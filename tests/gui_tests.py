#!/usr/bin/env python3
"""Behavioural tests for mklistg, the GUI, on a nested X server (Xephyr).

    python3 tests/gui_tests.py                 # tests build/mklistg
    MKLISTG_BIN=/path/to/mklistg python3 tests/gui_tests.py
    python3 tests/gui_tests.py -k markdown -v

Needs Xephyr, and python3-xlib for the tests that send real key events. Most tests drive the app with its own
--keys tokens and read back the state it writes with --dump (see `mklistg --help`)."""
import os
import subprocess
import sys
import time
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from gui_harness import Env, HAVE_XLIB, LiveApp, XServer  # noqa: E402

BIN = os.path.abspath(os.environ.get("MKLISTG_BIN", os.path.join(HERE, "..", "build", "mklistg")))
TESTS = []


def test(fn):
    TESTS.append(fn)
    return fn


def expect(cond, msg=""):
    if not cond:
        raise AssertionError(msg)


def eq(a, b, msg=""):
    if a != b:
        raise AssertionError("%s: expected %r, got %r" % (msg, b, a))


def lines(n, text="line of text"):
    return "".join("%d %s\n" % (i, text) for i in range(1, n + 1))


MD = ("# Title\n- item **bold** and *it*\n1. `code` [site](http://x.y) \\*lit\\*\n> quote\n"
      "snake_case_name 2 * 3 * 4\n---\n")
ANSI = "plain \x1b[1mbold\x1b[0m \x1b[4mul\x1b[24m \x1b[31mred\x1b[0m \x1b[7mrv\x1b[0m \x1b]8;;http://x\x1b\\link\x1b]8;;\x1b\\\n"
MAN = "N\bNA\bAM\bME\bE  _\bu_\bn_\bd x\n"


@test
def text_view(env):
    p = env.write("a.txt", lines(100))
    r = env.run([p])
    eq(r["mode"], "text")
    eq(r["file"], "a.txt")
    eq(r.rows[0], "1 line of text")
    eq(r["first"], "1")
    expect(int(r["last"]) >= 15, "fills the window: %s" % r["last"])
    eq(r["tabs"], "1")
    r = env.run([p], "pgdn")
    expect(int(r["first"]) > 10, "page down scrolled: %s" % r["first"])
    r = env.run([p], "end")
    eq(r["percent"], "100")
    r = env.run([p], "end home")
    eq(r["first"], "1")


@test
def unicode_text(env):
    p = env.write("u.txt", "café ☺ 中 €\n")
    r = env.run([p])
    eq(r.rows[0], "café ☺ 中 €", "real Unicode, not CP437 '?'")


@test
def markdown_formatting(env):
    p = env.write("d.md", MD)
    r = env.run([p])
    eq(r.rows[0], "Title")
    eq(r.rows[1], "• item bold and it")
    eq(r.rows[2], "1. code site *lit*")
    eq(r.rows[3], "quote")
    eq(r.rows[4], "snake_case_name 2 * 3 * 4", "no false emphasis")
    expect(set(r.rows[5]) == {"─"}, "rule drawn")
    eq(r.styles[0], "HHHHH")
    expect(r.styles[1].count("B") == 4 and r.styles[1].count("I") == 2, "bold and italic: " + r.styles[1])
    expect("C" in r.styles[2] and "L" in r.styles[2], "code and link: " + r.styles[2])
    eq(r.styles[3], "QQQQQ")
    r = env.run([p], "md")
    eq(r.rows[0], "# Title", "raw when markdown is off")
    p2 = env.write("d.txt", MD)
    r = env.run([p2])
    eq(r.rows[0], "# Title", "only .md files are formatted")


@test
def ansi_and_man_formatting(env):
    p = env.write("a.txt", ANSI + MAN)
    r = env.run([p])
    eq(r.rows[0], "plain bold ul red rv link")
    st = r.styles[0]
    eq(st[6:10], "BBBB", "bold")
    eq(st[11:13], "UU", "underline")
    eq(st[14:17], "ccc", "colour")
    eq(st[18:20], "VV", "reverse")
    eq(r.rows[1], "NAME  und x")
    eq(r.styles[1][:4], "BBBB", "overstrike bold")
    eq(r.styles[1][6:9], "UUU", "overstrike underline")
    r = env.run([p], "ansi")
    expect("\x1b" in r.rows[0] or "←" in r.rows[0], "raw escapes when off: %r" % r.rows[0])


@test
def hex_view_and_search_highlight(env):
    p = env.write("b.bin", bytes(range(256)) * 4)
    r = env.run([p])
    eq(r["mode"], "hex", "binary files open in hex")
    expect(r.rows[0].startswith("000000  00 01 02 03"), r.rows[0])
    expect(r.rows[1].startswith("000010  10 11"), r.rows[1])
    r = env.run([p], "bytes:41,42,43")
    expect("*" in "".join(r.rows), "match highlighted in hex")
    r = env.run([p], "hex")
    eq(r["mode"], "text", "toggled to text")
    t = env.write("t.txt", lines(5))
    r = env.run([t], "hex")
    eq(r["mode"], "hex", "toggled to hex")


@test
def find_regex_bytes_goto(env):
    p = env.write("f.txt", lines(400, "alpha beta") + "needle here\n" + lines(100, "gamma"))
    r = env.run([p], "find:NEEDLE")
    expect("needle" in "\n".join(r.rows), "found, any case")
    expect(any("*" in s for s in r.styles), "hit highlighted")
    r = env.run([p], "exact:NEEDLE")
    expect("not found" in r["message"].lower(), r["message"])
    r = env.run([p], "rx:^needle_h.re")
    expect("needle here" in "\n".join(r.rows), "regex")
    r = env.run([p], "rx:(unclosed")
    expect("regex" in r["message"].lower(), r["message"])
    r = env.run([p], "bytes:6e,65,65,64,6c,65")
    expect("needle here" in "\n".join(r.rows), "bytes")
    r = env.run([p], "goto:250")
    eq(r["first"], "250")
    r = env.run([p], "find:gamma find:gamma next")
    expect("gamma" in "\n".join(r.rows), "next")


@test
def options_toggle(env):
    p = env.write("w.txt", "x" * 300 + "\n" + "a\tb\n")
    r = env.run([p])
    eq(len(r.rows[0]), int(r["cols"].split()[0]), "line is cut at the window width")
    r = env.run([p], "wrap")
    eq(len(r.rows[0]), int(r["cols"].split()[0]), "wrapped to the width")
    expect(len(r.rows) > 2, "the long line takes several rows")
    r = env.run([p], "right right")
    eq(r["col"], "17", "scrolled sideways")
    r = env.run([p])
    expect("a       b" in r.rows[1], "tabs expanded: %r" % r.rows[1])
    r = env.run([p], "tabs")
    expect("\t" in r.rows[1] or "○" in r.rows[1], "tab shown raw: %r" % r.rows[1])


@test
def big_file_windows(env):
    p = env.write("huge.txt", "".join("line %07d the quick brown fox\n" % i for i in range(1, 100001)))
    r = env.run([p], "goto:90000", args=["--mem", "64K"])
    eq(r["byoffset"], "1", "windowed: positions are byte offsets")
    expect(r.rows[0].startswith("line 0090000"), r.rows[0])
    r = env.run([p], "goto:90000 down down find:0090050", args=["--mem", "64K"])
    expect(any("*" in s for s in r.styles), "match found in a reloaded window")
    r = env.run([p], "end", args=["--mem", "64K"])
    eq(r["percent"], "100")
    expect(r.rows[-1].startswith("line 0100000") or r.rows[-2].startswith("line 0100000"), r.rows[-2:])


@test
def tabs_open_close(env):
    a = env.write("a.txt", "first file\n")
    b = env.write("b.txt", "second file\n")
    r = env.run([a, b])
    eq(r["tabs"], "2")
    eq(r["file"], "a.txt")
    r = env.run([a, b], "nexttab")
    eq(r["file"], "b.txt")
    eq(r.rows[0], "second file")
    r = env.run([a], "open:" + b)
    eq(r["tabs"], "2")
    eq(r["file"], "b.txt", "a newly opened file becomes the active tab")
    r = env.run([a, b], "close")
    eq(r["tabs"], "1")
    eq(r["file"], "b.txt")
    r = env.run([a], "close")
    eq(r["tabs"], "0")


@test
def stdin_pager(env):
    r = env.run([], stdin=b"from a pipe\nsecond \x1b[1mline\x1b[0m\n")
    eq(r["file"], "(stdin)")
    eq(r.rows[0], "from a pipe")
    eq(r.rows[1], "second line")
    eq(r.styles[1][7:], "BBBB")
    r = env.run(["-"], "end", stdin=lines(50).encode())
    eq(r["last"], "50")


@test
def selection_and_copy(env):
    p = env.write("s.txt", "alpha beta gamma\nsecond line here\nthird\n")
    r = env.run([p], "sel:0:6:1:6 copy")
    eq(r["clipboard"], "beta gamma\\nsecond", "drag selection, copied as displayed")
    expect("S" in r.styles[0] and "S" in r.styles[1], "selection highlighted")
    r = env.run([p], "word:0:8 copy")
    eq(r["clipboard"], "beta")
    r = env.run([p], "line:1 copy")
    eq(r["clipboard"], "second line here")
    f = env.write("m.md", "**bold** text\n")
    r = env.run([f], "selall copy")
    eq(r["clipboard"], "bold text", "copy gives the text as shown (markers removed)")
    r = env.run([p], "copy")
    expect("nothing" in r["message"].lower(), r["message"])


@test
def themes_and_screenshot(env):
    p = env.write("a.txt", lines(30))
    shot = os.path.join(env.root, "shot.png")
    r = env.run([p], "dark", shot=shot)
    eq(r["theme"], "dark")
    expect(os.path.getsize(shot) > 3000, "screenshot written")
    r = env.run([p], "bigger bigger")
    expect(int(r["cols"].split()[0]) < 96, "a larger font means fewer columns: %s" % r["cols"])


@test
def real_key_events(env):
    if not HAVE_XLIB:
        raise AssertionError("python3-xlib is needed for this test")
    p = env.write("k.txt", lines(200))
    app = LiveApp(env, [p], wait=4)
    for _ in range(3):
        app.key("Down")
    app.key("Next")
    app.key("F2")
    r = app.finish()
    eq(r["mode"], "hex", "F2 toggles hex")
    expect(int(r["first"]) > 3, "keys scrolled: %s" % r["first"])
    app = LiveApp(env, [p], wait=4)
    app.key("End")
    app.key("Home")
    app.key("Down")
    app.key("w")
    app.key("h", alt=True)
    r = app.finish()
    eq(r["mode"], "hex", "Alt+H toggles hex")
    app = LiveApp(env, [p], wait=30)
    app.key("x", alt=True)
    t0 = time.time()
    app.proc.wait(10)
    expect(time.time() - t0 < 9, "Alt+X quits")
    app = LiveApp(env, [p], wait=4)
    app.key("End")
    app.key("Home")
    app.key("Down")
    app.key("Down")
    r = app.finish()
    eq(r["first"], "3", "End, Home, Down, Down")


@test
def find_and_goto_dialogs(env):
    if not HAVE_XLIB:
        raise AssertionError("python3-xlib is needed for this test")
    p = env.write("d.txt", lines(300, "alpha") + "needle here\n" + lines(50, "omega"))
    app = LiveApp(env, [p], wait=8)
    app.key("f", ctrl=True, pause=1.0)
    for ch in "needle":
        app.key(ch, pause=0.1)
    app.key("Return", pause=1.0)
    r = app.finish(timeout=20)
    expect("needle here" in "\n".join(r.rows), "Ctrl+F dialog found the text: %r" % r.rows[:2])
    expect(any("*" in s for s in r.styles), "hit highlighted")
    app = LiveApp(env, [p], wait=8)
    app.key("g", ctrl=True, pause=1.0)
    for ch in "120":
        app.key(ch, pause=0.1)
    app.key("Return", pause=1.0)
    r = app.finish(timeout=20)
    eq(r["first"], "120", "Ctrl+G dialog")


@test
def version_and_help(env):
    r = subprocess.run([BIN, "--version"], capture_output=True, text=True)
    expect(r.stdout.startswith("mklistg "), r.stdout)
    r = subprocess.run([BIN, "--help"], capture_output=True, text=True)
    expect("usage" in r.stdout.lower(), r.stdout)


def main(argv):
    pattern = None
    verbose = "-v" in argv
    if "-k" in argv:
        pattern = argv[argv.index("-k") + 1]
    if not os.path.exists(BIN):
        print("binary not found: %s (run `make gui`, or set MKLISTG_BIN)" % BIN)
        return 2
    selected = [t for t in TESTS if pattern is None or pattern in t.__name__]
    x = XServer()
    print("testing %s (%d tests) on %s" % (BIN, len(selected), x.name))
    failed = []
    t0 = time.time()
    try:
        for t in selected:
            env = Env(BIN, x)
            start = time.time()
            status = "ok"
            try:
                t(env)
            except Exception as e:  # noqa: BLE001
                status = "FAIL"
                failed.append((t.__name__, e, traceback.format_exc() if verbose else ""))
            finally:
                env.cleanup()
            print("  %-4s %-36s %.1fs" % (status, t.__name__, time.time() - start))
    finally:
        x.close()
    print()
    for name, err, tb in failed:
        print("FAILED %s: %s" % (name, err))
        if tb:
            print(tb)
    print("%d passed, %d failed in %.0fs" % (len(selected) - len(failed), len(failed), time.time() - t0))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
