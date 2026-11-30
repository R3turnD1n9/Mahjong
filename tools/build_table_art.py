#!/usr/bin/env python3
"""
Generate high-craft Hi-Bit 960x540 Neon Mahjong Parlor table art closely matching
docs/concept/sample_table_ui.jpg:
  - assets/ui/table_bg.png      (960x540 trapezoidal mahogany table, dithered jade felt,
                                 recessed parlor felt lines, cyan & amber neon rim bloom,
                                 and cozy late-night dark parlor backdrop)
  - assets/ui/compass_frame.png (196x120 chamfered retro-cyber center compass bezel)
"""

import struct
import zlib
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "ui"


def save_png(path: Path, rgba: np.ndarray) -> None:
    """Write HxWx4 uint8 numpy array as crisp uncompressed/deflated PNG."""
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def bayer4(h: int, w: int) -> np.ndarray:
    b4 = np.array([
        [0, 8, 2, 10],
        [12, 4, 14, 6],
        [3, 11, 1, 9],
        [15, 7, 13, 5],
    ], dtype=np.float32) / 16.0 - 0.5
    return np.tile(b4, (h // 4 + 1, w // 4 + 1))[:h, :w]


def trap_sdf(x: np.ndarray, y: np.ndarray, y_top: float, y_bot: float, hw_top: float, hw_bot: float, cx: float = 480.0) -> np.ndarray:
    """Signed distance (negative inside, positive outside) to a symmetric trapezoid."""
    t = np.clip((y - y_top) / (y_bot - y_top), 0.0, 1.0)
    hw = hw_top + (hw_bot - hw_top) * t
    dx = np.abs(x - cx) - hw
    dy_top = y_top - y
    dy_bot = y - y_bot
    dy = np.maximum(dy_top, dy_bot)
    # Approximate Euclidean-like SDF for clean parallel borders & rounded corners
    outside = np.sqrt(np.maximum(dx, 0.0) ** 2 + np.maximum(dy, 0.0) ** 2)
    inside = np.minimum(np.maximum(dx, dy), 0.0)
    return outside + inside


def build_table_bg() -> None:
    w, h = 960, 540
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dither = bayer4(h, w)

    # 1. Cozy dark late-night Showa parlor room backdrop
    img = np.zeros((h, w, 3), dtype=np.float32)
    # Vertical gradient: warm-navy midnight wall -> deeper floor
    bg_grad = np.clip(yy / h, 0.0, 1.0)
    img[:, :, 0] = 10.0 + 7.0 * (1.0 - bg_grad)
    img[:, :, 1] = 12.0 + 9.0 * (1.0 - bg_grad)
    img[:, :, 2] = 22.0 + 14.0 * (1.0 - bg_grad)

    # Subtle vertical wooden booth slats in upper parlor wall (y < 140)
    slat_mask = (yy < 150) & ((xx.astype(np.int32) % 28) < 2)
    img[slat_mask] += np.array([6.0, 4.0, 6.0])
    # Subtle warm parlor wall wainscot rail
    rail_mask = (yy >= 48) & (yy <= 52)
    img[rail_mask] += np.array([10.0, 6.0, 5.0])

    # Subtle ambient dark neon glow behind the table
    left_room_glow = np.exp(-((xx - 90.0) ** 2 / 48000.0 + (yy - 240.0) ** 2 / 42000.0))
    right_room_glow = np.exp(-((xx - 870.0) ** 2 / 48000.0 + (yy - 240.0) ** 2 / 42000.0))
    img += left_room_glow[:, :, None] * np.array([4.0, 18.0, 26.0])
    img += right_room_glow[:, :, None] * np.array([26.0, 14.0, 6.0])

    # 2. Trapezoidal Mahogany Table Geometry (matching sample_table_ui.jpg perspective)
    # Outer wood table edge: top y=18 (half-width=342 -> x=138..822), bottom y=468 (half-width=462 -> x=18..942)
    # Inner jade felt edge:  top y=38 (half-width=318 -> x=162..798), bottom y=446 (half-width=422 -> x=58..902)
    sdf_outer = trap_sdf(xx, yy, y_top=18.0, y_bot=468.0, hw_top=342.0, hw_bot=462.0) - 6.0
    sdf_felt = trap_sdf(xx, yy, y_top=38.0, y_bot=446.0, hw_top=318.0, hw_bot=422.0) - 3.0

    # Soft drop shadow cast by table onto dark parlor floor
    shadow = np.exp(-np.maximum(sdf_outer, 0.0) / 14.0) * (sdf_outer > 0.0)
    img *= (1.0 - 0.55 * shadow[:, :, None])

    # 3. Polished Dark Mahogany Wooden Rail
    wood_mask = (sdf_outer <= 0.0) & (sdf_felt > 0.0)
    # Procedural subtle wood grain + bevel lighting
    grain = np.sin(xx * 0.14 + np.sin(yy * 0.08) * 2.2) * 0.5 + np.sin(yy * 0.35) * 0.5
    # Distance from outer rim (0 at outer edge, ~20 at inner felt lip)
    rim_t = np.clip(-sdf_outer / 22.0, 0.0, 1.0)
    # Rounded wood rail specular crown peaking around rim_t ~ 0.35
    crown = np.exp(-((rim_t - 0.36) / 0.28) ** 2)
    wood_r = 46.0 + 44.0 * crown + 6.0 * grain + dither * 5.0
    wood_g = 21.0 + 23.0 * crown + 3.0 * grain + dither * 3.0
    wood_b = 16.0 + 15.0 * crown + 2.0 * grain + dither * 2.0

    # Darker underside bevel along very outer rim & inner lip recess
    outer_edge = (sdf_outer > -2.5) & wood_mask
    inner_lip = (sdf_felt <= 2.5) & wood_mask
    img[wood_mask, 0] = wood_r[wood_mask]
    img[wood_mask, 1] = wood_g[wood_mask]
    img[wood_mask, 2] = wood_b[wood_mask]
    img[outer_edge] *= 0.45
    img[inner_lip] *= 0.55

    # 4. Lush Jade-Green Felt Surface (dithered radial vignette + subtle woven texture)
    felt_mask = sdf_felt <= 0.0
    dist_center = np.sqrt(((xx - 480.0) / 420.0) ** 2 + ((yy - 236.0) / 230.0) ** 2)
    vig = np.clip(1.0 - dist_center * 0.48, 0.45, 1.05)

    # Pixel woven felt micro-texture (subtle checkerboard + ordered dither)
    weave = (((xx.astype(np.int32) + yy.astype(np.int32)) & 1).astype(np.float32) - 0.5) * 2.6
    # Quantized Hi-Bit color feel with Bayer dithering
    felt_r = np.round((28.0 * vig + weave + dither * 4.5) / 2.0) * 2.0
    felt_g = np.round((98.0 * vig + weave * 1.4 + dither * 6.5) / 2.0) * 2.0
    felt_b = np.round((78.0 * vig + weave * 1.2 + dither * 5.5) / 2.0) * 2.0

    # Ambient drop shadow from mahogany rim onto inner felt edge
    lip_shadow = np.exp(-np.maximum(-sdf_felt, 0.0) / 8.5)
    felt_shade = 1.0 - 0.38 * lip_shadow
    img[felt_mask, 0] = felt_r[felt_mask] * felt_shade[felt_mask]
    img[felt_mask, 1] = felt_g[felt_mask] * felt_shade[felt_mask]
    img[felt_mask, 2] = felt_b[felt_mask] * felt_shade[felt_mask]

    # 5. Subtle Recessed Parlor Felt Markings (just like sample_table_ui.jpg!)
    # Inner decorative trapezoid border inset by ~36px
    sdf_inlay = trap_sdf(xx, yy, y_top=74.0, y_bot=410.0, hw_top=270.0, hw_bot=360.0)
    inlay_line = felt_mask & (np.abs(sdf_inlay) < 1.1)
    # Don't draw inlay too loudly — dark recessed felt seam + faint highlight
    img[inlay_line] *= 0.80

    # Faint diagonal felt seam lines radiating from center compass corners toward table corners
    cx, cy = 480.0, 236.0
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            # Ray from (cx + sx*92, cy + sy*56) toward corner
            x0, y0 = cx + sx * 96.0, cy + sy * 58.0
            dx_r, dy_r = sx * 195.0, sy * 112.0
            length = np.hypot(dx_r, dy_r)
            ux, uy = dx_r / length, dy_r / length
            proj = (xx - x0) * ux + (yy - y0) * uy
            perp = np.abs((xx - x0) * (-uy) + (yy - y0) * ux)
            diag_mask = felt_mask & (proj >= 0.0) & (proj <= length * 0.72) & (perp < 0.9)
            img[diag_mask] *= 0.84

    # 6. Glowing Cyan (Left) & Warm Amber (Right) Neon Rim Tubes along the Felt/Wood seam!
    # Tube sits cleanly right along sdf_felt == -1.0 (inner lip)
    tube_dist = np.abs(sdf_felt + 1.0)
    # Left half: cool arcade cyan (#38e8ff), Right half: warm neon amber (#ffb240)
    # Smooth blend across center x=480 (width 40px)
    blend = np.clip((xx - 455.0) / 50.0, 0.0, 1.0)
    # Exclude bottom edge below y=444 so player's 14 standing hand tiles have maximum contrast
    rim_active = (yy <= 447.0).astype(np.float32)

    neon_r = (56.0 * (1.0 - blend) + 255.0 * blend) * rim_active
    neon_g = (232.0 * (1.0 - blend) + 178.0 * blend) * rim_active
    neon_b = (255.0 * (1.0 - blend) + 64.0 * blend) * rim_active

    # Bright crisp 2px tube core
    core = (tube_dist <= 1.25).astype(np.float32) * rim_active
    # Mid pixel halo (6px)
    halo_mid = np.exp(-(tube_dist ** 2) / 14.0) * 0.55 * rim_active
    # Wide soft neon bloom casting color onto nearby felt & mahogany wood (22px)
    halo_wide = np.exp(-(tube_dist ** 2) / 240.0) * 0.24 * rim_active

    # Apply bloom additively
    img[:, :, 0] += neon_r * (halo_mid + halo_wide)
    img[:, :, 1] += neon_g * (halo_mid + halo_wide)
    img[:, :, 2] += neon_b * (halo_mid + halo_wide)

    # Crisp white-hot neon core
    core_m = core > 0.5
    img[core_m, 0] = np.minimum(255.0, neon_r[core_m] * 0.55 + 135.0)
    img[core_m, 1] = np.minimum(255.0, neon_g[core_m] * 0.55 + 135.0)
    img[core_m, 2] = np.minimum(255.0, neon_b[core_m] * 0.55 + 135.0)

    # 7. Subtle dark parlor tray bar at bottom (y >= 468) behind player's standing tiles
    tray_mask = yy >= 468.0
    tray_fade = np.clip((yy - 468.0) / 12.0, 0.0, 1.0)
    img[tray_mask, 0] = img[tray_mask, 0] * (1.0 - 0.55 * tray_fade[tray_mask])
    img[tray_mask, 1] = img[tray_mask, 1] * (1.0 - 0.55 * tray_fade[tray_mask])
    img[tray_mask, 2] = img[tray_mask, 2] * (1.0 - 0.45 * tray_fade[tray_mask])

    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = np.clip(img, 0, 255).astype(np.uint8)
    rgba[:, :, 3] = 255
    save_png(OUT_DIR / "table_bg.png", rgba)
    print("Generated assets/ui/table_bg.png (960x540)")


def build_compass_frame() -> None:
    """196x120 Hi-Bit beveled cyber-retro center compass housing matching sample_table_ui.jpg."""
    w, h = 196, 120
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rgba = np.zeros((h, w, 4), dtype=np.uint8)

    # Outer chamfered rectangle (corner cut = 6px)
    dx = np.maximum(0.0, np.abs(xx - (w - 1) / 2.0) - (w / 2.0 - 6.0))
    dy = np.maximum(0.0, np.abs(yy - (h - 1) / 2.0) - (h / 2.0 - 6.0))
    chamfer = dx + dy
    inside = chamfer <= 6.5

    # Dark metallic chassis fill
    rgba[inside] = [18, 27, 46, 248]

    # Outer 1px obsidian outline
    outline = inside & ((chamfer >= 5.2) | (xx < 1) | (xx >= w - 1) | (yy < 1) | (yy >= h - 1))
    rgba[outline] = [8, 12, 22, 255]

    # Beveled metallic rim (top-left lighter slate, bottom-right darker)
    rim = inside & (~outline) & ((chamfer >= 3.2) | (xx < 4) | (xx >= w - 4) | (yy < 4) | (yy >= h - 4))
    rgba[rim] = [44, 66, 98, 255]
    top_hl = rim & ((yy < 4) | (xx < 4))
    rgba[top_hl] = [74, 108, 148, 255]

    # Inner recessed display screen
    screen = (xx >= 6) & (xx < w - 6) & (yy >= 6) & (yy < h - 6)
    rgba[screen] = [13, 21, 38, 252]

    # Subtle glowing inner border around central round panel
    center_box = (xx >= 44) & (xx < w - 44) & (yy >= 24) & (yy < h - 24)
    center_edge = center_box & ((xx == 44) | (xx == w - 45) | (yy == 24) | (yy == h - 25))
    rgba[center_box] = [17, 29, 52, 255]
    rgba[center_edge] = [52, 132, 172, 255]

    # Four subtle glowing cyan corner LED pips
    for cx, cy in [(10, 10), (w - 11, 10), (10, h - 11), (w - 11, h - 11)]:
        pip = (np.abs(xx - cx) <= 1.0) & (np.abs(yy - cy) <= 1.0)
        rgba[pip] = [56, 232, 255, 255]

    save_png(OUT_DIR / "compass_frame.png", rgba)
    print("Generated assets/ui/compass_frame.png (196x120)")


def main() -> None:
    build_table_bg()
    build_compass_frame()


if __name__ == "__main__":
    main()
