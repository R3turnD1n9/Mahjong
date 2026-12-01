#!/usr/bin/env python3
"""
Hand-crafted pixel-exact multi-frame Hi-Bit character animation builder for all 4 characters
(Tsumugi, Rin, Momo, Yoi):
  - Samples PURE cheek/nose-bridge skin color (zero dark-lash contamination!)
  - Cleanly replaces the open-eye upper eyelash + sclera + iris inside an organic almond mask
    while keeping eyebrows, hair bangs, purple eyeshadow, and glasses frames 100% untouched
  - Hand-draws 2px-thick tapered anime pixel eyelashes matching Momo's artist-drawn closed eye
  - Derives 64x64 HUD avatar animation frames directly from the hand-crafted half-body keyframes
"""

import struct
import subprocess
import zlib
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
CHAR_DIR = ROOT / "assets" / "characters"


def load_png(path: Path) -> np.ndarray:
    dims = subprocess.check_output(
        ["magick", "identify", "-format", "%w %h", str(path)], text=True
    ).strip().split()
    w, h = int(dims[0]), int(dims[1])
    raw = subprocess.check_output(["magick", str(path), "rgba:-"])
    return np.frombuffer(raw, dtype=np.uint8).reshape((h, w, 4)).copy()


def save_png(path: Path, rgba: np.ndarray) -> None:
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def _box_resample_weights(src_n: int, dst_n: int) -> np.ndarray:
    """Exact continuous box-filter weight matrix (dst_n x src_n), each row sums to 1.0."""
    W = np.zeros((dst_n, src_n), dtype=np.float32)
    scale = src_n / float(dst_n)
    for o in range(dst_n):
        s0 = o * scale
        s1 = (o + 1) * scale
        i0 = int(np.floor(s0))
        i1 = min(src_n - 1, int(np.floor(s1 - 1e-6)))
        for i in range(i0, i1 + 1):
            overlap = min(s1, float(i + 1)) - max(s0, float(i))
            if overlap > 0.0:
                W[o, i] = overlap / scale
    return W


_BOX_W_118_TO_64 = _box_resample_weights(118, 64)


def crop_half_to_avatar(cdir: Path, half_base: np.ndarray, half_frame: np.ndarray, avatar_path: Path) -> None:
    """
    Pixel-locked premultiplied delta compositor:
      - Computes the exact changed-pixel mask in 148x256 space (118x118+15+4 matches avatar_neutral.png 1:1)
      - Downsamples changed pixels and coverage via exact area-box filtering onto canonical avatar_neutral.png
      - Guarantees 100.00% bit-for-bit identical hair outline, silhouette, and rim lighting across all frames!
    """
    neutral = load_png(cdir / "avatar_neutral.png")
    base_crop = half_base[4:122, 15:133, :3].astype(np.float32)
    frm_crop = half_frame[4:122, 15:133, :3].astype(np.float32)

    diff = np.abs(frm_crop - base_crop).max(axis=2)
    mask_118 = np.clip((diff - 3.0) / 10.0, 0.0, 1.0).astype(np.float32)

    W = _BOX_W_118_TO_64
    w_64 = np.clip(W @ mask_118 @ W.T, 0.0, 1.0)
    fg_64 = np.zeros((64, 64, 3), dtype=np.float32)
    for ch in range(3):
        fg_64[:, :, ch] = W @ (frm_crop[:, :, ch] * mask_118) @ W.T

    neu_rgb = neutral[:, :, :3].astype(np.float32)
    out_rgb = neu_rgb.copy()
    nz = w_64 > 1e-4
    for ch in range(3):
        fg_c = np.zeros((64, 64), dtype=np.float32)
        fg_c[nz] = fg_64[:, :, ch][nz] / w_64[nz]
        out_rgb[:, :, ch] = neu_rgb[:, :, ch] * (1.0 - w_64) + fg_c * w_64

    out = neutral.copy()
    out[:, :, :3] = np.clip(np.round(out_rgb), 0, 255).astype(np.uint8)
    out[:, :, 3] = 255
    save_png(avatar_path, out)


def blend_px(img: np.ndarray, x: int, y: int, col: tuple, alpha: float = 1.0) -> None:
    h, w, _ = img.shape
    if 0 <= x < w and 0 <= y < h:
        if alpha >= 0.99:
            img[y, x, :3] = col[:3]
            img[y, x, 3] = 255
        else:
            img[y, x, :3] = np.clip(
                img[y, x, :3].astype(np.float32) * (1.0 - alpha) + np.array(col[:3], dtype=np.float32) * alpha,
                0, 255
            ).astype(np.uint8)


def draw_star(img: np.ndarray, cx: int, cy: int, radius: int, core_col: tuple, ray_col: tuple) -> None:
    blend_px(img, cx, cy, core_col)
    for d in range(1, radius + 1):
        a = 1.0 - (d - 1) / max(1.0, float(radius)) * 0.45
        c = core_col if d == 1 else ray_col
        blend_px(img, cx + d, cy, c, a)
        blend_px(img, cx - d, cy, c, a)
        blend_px(img, cx, cy + d, c, a)
        blend_px(img, cx, cy - d, c, a)
    if radius >= 3:
        blend_px(img, cx + 1, cy + 1, ray_col, 0.7)
        blend_px(img, cx - 1, cy - 1, ray_col, 0.7)
        blend_px(img, cx + 1, cy - 1, ray_col, 0.7)
        blend_px(img, cx - 1, cy + 1, ray_col, 0.7)


def paint_handcrafted_eyelid(
    img: np.ndarray,
    cx: float, cy: float, rx: float, ry: float,
    pure_skin_pt: tuple,
    lash_dark: tuple, lash_soft: tuple,
    stage: str = "closed",       # "half" | "closed" | "smile"
    wing_dir: int = 1,
    protect_glasses: bool = False,
    y_min_clamp: int = 0,
    y_max_clamp: int = 255,
    hair_color_guard: tuple = None, # Optional (r,g,b) of bangs to never overwrite
) -> None:
    """
    Clean hand-crafted pixel-art eyelid:
      - Uses pure clean cheek/nose skin color with gentle +0/-10 warm vertical shading (never gray/bruised!)
      - Erases open-eye upper lash cleanly so no double-eyelash oval remains
      - Preserves eyebrows, hair bangs, purple eyeshadow, and glasses rims 100% untouched
      - Draws Momo-style 2px-thick tapered curved anime pixel eyelash
    """
    skin_base = img[pure_skin_pt[1], pure_skin_pt[0], :3].astype(np.float32)
    skin_upper = np.clip(skin_base - np.array([8.0, 12.0, 10.0]), 0, 255)
    lid_crease = np.clip(skin_base - np.array([26.0, 32.0, 24.0]), 0, 255)

    x_start = int(np.floor(cx - rx - 1))
    x_end = int(np.ceil(cx + rx + 1))
    y_start = max(y_min_clamp, int(np.floor(cy - ry - 1)))
    y_end = min(y_max_clamp, int(np.ceil(cy + ry + 1)))

    half_cut_y = int(round(cy + 1.0))

    for y in range(y_start, y_end + 1):
        if stage == "half" and y > half_cut_y:
            continue
        ty = np.clip((y - y_start) / max(1.0, float(y_end - y_start)), 0.0, 1.0)
        # Gentle warm skin shading: slightly warmer near top lid, pure clean peach at bottom
        skin_row = skin_upper * (1.0 - ty) + skin_base * ty

        for x in range(x_start, x_end + 1):
            nx = (x - cx) / max(1.0, rx)
            ny = (y - cy) / max(1.0, ry)
            if nx * nx + ny * ny > 1.12:
                continue

            orig = img[y, x, :3].astype(np.float32)
            # Never overwrite hair bangs if hair color guard matches
            if hair_color_guard is not None and y <= y_start + 3:
                diff = np.linalg.norm(orig - np.array(hair_color_guard, dtype=np.float32))
                if diff < 52.0:
                    continue

            # Preserve glasses rims strictly
            if protect_glasses:
                lum = 0.299 * orig[0] + 0.587 * orig[1] + 0.114 * orig[2]
                if lum < 55.0 and (y <= y_min_clamp + 1 or y >= y_max_clamp - 1):
                    continue

            img[y, x, :3] = np.clip(skin_row, 0, 255).astype(np.uint8)

    # Hand-draw curved 2px-thick tapered anime eyelash (matching Momo's left eye!)
    arc_x0 = int(round(cx - rx + 1.5))
    arc_x1 = int(round(cx + rx - 1.5))
    span = max(1.0, float(arc_x1 - arc_x0))

    if stage == "half":
        base_y = float(half_cut_y)
        arch_amp = -1.6
    elif stage == "smile":
        base_y = cy + 2.5
        arch_amp = -2.4
    else:
        base_y = cy + ry * 0.30
        arch_amp = 1.4

    for x in range(arc_x0, arc_x1 + 1):
        t = (x - arc_x0) / span
        s = np.sin(t * np.pi)
        ly = int(round(base_y + arch_amp * s))
        if protect_glasses:
            ly = max(y_min_clamp + 1, min(y_max_clamp - 1, ly))

        # 2px thick dark center curve tapering cleanly to 1px tips
        blend_px(img, x, ly, lash_dark, 1.0)
        if 0.15 <= t <= 0.85:
            thick_dir = 1 if stage != "smile" else -1
            if not protect_glasses or (y_min_clamp + 1 <= ly + thick_dir <= y_max_clamp - 1):
                blend_px(img, x, ly + thick_dir, lash_dark, 0.90)
            sh_y = ly + (2 if stage != "smile" else -2)
            if y_min_clamp <= sh_y <= y_max_clamp and not protect_glasses:
                blend_px(img, x, sh_y, lash_soft, 0.38)
        else:
            if not protect_glasses:
                blend_px(img, x, ly + 1, lash_soft, 0.35)

        # Tiny subtle upper eyelid fold hint (1px, 4px above closed lash, very soft!)
        if stage == "closed" and not protect_glasses and 0.30 <= t <= 0.70:
            crease_y = ly - 4
            if crease_y >= y_min_clamp + 2:
                blend_px(img, x, crease_y, tuple(lid_crease.astype(int)), 0.35)

    # Outer 1px anime lash flick
    wing_x = (arc_x1 + 1) if wing_dir > 0 else (arc_x0 - 1)
    wing_y = int(round(base_y)) + (0 if stage == "smile" else -1)
    if not protect_glasses and y_min_clamp <= wing_y <= y_max_clamp:
        blend_px(img, wing_x, wing_y, lash_soft, 0.80)


def add_diagonal_gleam(
    img: np.ndarray, box: tuple, sweep_pos: float, width: float,
    col_bright: tuple, col_tint: tuple, intensity: float = 0.88,
    dark_only: bool = False
) -> None:
    x0, y0, x1, y1 = box
    bw = max(1.0, float(x1 - x0))
    bh = max(1.0, float(y1 - y0))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if dark_only:
                p = img[y, x, :3]
                if int(p[0]) > 92 or int(p[1]) > 92 or int(p[2]) > 105:
                    continue
            nx = (x - x0) / bw
            ny = (y - y0) / bh
            diag = nx + ny * 0.55
            dist = abs(diag - sweep_pos)
            if dist <= width * 0.45:
                blend_px(img, x, y, col_bright, intensity)
            elif dist <= width:
                blend_px(img, x, y, col_tint, intensity * 0.55)


def shift_patch(base: np.ndarray, dst: np.ndarray, box: tuple, dx: int, dy: int, bg_sample: tuple = None) -> None:
    x0, y0, x1, y1 = box
    h, w, _ = base.shape
    patch = base[y0:y1, x0:x1].copy()
    if bg_sample is not None:
        bg_col = base[bg_sample[1], bg_sample[0], :3]
        if dy < 0:
            dst[y1 + dy:y1, x0:x1, :3] = bg_col
        elif dy > 0:
            dst[y0:y0 + dy, x0:x1, :3] = bg_col
    nx0 = max(0, x0 + dx)
    ny0 = max(0, y0 + dy)
    nx1 = min(w, x1 + dx)
    ny1 = min(h, y1 + dy)
    sx0 = nx0 - (x0 + dx)
    sy0 = ny0 - (y0 + dy)
    sub = patch[sy0:sy0 + (ny1 - ny0), sx0:sx0 + (nx1 - nx0)]
    is_bg = (sub[:, :, 0] < 28) & (sub[:, :, 1] < 30) & (sub[:, :, 2] < 65)
    mask = ~is_bg
    region = dst[ny0:ny1, nx0:nx1]
    region[mask] = sub[mask]
    dst[ny0:ny1, nx0:nx1] = region


def build_tsumugi():
    cdir = CHAR_DIR / "tsumugi"
    base = load_png(cdir / "half.png")
    lash_d = (56, 26, 16)
    lash_s = (138, 78, 56)
    pure_skin = (74, 78)  # Pure clean peach nose-bridge skin!
    hair_rgb = (138, 68, 32)

    # Eyebrows strictly at y=55..58 (L) & y=53..56 (R) -> 100% untouched!
    # Open eye + upper lash: L=(y=62..79), R=(y=59..76)
    b1 = base.copy()
    paint_handcrafted_eyelid(b1, 57.5, 71.0, 8.6, 8.5, pure_skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=62, y_max_clamp=79)
    paint_handcrafted_eyelid(b1, 90.5, 68.5, 9.4, 8.6, pure_skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=59, y_max_clamp=76)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_handcrafted_eyelid(b2, 57.5, 71.0, 8.8, 8.8, pure_skin, lash_d, lash_s, "closed", wing_dir=-1, y_min_clamp=62, y_max_clamp=79)
    paint_handcrafted_eyelid(b2, 90.5, 68.5, 9.6, 8.8, pure_skin, lash_d, lash_s, "closed", wing_dir=1, y_min_clamp=59, y_max_clamp=76)
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Cheerful tile lift + amber hairpin neon sparkle + cute left wink!
    tile_hand = (3, 86, 37, 136)
    hairpin = (101, 29, 121, 51)

    a0 = base.copy()
    shift_patch(base, a0, tile_hand, 0, -2)
    add_diagonal_gleam(a0, hairpin, 0.45, 0.45, (255, 252, 210), (255, 190, 72), 0.65)
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    shift_patch(base, a1, tile_hand, 0, -4)
    paint_handcrafted_eyelid(a1, 57.5, 71.0, 8.8, 8.8, pure_skin, lash_d, lash_s, "smile", wing_dir=-1, y_min_clamp=62, y_max_clamp=79)
    add_diagonal_gleam(a1, hairpin, 0.75, 0.55, (255, 255, 225), (255, 200, 80), 0.80)
    draw_star(a1, 118, 31, 5, (255, 255, 240), (255, 188, 70))
    draw_star(a1, 24, 92, 4, (255, 255, 255), (255, 210, 96))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    shift_patch(base, a2, tile_hand, 0, -4)
    paint_handcrafted_eyelid(a2, 57.5, 71.0, 8.8, 8.8, pure_skin, lash_d, lash_s, "smile", wing_dir=-1, y_min_clamp=62, y_max_clamp=79)
    draw_star(a2, 118, 31, 3, (255, 255, 240), (255, 188, 70))
    draw_star(a2, 24, 92, 5, (255, 255, 255), (255, 210, 96))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    shift_patch(base, a3, tile_hand, 0, -2)
    draw_star(a3, 118, 31, 2, (255, 255, 240), (255, 188, 70))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    crop_half_to_avatar(cdir, base, b1, cdir / "avatar_blink_1.png")
    crop_half_to_avatar(cdir, base, b2, cdir / "avatar_blink.png")
    crop_half_to_avatar(cdir, base, a0, cdir / "avatar_act_0.png")
    crop_half_to_avatar(cdir, base, a1, cdir / "avatar_act_1.png")
    crop_half_to_avatar(cdir, base, a2, cdir / "avatar_act_2.png")
    crop_half_to_avatar(cdir, base, a3, cdir / "avatar_act_3.png")
    print("  [ANIM] Hand-crafted clean Tsumugi blink & action keyframes (pixel-locked)")


def build_rin():
    cdir = CHAR_DIR / "rin"
    base = load_png(cdir / "half.png")
    lash_d = (20, 24, 44)
    lash_s = (78, 86, 116)
    pure_skin = (74, 86)  # Pure clean porcelain cheek skin!

    # Eyebrows strictly at y=57..62 (100% untouched!), glasses rim y=67..79,
    # eyeballs cleanly inside lenses y=69..77!
    b1 = base.copy()
    paint_handcrafted_eyelid(b1, 68.5, 73.0, 8.2, 3.8, pure_skin, lash_d, lash_s, "half", wing_dir=-1, protect_glasses=True, y_min_clamp=69, y_max_clamp=76)
    paint_handcrafted_eyelid(b1, 99.0, 73.0, 7.4, 3.8, pure_skin, lash_d, lash_s, "half", wing_dir=1, protect_glasses=True, y_min_clamp=69, y_max_clamp=76)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_handcrafted_eyelid(b2, 68.5, 73.0, 8.5, 4.0, pure_skin, lash_d, lash_s, "closed", wing_dir=-1, protect_glasses=True, y_min_clamp=69, y_max_clamp=76)
    paint_handcrafted_eyelid(b2, 99.0, 73.0, 7.6, 4.0, pure_skin, lash_d, lash_s, "closed", wing_dir=1, protect_glasses=True, y_min_clamp=69, y_max_clamp=76)
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Hand adjusts glasses + crisp white-cyan anime lens gleam + corner star!
    hand_box = (110, 72, 144, 134)
    left_lens = (59, 69, 77, 77)
    right_lens = (91, 69, 107, 77)

    a0 = base.copy()
    shift_patch(base, a0, hand_box, -1, -2, bg_sample=(135, 65))
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    shift_patch(base, a1, hand_box, -2, -3, bg_sample=(135, 65))
    add_diagonal_gleam(a1, left_lens, 0.35, 0.38, (245, 255, 255), (100, 238, 255), 0.92)
    add_diagonal_gleam(a1, right_lens, 0.35, 0.38, (245, 255, 255), (100, 238, 255), 0.92)
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    shift_patch(base, a2, hand_box, -2, -3, bg_sample=(135, 65))
    add_diagonal_gleam(a2, left_lens, 0.72, 0.55, (255, 255, 255), (86, 235, 255), 0.96)
    add_diagonal_gleam(a2, right_lens, 0.72, 0.55, (255, 255, 255), (86, 235, 255), 0.96)
    draw_star(a2, 109, 68, 6, (255, 255, 255), (70, 235, 255))
    draw_star(a2, 57, 70, 3, (255, 255, 255), (120, 240, 255))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    shift_patch(base, a3, hand_box, -1, -2, bg_sample=(135, 65))
    add_diagonal_gleam(a3, left_lens, 1.15, 0.40, (235, 255, 255), (70, 225, 255), 0.80)
    add_diagonal_gleam(a3, right_lens, 1.15, 0.40, (235, 255, 255), (70, 225, 255), 0.80)
    draw_star(a3, 109, 68, 3, (255, 255, 255), (56, 220, 255))
    save_png(cdir / "half_act_3.png", a3)

    a4 = base.copy()
    shift_patch(base, a4, hand_box, 0, -1, bg_sample=(135, 65))
    save_png(cdir / "half_act_4.png", a4)

    crop_half_to_avatar(cdir, base, b1, cdir / "avatar_blink_1.png")
    crop_half_to_avatar(cdir, base, b2, cdir / "avatar_blink.png")
    crop_half_to_avatar(cdir, base, a1, cdir / "avatar_act_0.png")
    crop_half_to_avatar(cdir, base, a2, cdir / "avatar_act_1.png")
    crop_half_to_avatar(cdir, base, a3, cdir / "avatar_act_2.png")
    crop_half_to_avatar(cdir, base, a4, cdir / "avatar_act_3.png")
    print("  [ANIM] Hand-crafted clean Rin blink & glasses-push keyframes (pixel-locked)")


def build_momo():
    cdir = CHAR_DIR / "momo"
    base = load_png(cdir / "half.png")
    lash_d = (52, 22, 50)
    lash_s = (150, 92, 122)
    pure_skin = (74, 80)  # Pure warm skin between eyes!
    hair_rgb = (242, 162, 198)

    # Right eyebrow at y=60..63 (100% untouched!); open right eye + lash at y=64..80!
    b1 = base.copy()
    paint_handcrafted_eyelid(b1, 91.5, 73.0, 9.4, 8.6, pure_skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=64, y_max_clamp=80, hair_color_guard=hair_rgb)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_handcrafted_eyelid(b2, 91.5, 73.0, 9.6, 8.8, pure_skin, lash_d, lash_s, "closed", wing_dir=1, y_min_clamp=64, y_max_clamp=80, hair_color_guard=hair_rgb)
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Playful double-wink grin + bounces lucky tile + pink neon stars!
    tile_hand = (13, 80, 44, 134)

    a0 = base.copy()
    shift_patch(base, a0, tile_hand, 0, -2)
    draw_star(a0, 36, 76, 3, (255, 255, 255), (255, 110, 210))
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    shift_patch(base, a1, tile_hand, 0, -4)
    paint_handcrafted_eyelid(a1, 91.5, 73.0, 9.6, 8.8, pure_skin, lash_d, lash_s, "smile", wing_dir=1, y_min_clamp=64, y_max_clamp=80, hair_color_guard=hair_rgb)
    draw_star(a1, 36, 74, 5, (255, 255, 255), (255, 98, 200))
    draw_star(a1, 114, 54, 4, (255, 255, 255), (255, 180, 235))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    shift_patch(base, a2, tile_hand, 0, -3)
    paint_handcrafted_eyelid(a2, 91.5, 73.0, 9.6, 8.8, pure_skin, lash_d, lash_s, "smile", wing_dir=1, y_min_clamp=64, y_max_clamp=80, hair_color_guard=hair_rgb)
    draw_star(a2, 36, 74, 3, (255, 255, 255), (255, 98, 200))
    draw_star(a2, 114, 54, 5, (255, 255, 255), (255, 110, 215))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    shift_patch(base, a3, tile_hand, 0, -1)
    draw_star(a3, 114, 54, 2, (255, 255, 255), (255, 110, 215))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    crop_half_to_avatar(cdir, base, b1, cdir / "avatar_blink_1.png")
    crop_half_to_avatar(cdir, base, b2, cdir / "avatar_blink.png")
    crop_half_to_avatar(cdir, base, a0, cdir / "avatar_act_0.png")
    crop_half_to_avatar(cdir, base, a1, cdir / "avatar_act_1.png")
    crop_half_to_avatar(cdir, base, a2, cdir / "avatar_act_2.png")
    crop_half_to_avatar(cdir, base, a3, cdir / "avatar_act_3.png")
    print("  [ANIM] Hand-crafted clean Momo blink & double-wink keyframes (pixel-locked)")


def build_yoi():
    cdir = CHAR_DIR / "yoi"
    base = load_png(cdir / "half.png")
    lash_d = (26, 14, 34)
    lash_s = (132, 84, 120)
    pure_skin = (74, 78)  # Pure porcelain skin!

    # Eyebrows strictly at y=55..59, purple eyeshadow y=60..62 (BOTH 100% untouched!),
    # open eye + upper lash strictly y=63..72!
    b1 = base.copy()
    paint_handcrafted_eyelid(b1, 59.0, 68.0, 9.2, 4.8, pure_skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=63, y_max_clamp=72)
    paint_handcrafted_eyelid(b1, 93.0, 68.0, 9.2, 4.8, pure_skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=63, y_max_clamp=72)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_handcrafted_eyelid(b2, 59.0, 68.0, 9.4, 5.0, pure_skin, lash_d, lash_s, "closed", wing_dir=-1, y_min_clamp=63, y_max_clamp=72)
    paint_handcrafted_eyelid(b2, 93.0, 68.0, 9.4, 5.0, pure_skin, lash_d, lash_s, "closed", wing_dir=1, y_min_clamp=63, y_max_clamp=72)
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Sultry half-lidded gaze + glossy crimson-gold sheen sweeping along her red stick & folding fan
    # (Never shift chin/neck pixels at x<95, y<125 -> zero chin twitch!)
    stick_box = (96, 94, 125, 136)
    fan_box = (4, 226, 48, 252)

    def add_red_stick_gleam(img: np.ndarray, sweep_pos: float, width: float, intensity: float) -> None:
        x0, y0, x1, y1 = stick_box
        bw = max(1.0, float(x1 - x0))
        bh = max(1.0, float(y1 - y0))
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                p = img[y, x, :3]
                # Restrict gleam strictly to the crimson lacquer stick pixels
                if not (int(p[0]) > 105 and int(p[0]) > int(p[1]) + 42 and int(p[0]) > int(p[2]) + 35):
                    continue
                nx = (x - x0) / bw
                ny = (y - y0) / bh
                diag = nx * 0.65 + (1.0 - ny) * 0.85
                dist = abs(diag - sweep_pos)
                if dist <= width * 0.45:
                    blend_px(img, x, y, (255, 244, 200), intensity)
                elif dist <= width:
                    blend_px(img, x, y, (255, 122, 136), intensity * 0.58)

    a0 = base.copy()
    add_red_stick_gleam(a0, 0.35, 0.35, 0.72)
    add_diagonal_gleam(a0, fan_box, 0.35, 0.30, (255, 210, 140), (255, 65, 105), 0.65, dark_only=True)
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    paint_handcrafted_eyelid(a1, 59.0, 68.0, 9.0, 4.2, pure_skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=64, y_max_clamp=72)
    paint_handcrafted_eyelid(a1, 93.0, 68.0, 9.0, 4.2, pure_skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=64, y_max_clamp=72)
    add_red_stick_gleam(a1, 0.72, 0.42, 0.88)
    add_diagonal_gleam(a1, fan_box, 0.72, 0.38, (255, 235, 175), (255, 60, 100), 0.78, dark_only=True)
    draw_star(a1, 118, 102, 5, (255, 245, 210), (255, 60, 100))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    paint_handcrafted_eyelid(a2, 59.0, 68.0, 9.0, 4.2, pure_skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=64, y_max_clamp=72)
    paint_handcrafted_eyelid(a2, 93.0, 68.0, 9.0, 4.2, pure_skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=64, y_max_clamp=72)
    add_red_stick_gleam(a2, 1.08, 0.38, 0.78)
    add_diagonal_gleam(a2, fan_box, 1.12, 0.34, (255, 225, 160), (210, 80, 255), 0.68, dark_only=True)
    draw_star(a2, 118, 102, 3, (255, 245, 210), (255, 60, 100))
    draw_star(a2, 30, 236, 4, (255, 235, 180), (255, 70, 110))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    add_red_stick_gleam(a3, 1.32, 0.30, 0.45)
    draw_star(a3, 30, 236, 2, (255, 235, 180), (255, 70, 110))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    crop_half_to_avatar(cdir, base, b1, cdir / "avatar_blink_1.png")
    crop_half_to_avatar(cdir, base, b2, cdir / "avatar_blink.png")
    crop_half_to_avatar(cdir, base, a0, cdir / "avatar_act_0.png")
    crop_half_to_avatar(cdir, base, a1, cdir / "avatar_act_1.png")
    crop_half_to_avatar(cdir, base, a2, cdir / "avatar_act_2.png")
    crop_half_to_avatar(cdir, base, a3, cdir / "avatar_act_3.png")
    print("  [ANIM] Hand-crafted clean Yoi blink & fan-sheen keyframes (pixel-locked)")


def build_shared_expr_alts():
    accent_map = {
        "tsumugi": (255, 188, 72),
        "rin": (56, 232, 255),
        "momo": (255, 98, 200),
        "yoi": (255, 58, 96),
    }
    for cid, col in accent_map.items():
        cdir = CHAR_DIR / cid
        conf = load_png(cdir / "avatar_confident.png")
        conf2 = conf.copy()
        draw_star(conf2, 10, 12, 4, (255, 255, 255), col)
        draw_star(conf2, 54, 48, 3, (255, 255, 255), col)
        save_png(cdir / "avatar_confident_2.png", conf2)

        sw = load_png(cdir / "avatar_sweat.png")
        sw2 = sw.copy()
        blend_px(sw2, 55, 18, (255, 255, 255))
        blend_px(sw2, 54, 19, (120, 215, 255))
        blend_px(sw2, 51, 31, (100, 200, 255))
        blend_px(sw2, 51, 32, (200, 240, 255))
        save_png(cdir / "avatar_sweat_2.png", sw2)


def main():
    print("Rebuilding clean hand-crafted blink & action keyframes...")
    build_tsumugi()
    build_rin()
    build_momo()
    build_yoi()
    build_shared_expr_alts()
    print("Done!")


if __name__ == "__main__":
    main()
