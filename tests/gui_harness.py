"""Helpers for driving mklistg on a nested X server (Xephyr).

Most tests use the app's own scripting options (--keys TOKENS --dump FILE); a few send real key events with the
XTEST extension (python-xlib) to check the keyboard handling. Needs Xephyr and, for key events, python3-xlib."""
import os
import shutil
import subprocess
import tempfile
import time

try:
    from Xlib import X, XK, display as xdisplay
    from Xlib.ext import xtest
    HAVE_XLIB = True
except ImportError:  # pragma: no cover
    HAVE_XLIB = False


class XServer:
    def __init__(self, num=None, size="1100x760"):
        self.num = num or (90 + os.getpid() % 800)
        self.name = ":%d" % self.num
        self.proc = subprocess.Popen(["Xephyr", self.name, "-screen", size, "-noreset"],
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(50):
            time.sleep(0.1)
            if os.path.exists("/tmp/.X11-unix/X%d" % self.num):
                break
        time.sleep(0.3)

    def close(self):
        self.proc.terminate()
        try:
            self.proc.wait(3)
        except subprocess.TimeoutExpired:
            self.proc.kill()


class Result:
    """The parsed --dump file."""

    def __init__(self, text):
        self.kv = {}
        self.rows = []      # text rows
        self.styles = []    # the style letters of each text row
        for line in text.split("\n"):
            if line.startswith("|"):
                self.rows.append(line[1:])
            elif line.startswith("~"):
                self.styles.append(line[1:])
            elif "=" in line:
                k, v = line.split("=", 1)
                self.kv[k.split(" ")[0]] = v

    def __getitem__(self, k):
        return self.kv[k]

    def get(self, k, d=None):
        return self.kv.get(k, d)


class Env:
    def __init__(self, binary, x):
        self.binary = binary
        self.x = x
        self.root = tempfile.mkdtemp(prefix="mklistg-test-")
        self.home = os.path.join(self.root, "home")
        os.makedirs(self.home)
        self.data = os.path.join(self.root, "data")
        os.makedirs(self.data)

    def path(self, name):
        return os.path.join(self.data, name)

    def write(self, name, content):
        p = self.path(name)
        mode = "wb" if isinstance(content, bytes) else "w"
        with open(p, mode) as f:
            f.write(content)
        return p

    def environ(self):
        e = dict(os.environ)
        e["DISPLAY"] = self.x.name
        e["HOME"] = self.home
        e["XDG_CONFIG_HOME"] = os.path.join(self.home, ".config")
        e["GDK_BACKEND"] = "x11"
        return e

    def run(self, files, keys="", args=(), stdin=None, timeout=40, shot=None):
        """Start mklistg, run the key tokens, dump the state and exit. Returns a Result."""
        dump = os.path.join(self.root, "dump.txt")
        if os.path.exists(dump):
            os.remove(dump)
        cmd = [self.binary, "--size", "900x560"] + list(args)
        if keys:
            cmd += ["--keys", keys]
        cmd += ["--dump", dump]
        if shot:
            cmd += ["--screenshot", shot]
        cmd += list(files)
        r = subprocess.run(cmd, env=self.environ(), cwd=self.data, input=stdin, capture_output=True, timeout=timeout)
        if not os.path.exists(dump):
            raise AssertionError("no dump written (rc=%s): %s" % (r.returncode, r.stderr.decode(errors="replace")[-400:]))
        with open(dump, encoding="utf-8") as f:
            return Result(f.read())

    def cleanup(self):
        shutil.rmtree(self.root, ignore_errors=True)


class LiveApp:
    """mklistg left running, driven with real X key events; ends with a dump after --wait seconds."""

    def __init__(self, env, files, wait=3, args=()):
        self.env = env
        self.dump = os.path.join(env.root, "live.txt")
        if os.path.exists(self.dump):
            os.remove(self.dump)
        cmd = [env.binary, "--size", "900x560", "--wait", str(wait), "--dump", self.dump] + list(args) + list(files)
        self.proc = subprocess.Popen(cmd, env=env.environ(), cwd=env.data, stdout=subprocess.DEVNULL,
                                     stderr=subprocess.DEVNULL)
        self.d = xdisplay.Display(env.x.name)
        try:    # Xephyr has no Alt modifier by default: make Alt_L Mod1
            alt = self.d.keysym_to_keycode(XK.string_to_keysym("Alt_L"))
            mapping = self.d.get_modifier_mapping()
            mapping[X.Mod1MapIndex] = [alt]
            self.d.set_modifier_mapping(mapping)
        except Exception:
            pass
        time.sleep(1.2)
        self.win = self._find()
        if self.win is not None:
            try:
                self.win.set_input_focus(X.RevertToParent, X.CurrentTime)
                self.d.sync()
            except Exception:
                pass

    def _find(self, win=None, depth=0):
        win = win or self.d.screen().root
        try:
            name = win.get_wm_name()
        except Exception:
            name = None
        if name and "mklistg" in str(name) or (name and name.endswith(".txt")):
            return win
        if depth > 4:
            return None
        for c in win.query_tree().children:
            r = self._find(c, depth + 1)
            if r is not None:
                return r
        return None

    def key(self, name, shift=False, ctrl=False, alt=False, pause=0.15):
        ks = XK.string_to_keysym(name)
        kc = self.d.keysym_to_keycode(ks)
        mods = []
        if ctrl:
            mods.append(XK.string_to_keysym("Control_L"))
        if alt:
            mods.append(XK.string_to_keysym("Alt_L"))
        if shift:
            mods.append(XK.string_to_keysym("Shift_L"))
        for m in mods:
            xtest.fake_input(self.d, X.KeyPress, self.d.keysym_to_keycode(m))
        xtest.fake_input(self.d, X.KeyPress, kc)
        xtest.fake_input(self.d, X.KeyRelease, kc)
        for m in reversed(mods):
            xtest.fake_input(self.d, X.KeyRelease, self.d.keysym_to_keycode(m))
        self.d.sync()
        time.sleep(pause)

    def finish(self, timeout=15):
        try:
            self.proc.wait(timeout)
        except subprocess.TimeoutExpired:
            self.proc.kill()
        with open(self.dump, encoding="utf-8") as f:
            return Result(f.read())
