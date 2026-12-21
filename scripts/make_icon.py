#!/usr/bin/env python3
"""Generate AppIcon-1024.png with stdlib only (no PIL needed on CI)."""
import struct, zlib, os

W = H = 1024
out = os.path.join(os.path.dirname(__file__), "..", "NetSpeedFloat", "NetSpeedFloat",
                   "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
out = os.path.normpath(out)

def chunk(tag, data):
    c = struct.pack(">I", len(data)) + tag + data
    return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

rows = []
for y in range(H):
    row = bytearray(b"\x00")
    for x in range(W):
        # blue-to-teal diagonal gradient
        t = (x + y) / (2 * W)
        r = int(20 + 10 * t); g = int(90 + 110 * t); b = int(220 - 60 * t)
        # down arrow (green) left, up arrow (orange) right: simple shaft+head shapes
        def arrow(cx, top, bottom, pointing_down):
            if abs(x - cx) < 55 and top < y < bottom:
                return True
            if pointing_down:
                return bottom - 170 < y < bottom + 60 and abs(x - cx) < (bottom + 60 - y) * 0.9
            return top - 60 < y < top + 170 and abs(x - cx) < (y - (top - 60)) * 0.9
        if arrow(340, 260, 700, True):
            r, g, b = 60, 230, 140
        elif arrow(684, 324, 764, False):
            r, g, b = 255, 170, 60
        row += bytes((r, g, b, 255))
    rows.append(bytes(row))

png = b"\x89PNG\r\n\x1a\n"
png += chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(b"".join(rows), 6))
png += chunk(b"IEND", b"")
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "wb") as f:
    f.write(png)
print("wrote", out, len(png))
