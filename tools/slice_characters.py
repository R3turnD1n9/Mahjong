#!/usr/bin/env python3
"""
Slice the 4 Neon Mahjong Parlor character concept portraits and HUD expression icons
from docs/concept/sample_characters.jpg (1376x768) into crisp Hi-Bit PNGs under
assets/characters/<id>/.
"""

import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "docs" / "concept" / "sample_characters.jpg"
OUT = ROOT / "assets" / "characters"

# Four evenly spaced columns in 1376x768 (each panel ~344px wide)
# Panel portrait interior: y ~ 94..616 (h=522), x_offset inside each 344px column: +24..+320 (w=296)
# Two square expression icons underneath each panel:
#   Left icon (confident/neutral):  y ~ 630..738 (108x108), x_offset ~ +48..+156
#   Right icon (sweat/shock):       y ~ 630..738 (108x108), x_offset ~ +188..+296
CHARS = [
    ("tsumugi", 0),
    ("rin", 1),
    ("momo", 2),
    ("yoi", 3),
]

def run(cmd):
    subprocess.run(cmd, check=True)

def main():
    col_w = 344
    for cid, idx in CHARS:
        cdir = OUT / cid
        cdir.mkdir(parents=True, exist_ok=True)
        x0 = idx * col_w

        # Half-body Cut-in portrait -> 148x256
        px = x0 + 24
        py = 96
        pw = 296
        ph = 512
        run([
            "magick", str(SRC),
            "-crop", f"{pw}x{ph}+{px}+{py}", "+repage",
            "-filter", "Point", "-resize", "148x256!",
            str(cdir / "half.png"),
        ])

        # Neutral HUD avatar: tight head/shoulder crop from the half-body portrait -> 64x64
        hx = x0 + 54
        hy = 104
        hw = 236
        hh = 236
        run([
            "magick", str(SRC),
            "-crop", f"{hw}x{hh}+{hx}+{hy}", "+repage",
            "-filter", "Box", "-resize", "64x64!",
            str(cdir / "avatar_neutral.png"),
        ])

        # Confident / happy expression icon (bottom-left square) -> 64x64
        cx = x0 + 54
        cy = 634
        cw = 100
        ch = 100
        run([
            "magick", str(SRC),
            "-crop", f"{cw}x{ch}+{cx}+{cy}", "+repage",
            "-filter", "Box", "-resize", "64x64!",
            str(cdir / "avatar_confident.png"),
        ])

        # Sweat / flustered expression icon (bottom-right square) -> 64x64
        sx = x0 + 190
        sy = 634
        sw = 100
        sh = 100
        run([
            "magick", str(SRC),
            "-crop", f"{sw}x{sh}+{sx}+{sy}", "+repage",
            "-filter", "Box", "-resize", "64x64!",
            str(cdir / "avatar_sweat.png"),
        ])

    print("Sliced all 4 characters cleanly into assets/characters/")

if __name__ == "__main__":
    main()
