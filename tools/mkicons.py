#!/usr/bin/env python3
"""Regenerate the icon files of mklistg from icons/mklistg.svg:
     icons/mklistg-{16,32,48,64,128,256}.png   (rsvg-convert)
     gui/mklistg.ico                           (ImageMagick convert)
     gui/mklistg.res                           the icon as the MAINICON resource (written here, no resource compiler needed)
Run it from anywhere:  python3 tools/mkicons.py"""
import os
import struct
import subprocess

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SIZES = (16, 32, 48, 64, 128, 256)

def render():
    svg = os.path.join(ROOT, "icons", "mklistg.svg")
    pngs = []
    for n in SIZES:
        out = os.path.join(ROOT, "icons", "mklistg-%d.png" % n)
        subprocess.run(["rsvg-convert", "-w", str(n), "-h", str(n), svg, "-o", out], check=True)
        pngs.append(out)
    subprocess.run(["convert"] + pngs + [os.path.join(ROOT, "gui", "mklistg.ico")], check=True)

def res_entry(rtype, name, data):
    """one 32 bit .res resource: a type and a name (numbers or strings), then the data"""
    def ident(x):
        if isinstance(x, int):
            return struct.pack("<HH", 0xFFFF, x)
        return (x.upper() + "\0").encode("utf-16-le")
    body = ident(rtype) + ident(name)
    body += b"\0" * ((4 - (8 + len(body)) % 4) % 4)
    mem = 0x1010 if rtype == 3 else 0x1030
    head_size = 8 + len(body) + 16
    out = struct.pack("<II", len(data), head_size) + body
    out += struct.pack("<IHHII", 0, mem, 0x0409, 0, 0)
    out += data + b"\0" * ((4 - len(data) % 4) % 4)
    return out

def write_res():
    ico = open(os.path.join(ROOT, "gui", "mklistg.ico"), "rb").read()
    _, _, count = struct.unpack("<HHH", ico[:6])
    res = struct.pack("<IIHHHHIIII", 0, 32, 0xFFFF, 0, 0xFFFF, 0, 0, 0, 0, 0)   # the empty first entry
    group = struct.pack("<HHH", 0, 1, count)
    for i in range(count):
        w, h, cc, _, planes, bpp, size, off = struct.unpack("<BBBBHHII", ico[6 + 16 * i:22 + 16 * i])
        data = ico[off:off + size]
        res += res_entry(3, i + 1, data)                          # RT_ICON
        group += struct.pack("<BBBBHHIH", w, h, cc, 0, planes or 1, bpp or 32, size, i + 1)
    res += res_entry(14, "MAINICON", group)                      # RT_GROUP_ICON
    open(os.path.join(ROOT, "gui", "mklistg.res"), "wb").write(res)

if __name__ == "__main__":
    render()
    write_res()
    print("icons written")
