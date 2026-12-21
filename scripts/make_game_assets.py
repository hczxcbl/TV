#!/usr/bin/env python3
"""Generate all binary assets for StarGuard （星际塔防） with Python stdlib only.

Why: GitHub push in this workflow is text-only, so PNG/WAV assets are
generated deterministically at Codemagic build time (and can be generated
locally the same way). Assets produced:
  - AppIcon-1024.png            (into Assets.xcassets)
  - bg_chapter1/2/3.png         1792x1008 chapter backgrounds (used in game)
  - music_chapter1/2/3.wav      28s stereo loops, one per chapter
  - sfx_*.wav                   synthesized sound effects
Total asset size is tuned so the final IPA lands around 20 MB.
"""
import array
import math
import os
import random
import struct
import wave
import zlib

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
APP_DIR = os.path.join(ROOT, "StarGuard", "StarGuard")
RES_DIR = os.path.join(APP_DIR, "Resources")
ICON_PATH = os.path.join(APP_DIR, "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")

# ---------------------------------------------------------------- PNG writer

def _chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(
        ">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path, width, height, rows):
    """rows: list of bytearray, each = 1 filter byte + width*3 RGB bytes."""
    raw = b"".join(bytes(r) for r in rows)
    png = b"\x89PNG\r\n\x1a\n"
    png += _chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += _chunk(b"IDAT", zlib.compress(raw, 6))
    png += _chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)
    return len(png)


def set_px(rows, width, height, x, y, rgb):
    if 0 <= x < width and 0 <= y < height:
        i = 1 + x * 3
        rows[y][i:i + 3] = bytes(max(0, min(255, int(c))) for c in rgb)


def fill_rect(rows, width, height, x0, y0, x1, y1, rgb):
    x0, x1 = max(0, x0), min(width, x1)
    if x0 >= x1:
        return
    seg = bytes(rgb) * (x1 - x0)
    for y in range(max(0, y0), min(height, y1)):
        i = 1 + x0 * 3
        rows[y][i:i + len(seg)] = seg


def fill_circle(rows, width, height, cx, cy, radius, color_fn):
    for y in range(max(0, cy - radius), min(height, cy + radius)):
        dy = y - cy
        dx = int(math.sqrt(max(0, radius * radius - dy * dy)))
        for x in range(max(0, cx - dx), min(width, cx + dx)):
            set_px(rows, width, height, x, y, color_fn(x, y, dx))


# ------------------------------------------------------------- backgrounds

BG_W, BG_H = 1792, 1008

PALETTES = {
    1: dict(top=(6, 18, 54), bottom=(10, 74, 84), nebula=(46, 130, 170),
            terrain=(9, 44, 40), terrain_hi=(20, 84, 72)),
    2: dict(top=(2, 4, 18), bottom=(30, 32, 52), nebula=(76, 88, 132),
            terrain=(86, 88, 98), terrain_hi=(128, 130, 140)),
    3: dict(top=(20, 4, 44), bottom=(64, 12, 54), nebula=(158, 64, 148),
            terrain=(32, 14, 48), terrain_hi=(66, 30, 84)),
}


def make_background(chapter):
    rng = random.Random(1000 + chapter * 77)
    pal = PALETTES[chapter]
    width, height = BG_W, BG_H
    grids = []
    for cell in (256, 128, 64):
        gw, gh = width // cell + 2, height // cell + 2
        grids.append(([[rng.random() for _ in range(gw)] for _ in range(gh)], cell))
    rows = []
    for y in range(height):
        v = y / height
        br = pal["top"][0] + (pal["bottom"][0] - pal["top"][0]) * v
        bg = pal["top"][1] + (pal["bottom"][1] - pal["top"][1]) * v
        bb = pal["top"][2] + (pal["bottom"][2] - pal["top"][2]) * v
        noise = [0.0] * width
        for g, cell in grids:
            gy = y // cell
            fy = (y % cell) / cell
            grow = [a * (1 - fy) + b * fy for a, b in zip(g[gy], g[gy + 1])]
            out = []
            for gx in range(len(grow) - 1):
                a = grow[gx]
                d = (grow[gx + 1] - a) / cell
                out.extend(a + d * i for i in range(cell))
            noise = [n + o for n, o in zip(noise, out[:width])]
        grain = rng.randbytes(width)
        vals = []
        ap = vals.append
        nr, ng, nb = pal["nebula"]
        for n, gr in zip(noise, grain):
            gg = (gr - 128) // 10
            t = max(0.0, n / 3.0 - 0.32) * 1.5  # nebula only in bright noise areas
            ap(max(0, min(255, int(br + (nr - br) * t + gg))))
            ap(max(0, min(255, int(bg + (ng - bg) * t + gg))))
            ap(max(0, min(255, int(bb + (nb - bb) * t + gg))))
        row = bytearray(width * 3 + 1)
        row[1:] = bytes(vals)
        rows.append(row)

    # stars
    for _ in range(1100):
        x = rng.randrange(width)
        y = rng.randrange(int(height * 0.82))
        b = rng.choice((140, 180, 220, 255, 255))
        tint = rng.choice(((b, b, b), (b, b, int(b * 0.8)), (int(b * 0.8), b, b)))
        set_px(rows, width, height, x, y, tint)
        if rng.random() < 0.18:
            set_px(rows, width, height, x + 1, y, tint)
            set_px(rows, width, height, x, y + 1, tint)

    # planet
    if chapter == 1:
        cx, cy, r = int(width * 0.82), int(height * 0.20), 92
        def planet(x, y, dx, cx=cx, cy=cy, r=r):
            shade = 0.45 + 0.55 * max(0.0, 1.0 - ((x - cx) / r) * 0.5 - ((y - cy) / r) * 0.4)
            band = 0.85 + 0.15 * math.sin((y - cy) * 0.11)
            return (int(70 * shade * band), int(140 * shade * band), int(210 * shade))
        fill_circle(rows, width, height, cx, cy, r, planet)
    elif chapter == 2:
        cx, cy, r = int(width * 0.16), int(height * 0.18), 78  # Earth seen from Moon
        def earth(x, y, dx, cx=cx, cy=cy, r=r):
            n = math.sin(x * 0.045) * math.cos(y * 0.05)
            if n > 0.35:
                return (52, 150, 84)
            return (36, 96, 196)
        fill_circle(rows, width, height, cx, cy, r, earth)
    else:
        cx, cy, r = int(width * 0.80), int(height * 0.24), 118
        def giant(x, y, dx, cx=cx, cy=cy, r=r):
            band = 0.7 + 0.3 * math.sin((y - cy) * 0.07)
            return (int(196 * band), int(112 * band), int(150 * band))
        fill_circle(rows, width, height, cx, cy, r, giant)
        # ring
        for x in range(cx - int(r * 1.9), cx + int(r * 1.9)):
            t = (x - cx) / (r * 1.9)
            if abs(t) < 0.55:
                continue
            y = cy + int(26 * t)
            for k in range(-3, 4):
                set_px(rows, width, height, x, y + k, (226, 196, 170))

    # terrain silhouette with noisy profile
    base_y = int(height * (0.86 if chapter != 2 else 0.80))
    profile = []
    level = 0.0
    for x in range(width):
        level += rng.uniform(-1.6, 1.6)
        level *= 0.985
        profile.append(base_y + int(level + 26 * math.sin(x * 0.004 + chapter)
                                    + 12 * math.sin(x * 0.017 + chapter * 2)))
    for x in range(width):
        top = profile[x]
        for y in range(top, height):
            depth = (y - top) / max(1, height - top)
            c = tuple(int(pal["terrain_hi"][i] * (1 - depth) + pal["terrain"][i] * depth)
                      for i in range(3))
            set_px(rows, width, height, x, y, c)
    # terrain texture speckles
    for _ in range(2600):
        x = rng.randrange(width)
        y = rng.randrange(profile[x], height)
        b = rng.randrange(-24, 30)
        i = 1 + x * 3
        for k in range(3):
            rows[y][i + k] = max(0, min(255, rows[y][i + k] + b))

    if chapter == 1:
        # city skyline with lit windows on the horizon
        x = 30
        while x < width - 60:
            bw = rng.randrange(46, 110)
            bh = rng.randrange(50, 190)
            ground = profile[min(width - 1, x + bw // 2)]
            fill_rect(rows, width, height, x, ground - bh, x + bw, ground + 4, (10, 22, 40))
            for _ in range(bw * bh // 260):
                wx = rng.randrange(x + 5, x + bw - 5)
                wy = rng.randrange(ground - bh + 8, ground - 6)
                fill_rect(rows, width, height, wx, wy, wx + 4, wy + 6, (255, 214, 120))
            x += bw + rng.randrange(8, 40)
    elif chapter == 2:
        # craters + a small moon base dome
        for _ in range(26):
            cx = rng.randrange(60, width - 60)
            cy = rng.randrange(profile[cx] + 16, height - 14)
            r = rng.randrange(12, 44)
            fill_circle(rows, width, height, cx, cy, r,
                        lambda x, y, dx: (64, 66, 76))
            fill_circle(rows, width, height, cx, cy - 3, max(4, r - 6),
                        lambda x, y, dx: (96, 98, 108))
        dx, dy = int(width * 0.68), profile[int(width * 0.68)]
        fill_circle(rows, width, height, dx, dy, 64,
                    lambda x, y, dx2: (168, 186, 204) if y <= dy else (86, 88, 98))
        fill_rect(rows, width, height, dx - 12, dy - 34, dx + 12, dy, (40, 60, 84))
    else:
        # asteroids
        for _ in range(20):
            cx = rng.randrange(50, width - 50)
            cy = rng.randrange(50, int(height * 0.66))
            r = rng.randrange(10, 42)
            wob = [rng.uniform(0.72, 1.0) for _ in range(36)]
            for y in range(cy - r, cy + r):
                for x in range(cx - r, cx + r):
                    ddx, ddy = x - cx, y - cy
                    ang = int((math.atan2(ddy, ddx) + math.pi) / (2 * math.pi) * 36) % 36
                    if ddx * ddx + ddy * ddy <= (r * wob[ang]) ** 2:
                        shade = 0.6 + 0.4 * max(0.0, 1 - (ddx + ddy) / (2 * r))
                        set_px(rows, width, height, x, y,
                               (int(112 * shade), int(96 * shade), int(104 * shade)))

    path = os.path.join(RES_DIR, "bg_chapter%d.png" % chapter)
    return path, write_png(path, width, height, rows)


# ------------------------------------------------------------------- icon

def make_icon():
    size = 1024
    rng = random.Random(42)
    rows = []
    for y in range(size):
        v = y / size
        row = bytearray(size * 3 + 1)
        vals = []
        for x in range(size):
            t = (x + y) / (2 * size)
            vals.extend((int(8 + 26 * t), int(16 + 44 * v), int(64 + 90 * (1 - t))))
        row[1:] = bytes(vals)
        rows.append(row)
    for _ in range(420):
        x, y = rng.randrange(size), rng.randrange(size)
        b = rng.choice((160, 210, 255))
        set_px(rows, size, size, x, y, (b, b, b))
        set_px(rows, size, size, x + 1, y, (b, b, b))
    # planet
    cx, cy, r = 512, 430, 300
    def planet(x, y, dx):
        shade = 0.4 + 0.6 * max(0.0, 1.0 - ((x - cx) / r) * 0.45 - ((y - cy) / r) * 0.35)
        band = 0.85 + 0.15 * math.sin((y - cy) * 0.045)
        return (int(46 * shade * band), int(150 * shade * band), int(226 * shade))
    fill_circle(rows, size, size, cx, cy, r, planet)
    # tower silhouette in front of planet
    fill_rect(rows, size, size, 512, 486, 796, 534, (22, 36, 64))    # cannon barrel
    fill_rect(rows, size, size, 756, 470, 812, 550, (16, 26, 48))    # muzzle
    fill_rect(rows, size, size, 438, 560, 586, 902, (16, 26, 48))    # tower body
    fill_rect(rows, size, size, 398, 520, 626, 592, (22, 36, 64))    # top platform
    for bx in (398, 478, 558):                                       # battlements
        fill_rect(rows, size, size, bx, 478, bx + 68, 524, (22, 36, 64))
    fill_circle(rows, size, size, 512, 510, 58, lambda x, y, dx: (255, 196, 64))
    fill_circle(rows, size, size, 512, 510, 28, lambda x, y, dx: (255, 240, 190))
    for wy in (650, 740, 830):                                       # lit windows
        fill_rect(rows, size, size, 488, wy, 536, wy + 34, (255, 214, 120))
    fill_rect(rows, size, size, 356, 902, 668, 944, (16, 26, 48))   # base
    return ICON_PATH, write_png(ICON_PATH, size, size, rows)


# ------------------------------------------------------------------ music

SR = 32000
SINE = [math.sin(2 * math.pi * i / 8192) for i in range(8192)]
_note_cache = {}


def note_buffer(freq, frames, amp, harmonics):
    key = (round(freq, 2), frames, amp, harmonics)
    buf = _note_cache.get(key)
    if buf is not None:
        return buf
    out = array.array("f", [0.0]) * frames
    phase = 0.0
    inc = freq / SR * 8192
    attack = max(1, int(SR * 0.012))
    for i in range(frames):
        v = 0.0
        for hi, ha in enumerate(harmonics):
            v += ha * SINE[int(phase * (hi + 1)) & 8191]
        env = min(1.0, i / attack) * max(0.0, 1.0 - 0.72 * i / frames)
        out[i] = v * amp * env
        phase += inc
        if phase >= 8192:
            phase -= 8192
    _note_cache[key] = out
    return out


def mix_into(track, start, buf, gain=1.0):
    end = min(len(track), start + len(buf))
    for i in range(end - start):
        track[start + i] += buf[i] * gain


TRACKS = {
    1: dict(seed=11, bar=2.0, chords=[(110.0, 164.8, 220.0), (87.3, 130.8, 174.6),
                                      (98.0, 146.8, 196.0), (130.8, 196.0, 261.6)],
            lead=[440.0, 523.3, 659.3, 587.3, 523.3, 440.0, 392.0, 440.0],
            harm=(1.0, 0.42, 0.16, 0.06), drum=0.07),
    2: dict(seed=22, bar=2.0, chords=[(98.0, 146.8, 196.0), (73.4, 110.0, 146.8),
                                      (82.4, 123.5, 164.8), (110.0, 164.8, 220.0)],
            lead=[392.0, 493.9, 587.3, 493.9, 440.0, 392.0, 329.6, 392.0],
            harm=(1.0, 0.3, 0.22, 0.1), drum=0.05),
    3: dict(seed=33, bar=2.0, chords=[(82.4, 123.5, 164.8), (82.4, 110.0, 138.6),
                                      (73.4, 110.0, 146.8), (98.0, 146.8, 185.0)],
            lead=[329.6, 415.3, 493.9, 659.3, 587.3, 493.9, 415.3, 329.6],
            harm=(1.0, 0.55, 0.28, 0.14), drum=0.10),
}
MUSIC_SECONDS = 28


def make_music(chapter):
    cfg = TRACKS[chapter]
    rng = random.Random(cfg["seed"])
    frames = SR * MUSIC_SECONDS
    left = array.array("f", [0.0]) * frames
    right = array.array("f", [0.0]) * frames
    bar_frames = int(SR * cfg["bar"])
    step = bar_frames // 4
    bars = frames // bar_frames
    for bar in range(bars):
        chord = cfg["chords"][bar % len(cfg["chords"])]
        start = bar * bar_frames
        # pad chords (stereo spread)
        for ci, f in enumerate(chord):
            buf = note_buffer(f * 2, bar_frames, 0.085, cfg["harm"])
            mix_into(left if ci % 2 == 0 else right, start, buf)
            mix_into(right if ci % 2 == 0 else left, start, buf, 0.55)
        # bass + arpeggio + lead
        for s in range(4):
            st = start + s * step
            bass = note_buffer(chord[0], step, 0.20, cfg["harm"])
            mix_into(left, st, bass)
            mix_into(right, st, bass)
            arp = note_buffer(chord[s % 3] * 4, step, 0.10, cfg["harm"])
            mix_into(right if s % 2 else left, st, arp)
            if bar % 2 == 1:
                lead_note = cfg["lead"][(bar * 2 + s) % len(cfg["lead"])]
                lead = note_buffer(lead_note, step, 0.11, (1.0, 0.35, 0.12))
                mix_into(left, st, lead, 0.8)
                mix_into(right, st, lead, 0.8)
        # drums: hats + kick thump
        for s in range(8):
            st = start + s * (bar_frames // 8)
            n = 1100
            for i in range(n):
                v = (rng.random() * 2 - 1) * cfg["drum"] * (1 - i / n)
                if st + i < frames:
                    left[st + i] += v
                    right[st + i] += v
        for s in (0, 2):
            st = start + s * step
            kick = note_buffer(58.0, SR // 6, 0.30, (1.0, 0.2))
            mix_into(left, st, kick)
            mix_into(right, st, kick)
    peak = max(max(left), -min(left), max(right), -min(right), 0.001)
    scale = 0.92 / peak
    pcm = array.array("h", [0]) * (frames * 2)
    for i in range(frames):
        pcm[i * 2] = int(max(-1.0, min(1.0, left[i] * scale)) * 32767)
        pcm[i * 2 + 1] = int(max(-1.0, min(1.0, right[i] * scale)) * 32767)
    path = os.path.join(RES_DIR, "music_chapter%d.wav" % chapter)
    os.makedirs(RES_DIR, exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    return path, os.path.getsize(path)


# -------------------------------------------------------------------- sfx

SFX_SR = 22050


def write_wav_mono(path, samples):
    pcm = array.array("h", [int(max(-1.0, min(1.0, s)) * 32767) for s in samples])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SFX_SR)
        w.writeframes(pcm.tobytes())
    return os.path.getsize(path)


def tone(freq0, freq1, seconds, amp=0.5, harmonics=(1.0, 0.3), decay=2.2):
    n = int(SFX_SR * seconds)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        f = freq0 + (freq1 - freq0) * t
        phase += 2 * math.pi * f / SFX_SR
        v = sum(ha * math.sin(phase * (hi + 1)) for hi, ha in enumerate(harmonics))
        out.append(v * amp * math.exp(-decay * t) * min(1.0, i / 120))
    return out


def noise_burst(seconds, amp=0.6, decay=3.0, smooth=6, seed=5):
    rng = random.Random(seed)
    n = int(SFX_SR * seconds)
    out = []
    acc = 0.0
    for i in range(n):
        acc += ((rng.random() * 2 - 1) - acc) / max(1, smooth)
        out.append(acc * amp * 2.4 * math.exp(-decay * i / n))
    return out


def mix_samples(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for t in tracks:
        for i, v in enumerate(t):
            out[i] += v
    return out


def sequence(notes):
    out = []
    for samples, gap in notes:
        out.extend(samples)
        out.extend([0.0] * int(SFX_SR * gap))
    return out


def make_sfx():
    specs = {
        "sfx_shoot.wav": tone(880, 320, 0.09, 0.32, (1.0, 0.2), 3.0),
        "sfx_missile.wav": mix_samples(tone(240, 980, 0.34, 0.30, (1.0, 0.4), 1.2),
                                       noise_burst(0.34, 0.20, 1.6, 3, 6)),
        "sfx_laser.wav": tone(1560, 1180, 0.16, 0.26, (1.0, 0.5, 0.25), 1.4),
        "sfx_freeze.wav": tone(1240, 1860, 0.28, 0.30, (1.0, 0.6, 0.3), 1.8),
        "sfx_arc.wav": mix_samples(tone(2200, 700, 0.18, 0.24, (1.0, 0.7), 2.4),
                                   noise_burst(0.18, 0.26, 2.2, 1, 7)),
        "sfx_cannon.wav": mix_samples(tone(120, 46, 0.42, 0.62, (1.0, 0.5, 0.2), 2.0),
                                      noise_burst(0.42, 0.42, 2.0, 8, 8)),
        "sfx_explosion.wav": mix_samples(noise_burst(0.7, 0.66, 2.4, 10, 9),
                                         tone(96, 38, 0.7, 0.5, (1.0, 0.4), 1.8)),
        "sfx_build.wav": sequence([(tone(392, 392, 0.1, 0.4), 0.02),
                                   (tone(587, 587, 0.14, 0.4), 0.0)]),
        "sfx_upgrade.wav": sequence([(tone(523, 523, 0.09, 0.4), 0.02),
                                     (tone(659, 659, 0.09, 0.4), 0.02),
                                     (tone(784, 784, 0.16, 0.42), 0.0)]),
        "sfx_coin.wav": sequence([(tone(988, 988, 0.07, 0.34), 0.01),
                                  (tone(1319, 1319, 0.14, 0.34), 0.0)]),
        "sfx_leak.wav": tone(330, 147, 0.45, 0.5, (1.0, 0.45, 0.2), 1.2),
        "sfx_click.wav": tone(740, 740, 0.05, 0.3, (1.0,), 3.0),
        "sfx_wave.wav": sequence([(tone(262, 262, 0.16, 0.42, (1.0, 0.4, 0.2)), 0.03),
                                  (tone(392, 392, 0.24, 0.42, (1.0, 0.4, 0.2)), 0.0)]),
        "sfx_victory.wav": sequence([(tone(f, f, 0.18, 0.42, (1.0, 0.35, 0.15)), 0.03)
                                     for f in (523, 659, 784, 1047)]),
        "sfx_defeat.wav": sequence([(tone(f, f, 0.26, 0.42, (1.0, 0.35, 0.15)), 0.04)
                                    for f in (392, 330, 262, 196)]),
    }
    results = []
    for name, samples in specs.items():
        path = os.path.join(RES_DIR, name)
        results.append((path, write_wav_mono(path, samples)))
    return results


def main():
    total = 0
    for chapter in (1, 2, 3):
        path, size = make_background(chapter)
        print("bg", os.path.basename(path), size)
        total += size
    path, size = make_icon()
    print("icon", size)
    total += size
    for chapter in (1, 2, 3):
        path, size = make_music(chapter)
        print("music", os.path.basename(path), size)
        total += size
    for path, size in make_sfx():
        print("sfx", os.path.basename(path), size)
        total += size
    print("TOTAL_ASSETS_BYTES", total)


if __name__ == "__main__":
    main()
