"""Unpack the raw files (scripts, menus, string tables) of CoD 4 zones, read only. unpack.py <zone>..."""
import os, re, struct, sys, zlib
ROOT = os.path.dirname(os.path.abspath(__file__))
ZONE = r"E:\Call of Duty 4 Modern Warfare\zone\english"
RAW = re.compile(rb"\xff\xff\xff\xff(....)\xff\xff\xff\xff([a-zA-Z0-9_/\\.\-]{3,96}\.(?:gsc|csc|cfg|atr|rmb|vision|menu|txt|csv|shock|arena|lightshow|sun))\x00", re.S)
for zone in sys.argv[1:]:
    data = open(os.path.join(ZONE, zone + ".ff"), "rb").read()
    print(zone, data[:12])
    z = zlib.decompressobj().decompress(data[12:])
    out = os.path.join(ROOT, "dump", zone); os.makedirs(out, exist_ok=True)
    open(os.path.join(ROOT, "dump", zone + ".zone"), "wb").write(z)
    n = 0
    for m in RAW.finditer(z):
        size = struct.unpack("<I", m[1])[0]
        if size > 4 << 20 or z[m.end() + size:m.end() + size + 1] != b"\0": continue
        p = os.path.join(out, m[2].decode().replace("\\", "/")); os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "wb").write(z[m.end():m.end() + size]); n += 1
    print(zone, len(z), n, "raw files")
