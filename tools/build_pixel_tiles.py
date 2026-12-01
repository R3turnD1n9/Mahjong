#!/usr/bin/env python3
"""
Build Hi-Bit pixel-art Riichi Mahjong tile sprites from FluffyStuff/riichi-mahjong-tiles SVGs.
Outputs:
  assets/tiles/hand/<code >.png   (44x62 px standing player hand tiles)
  assets/tiles/table/<code>.png   (28x38 px discard river / meld / dora tiles)
  assets/tiles/riichi_stick.png   (64x10 px 1000-pt Riichi stick)

Codes:
  1m..9m, 0m (Red 5m)
  1p..9p, 0p (Red 5p)
  1s..9s, 0s (Red 5s)
  1z..7z (1z=East, 2z=South, 3z=West, 4z=North, 5z=White/Haku, 6z=Green/Hatsu, 7z=Red/Chun)
  back   (Neon Emerald tile back)
"""

import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SVG_DIR = ROOT / "tools" / "vendor" / "riichi-mahjong-tiles" / "Regular"
OUT_HAND = ROOT / "assets" / "tiles" / "hand"
OUT_TABLE = ROOT / "assets" / "tiles" / "table"
OUT_HD = ROOT / "assets" / "tiles" / "hd"
OUT_ROOT = ROOT / "assets" / "tiles"

TILE_MAP = {
    "1m": "Man1.svg", "2m": "Man2.svg", "3m": "Man3.svg",
    "4m": "Man4.svg", "5m": "Man5.svg", "0m": "Man5-Dora.svg",
    "6m": "Man6.svg", "7m": "Man7.svg", "8m": "Man8.svg", "9m": "Man9.svg",
    "1p": "Pin1.svg", "2p": "Pin2.svg", "3p": "Pin3.svg",
    "4p": "Pin4.svg", "5p": "Pin5.svg", "0p": "Pin5-Dora.svg",
    "6p": "Pin6.svg", "7p": "Pin7.svg", "8p": "Pin8.svg", "9p": "Pin9.svg",
    "1s": "Sou1.svg", "2s": "Sou2.svg", "3s": "Sou3.svg",
    "4s": "Sou4.svg", "5s": "Sou5.svg", "0s": "Sou5-Dora.svg",
    "6s": "Sou6.svg", "7s": "Sou7.svg", "8s": "Sou8.svg", "9s": "Sou9.svg",
    "1z": "Ton.svg",  "2z": "Nan.svg",  "3z": "Shaa.svg", "4z": "Pei.svg",
    "5z": "Haku.svg", "6z": "Hatsu.svg", "7z": "Chun.svg",
}

def run(cmd):
    subprocess.run(cmd, check=True)

def make_base_front(path: Path, w: int, h: int, top_depth: int, side_depth: int):
    """Draw crisp 3D pixel-beveled tile front base (emerald top/right depth + ivory front face)."""
    fw = w - side_depth
    fh = h - top_depth
    # Coordinates: front face sits at (0, top_depth) to (fw-1, h-1)
    # Top emerald cap at y=0..top_depth-1, right emerald cap at x=fw..w-1
    cmds = [
        "magick", "-size", f"{w}x{h}", "xc:none",
        # Outer dark outline silhouette (pixel-rounded corners)
        "-fill", "#101824",
        "-draw", f"rectangle 2,0 {w-3},{h-1}",
        "-draw", f"rectangle 0,2 {w-1},{h-3}",
        "-draw", f"rectangle 1,1 {w-2},{h-2}",
        # Emerald top 3D back strip
        "-fill", "#1e9b71",
        "-draw", f"rectangle 2,1 {w-3},{top_depth}",
        "-fill", "#38d49c",
        "-draw", f"rectangle 3,1 {w-4},1",
        # Emerald right 3D side strip
        "-fill", "#136e52",
        "-draw", f"rectangle {fw},{top_depth} {w-2},{h-3}",
        "-fill", "#1c8c68",
        "-draw", f"rectangle {fw},{top_depth+1} {fw},{h-4}",
        # Warm ivory front face
        "-fill", "#f5eedc",
        "-draw", f"rectangle 1,{top_depth+1} {fw-1},{h-2}",
        # Crisp inner bevel highlight (top & left of ivory face)
        "-fill", "#fffdf6",
        "-draw", f"rectangle 2,{top_depth+1} {fw-2},{top_depth+2}",
        "-draw", f"rectangle 1,{top_depth+2} 2,{h-3}",
        # Subtle warm bottom & right shadow on ivory face
        "-fill", "#dcd0b3",
        "-draw", f"rectangle 2,{h-3} {fw-1},{h-2}",
        "-draw", f"rectangle {fw-1},{top_depth+2} {fw-1},{h-2}",
        str(path),
    ]
    run(cmds)

def make_tile_back(path: Path, w: int, h: int, top_depth: int, side_depth: int):
    """Draw crisp 3D pixel-beveled Neon Emerald tile back."""
    fw = w - side_depth
    cmds = [
        "magick", "-size", f"{w}x{h}", "xc:none",
        # Outer dark border
        "-fill", "#101824",
        "-draw", f"rectangle 2,0 {w-3},{h-1}",
        "-draw", f"rectangle 0,2 {w-1},{h-3}",
        "-draw", f"rectangle 1,1 {w-2},{h-2}",
        # Top ivory edge peeking slightly
        "-fill", "#e8dfc8",
        "-draw", f"rectangle 2,1 {w-3},{top_depth}",
        "-fill", "#fffdf6",
        "-draw", f"rectangle 3,1 {w-4},1",
        # Right ivory side depth
        "-fill", "#c7bc9e",
        "-draw", f"rectangle {fw},{top_depth} {w-2},{h-3}",
        # Main neon emerald back face
        "-fill", "#178f68",
        "-draw", f"rectangle 1,{top_depth+1} {fw-1},{h-2}",
        # Inner bevel highlight
        "-fill", "#38d49c",
        "-draw", f"rectangle 2,{top_depth+1} {fw-2},{top_depth+2}",
        "-draw", f"rectangle 1,{top_depth+2} 2,{h-3}",
        # Inner inset border motif
        "-fill", "#0f694d",
        "-draw", f"rectangle 4,{top_depth+4} {fw-4},{h-5}",
        "-fill", "#1ea377",
        "-draw", f"rectangle 5,{top_depth+5} {fw-5},{h-6}",
        # Bottom shadow
        "-fill", "#0c523c",
        "-draw", f"rectangle 2,{h-3} {fw-1},{h-2}",
        str(path),
    ]
    run(cmds)

def make_riichi_stick(path: Path):
    """Draw 64x10 pixel-art 1000-point Riichi stick."""
    run([
        "magick", "-size", "64x10", "xc:none",
        "-fill", "#101824", "-draw", "rectangle 1,0 62,9", "-draw", "rectangle 0,1 63,8",
        "-fill", "#f5eedc", "-draw", "rectangle 1,1 62,8",
        "-fill", "#fffdf6", "-draw", "rectangle 2,1 61,2",
        "-fill", "#d4c7a8", "-draw", "rectangle 2,7 61,8",
        # Red center dot (1000 pt)
        "-fill", "#c92038", "-draw", "rectangle 30,3 33,6",
        "-fill", "#ff5c72", "-draw", "point 31,4",
        str(path),
    ])

def build_variant(out_dir: Path, w: int, h: int, top_depth: int, side_depth: int, pad_x: int, pad_y: int):
    out_dir.mkdir(parents=True, exist_ok=True)
    fw = w - side_depth
    fh = h - top_depth
    glyph_w = fw - pad_x * 2
    glyph_h = fh - pad_y * 2

    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        base_front = tmp_path / "base_front.png"
        make_base_front(base_front, w, h, top_depth, side_depth)
        make_tile_back(out_dir / "back.png", w, h, top_depth, side_depth)

        for code, svg_name in TILE_MAP.items():
            out_file = out_dir / f"{code}.png"
            if code == "5z":
                # Authentic Japanese Riichi White Dragon (Haku): pure clean ivory face!
                run(["cp", str(base_front), str(out_file)])
                continue

            svg_file = SVG_DIR / svg_name
            raw_png = tmp_path / f"{code}_raw.png"
            # Render SVG at 2x target glyph height for clean supersampled pixel snap,
            # then crisp point/box resize and sharpen into Hi-Bit pixel aesthetic.
            run([
                "rsvg-convert",
                "-w", str(glyph_w * 2),
                "-h", str(glyph_h * 2),
                "--keep-aspect-ratio",
                str(svg_file),
                "-o", str(raw_png),
            ])

            glyph_png = tmp_path / f"{code}_glyph.png"
            # Trim transparent padding slightly, fit cleanly, crisp alpha threshold for pixel art feel
            run([
                "magick", str(raw_png),
                "-filter", "Box",
                "-resize", f"{glyph_w}x{glyph_h}",
                "-unsharp", "0x0.7+1.2+0.02",
                "-channel", "A", "-threshold", "38%", "+channel",
                str(glyph_png),
            ])

            # Composite centered on front face (x in [0..fw-1], y in [top_depth..h-1])
            face_cx = fw // 2
            face_cy = top_depth + fh // 2
            # Get glyph dimensions to center precisely
            dims = subprocess.check_output(
                ["magick", "identify", "-format", "%w %h", str(glyph_png)], text=True
            ).strip().split()
            gw, gh = int(dims[0]), int(dims[1])
            ox = max(2, face_cx - gw // 2)
            oy = max(top_depth + 2, face_cy - gh // 2)

            cmd = [
                "magick", str(base_front),
                str(glyph_png), "-geometry", f"+{ox}+{oy}", "-composite",
            ]
            # Add tiny crisp gold pixel sparkle on Red 5s (Aka-Dora)
            if code in ("0m", "0p", "0s"):
                sx = fw - 5
                sy = top_depth + 4
                cmd += [
                    "-fill", "#ffd84d",
                    "-draw", f"point {sx},{sy-1} point {sx-1},{sy} point {sx+1},{sy} point {sx},{sy+1}",
                    "-fill", "#ffffff",
                    "-draw", f"point {sx},{sy}",
                ]
            cmd.append(str(out_file))
            run(cmd)

def build_hd_pixel_3d():
    """Build 480x660 (12x nearest-neighbor) 3D tile face textures directly from the exact
    40x55 ivory front face of assets/tiles/hand/*.png (zero black border!) so 3D table tiles
    and 2D hand tiles share the 100% identical Hi-Bit pixel art style cleanly."""
    OUT_HD.mkdir(parents=True, exist_ok=True)
    codes = list(TILE_MAP.keys()) + ["back"]
    for code in codes:
        src = OUT_HAND / f"{code}.png"
        dst = OUT_HD / f"{code}.png"
        run([
            "magick", str(src),
            "-crop", "40x55+1+6", "+repage",
            "-filter", "Point", "-resize", "480x660!",
            "PNG32:" + str(dst),
        ])
    # Matching warm ivory side texture (pixel-clean, subtle horizontal split shading)
    run([
        "magick", "-size", "128x128", "xc:#efe6d1",
        "-fill", "#faf4e5", "-draw", "rectangle 0,0 127,20",
        "-fill", "#dcd0b3", "-draw", "rectangle 0,108 127,127",
        "PNG32:" + str(OUT_HD / "ivory_side.png"),
    ])

def main():
    print("Building Hi-Bit hand tiles (44x62)...")
    build_variant(OUT_HAND, w=44, h=62, top_depth=5, side_depth=3, pad_x=3, pad_y=4)
    print("Building Hi-Bit table tiles (28x38)...")
    build_variant(OUT_TABLE, w=28, h=38, top_depth=3, side_depth=2, pad_x=2, pad_y=2)
    print("Building 12x crisp Hi-Bit 3D HD tiles (504x684) from hand faces...")
    build_hd_pixel_3d()
    print("Building Riichi stick (64x10)...")
    make_riichi_stick(OUT_ROOT / "riichi_stick.png")
    print("Done! Generated", len(TILE_MAP) + 1, "tiles per size.")

if __name__ == "__main__":
    main()
