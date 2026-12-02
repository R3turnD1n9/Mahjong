#!/usr/bin/env python3
"""
Precision Hi-Bit sprite slicer & multi-frame pixel animation builder for:
  - roxy
  - mio
  - neco_arc
  - sakiko/oblivionis
  - sakiko/uniform
"""

from collections import deque
from pathlib import Path
import struct
import zlib
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
CHAR_DIR = ROOT / "assets" / "characters"
BG_RGB = np.array([11, 16, 32], dtype=np.uint8)  # #0b1020 clean midnight navy

SHEETS = {
    "roxy": {
        "src": r"C:\Users\21849\.gemini\antigravity\brain\c4e1ee7f-b89c-4b29-9c5e-64ba37933e42\roxy_sprite_sheet_v2_1796218260933.jpg",
        "out": CHAR_DIR / "roxy",
        "head_box_src": (280, 178, 592, 490),
    },
    "mio": {
        "src": r"C:\Users\21849\.gemini\antigravity\brain\c4e1ee7f-b89c-4b29-9c5e-64ba37933e42\mio_akiyama_sprite_sheet_1796218338273.jpg",
        "out": CHAR_DIR / "mio",
        "head_box_src": (255, 22, 623, 390),
    },
    "neco_arc": {
        "src": r"C:\Users\21849\.gemini\antigravity\brain\c4e1ee7f-b89c-4b29-9c5e-64ba37933e42\neco_arc_sprite_sheet_1796218438661.jpg",
        "out": CHAR_DIR / "neco_arc",
        "head_box_src": (232, 18, 666, 452),
    },
    "sakiko/oblivionis": {
        "src": r"C:\Users\21849\.gemini\antigravity\brain\c4e1ee7f-b89c-4b29-9c5e-64ba37933e42\oblivionis_sprite_sheet_1796218506224.jpg",
        "out": CHAR_DIR / "sakiko" / "oblivionis",
        "head_box_src": (288, 22, 656, 390),
    },
    "sakiko/uniform": {
        "src": r"C:\Users\21849\.gemini\antigravity\brain\c4e1ee7f-b89c-4b29-9c5e-64ba37933e42\sakiko_casual_sprite_sheet_1796218567873.jpg",
        "out": CHAR_DIR / "sakiko" / "uniform",
        "head_box_src": (288, 22, 656, 390),
    },
}


def load_png(path: Path) -> np.ndarray:
    im = Image.open(path).convert("RGBA")
    return np.asarray(im, dtype=np.uint8).copy()


def save_png(path: Path, rgba: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def clean_outer_background(rgb: np.ndarray, tol: int = 16):
    out = rgb.copy()
    h, w, _ = out.shape
    bg = np.median(out[:14, :14], axis=(0, 1))
    near_bg = np.abs(out.astype(np.int32) - bg.astype(np.int32)).max(axis=2) <= tol
    visited = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if near_bg[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if near_bg[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and near_bg[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))
    out[visited] = BG_RGB
    return out, visited


def crisp_downsample_rgb(rgb: np.ndarray, dst_w: int, dst_h: int, bg_mask: np.ndarray = None) -> np.ndarray:
    src_h, src_w, _ = rgb.shape
    src_f = rgb.astype(np.float32)
    out = np.zeros((dst_h, dst_w, 4), dtype=np.uint8)
    sx = src_w / float(dst_w)
    sy = src_h / float(dst_h)
    for dy in range(dst_h):
        y_c = (dy + 0.5) * sy
        y0 = max(0, int(round(y_c - sy * 0.22)))
        y1 = min(src_h, max(y0 + 1, int(round(y_c + sy * 0.22))))
        for dx in range(dst_w):
            x_c = (dx + 0.5) * sx
            x0 = max(0, int(round(x_c - sx * 0.22)))
            x1 = min(src_w, max(x0 + 1, int(round(x_c + sx * 0.22))))
            patch = src_f[y0:y1, x0:x1]
            out[dy, dx, :3] = np.clip(np.round(patch.mean(axis=(0, 1))), 0, 255).astype(np.uint8)
            if bg_mask is not None:
                is_bg = float(bg_mask[y0:y1, x0:x1].mean()) >= 0.5
                out[dy, dx, 3] = 0 if is_bg else 255
                if is_bg:
                    out[dy, dx, :3] = BG_RGB
            else:
                out[dy, dx, 3] = 255
    return out


def find_square_inner(sub_rgb: np.ndarray, bg: np.ndarray) -> np.ndarray:
    dist = np.abs(sub_rgb.astype(np.int32) - bg.astype(np.int32)).max(axis=2)
    fg = dist > 20
    sh, sw = fg.shape
    rd = fg.mean(axis=1)
    br = np.where(rd > 0.65)[0]
    y0, y1 = (int(br[0]), int(br[-1])) if len(br) else (0, sh - 1)
    cd = fg[y0:y1 + 1, :].mean(axis=0)
    bc = np.where(cd > 0.65)[0]
    x0, x1 = (int(bc[0]), int(bc[-1])) if len(bc) else (0, sw - 1)
    ym = (y0 + y1) // 2
    il = x0 + 1
    while il < x0 + 22 and fg[ym, il]:
        il += 1
    ir = x1 - 1
    while ir > x1 - 22 and fg[ym, ir]:
        ir -= 1
    xm = (il + ir) // 2
    it = y0 + 1
    while it < y0 + 22 and fg[it, xm]:
        it += 1
    ib = y1 - 1
    while ib > y1 - 22 and fg[ib, xm]:
        ib -= 1
    ix0, iy0, ix1, iy1 = il + 4, it + 4, ir - 3, ib - 3
    iw, ih = ix1 - ix0, iy1 - iy0
    side = min(iw, ih)
    cx = (ix0 + ix1) // 2
    sq_x0 = cx - side // 2
    sq_y0 = iy1 - side
    cleaned, _ = clean_outer_background(sub_rgb[sq_y0:sq_y0 + side, sq_x0:sq_x0 + side], tol=14)
    return cleaned


def _box_resample_weights(src_n: int, dst_n: int) -> np.ndarray:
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


def crop_half_to_avatar(cdir: Path, half_base: np.ndarray, half_frame: np.ndarray, head_box_half: tuple, avatar_path: Path) -> None:
    neutral = load_png(cdir / "avatar_neutral.png")
    mx0, my0, mx1, my1 = head_box_half
    base_crop = half_base[my0:my1, mx0:mx1, :3].astype(np.float32)
    frm_crop = half_frame[my0:my1, mx0:mx1, :3].astype(np.float32)

    diff = np.abs(frm_crop - base_crop).max(axis=2)
    mask_crop = np.clip((diff - 3.0) / 10.0, 0.0, 1.0).astype(np.float32)

    Wy = _box_resample_weights(my1 - my0, 64)
    Wx = _box_resample_weights(mx1 - mx0, 64)
    w_64 = np.clip(Wy @ mask_crop @ Wx.T, 0.0, 1.0)
    fg_64 = np.zeros((64, 64, 3), dtype=np.float32)
    for ch in range(3):
        fg_64[:, :, ch] = Wy @ (frm_crop[:, :, ch] * mask_crop) @ Wx.T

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
                0, 255,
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


def add_diagonal_gleam(
    img: np.ndarray, box: tuple, sweep_pos: float, width: float,
    col_bright: tuple, col_tint: tuple, intensity: float = 0.85,
    pixel_pred=None,
) -> None:
    x0, y0, x1, y1 = box
    bw = max(1.0, float(x1 - x0))
    bh = max(1.0, float(y1 - y0))
    for y in range(max(0, y0), min(img.shape[0], y1 + 1)):
        for x in range(max(0, x0), min(img.shape[1], x1 + 1)):
            p = img[y, x, :3]
            if np.abs(p.astype(int) - BG_RGB.astype(int)).max() <= 14:
                continue
            if pixel_pred is not None and not pixel_pred(int(p[0]), int(p[1]), int(p[2])):
                continue
            nx = (x - x0) / bw
            ny = (y - y0) / bh
            diag = nx + ny * 0.55
            dist = abs(diag - sweep_pos)
            if dist <= width * 0.45:
                blend_px(img, x, y, col_bright, intensity)
            elif dist <= width:
                blend_px(img, x, y, col_tint, intensity * 0.55)


def clear_eye_region(img: np.ndarray, x0: int, y0: int, x1: int, y1: int, skin_pt: tuple, hair_guard=None) -> None:
    """Replace large cartoon sclera + dark rim cleanly with soft-shaded skin while preserving bangs."""
    skin_base = img[skin_pt[1], skin_pt[0], :3].astype(np.float32)
    skin_top = np.clip(skin_base - np.array([10.0, 13.0, 12.0]), 0, 255)
    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    rx = max(1.0, (x1 - x0) * 0.55)
    ry = max(1.0, (y1 - y0) * 0.56)
    for y in range(max(0, y0), min(img.shape[0], y1 + 1)):
        ty = np.clip((y - y0) / max(1.0, float(y1 - y0)), 0.0, 1.0)
        row_col = skin_top * (1.0 - ty) + skin_base * ty
        for x in range(max(0, x0), min(img.shape[1], x1 + 1)):
            if ((x - cx) / rx) ** 4 + ((y - cy) / ry) ** 4 > 1.25:
                continue
            p = img[y, x, :3]
            if hair_guard is not None and hair_guard(int(p[0]), int(p[1]), int(p[2])):
                continue
            img[y, x, :3] = np.clip(row_col, 0, 255).astype(np.uint8)


def paint_eyelid(
    img: np.ndarray,
    cx: float, cy: float, rx: float, ry: float,
    pure_skin_pt: tuple,
    lash_dark: tuple, lash_soft: tuple,
    stage: str = "closed",       # "half" | "closed" | "smile"
    wing_dir: int = 1,
    y_min_clamp: int = 0,
    y_max_clamp: int = 255,
    hair_color_guard: tuple = None,
    hair_tol: float = 54.0,
) -> None:
    skin_base = img[pure_skin_pt[1], pure_skin_pt[0], :3].astype(np.float32)
    skin_upper = np.clip(skin_base - np.array([8.0, 11.0, 10.0]), 0, 255)
    lid_crease = np.clip(skin_base - np.array([25.0, 30.0, 24.0]), 0, 255)

    x_start = max(0, int(np.floor(cx - rx - 1)))
    x_end = min(img.shape[1] - 1, int(np.ceil(cx + rx + 1)))
    y_start = max(y_min_clamp, int(np.floor(cy - ry - 1)))
    y_end = min(y_max_clamp, int(np.ceil(cy + ry + 1)))
    half_cut_y = int(round(cy + 1.0))

    for y in range(y_start, y_end + 1):
        if stage == "half" and y > half_cut_y:
            continue
        ty = np.clip((y - y_start) / max(1.0, float(y_end - y_start)), 0.0, 1.0)
        skin_row = skin_upper * (1.0 - ty) + skin_base * ty
        for x in range(x_start, x_end + 1):
            nx = (x - cx) / max(1.0, rx)
            ny = (y - cy) / max(1.0, ry)
            if nx * nx + ny * ny > 1.12:
                continue
            orig = img[y, x, :3].astype(np.float32)
            if hair_color_guard is not None and y <= y_start + 2:
                if np.linalg.norm(orig - np.array(hair_color_guard, dtype=np.float32)) < hair_tol:
                    continue
            img[y, x, :3] = np.clip(skin_row, 0, 255).astype(np.uint8)

    arc_x0 = int(round(cx - rx + 1.5))
    arc_x1 = int(round(cx + rx - 1.5))
    span = max(1.0, float(arc_x1 - arc_x0))
    if stage == "half":
        base_y = float(half_cut_y)
        arch_amp = -1.4
    elif stage == "smile":
        base_y = cy + 2.0
        arch_amp = -2.2
    else:
        base_y = cy + ry * 0.25
        arch_amp = 1.4

    for x in range(arc_x0, arc_x1 + 1):
        t = (x - arc_x0) / span
        s = np.sin(t * np.pi)
        ly = int(round(base_y + arch_amp * s))
        if y_min_clamp <= ly <= y_max_clamp:
            orig_row = img[ly, x, :3].astype(np.float32)
            if hair_color_guard is not None and ly <= y_start + 2:
                if np.linalg.norm(orig_row - np.array(hair_color_guard, dtype=np.float32)) < hair_tol:
                    continue
            blend_px(img, x, ly, lash_dark, 1.0)
            if 0.15 <= t <= 0.85:
                td = 1 if stage != "smile" else -1
                blend_px(img, x, ly + td, lash_dark, 0.88)
                sh_y = ly + (2 if stage != "smile" else -2)
                if y_min_clamp <= sh_y <= y_max_clamp:
                    blend_px(img, x, sh_y, lash_soft, 0.36)
            if stage == "closed" and 0.30 <= t <= 0.70:
                cy_fold = ly - 3
                if cy_fold >= y_min_clamp + 1:
                    blend_px(img, x, cy_fold, tuple(lid_crease.astype(int)), 0.35)

    wing_x = (arc_x1 + 1) if wing_dir > 0 else (arc_x0 - 1)
    wing_y = int(round(base_y)) + (0 if stage == "smile" else -1)
    if y_min_clamp <= wing_y <= y_max_clamp:
        blend_px(img, wing_x, wing_y, lash_soft, 0.75)


def emit_avatar_frames(cdir: Path, base: np.ndarray, head_box_half: tuple, b1, b2, acts: list, accent: tuple) -> None:
    crop_half_to_avatar(cdir, base, b1, head_box_half, cdir / "avatar_blink_1.png")
    crop_half_to_avatar(cdir, base, b2, head_box_half, cdir / "avatar_blink.png")
    for idx, af in enumerate(acts[:4]):
        crop_half_to_avatar(cdir, base, af, head_box_half, cdir / f"avatar_act_{idx}.png")

    conf = load_png(cdir / "avatar_confident.png")
    conf2 = conf.copy()
    draw_star(conf2, 10, 12, 4, (255, 255, 255), accent)
    draw_star(conf2, 54, 48, 3, (255, 255, 255), accent)
    save_png(cdir / "avatar_confident_2.png", conf2)

    sw = load_png(cdir / "avatar_sweat.png")
    sw2 = sw.copy()
    blend_px(sw2, 55, 18, (255, 255, 255))
    blend_px(sw2, 54, 19, (120, 215, 255))
    blend_px(sw2, 51, 31, (100, 200, 255))
    blend_px(sw2, 51, 32, (200, 240, 255))
    save_png(cdir / "avatar_sweat_2.png", sw2)


def build_roxy_anims(cdir: Path, head_box: tuple) -> None:
    base = load_png(cdir / "half.png")
    lash_d, lash_s = (26, 36, 64), (88, 114, 158)
    skin = (100, 102)
    bang_rgb = (68, 126, 210)
    is_orb = lambda r, g, b: (b > r + 15) and (g > 130)

    b1 = base.copy()
    paint_eyelid(b1, 84.5, 93.0, 8.6, 5.6, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    paint_eyelid(b1, 114.5, 93.0, 8.2, 5.6, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_eyelid(b2, 84.5, 93.5, 8.8, 6.2, skin, lash_d, lash_s, "closed", wing_dir=-1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    paint_eyelid(b2, 114.5, 93.5, 8.4, 6.2, skin, lash_d, lash_s, "closed", wing_dir=1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Aqua magic orb surges with rune gleam + warm smile-wink + tile sparkle
    orb_box = (170, 48, 202, 82)

    a0 = base.copy()
    add_diagonal_gleam(a0, orb_box, 0.35, 0.40, (240, 255, 255), (85, 210, 255), 0.72, pixel_pred=is_orb)
    draw_star(a0, 186, 64, 3, (255, 255, 255), (77, 166, 255))
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    paint_eyelid(a1, 84.5, 93.5, 8.8, 6.2, skin, lash_d, lash_s, "smile", wing_dir=-1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    paint_eyelid(a1, 114.5, 93.5, 8.4, 6.2, skin, lash_d, lash_s, "smile", wing_dir=1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    add_diagonal_gleam(a1, orb_box, 0.72, 0.48, (255, 255, 255), (120, 230, 255), 0.88, pixel_pred=is_orb)
    draw_star(a1, 186, 64, 6, (255, 255, 255), (77, 166, 255))
    draw_star(a1, 30, 99, 4, (255, 255, 255), (140, 220, 255))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    paint_eyelid(a2, 84.5, 93.5, 8.8, 6.2, skin, lash_d, lash_s, "smile", wing_dir=-1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    paint_eyelid(a2, 114.5, 93.5, 8.4, 6.2, skin, lash_d, lash_s, "smile", wing_dir=1, y_min_clamp=87, y_max_clamp=99, hair_color_guard=bang_rgb, hair_tol=58.0)
    add_diagonal_gleam(a2, orb_box, 1.12, 0.42, (240, 255, 255), (90, 200, 255), 0.75, pixel_pred=is_orb)
    draw_star(a2, 186, 64, 4, (255, 255, 255), (77, 166, 255))
    draw_star(a2, 150, 48, 4, (255, 255, 255), (160, 232, 255))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    draw_star(a3, 186, 64, 2, (255, 255, 255), (77, 166, 255))
    draw_star(a3, 30, 99, 2, (255, 255, 255), (140, 220, 255))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    emit_avatar_frames(cdir, base, head_box, b1, b2, [a0, a1, a2, a3], (77, 166, 255))
    print("[ANIM] roxy complete")


def build_mio_anims(cdir: Path, head_box: tuple) -> None:
    base = load_png(cdir / "half.png")
    lash_d, lash_s = (20, 24, 40), (74, 84, 112)
    skin = (145, 76)
    is_sunburst = lambda r, g, b: (r > 125 and r > b + 30) or (r > 180 and g > 180 and b > 190 and r < 235)

    b1 = base.copy()
    paint_eyelid(b1, 130.5, 66.5, 8.2, 5.8, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=60, y_max_clamp=72)
    paint_eyelid(b1, 159.5, 66.5, 7.2, 5.8, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=60, y_max_clamp=72)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_eyelid(b2, 130.5, 66.5, 8.4, 6.0, skin, lash_d, lash_s, "closed", wing_dir=-1, y_min_clamp=60, y_max_clamp=72)
    paint_eyelid(b2, 159.5, 66.5, 7.4, 6.0, skin, lash_d, lash_s, "closed", wing_dir=1, y_min_clamp=60, y_max_clamp=72)
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Shy one-eye wink + bass sunburst wood polish gleam & tile sparkle
    bass_box = (152, 168, 232, 248)

    a0 = base.copy()
    add_diagonal_gleam(a0, bass_box, 0.35, 0.34, (255, 248, 220), (114, 137, 255), 0.68, pixel_pred=is_sunburst)
    draw_star(a0, 229, 96, 3, (255, 255, 255), (114, 137, 255))
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    paint_eyelid(a1, 130.5, 66.5, 8.2, 6.0, skin, lash_d, lash_s, "smile", wing_dir=-1, y_min_clamp=60, y_max_clamp=72)
    add_diagonal_gleam(a1, bass_box, 0.72, 0.42, (255, 255, 240), (140, 165, 255), 0.82, pixel_pred=is_sunburst)
    draw_star(a1, 229, 96, 5, (255, 255, 255), (114, 137, 255))
    draw_star(a1, 198, 212, 4, (255, 255, 240), (150, 175, 255))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    paint_eyelid(a2, 130.5, 66.5, 8.2, 6.0, skin, lash_d, lash_s, "smile", wing_dir=-1, y_min_clamp=60, y_max_clamp=72)
    add_diagonal_gleam(a2, bass_box, 1.10, 0.36, (255, 255, 240), (114, 137, 255), 0.68, pixel_pred=is_sunburst)
    draw_star(a2, 229, 96, 3, (255, 255, 255), (114, 137, 255))
    draw_star(a2, 26, 122, 4, (255, 255, 255), (180, 195, 255))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    draw_star(a3, 229, 96, 2, (255, 255, 255), (114, 137, 255))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    emit_avatar_frames(cdir, base, head_box, b1, b2, [a0, a1, a2, a3], (114, 137, 255))
    print("[ANIM] mio complete")


def build_neco_arc_anims(cdir: Path, head_box: tuple) -> None:
    base = load_png(cdir / "half.png")
    lash_d, lash_s = (46, 26, 22), (140, 96, 68)
    skin = (102, 126)
    blonde_rgb = (242, 195, 108)
    is_blonde = lambda r, g, b: (r > 185 and g > 130 and b < 138 and (r - b) > 55)

    def paint_neco_eyes(img: np.ndarray, mode_name: str) -> None:
        if mode_name == "half":
            clear_eye_region(img, 55, 99, 98, 113, skin, hair_guard=is_blonde)
            clear_eye_region(img, 105, 99, 148, 113, skin, hair_guard=is_blonde)
            for lx, rx in ((59, 94), (109, 143)):
                for x in range(lx, rx + 1):
                    t = (x - lx) / max(1.0, float(rx - lx))
                    y = int(round(112 + 1.5 * np.sin(t * np.pi)))
                    blend_px(img, x, y, lash_d)
                    blend_px(img, x, y + 1, lash_d, 0.85)
        else:
            clear_eye_region(img, 55, 97, 98, 128, skin, hair_guard=is_blonde)
            clear_eye_region(img, 105, 97, 148, 128, skin, hair_guard=is_blonde)
            amp = 2.0 if mode_name == "closed" else -3.5
            base_y = 113.0 if mode_name == "closed" else 115.0
            for lx, rx in ((60, 94), (110, 143)):
                for x in range(lx, rx + 1):
                    t = (x - lx) / max(1.0, float(rx - lx))
                    y = int(round(base_y + amp * np.sin(t * np.pi)))
                    blend_px(img, x, y, lash_d)
                    blend_px(img, x, y + (1 if amp > 0 else -1), lash_d, 0.90)

    b1 = base.copy()
    paint_neco_eyes(b1, "half")
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_neco_eyes(b2, "closed")
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Mischievous happy ^ ^ cat-squint + crimson laser glint & golden stars!
    a0 = base.copy()
    draw_star(a0, 42, 130, 3, (255, 255, 240), (255, 217, 61))
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    paint_neco_eyes(a1, "smile")
    draw_star(a1, 42, 128, 6, (255, 255, 255), (255, 217, 61))
    draw_star(a1, 152, 64, 5, (255, 255, 255), (255, 59, 127))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    draw_star(a2, 78, 108, 4, (255, 240, 245), (255, 50, 100))
    draw_star(a2, 126, 108, 4, (255, 240, 245), (255, 50, 100))
    draw_star(a2, 42, 128, 4, (255, 255, 240), (255, 217, 61))
    draw_star(a2, 152, 64, 3, (255, 255, 255), (255, 217, 61))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    draw_star(a3, 42, 130, 2, (255, 255, 240), (255, 217, 61))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    emit_avatar_frames(cdir, base, head_box, b1, b2, [a0, a1, a2, a3], (255, 217, 61))
    print("[ANIM] neco_arc complete")


def build_sakiko_oblivionis_anims(cdir: Path, head_box: tuple) -> None:
    base = load_png(cdir / "half.png")
    lash_d, lash_s = (24, 24, 48), (94, 102, 138)
    skin = (124, 77)
    hair_rgb = (196, 215, 240)
    is_mask = lambda r, g, b: (r < 92 and g < 92 and b < 110 and not (b > r + 15 and g > 130))

    b1 = base.copy()
    paint_eyelid(b1, 106.5, 68.0, 8.2, 5.2, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(b1, 136.5, 68.0, 8.4, 5.2, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_eyelid(b2, 106.5, 68.5, 8.4, 5.6, skin, lash_d, lash_s, "closed", wing_dir=-1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(b2, 136.5, 68.5, 8.6, 5.6, skin, lash_d, lash_s, "closed", wing_dir=1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    save_png(cdir / "half_blink_2.png", b2)

    # Signature Action: Half-lidded poised gaze + subtle translucent blue/gold sheen along mask + crest sparkles
    mask_box = (8, 45, 92, 114)

    a0 = base.copy()
    add_diagonal_gleam(a0, mask_box, 0.35, 0.28, (180, 205, 255), (108, 140, 255), 0.32, pixel_pred=is_mask)
    draw_star(a0, 212, 82, 3, (255, 255, 255), (108, 140, 255))
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    paint_eyelid(a1, 106.5, 68.0, 8.2, 4.8, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(a1, 136.5, 68.0, 8.4, 4.8, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    add_diagonal_gleam(a1, mask_box, 0.74, 0.32, (255, 232, 175), (108, 140, 255), 0.38, pixel_pred=is_mask)
    draw_star(a1, 56, 74, 5, (255, 250, 225), (240, 196, 90))
    draw_star(a1, 212, 82, 5, (255, 255, 255), (108, 140, 255))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    paint_eyelid(a2, 106.5, 68.0, 8.2, 4.8, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(a2, 136.5, 68.0, 8.4, 4.8, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    add_diagonal_gleam(a2, mask_box, 1.12, 0.28, (205, 220, 255), (140, 165, 255), 0.30, pixel_pred=is_mask)
    draw_star(a2, 56, 74, 3, (255, 250, 225), (240, 196, 90))
    draw_star(a2, 117, 108, 4, (255, 252, 220), (240, 196, 90))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    draw_star(a3, 117, 108, 2, (255, 252, 220), (240, 196, 90))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    emit_avatar_frames(cdir, base, head_box, b1, b2, [a0, a1, a2, a3], (108, 140, 255))
    print("[ANIM] sakiko/oblivionis complete")


def build_sakiko_uniform_anims(cdir: Path, head_box: tuple) -> None:
    base = load_png(cdir / "half.png")
    lash_d, lash_s = (24, 24, 48), (94, 102, 138)
    skin = (102, 77)
    hair_rgb = (196, 215, 240)
    is_dark_ribbon = lambda r, g, b: (0.3 * r + 0.59 * g + 0.11 * b) < 76

    b1 = base.copy()
    paint_eyelid(b1, 83.5, 68.0, 8.2, 5.2, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(b1, 113.5, 68.0, 8.4, 5.2, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    save_png(cdir / "half_blink_1.png", b1)

    b2 = base.copy()
    paint_eyelid(b2, 83.5, 68.5, 8.4, 5.6, skin, lash_d, lash_s, "closed", wing_dir=-1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(b2, 113.5, 68.5, 8.6, 5.6, skin, lash_d, lash_s, "closed", wing_dir=1, y_min_clamp=62, y_max_clamp=74, hair_color_guard=hair_rgb, hair_tol=52.0)
    save_png(cdir / "half_blink_2.png", b2)

    ribbon_box = (82, 112, 118, 146)

    a0 = base.copy()
    draw_star(a0, 189, 80, 3, (255, 255, 255), (119, 170, 255))
    save_png(cdir / "half_act_0.png", a0)

    a1 = base.copy()
    paint_eyelid(a1, 83.5, 68.0, 8.2, 4.8, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(a1, 113.5, 68.0, 8.4, 4.8, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    add_diagonal_gleam(a1, ribbon_box, 0.70, 0.34, (210, 228, 255), (119, 170, 255), 0.45, pixel_pred=is_dark_ribbon)
    draw_star(a1, 189, 78, 6, (255, 255, 255), (119, 170, 255))
    draw_star(a1, 100, 128, 4, (255, 250, 220), (255, 217, 125))
    save_png(cdir / "half_act_1.png", a1)

    a2 = base.copy()
    paint_eyelid(a2, 83.5, 68.0, 8.2, 4.8, skin, lash_d, lash_s, "half", wing_dir=-1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    paint_eyelid(a2, 113.5, 68.0, 8.4, 4.8, skin, lash_d, lash_s, "half", wing_dir=1, y_min_clamp=63, y_max_clamp=73, hair_color_guard=hair_rgb, hair_tol=52.0)
    draw_star(a2, 189, 78, 4, (255, 255, 255), (119, 170, 255))
    draw_star(a2, 62, 52, 4, (255, 255, 255), (180, 215, 255))
    save_png(cdir / "half_act_2.png", a2)

    a3 = base.copy()
    draw_star(a3, 189, 80, 2, (255, 255, 255), (119, 170, 255))
    save_png(cdir / "half_act_3.png", a3)
    save_png(cdir / "half_act_4.png", base.copy())

    emit_avatar_frames(cdir, base, head_box, b1, b2, [a0, a1, a2, a3], (119, 170, 255))
    print("[ANIM] sakiko/uniform complete")


ANIM_BUILDERS = {
    "roxy": build_roxy_anims,
    "mio": build_mio_anims,
    "neco_arc": build_neco_arc_anims,
    "sakiko/oblivionis": build_sakiko_oblivionis_anims,
    "sakiko/uniform": build_sakiko_uniform_anims,
}


def main() -> None:
    for key, spec in SHEETS.items():
        arr = np.asarray(Image.open(spec["src"]).convert("RGB"))
        h, w, _ = arr.shape
        bg = np.median(arr[:16, :16], axis=(0, 1))
        dist = np.abs(arr.astype(np.int32) - bg.astype(np.int32)).max(axis=2)
        fg = dist > 20
        row_cnt = fg.sum(axis=1)
        split_y = int(h * 0.55) + int(np.argmin(row_cnt[int(h * 0.55):int(h * 0.80)]))

        top_raw, top_bg = clean_outer_background(arr[:split_y, :])
        dist_top = np.abs(top_raw.astype(np.int32) - BG_RGB.astype(np.int32)).max(axis=2)
        ys, xs = np.where(dist_top > 10)
        tx0, ty0, tx1, ty1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1

        fig_w = tx1 - tx0
        fig_h = ty1 - ty0
        dst_fig_h = 250
        scale = dst_fig_h / float(fig_h)
        dst_fig_w = int(round(fig_w * scale))
        half_w = max(148, dst_fig_w + 10)
        if half_w % 2 == 1:
            half_w += 1
        pad_x = (half_w - dst_fig_w) // 2
        pad_y = 6

        resized_fig = crisp_downsample_rgb(top_raw[ty0:ty1, tx0:tx1], dst_fig_w, dst_fig_h, bg_mask=top_bg[ty0:ty1, tx0:tx1])
        half_rgba = np.zeros((256, half_w, 4), dtype=np.uint8)
        half_rgba[:, :, :3] = BG_RGB
        half_rgba[:, :, 3] = 0
        half_rgba[pad_y:pad_y + dst_fig_h, pad_x:pad_x + dst_fig_w] = resized_fig

        out_dir: Path = spec["out"]
        save_png(out_dir / "half.png", half_rgba)

        hx0, hy0, hx1, hy1 = spec["head_box_src"]
        save_png(out_dir / "avatar_neutral.png", crisp_downsample_rgb(top_raw[hy0:hy1, hx0:hx1], 64, 64))

        mx0 = int(round(pad_x + (hx0 - tx0) * scale))
        my0 = int(round(pad_y + (hy0 - ty0) * scale))
        mx1 = int(round(pad_x + (hx1 - tx0) * scale))
        my1 = int(round(pad_y + (hy1 - ty0) * scale))
        head_box_half = (mx0, my0, mx1, my1)

        bl_crop = find_square_inner(arr[split_y:, :w // 2], bg)
        br_crop = find_square_inner(arr[split_y:, w // 2:], bg)
        save_png(out_dir / "avatar_confident.png", crisp_downsample_rgb(bl_crop, 64, 64))
        save_png(out_dir / "avatar_sweat.png", crisp_downsample_rgb(br_crop, 64, 64))

        ANIM_BUILDERS[key](out_dir, head_box_half)
        print(f"[DONE] {key} -> {len(list(out_dir.glob('*.png')))} PNGs")


if __name__ == "__main__":
    main()
