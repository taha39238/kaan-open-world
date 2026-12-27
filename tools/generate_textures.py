"""Generate high-resolution PBR texture atlases for KAAN, Cockpit, TCG Anadolu, Airbase, Terrain & Kemer Buildings."""

import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
TEX_DIR = ROOT / "assets" / "textures"
TEX_DIR.mkdir(parents=True, exist_ok=True)


def _get_font(size: int):
    for p in [
        r"C:\Windows\Fonts\arialbd.ttf",
        r"C:\Windows\Fonts\seguisb.ttf",
        r"C:\Windows\Fonts\consolab.ttf",
    ]:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def _periodic_noise_2d(h: int, w: int, freq_y: int, freq_x: int, rng: np.random.Generator) -> np.ndarray:
    """Bilinear periodic value noise that tiles seamlessly at (0..w, 0..h)."""
    grid = rng.random((freq_y, freq_x), dtype=np.float32)
    yy = (np.arange(h, dtype=np.float32) / h) * freq_y
    xx = (np.arange(w, dtype=np.float32) / w) * freq_x
    y0 = np.floor(yy).astype(np.int32) % freq_y
    x0 = np.floor(xx).astype(np.int32) % freq_x
    y1 = (y0 + 1) % freq_y
    x1 = (x0 + 1) % freq_x
    fy = yy - np.floor(yy)
    fx = xx - np.floor(xx)
    # Quintic C2 smoothstep
    uy = (fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0))[:, None]
    ux = (fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0))[None, :]
    c00 = grid[y0[:, None], x0[None, :]]
    c10 = grid[y0[:, None], x1[None, :]]
    c01 = grid[y1[:, None], x0[None, :]]
    c11 = grid[y1[:, None], x1[None, :]]
    return (c00 * (1.0 - ux) + c10 * ux) * (1.0 - uy) + (c01 * (1.0 - ux) + c11 * ux) * uy


def _periodic_fbm(h: int, w: int, base_freq: int, octaves: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 0.5
    norm = 0.0
    freq = base_freq
    for _ in range(octaves):
        acc += amp * _periodic_noise_2d(h, w, freq, freq, rng)
        norm += amp
        amp *= 0.5
        freq *= 2
    return acc / max(1e-5, norm)


def _np_smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    if edge1 < edge0:
        return 1.0 - _np_smoothstep(edge1, edge0, x)
    t = np.clip((x - edge0) / max(1e-6, edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _worley_2d(h: int, w: int, freq: int, seed: int, periodic: bool = False) -> np.ndarray:
    """Fast vectorized 3x3 Worley inverted cellular billow field in [0, 1]."""
    rng = np.random.default_rng(seed)
    pts_x = rng.random((freq, freq), dtype=np.float32)
    pts_y = rng.random((freq, freq), dtype=np.float32)

    yy = (np.arange(h, dtype=np.float32) / float(h)) * float(freq)
    xx = (np.arange(w, dtype=np.float32) / float(w)) * float(freq)
    cy = np.floor(yy).astype(np.int32)
    cx = np.floor(xx).astype(np.int32)

    min_d2 = np.full((h, w), 10.0, dtype=np.float32)
    for dy in (-1, 0, 1):
        ny_raw = cy + dy
        ny = (ny_raw % freq) if periodic else np.clip(ny_raw, 0, freq - 1)
        for dx in (-1, 0, 1):
            nx_raw = cx + dx
            nx = (nx_raw % freq) if periodic else np.clip(nx_raw, 0, freq - 1)
            fx = (nx_raw.astype(np.float32))[None, :] + pts_x[ny[:, None], nx[None, :]]
            fy = (ny_raw.astype(np.float32))[:, None] + pts_y[ny[:, None], nx[None, :]]
            d2 = (fx - xx[None, :]) ** 2 + (fy - yy[:, None]) ** 2
            min_d2 = np.minimum(min_d2, d2)

    dist = np.sqrt(np.clip(min_d2, 0.0, 2.0))
    # Inverted dome-shaped Worley lobe for puffy cumulus billows
    billow = np.clip(1.0 - dist * 1.05, 0.0, 1.0)
    return (billow * (2.0 - billow)).astype(np.float32)


def _height_to_normal_rgb(height: np.ndarray, strength: float = 3.2, periodic: bool = True) -> np.ndarray:
    """Derive OpenGL +Y tangent-space RGB normal map via central-difference height gradients."""
    h = height.astype(np.float32)
    if periodic:
        dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
        dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    else:
        dy, dx = np.gradient(h)
    nx = -dx * strength
    ny = dy * strength
    nz = np.ones_like(h, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len
    rgb = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], axis=-1) * 255.0
    return np.clip(rgb, 0.0, 255.0).astype(np.uint8)


def _draw_turkish_flag(draw: ImageDraw.ImageDraw, cx: int, cy: int, h: int,
                       red_col=(206, 18, 34), white_col=(242, 244, 246)):
    w = int(h * 1.5)
    x0, y0 = cx - w // 2, cy - h // 2
    draw.rectangle([x0, y0, x0 + w, y0 + h], fill=red_col)
    ocx = x0 + int(w * 0.36)
    r_out = max(4, int(h * 0.25))
    r_in = max(3, int(h * 0.20))
    draw.ellipse([ocx - r_out, cy - r_out, ocx + r_out, cy + r_out], fill=white_col)
    icx = ocx + max(2, int(h * 0.07))
    draw.ellipse([icx - r_in, cy - r_in, icx + r_in, cy + r_in], fill=red_col)
    scx = x0 + int(w * 0.62)
    sr_out = max(3, int(h * 0.125))
    sr_in = max(2, int(h * 0.05))
    pts = []
    for i in range(10):
        # Point star vertex straight toward the crescent (180 deg)
        ang = math.radians(180.0 + i * 36.0)
        r = sr_out if i % 2 == 0 else sr_in
        pts.append((scx + math.cos(ang) * r, cy + math.sin(ang) * r))
    draw.polygon(pts, fill=white_col)


def _draw_turaf_roundel(draw: ImageDraw.ImageDraw, cx: int, cy: int, s: int):
    """Low-visibility tactical TurAF square roundel (subdued stealth crimson & tactical grey)."""
    h = s // 2
    draw.rectangle([cx - h, cy - h, cx + h, cy + h], fill=(122, 54, 56))
    h2 = int(h * 0.64)
    draw.rectangle([cx - h2, cy - h2, cx + h2, cy + h2], fill=(154, 160, 168))
    h3 = int(h * 0.30)
    draw.rectangle([cx - h3, cy - h3, cx + h3, cy + h3], fill=(122, 54, 56))


def _meter_to_px(x_m: float, y_m: float, W: int):
    """Map aircraft coordinates (X in [-7.0..+7.0], Y in [-10.5..+10.5]) to 4K PIL pixels."""
    u = (x_m + 7.0) / 14.0
    v = (y_m + 10.5) / 21.0
    return int(round(u * (W - 1))), int(round((1.0 - v) * (W - 1)))


def _draw_sym_polygon(draw, pts_xy_meters, fill_col, W: int, outline_col=None, width=2):
    for sx in (-1.0, 1.0):
        px_pts = [_meter_to_px(sx * xm, ym, W) for xm, ym in pts_xy_meters]
        draw.polygon(px_pts, fill=fill_col, outline=outline_col, width=width)


def _draw_rivet_line(draw_alb, draw_h, draw_r, draw_m, p0, p1, step_px=34):
    """Subtle flush RAM fasteners without high-contrast metallic moire."""
    dx = p1[0] - p0[0]
    dy = p1[1] - p0[1]
    dist = math.hypot(dx, dy)
    n = max(2, int(dist // step_px))
    for i in range(1, n):
        t = i / float(n)
        rx = int(round(p0[0] + dx * t))
        ry = int(round(p0[1] + dy * t))
        draw_alb.ellipse([rx - 1, ry - 1, rx + 1, ry + 1], fill=(82, 88, 96))
        draw_h.ellipse([rx - 1, ry - 1, rx + 1, ry + 1], fill=112)
        draw_r.ellipse([rx - 1, ry - 1, rx + 1, ry + 1], fill=158)


def _draw_sawtooth_seam(draw_alb, draw_h, draw_r, p0_m, p1_m, W: int, teeth=10, amp_m=0.11,
                        line_col=(44, 49, 56), fill_band_col=None):
    """Draw 5th-gen stealth sawtooth chevron seam between two meter-space endpoints."""
    x0, y0 = p0_m
    x1, y1 = p1_m
    dx, dy = x1 - x0, y1 - y0
    seg_len = max(1e-4, math.hypot(dx, dy))
    nx, ny = -dy / seg_len, dx / seg_len
    pts = []
    for k in range(teeth * 2 + 1):
        t = k / float(teeth * 2)
        off = amp_m if (k % 2 == 1) else -amp_m * 0.45
        pts.append(_meter_to_px(x0 + dx * t + nx * off, y0 + dy * t + ny * off, W))
    if fill_band_col:
        band_pts = pts + [
            _meter_to_px(x1 - nx * amp_m * 1.6, y1 - ny * amp_m * 1.6, W),
            _meter_to_px(x0 - nx * amp_m * 1.6, y0 - ny * amp_m * 1.6, W),
        ]
        draw_alb.polygon(band_pts, fill=fill_band_col)
    draw_alb.line(pts, fill=line_col, width=4)
    draw_h.line(pts, fill=48, width=5)
    draw_r.line(pts, fill=172, width=5)


def build_kaan_textures():
    """
    Generate 4096x4096 5th-gen RAM splinter PBR livery aligned 1:1 to KAAN meters,
    2048x2048 tail fin texture, and 1024x1024 heat-tempered F110 titanium nozzle PBR textures.
    """
    W = 4096
    rng = np.random.default_rng(42)
    fine_grain = rng.normal(0.0, 1.4, (W, W)).astype(np.float32)
    panel_fbm = _periodic_fbm(W, W, 12, 3, seed=42) - 0.5

    # Have-Glass V graphite-slate metallic-satin PBR (calibrated 96..134 albedo)
    base = np.zeros((W, W, 3), dtype=np.float32)
    base[:, :, 0] = 112.0 + fine_grain + panel_fbm * 7.0
    base[:, :, 1] = 116.0 + fine_grain + panel_fbm * 7.0
    base[:, :, 2] = 122.0 + fine_grain + panel_fbm * 7.5

    img = Image.fromarray(base.clip(0, 255).astype(np.uint8), mode="RGB")
    draw = ImageDraw.Draw(img)
    h_img = Image.new("L", (W, W), 128)
    h_draw = ImageDraw.Draw(h_img)
    rough_img = Image.new("L", (W, W), 108)  # 0.424 metallic-satin Have-Glass V (target 97..122)
    r_draw = ImageDraw.Draw(rough_img)
    metal_img = Image.new("L", (W, W), 64)   # 0.251 Have-Glass V RAM metallic sheen (target 51..77)
    m_draw = ImageDraw.Draw(metal_img)

    dark_splinter = (98, 102, 108)
    mid_splinter = (106, 110, 116)
    light_splinter = (128, 131, 136)
    ram_tape = (88, 92, 98)
    seam_col = (60, 64, 70)

    # 1. Low-Observability Turkish Air Force Two/Three-Tone Have-Glass V Splinter Scheme
    _draw_sym_polygon(draw, [(0.0, 7.2), (0.95, 5.1), (2.25, 2.2), (0.90, 0.2), (0.0, 1.8)], dark_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(0.0, 7.2), (0.95, 5.1), (2.25, 2.2), (0.90, 0.2), (0.0, 1.8)], 115, W, width=0)
    _draw_sym_polygon(m_draw, [(0.0, 7.2), (0.95, 5.1), (2.25, 2.2), (0.90, 0.2), (0.0, 1.8)], 58, W, width=0)

    _draw_sym_polygon(draw, [(2.05, 2.0), (5.05, -0.55), (4.20, -2.95), (1.45, -2.05)], dark_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(2.05, 2.0), (5.05, -0.55), (4.20, -2.95), (1.45, -2.05)], 115, W, width=0)
    _draw_sym_polygon(m_draw, [(2.05, 2.0), (5.05, -0.55), (4.20, -2.95), (1.45, -2.05)], 58, W, width=0)

    _draw_sym_polygon(draw, [(0.0, -2.1), (1.55, -3.5), (1.78, -6.7), (0.45, -8.2), (0.0, -7.4)], dark_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(0.0, -2.1), (1.55, -3.5), (1.78, -6.7), (0.45, -8.2), (0.0, -7.4)], 114, W, width=0)
    _draw_sym_polygon(m_draw, [(0.0, -2.1), (1.55, -3.5), (1.78, -6.7), (0.45, -8.2), (0.0, -7.4)], 59, W, width=0)

    _draw_sym_polygon(draw, [(4.70, -2.1), (6.70, -3.5), (6.70, -4.6), (3.65, -3.95)], mid_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(4.70, -2.1), (6.70, -3.5), (6.70, -4.6), (3.65, -3.95)], 111, W, width=0)
    _draw_sym_polygon(m_draw, [(4.70, -2.1), (6.70, -3.5), (6.70, -4.6), (3.65, -3.95)], 62, W, width=0)

    _draw_sym_polygon(draw, [(1.65, -7.0), (4.35, -8.6), (4.35, -9.85), (1.45, -9.45)], dark_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(1.65, -7.0), (4.35, -8.6), (4.35, -9.85), (1.45, -9.45)], 114, W, width=0)
    _draw_sym_polygon(m_draw, [(1.65, -7.0), (4.35, -8.6), (4.35, -9.85), (1.45, -9.45)], 58, W, width=0)

    _draw_sym_polygon(draw, [(1.45, 3.25), (3.60, 1.05), (2.60, -0.40), (1.10, 1.25)], light_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(1.45, 3.25), (3.60, 1.05), (2.60, -0.40), (1.10, 1.25)], 100, W, width=0)
    _draw_sym_polygon(m_draw, [(1.45, 3.25), (3.60, 1.05), (2.60, -0.40), (1.10, 1.25)], 73, W, width=0)

    # 2. Dark RAM Leading-Edge & Trailing-Edge Radar-Absorbent Sealant Strips
    _draw_sym_polygon(draw, [(1.40, 3.30), (6.75, -2.00), (6.75, -2.38), (1.40, 2.84)], ram_tape, W, width=0)
    _draw_sym_polygon(r_draw, [(1.40, 3.30), (6.75, -2.00), (6.75, -2.38), (1.40, 2.84)], 119, W, width=0)
    _draw_sym_polygon(m_draw, [(1.40, 3.30), (6.75, -2.00), (6.75, -2.38), (1.40, 2.84)], 53, W, width=0)

    _draw_sym_polygon(draw, [(1.45, -7.15), (4.38, -8.75), (4.38, -9.02), (1.45, -7.48)], ram_tape, W, width=0)
    _draw_sym_polygon(r_draw, [(1.45, -7.15), (4.38, -8.75), (4.38, -9.02), (1.45, -7.48)], 119, W, width=0)
    _draw_sym_polygon(m_draw, [(1.45, -7.15), (4.38, -8.75), (4.38, -9.02), (1.45, -7.48)], 53, W, width=0)

    # Subtle DSI intake lip border line (avoids stretching dark band down curved side wall)
    for sx in (-1.0, 1.0):
        p_lip0 = _meter_to_px(sx * 0.94, 4.54, W)
        p_lip1 = _meter_to_px(sx * 1.48, 4.24, W)
        draw.line([p_lip0, p_lip1], fill=seam_col, width=5)
        h_draw.line([p_lip0, p_lip1], fill=34, width=5)

    # 3. 5th-Gen Sawtooth Radome Collar & Stealth Sawtooth Access Hatches
    _draw_sawtooth_seam(draw, h_draw, r_draw, (-0.56, 8.76), (0.56, 8.76), W, teeth=8, amp_m=0.12,
                        line_col=seam_col, fill_band_col=ram_tape)

    for sx in (-1.0, 1.0):
        # Diagonal LERX/intake sawtooth RAM tape seams
        _draw_sawtooth_seam(draw, h_draw, r_draw, (sx * 0.90, 4.42), (sx * 1.42, 3.30), W, teeth=6, amp_m=0.045)
        _draw_sawtooth_seam(draw, h_draw, r_draw, (sx * 1.45, 2.70), (sx * 1.45, -3.70), W, teeth=14, amp_m=0.040)
        # Wing root & mid-span sawtooth avionics hatches
        _draw_sawtooth_seam(draw, h_draw, r_draw, (sx * 2.15, 0.25), (sx * 3.85, -1.45), W, teeth=7, amp_m=0.055)
        _draw_sawtooth_seam(draw, h_draw, r_draw, (sx * 0.35, -3.00), (sx * 1.15, -5.80), W, teeth=8, amp_m=0.040)
        # Wing flap / aileron hinge lines cleanly aligned to Wing Y coordinates
        p_hinge_0 = _meter_to_px(sx * 1.42, -3.86, W)
        p_hinge_1 = _meter_to_px(sx * 6.68, -3.38, W)
        draw.line([p_hinge_0, p_hinge_1], fill=seam_col, width=5)
        h_draw.line([p_hinge_0, p_hinge_1], fill=32, width=5)
        r_draw.line([p_hinge_0, p_hinge_1], fill=172, width=5)
        _draw_rivet_line(draw, h_draw, r_draw, m_draw, p_hinge_0, p_hinge_1, step_px=26)

    # 4. Crisp Anti-Aliased Structural Panel Seams (wider spacing to avoid grazing-angle moire)
    for xm, ym0, ym1 in [
        (-1.65, 3.4, -7.8), (-0.82, 7.6, -8.8), (0.0, 8.6, -9.4),
        (0.82, 7.6, -8.8), (1.65, 3.4, -7.8),
    ]:
        p0 = _meter_to_px(xm, ym0, W)
        p1 = _meter_to_px(xm, ym1, W)
        draw.line([p0, p1], fill=seam_col, width=5)
        h_draw.line([p0, p1], fill=72, width=5)
        r_draw.line([p0, p1], fill=172, width=5)

    for ym, x_lim in [
        (7.8, 0.85), (5.2, 1.35), (2.0, 2.65),
        (-1.5, 5.80), (-3.8, 5.80), (-6.4, 1.75), (-8.4, 3.20),
    ]:
        p0 = _meter_to_px(-x_lim, ym, W)
        p1 = _meter_to_px(x_lim, ym, W)
        draw.line([p0, p1], fill=seam_col, width=5)
        h_draw.line([p0, p1], fill=72, width=5)
        r_draw.line([p0, p1], fill=172, width=5)

    # Sawtooth ventral/dorsal service hatches
    hatch_boxes = [
        (-0.52, 2.2, 0.52, -2.2),
        (-0.92, -2.8, -0.35, -5.8),
        (0.35, -2.8, 0.92, -5.8),
        (-3.2, -1.1, -2.1, -2.5),
        (2.1, -1.1, 3.2, -2.5),
        (-0.32, 8.5, 0.32, 7.6),
    ]
    for x0m, y0m, x1m, y1m in hatch_boxes:
        x0p, y0p = _meter_to_px(x0m, y0m, W)
        x1p, y1p = _meter_to_px(x1m, y1m, W)
        draw.rectangle([x0p, y0p, x1p, y1p], outline=(44, 48, 56), width=5)
        h_draw.rectangle([x0p, y0p, x1p, y1p], outline=64, width=5)
        r_draw.rectangle([x0p, y0p, x1p, y1p], outline=172, width=5)

    # 5. TurAF Square Wing Roundels + Intake Warning Triangles + TUSAŞ KAAN Stencils
    for wx in (-4.25, 4.25):
        rx, ry = _meter_to_px(wx, -1.88, W)
        _draw_turaf_roundel(draw, rx, ry, 204)

    f_stencil = _get_font(34)
    f_small = _get_font(22)
    f_warn = _get_font(18)
    for sx in (-1.0, 1.0):
        # Intake Danger Warning Triangle on upper intake cheek (low-vis tactical)
        tx0, ty0 = _meter_to_px(sx * 1.28, 3.85, W)
        tx1, ty1 = _meter_to_px(sx * 1.36, 3.55, W)
        tx2, ty2 = _meter_to_px(sx * 1.20, 3.55, W)
        draw.polygon([(tx0, ty0), (tx1, ty1), (tx2, ty2)], fill=(142, 54, 52), outline=(186, 188, 184), width=2)
        draw.text((min(tx1, tx2) - 10, max(ty1, ty2) + 4), "TEHLİKE", fill=(154, 58, 54), font=f_warn)

        # Ejection Seat Warning Triangle near cockpit sill
        ex0, ey0 = _meter_to_px(sx * 0.80, 6.48, W)
        draw.polygon([(ex0, ey0 - 16), (ex0 - 14, ey0 + 12), (ex0 + 14, ey0 + 12)],
                     fill=(152, 56, 48), outline=(186, 176, 128), width=2)

        # TUSAŞ KAAN & NO STEP Stencils
        kx, ky = _meter_to_px(sx * 1.70, 0.72, W)
        draw.text((kx - 42, ky), "KAAN", fill=(54, 60, 68), font=f_stencil)
        draw.text((kx - 44, ky + 38), "TUSAŞ", fill=(62, 68, 76), font=f_small)
        nx_p, ny_p = _meter_to_px(sx * 2.55, -2.95, W)
        draw.text((nx_p - 52, ny_p), "BASMAYINIZ", fill=(138, 56, 54), font=f_warn)

    # Dorsal Spine "TÜRK HAVA KUVVETLERİ" low-vis stencil
    dx_p, dy_p = _meter_to_px(0.0, 2.35, W)
    draw.text((dx_p - 122, dy_p), "TÜRK HAVA KUVVETLERİ", fill=(52, 58, 66), font=f_small)

    # 6. Geometric Ambient Occlusion Baking + Aft Exhaust/Titanium Soot Feathering
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
    x_m_grid = (xx / (W - 1) - 0.5) * 14.0
    y_m_grid = (1.0 - yy / (W - 1)) * 21.0 - 10.5
    abs_x = np.abs(x_m_grid)

    # Wing-fuselage blend AO (|x| in 1.1..1.9, y in -4.3..+3.5)
    ao_wing_root = (
        np.exp(-((abs_x - 1.48) ** 2) / (2.0 * 0.25 ** 2))
        * _np_smoothstep(1.05, 1.24, abs_x)
        * _np_smoothstep(1.96, 1.72, abs_x)
        * _np_smoothstep(-4.4, -3.4, y_m_grid)
        * _np_smoothstep(3.6, 2.5, y_m_grid)
    )
    # Twin engine nacelle spine trough AO (|x| < 0.52, y < -1.0)
    ao_spine = (
        np.exp(-(x_m_grid ** 2) / (2.0 * 0.26 ** 2))
        * _np_smoothstep(0.54, 0.30, abs_x)
        * _np_smoothstep(-0.9, -2.0, y_m_grid)
        * _np_smoothstep(-9.8, -8.8, y_m_grid)
    )
    # Vertical tail root AO (|x| ~ 1.44, y in -7.8..-4.8)
    ao_vtail = (
        np.exp(-((abs_x - 1.44) ** 2) / (2.0 * 0.22 ** 2))
        * _np_smoothstep(-7.9, -7.1, y_m_grid)
        * _np_smoothstep(-4.7, -5.5, y_m_grid)
    )
    # Stabilator root AO (|x| ~ 1.72, y in -9.5..-7.0)
    ao_stab = (
        np.exp(-((abs_x - 1.72) ** 2) / (2.0 * 0.20 ** 2))
        * _np_smoothstep(-9.6, -8.9, y_m_grid)
        * _np_smoothstep(-6.9, -7.6, y_m_grid)
    )
    # Intake lip crease AO (|x| in 0.90..1.58, y ~ 4.3)
    ao_intake = (
        _np_smoothstep(0.84, 1.04, abs_x)
        * _np_smoothstep(1.62, 1.40, abs_x)
        * np.exp(-((y_m_grid - 4.32) ** 2) / (2.0 * 0.32 ** 2))
    )
    ao_total = np.clip(
        ao_wing_root * 0.16 + ao_spine * 0.20 + ao_vtail * 0.16 + ao_stab * 0.14 + ao_intake * 0.16,
        0.0, 0.26,
    )

    # Subtle aft exhaust / titanium soot feathering near y = -8.4..-9.4 around twin engine nacelles
    soot_feather = (
        np.exp(-((abs_x - 0.76) ** 2) / (2.0 * 0.42 ** 2))
        * _np_smoothstep(-7.3, -8.45, y_m_grid)
        * _np_smoothstep(-9.8, -9.15, y_m_grid)
        * (0.76 + 0.24 * (panel_fbm + 0.5))
    )

    albedo_arr = np.asarray(img, dtype=np.float32) * (1.0 - ao_total[:, :, None])
    albedo_arr[:, :, 0] -= soot_feather * 13.0
    albedo_arr[:, :, 1] -= soot_feather * 15.0
    albedo_arr[:, :, 2] -= soot_feather * 17.5
    Image.fromarray(albedo_arr.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "kaan_albedo.png")

    # Calibrated Have-Glass V Roughness (97..122 -> 0.38..0.48) & Metallic (51..77 -> 0.20..0.30)
    rough_arr = np.asarray(rough_img, dtype=np.float32) + panel_fbm * 10.0 + ao_total * 14.0 + soot_feather * 12.0
    rough_arr = np.clip(rough_arr, 97.0, 122.0)
    Image.fromarray(rough_arr.astype(np.uint8), mode="L").save(TEX_DIR / "kaan_roughness.png")

    metal_arr = np.asarray(metal_img, dtype=np.float32) + panel_fbm * 8.0 - ao_total * 10.0 - soot_feather * 10.0
    metal_arr = np.clip(metal_arr, 51.0, 77.0)
    Image.fromarray(metal_arr.astype(np.uint8), mode="L").save(TEX_DIR / "kaan_metallic.png")

    # Crisp 4K OpenGL +Y Tangent-Space Normal Map from panel height field
    h_arr = np.asarray(h_img, dtype=np.float32) / 255.0
    kaan_nrm = _height_to_normal_rgb(h_arr, strength=5.4, periodic=False)
    Image.fromarray(kaan_nrm, mode="RGB").save(TEX_DIR / "kaan_normal.png")

    # Dedicated Titanium F110 Exhaust Nozzle PBR Textures (1024x1024)
    NW = 1024
    nyy, nxx = np.mgrid[0:NW, 0:NW].astype(np.float32) / (NW - 1)
    u_edge = np.abs(nxx - 0.5) * 2.0
    groove = np.exp(-((u_edge - 0.88) ** 2) / 0.004)
    spine_rib = np.exp(-(u_edge ** 2) / 0.008)
    streak = rng.normal(0.0, 4.0, (1, NW)).repeat(NW, axis=0)
    r_ch = 114.0 - 46.0 * (nyy ** 1.6) + 20.0 * np.exp(-((nyy - 0.52) ** 2) / 0.05) + spine_rib * 18.0 - groove * 40.0 + streak
    g_ch = 115.0 - 52.0 * (nyy ** 1.5) + 7.0 * np.exp(-((nyy - 0.45) ** 2) / 0.04) + spine_rib * 14.0 - groove * 40.0 + streak
    b_ch = 122.0 - 50.0 * (nyy ** 1.4) + 16.0 * np.exp(-((nyy - 0.68) ** 2) / 0.04) + spine_rib * 16.0 - groove * 40.0 + streak
    Image.fromarray(np.stack([r_ch, g_ch, b_ch], axis=-1).clip(18, 224).astype(np.uint8), mode="RGB").save(
        TEX_DIR / "kaan_nozzle_albedo.png"
    )
    Image.fromarray((56.0 + 64.0 * (nyy ** 1.8) + groove * 55.0 - spine_rib * 14.0).clip(35, 212).astype(np.uint8), mode="L").save(
        TEX_DIR / "kaan_nozzle_rough.png"
    )
    Image.fromarray((240.0 - 58.0 * (nyy ** 2.0) - groove * 40.0).clip(142, 248).astype(np.uint8), mode="L").save(
        TEX_DIR / "kaan_nozzle_metal.png"
    )

    # Dedicated Tail Fin Texture (2048x2048) calibrated to Have-Glass V slate + subtle root AO
    tw = 2048
    t_rng = np.random.default_rng(99)
    t_noise = t_rng.normal(0.0, 1.6, (tw, tw)).astype(np.float32)
    t_base = np.zeros((tw, tw, 3), dtype=np.float32)
    t_base[:, :, 0] = 109.0 + t_noise
    t_base[:, :, 1] = 113.0 + t_noise
    t_base[:, :, 2] = 119.0 + t_noise
    tail_img = Image.fromarray(t_base.clip(0, 255).astype(np.uint8), mode="RGB")
    td = ImageDraw.Draw(tail_img)
    td.rectangle([int(tw * 0.68), 0, tw, tw], fill=(95, 99, 106))
    td.rectangle([0, 0, int(tw * 0.08), tw], fill=(82, 86, 93))
    td.line([(int(tw * 0.68), 0), (int(tw * 0.68), tw)], fill=(58, 62, 68), width=8)
    td.line([(0, int(tw * 0.42)), (tw, int(tw * 0.42))], fill=(62, 66, 72), width=5)
    td.line([(0, int(tw * 0.72)), (tw, int(tw * 0.72))], fill=(62, 66, 72), width=4)
    _draw_turkish_flag(td, int(tw * 0.54), int(tw * 0.25), 250,
                       red_col=(166, 38, 44), white_col=(216, 222, 228))
    td.text((int(tw * 0.35), int(tw * 0.49)), "02", fill=(214, 220, 228), font=_get_font(180))
    td.text((int(tw * 0.33), int(tw * 0.64)), "KAAN", fill=(182, 190, 200), font=_get_font(88))
    t_arr = np.asarray(tail_img, dtype=np.float32)
    t_rows = np.linspace(1.0, 0.0, tw, dtype=np.float32)[:, None]  # v=0 at bottom
    root_ao = _np_smoothstep(0.14, 0.0, t_rows) * 0.16
    t_arr *= (1.0 - root_ao[:, :, None])
    Image.fromarray(t_arr.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "kaan_tail.png")

    # Crisp 512x340 Turkish Naval Ensign Flag texture (for TCG Anadolu, Airbase, Escort Frigate)
    fw, fh = 512, 340
    flag_img = Image.new("RGB", (fw, fh), (206, 18, 34))
    fd = ImageDraw.Draw(flag_img)
    _draw_turkish_flag(fd, fw // 2, fh // 2, fh)
    flag_img.save(TEX_DIR / "turkish_flag.png")
    flag_img.save(TEX_DIR / "tcg_flag.png")

    print("Generated 4K KAAN RAM splinter livery, titanium nozzle, 2K tail & Turkish flag textures.")


def build_cockpit_interior_textures():
    """
    2048x2048 Cockpit Interior PBR maps:
      - Top half (v=0.5..1.0): dark 2x2 twill carbon coaming weave
      - Bottom-left (u=0..0.5, v=0..0.5): dark anodized instrument panel bezels & Dzus fasteners
      - Bottom-right (u=0.5..1.0, v=0..0.5): side console switches, annunciator labels & caution ticks
    """
    W = 2048
    H = 2048
    rng = np.random.default_rng(108)
    alb = np.zeros((H, W, 3), dtype=np.float32)
    rgh = np.full((H, W), 145.0, dtype=np.float32)

    # 1. Top Half: 2x2 Twill Carbon Fiber Weave (py = 0..1024)
    yy, xx = np.mgrid[0:1024, 0:W]
    cell_x = (xx // 4) % 4
    cell_y = (yy // 4) % 4
    phase = (cell_x + cell_y) % 4
    is_warp = phase < 2
    sub_u = (xx % 4) / 3.0
    sub_v = (yy % 4) / 3.0
    crown = np.where(is_warp, np.sin(sub_v * math.pi), np.sin(sub_u * math.pi))
    c_val = np.where(is_warp, 22.0 + 18.0 * crown, 15.0 + 13.0 * crown) + rng.normal(0.0, 1.4, (1024, W))
    alb[:1024, :, 0] = c_val
    alb[:1024, :, 1] = c_val * 1.02
    alb[:1024, :, 2] = c_val * 1.06
    rgh[:1024, :] = np.where(is_warp, 118.0 - 20.0 * crown, 152.0 - 15.0 * crown)

    # 2. Bottom-Left: Anodized Black-Gunmetal Panel Bezel + Fasteners (py=1024..2048, px=0..1024)
    grain = rng.normal(0.0, 2.5, (1024, 1024)).astype(np.float32)
    alb[1024:, :1024, 0] = 32.0 + grain
    alb[1024:, :1024, 1] = 34.0 + grain
    alb[1024:, :1024, 2] = 38.0 + grain
    rgh[1024:, :1024] = 112.0 + grain * 2.0

    # 3. Bottom-Right: Side Console & Switch Matrix Plate (py=1024..2048, px=1024..2048)
    alb[1024:, 1024:, 0] = 28.0 + grain
    alb[1024:, 1024:, 1] = 30.0 + grain
    alb[1024:, 1024:, 2] = 33.0 + grain
    rgh[1024:, 1024:] = 126.0 + grain * 2.0

    img_alb = Image.fromarray(alb.clip(0, 255).astype(np.uint8), mode="RGB")
    img_rgh = Image.fromarray(rgh.clip(0, 255).astype(np.uint8), mode="L")
    da = ImageDraw.Draw(img_alb)
    dr = ImageDraw.Draw(img_rgh)

    # Panel bevel grid & metallic Dzus screw heads in Bottom-Left (top 3 rows) + UFC Bezel Labels (bottom row)
    for bx in range(16, 1008, 256):
        for by in range(1040, 1790, 256):
            da.rectangle([bx, by, bx + 240, by + 240], outline=(18, 20, 24), width=4)
            da.rectangle([bx + 4, by + 4, bx + 236, by + 236], outline=(52, 56, 62), width=2)
            dr.rectangle([bx, by, bx + 240, by + 240], outline=175, width=4)
            for fx, fy in [(bx + 18, by + 18), (bx + 222, by + 18), (bx + 18, by + 222), (bx + 222, by + 222)]:
                da.ellipse([fx - 7, fy - 7, fx + 7, fy + 7], fill=(118, 124, 132), outline=(22, 24, 28), width=2)
                da.line([(fx - 4, fy - 4), (fx + 4, fy + 4)], fill=(36, 38, 42), width=2)
                dr.ellipse([fx - 7, fy - 7, fx + 7, fy + 7], fill=78)

    # Dedicated UFC Keypad Faceplate with COM1 / ILS / TAC / AP legends (px=16..1008, py=1792..2032)
    da.rectangle([16, 1792, 1008, 2032], fill=(22, 24, 28), outline=(58, 64, 72), width=4)
    da.rectangle([140, 1812, 880, 1872], fill=(10, 28, 20), outline=(48, 56, 62), width=3)
    da.text((170, 1824), "COM1 124.8  ·  ILS 110.3  ·  AP ON", fill=(90, 215, 140), font=_get_font(28))
    f_ufc = _get_font(24)
    for bi, b_txt in enumerate(["COM1", "ILS", "TAC", "AP"]):
        kx = 135 + bi * 205
        da.rectangle([kx, 1898, kx + 145, 1986], fill=(32, 36, 40), outline=(66, 74, 82), width=3)
        da.text((kx + 30, 1928), b_txt, fill=(105, 224, 152), font=f_ufc)

    # Console labels, caution bars, rotary ticks & fastener screws in Bottom-Right
    f_lbl = _get_font(22)
    labels = ["MASTER", "ENG", "HYD", "BINGO", "RADAR", "ECM", "IFF", "FLAPS", "HOOK", "COMM 1", "COMM 2", "HUD BRT"]
    for idx in range(12):
        col = idx % 3
        row = idx // 3
        cx = 1060 + col * 320
        cy = 1060 + row * 240
        da.rectangle([cx, cy, cx + 290, cy + 210], outline=(56, 60, 68), width=3)
        da.text((cx + 18, cy + 14), labels[idx], fill=(182, 198, 202), font=f_lbl)
        # Switch circular collar + tick marks
        for kx in [cx + 75, cx + 205]:
            ky = cy + 118
            da.ellipse([kx - 30, ky - 30, kx + 30, ky + 30], outline=(112, 120, 128), width=3)
            da.ellipse([kx - 16, ky - 16, kx + 16, ky + 16], fill=(56, 60, 66))
            dr.ellipse([kx - 30, ky - 30, kx + 30, ky + 30], fill=78)
            for a_deg in range(-120, 121, 40):
                ar = math.radians(a_deg - 90)
                da.line([(kx + math.cos(ar) * 33, ky + math.sin(ar) * 33),
                         (kx + math.cos(ar) * 41, ky + math.sin(ar) * 41)], fill=(190, 205, 200), width=2)
        # Caution stripes at corner
        if idx in (0, 5):
            for s in range(0, 80, 16):
                da.line([(cx + 180 + s, cy + 195), (cx + 192 + s, cy + 178)], fill=(210, 165, 28), width=6)

    img_alb.save(TEX_DIR / "cockpit_interior_albedo.png")
    img_rgh.save(TEX_DIR / "cockpit_interior_rough.png")
    print("Generated 2K cockpit interior albedo & roughness textures.")


def build_terrain_detail_maps():
    """Generate 3 seamless 1024x1024 tileable terrain detail maps + 2 tangent-space OpenGL normal maps."""
    W = 1024
    rng = np.random.default_rng(314)

    # 1. Scrub Detail: rich Mediterranean deep olive-pine & warm maquis earth (NOT neon green!)
    f1 = _periodic_fbm(W, W, 6, 5, seed=314)
    f2 = _periodic_fbm(W, W, 24, 4, seed=315)
    f3 = _periodic_fbm(W, W, 64, 3, seed=316)
    clumps = _worley_2d(W, W, 32, seed=317, periodic=True)
    speck = rng.normal(0.0, 0.022, (W, W)).astype(np.float32)
    dry_mask = _np_smoothstep(0.42, 0.72, f1 * 0.72 + f2 * 0.28)

    # Deep olive-pine needles blended with warm maquis limestone earth
    pine_r = 0.14 + 0.06 * f2 + 0.04 * clumps + 0.03 * f3 + speck
    pine_g = 0.20 + 0.06 * f2 + 0.04 * clumps + 0.03 * f3 + speck
    pine_b = 0.10 + 0.03 * f2 + 0.02 * clumps + 0.02 * f3 + speck

    earth_r = 0.35 + 0.09 * f2 + 0.05 * f3 + speck
    earth_g = 0.30 + 0.07 * f2 + 0.04 * f3 + speck
    earth_b = 0.20 + 0.05 * f2 + 0.03 * f3 + speck

    scrub = np.zeros((W, W, 3), dtype=np.float32)
    scrub[:, :, 0] = (pine_r * (1.0 - dry_mask) + earth_r * dry_mask) * 255.0
    scrub[:, :, 1] = (pine_g * (1.0 - dry_mask) + earth_g * dry_mask) * 255.0
    scrub[:, :, 2] = (pine_b * (1.0 - dry_mask) + earth_b * dry_mask) * 255.0
    Image.fromarray(scrub.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "terrain_scrub_detail.png")

    scrub_height = f1 * 0.35 + f2 * 0.38 + f3 * 0.15 + clumps * 0.12
    Image.fromarray(_height_to_normal_rgb(scrub_height, strength=4.2, periodic=True), mode="RGB").save(
        TEX_DIR / "terrain_scrub_normal.png"
    )

    # 2. Rock Detail: Taurus karst limestone strata & fractured crags
    s_macro = _periodic_fbm(W, W, 6, 5, seed=414)
    s_mid = _periodic_fbm(W, W, 18, 4, seed=416)
    karst_w = _worley_2d(W, W, 24, seed=417, periodic=True)
    yy = np.linspace(0.0, 2.0 * math.pi * 8.0, W, endpoint=False)[:, None]
    strata = 0.5 + 0.5 * np.sin(yy + s_macro * 7.5 + s_mid * 2.2)
    cracks = np.abs(_periodic_fbm(W, W, 16, 4, seed=415) - 0.5) * 2.0
    crevice = np.clip(1.0 - cracks * 4.8, 0.0, 1.0)
    r_tone = 0.45 + 0.21 * strata + 0.13 * s_macro + 0.07 * s_mid - 0.21 * crevice + rng.normal(0.0, 0.018, (W, W))
    rock = np.stack([r_tone * 1.04, r_tone * 1.00, r_tone * 0.93], axis=-1) * 255.0
    Image.fromarray(rock.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "terrain_rock_detail.png")

    rock_height = 0.38 * strata + 0.30 * s_macro + 0.18 * s_mid + 0.16 * karst_w - 0.32 * crevice
    Image.fromarray(_height_to_normal_rgb(rock_height, strength=4.8, periodic=True), mode="RGB").save(
        TEX_DIR / "terrain_rock_normal.png"
    )

    # 3. Urban Detail: natural Mediterranean stone paving & sandy coastal gravel aggregate (seamless)
    u_macro = _periodic_fbm(W, W, 8, 4, seed=514)
    u_fine = _periodic_fbm(W, W, 48, 3, seed=515)
    gravel = _worley_2d(W, W, 64, seed=516, periodic=True)
    # Soft natural flagstone joints (16x16 staggered blocks, subtle mortar shading without harsh lines)
    yy_u, xx_u = np.mgrid[0:W, 0:W].astype(np.float32)
    row_id = np.floor((yy_u / W) * 16.0)
    u_x_shift = ((xx_u / W) * 16.0 + (row_id % 2.0) * 0.5) % 1.0
    u_y_frac = ((yy_u / W) * 16.0) % 1.0
    edge_d = np.minimum(np.minimum(u_x_shift, 1.0 - u_x_shift), np.minimum(u_y_frac, 1.0 - u_y_frac))
    mortar = 1.0 - _np_smoothstep(0.055, 0.0, edge_d) * 0.14
    stone_tone = (0.48 + 0.10 * u_macro + 0.06 * u_fine + 0.04 * gravel) * mortar
    urb = np.zeros((W, W, 3), dtype=np.float32)
    urb[:, :, 0] = (stone_tone * 1.04 + rng.normal(0.0, 0.014, (W, W))) * 255.0
    urb[:, :, 1] = (stone_tone * 1.00 + rng.normal(0.0, 0.014, (W, W))) * 255.0
    urb[:, :, 2] = (stone_tone * 0.92 + rng.normal(0.0, 0.014, (W, W))) * 255.0
    Image.fromarray(urb.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "terrain_urban_detail.png")
    print("Generated 3 seamless 1K terrain detail maps + terrain_rock_normal.png & terrain_scrub_normal.png.")


def build_cloud_puff_atlas():
    """
    1024x1024 RGBA 2x2 grid of 4 distinct 512x512 Perlin-Worley eroded cauliflower cumulus puffs.
      - R: dense soft cumulus billow profile (higher center/top, sheared fluff near base)
      - G: baked illumination X normal (nx * 0.5 + 0.5) * 255
      - B: baked dome vertical lighting gradient (darker cool underside -> bright cauliflower crown)
      - A: high-frequency wispy silver-lining erosion mask (clean 0.0 before pixel radius 0.92)
    """
    SZ = 512
    atlas = np.zeros((SZ * 2, SZ * 2, 4), dtype=np.uint8)
    jj, ii = np.meshgrid(np.arange(SZ, dtype=np.float32), np.arange(SZ, dtype=np.float32))
    x_ndc = (jj / float(SZ - 1)) * 2.0 - 1.0
    y_up = 1.0 - (ii / float(SZ - 1)) * 2.0
    r_circ = np.hypot(x_ndc, y_up)

    # 4 distinct cumulus silhouettes: (grid_r, grid_c, seed, off_x, off_y, scale_x, scale_y, shear_y)
    puff_specs = [
        (0, 0, 1201,  0.00,  0.06, 0.96, 1.00, -0.46),  # Classic broad convective cumulus dome
        (0, 1, 1202,  0.05,  0.09, 0.88, 1.06, -0.42),  # Towering cumulus congestus turret
        (1, 0, 1203, -0.04,  0.02, 1.06, 0.88, -0.48),  # Wide sheared stratocumulus shelf
        (1, 1, 1204,  0.02,  0.05, 0.94, 0.94, -0.40),  # Wind-sculpted asymmetric cumulus tuft
    ]

    for gr, gc, seed, ox, oy, sx, sy, shear_lvl in puff_specs:
        fbm_warp_x = _periodic_fbm(SZ, SZ, 4, 4, seed=seed)
        fbm_warp_y = _periodic_fbm(SZ, SZ, 4, 4, seed=seed + 11)
        fbm_base = _periodic_fbm(SZ, SZ, 6, 4, seed=seed + 23)
        fbm_wispy = _periodic_fbm(SZ, SZ, 16, 4, seed=seed + 37)

        w_lo = _worley_2d(SZ, SZ, 4, seed=seed + 51, periodic=False)
        w_mid = _worley_2d(SZ, SZ, 8, seed=seed + 61, periodic=False)
        w_hi = _worley_2d(SZ, SZ, 16, seed=seed + 71, periodic=False)
        billow_worley = 0.56 * w_lo + 0.30 * w_mid + 0.14 * w_hi

        px = (x_ndc - ox) / sx + (fbm_warp_x - 0.5) * 0.22
        py = (y_up - oy) / sy + (fbm_warp_y - 0.5) * 0.22
        r_ellip = np.hypot(px, py)

        # Cauliflower dome profile + sheared flat condensation base
        dome = np.clip(1.0 - (r_ellip / 0.86) ** 2, 0.0, 1.0)
        base_shear = _np_smoothstep(shear_lvl - 0.26, shear_lvl + 0.22, y_up + (fbm_base - 0.5) * 0.24)
        top_bias = 0.80 + 0.32 * np.clip(y_up * 0.5 + 0.5, 0.0, 1.0)
        perlin_worley = np.clip(dome * 0.68 + billow_worley * 0.58 + (fbm_base - 0.5) * 0.22 - 0.12, 0.0, 1.0)

        # Radial edge kill reaching exactly 0.0 before pixel radius 0.92 (at r = 0.90)
        radial_kill = _np_smoothstep(0.90, 0.56, r_circ)
        r_density = np.where(
            r_circ >= 0.90,
            0.0,
            np.clip(perlin_worley * base_shear * radial_kill * top_bias, 0.0, 1.0),
        )

        # Continuous dome + cauliflower billow surface height for baked illumination normals (never black near edge!)
        surf_h = dome * 0.62 + billow_worley * 0.48 + fbm_wispy * 0.10
        dh_dx = (np.roll(surf_h, -1, axis=1) - np.roll(surf_h, 1, axis=1)) * 12.0
        dh_dy = (np.roll(surf_h, -1, axis=0) - np.roll(surf_h, 1, axis=0)) * 12.0
        nx = np.clip(x_ndc * 0.72 - dh_dx, -2.5, 2.5)
        ny = np.clip(y_up * 0.80 + 0.22 + dh_dy, -2.5, 2.5)
        nz = np.sqrt(np.clip(1.0 - np.minimum(0.92, r_circ * r_circ), 0.08, 1.0))
        inv_n = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-6)
        nx *= inv_n
        ny *= inv_n

        g_norm_x = np.clip(nx * 0.5 + 0.5, 0.0, 1.0)
        b_vert_lit = np.clip(
            (ny * 0.5 + 0.5) * 0.48
            + (y_up * 0.5 + 0.5) * 0.34
            + billow_worley * 0.24
            - (1.0 - base_shear) * 0.18,
            0.06, 1.0,
        )

        # High-frequency wispy silver-lining alpha erosion mask (strict 0.0 before r=0.92)
        erode_hi = 0.52 * w_hi + 0.48 * fbm_wispy
        alpha_raw = _np_smoothstep(0.08, 0.66, r_density * (0.68 + 0.68 * erode_hi)) * _np_smoothstep(0.90, 0.70, r_circ)
        alpha = np.where(r_circ >= 0.90, 0.0, np.clip(alpha_raw, 0.0, 1.0))

        tile = np.stack([r_density, g_norm_x, b_vert_lit, alpha], axis=-1) * 255.0
        y0, y1 = gr * SZ, (gr + 1) * SZ
        x0, x1 = gc * SZ, (gc + 1) * SZ
        atlas[y0:y1, x0:x1, :] = np.clip(tile, 0.0, 255.0).astype(np.uint8)

    Image.fromarray(atlas, mode="RGBA").save(TEX_DIR / "cloud_puff_atlas.png")
    print("Generated 1024x1024 RGBA cloud_puff_atlas.png (2x2 Perlin-Worley cumulus grid).")


def build_cloud_layer_noise():
    """
    1024x1024 RGBA seamless periodic cloud layer noise:
      - R: Perlin-Worley seamless FBM coverage density
      - G: directional shifted density sample for single-fetch self-shadow
      - B: finer high-frequency wispy FBM octave
      - A: 255
    """
    W = 1024
    fbm_base = _periodic_fbm(W, W, 6, 5, seed=620)
    w_lo = _worley_2d(W, W, 6, seed=621, periodic=True)
    w_hi = _worley_2d(W, W, 14, seed=623, periodic=True)
    worley_mix = 0.65 * w_lo + 0.35 * w_hi
    # Perlin-Worley seamless cloud coverage density
    cov = np.clip(fbm_base * 0.62 + worley_mix * 0.44 - 0.08, 0.0, 1.0)
    cov_shift = np.roll(cov, shift=(-22, -16), axis=(0, 1))
    wispy_hi = _periodic_fbm(W, W, 24, 4, seed=622)
    alpha = np.ones((W, W), dtype=np.float32)

    rgba = np.stack([cov, cov_shift, wispy_hi, alpha], axis=-1) * 255.0
    Image.fromarray(np.clip(rgba, 0.0, 255.0).astype(np.uint8), mode="RGBA").save(TEX_DIR / "cloud_layer_noise.png")
    print("Generated 1024x1024 RGBA seamless cloud_layer_noise.png.")


def build_noise_1k():
    """
    1024x1024 RGBA seamless periodic noise_1k.png:
      - R: 4-octave smooth FBM
      - G: higher-frequency 3-octave FBM
      - B: stratified rock FBM
      - A: fine noise grain
    """
    W = 1024
    r_fbm = _periodic_fbm(W, W, 6, 4, seed=801)
    g_fbm = _periodic_fbm(W, W, 24, 3, seed=802)
    strata_warp = _periodic_fbm(W, W, 8, 4, seed=803)
    yy = np.linspace(0.0, 2.0 * math.pi * 12.0, W, endpoint=False)[:, None]
    b_strata = np.clip(0.5 + 0.5 * np.sin(yy + strata_warp * 8.0) * 0.72 + (strata_warp - 0.5) * 0.45, 0.0, 1.0)
    a_grain = np.clip(_periodic_fbm(W, W, 96, 3, seed=804) * 0.70 + _periodic_fbm(W, W, 192, 1, seed=805) * 0.30, 0.0, 1.0)

    rgba = np.stack([r_fbm, g_fbm, b_strata, a_grain], axis=-1) * 255.0
    Image.fromarray(np.clip(rgba, 0.0, 255.0).astype(np.uint8), mode="RGBA").save(TEX_DIR / "noise_1k.png")
    print("Generated 1024x1024 RGBA seamless noise_1k.png.")


def build_building_facade_atlas():
    """
    2048x2048 Mediterranean Building Facade Atlas:
      - Top-Left  (u=0.0..0.5, v=0.5..1.0): Villa/Apartment warm cream & travertine stucco courses, dark-tinted mullions/curtains
      - Top-Right (u=0.5..1.0, v=0.5..1.0): Resort Hotel travertine slabs, dark architectural glass & curtain drapes
      - Bot-Left  (u=0.0..0.5, v=0.0..0.5): Storefronts, muted awnings & ashlar limestone plinth base
      - Bot-Right Upper (u=0.5..1.0, v=0.25..0.5): 3 distinct weathered Mediterranean terracotta & stone-terrace roof tile zones
      - Bot-Right Lower (u=0.5..1.0, v=0.0..0.25): Mosque limestone ashlar & weathered lead dome tiles
    """
    W = 2048
    rng = np.random.default_rng(777)
    stucco = rng.normal(0.0, 4.0, (W, W, 1)).repeat(3, axis=2).astype(np.float32)
    base = np.full((W, W, 3), 220.0, dtype=np.float32) + stucco
    img = Image.fromarray(base.clip(0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(img)

    # 1. Top-Left (px=0..1024, py=0..1024): Warm Cream & Travertine Stucco Courses + Dark-Tinted Window Mullions/Curtains
    d.rectangle([0, 0, 1024, 1024], fill=(224, 214, 198))
    for sy in range(0, 1024, 62):
        d.line([(0, sy), (1024, sy)], fill=(208, 198, 182), width=2)
    for fl in range(4):
        y_top = 48 + fl * 248
        d.rectangle([0, y_top + 204, 1024, y_top + 220], fill=(198, 188, 172))
        d.rectangle([0, y_top + 220, 1024, y_top + 226], fill=(168, 158, 144))
        for bay in range(5):
            x0 = 36 + bay * 196
            is_lit = ((fl * 5 + bay * 3) % 9) == 2
            glass_col = (138, 114, 78) if is_lit else (24, 34, 44)
            curtain_col = (116, 108, 96) if ((fl + bay) % 2 == 0) else (62, 68, 74)
            # Recessed travertine sill & shadow reveal
            d.rectangle([x0 - 16, y_top, x0 + 144, y_top + 142], fill=(142, 132, 118))
            d.rectangle([x0, y_top + 8, x0 + 128, y_top + 134], fill=(214, 206, 192), outline=(88, 82, 74), width=3)
            # Dark bronze-anodized mullions & interior curtain fold
            d.rectangle([x0 + 8, y_top + 16, x0 + 60, y_top + 126], fill=glass_col, outline=(46, 50, 56), width=3)
            d.rectangle([x0 + 68, y_top + 16, x0 + 120, y_top + 126], fill=glass_col, outline=(46, 50, 56), width=3)
            if not is_lit:
                d.rectangle([x0 + 11, y_top + 19, x0 + 30, y_top + 123], fill=curtain_col)
                d.rectangle([x0 + 98, y_top + 19, x0 + 117, y_top + 123], fill=curtain_col)
            d.line([(x0 + 8, y_top + 68), (x0 + 120, y_top + 68)], fill=(46, 50, 56), width=3)
            if fl > 0 and (bay % 2 == 0):
                d.rectangle([x0 - 14, y_top + 128, x0 + 142, y_top + 196], fill=(196, 188, 174), outline=(132, 124, 114), width=3)
                for rx in range(x0 - 6, x0 + 138, 14):
                    d.line([(rx, y_top + 134), (rx, y_top + 192)], fill=(46, 50, 56), width=3)

    # 2. Top-Right (px=1024..2048, py=0..1024): Resort Hotel Travertine Slabs, Dark-Tinted Curtain Glass & Drapes
    d.rectangle([1024, 0, 2048, 1024], fill=(216, 207, 192))
    for sy in range(0, 1024, 51):
        d.line([(1024, sy), (2048, sy)], fill=(194, 185, 170), width=2)
    for fl in range(5):
        y0 = 16 + fl * 202
        d.rectangle([1024, y0 + 146, 2048, y0 + 194], fill=(220, 212, 198))
        d.rectangle([1024, y0 + 120, 2048, y0 + 146], fill=(92, 98, 104))
        for bay in range(6):
            bx = 1044 + bay * 164
            is_lit = ((fl * 7 + bay * 5) % 8) == 3
            win_c = (146, 120, 82) if is_lit else (24, 36, 46)
            drape_c = (128, 120, 106) if (bay % 2 == 0) else (78, 82, 86)
            d.rectangle([bx, y0 + 10, bx + 142, y0 + 118], fill=win_c, outline=(52, 56, 62), width=4)
            if not is_lit:
                d.rectangle([bx + 5, y0 + 14, bx + 36, y0 + 114], fill=drape_c)
                d.rectangle([bx + 106, y0 + 14, bx + 137, y0 + 114], fill=drape_c)
            d.line([(bx + 71, y0 + 10), (bx + 71, y0 + 118)], fill=(52, 56, 62), width=4)
            d.line([(bx, y0 + 56), (bx + 142, y0 + 56)], fill=(52, 56, 62), width=3)
        for px in [1024, 1528, 2024]:
            d.rectangle([px, y0, px + 24, y0 + 202], fill=(202, 192, 176))

    # 3. Bottom-Left (px=0..1024, py=1024..2048): Storefronts (top) & Travertine Plinth (bottom)
    d.rectangle([0, 1024, 1024, 1600], fill=(214, 204, 188))
    for shop in range(4):
        sx = 28 + shop * 246
        d.rectangle([sx, 1140, sx + 218, 1520], fill=(136, 114, 82) if shop % 2 == 0 else (28, 38, 48),
                    outline=(54, 50, 46), width=8)
        d.line([(sx + 109, 1140), (sx + 109, 1520)], fill=(54, 50, 46), width=5)
        for st_i in range(8):
            col_a = (132, 74, 58) if (st_i % 2 == 0) else (218, 210, 196)
            ax0 = sx - 8 + st_i * 29
            d.rectangle([ax0, 1068, ax0 + 29, 1142], fill=col_a)
        d.rectangle([sx - 8, 1142, sx + 224, 1152], fill=(78, 46, 38))

    # Travertine / Limestone Foundation Skirt Zone (py=1600..2048) with mortar joint variation
    d.rectangle([0, 1600, 1024, 2048], fill=(166, 156, 140))
    for row_i, ry in enumerate(range(1600, 2048, 56)):
        off = 64 if (row_i % 2 == 1) else 0
        for rx in range(0, 1024, 128):
            bx0 = (rx + off) % 1024
            tone = int(rng.integers(-11, 12))
            bcol = (166 + tone, 156 + tone, 140 + tone)
            d.rectangle([bx0 + 2, ry + 2, min(1024, bx0 + 125), min(2048, ry + 53)], fill=bcol)
        d.line([(0, ry), (1024, ry)], fill=(116, 108, 96), width=4)
        for rx in range(off, 1024, 128):
            d.line([(rx, ry), (rx, ry + 56)], fill=(120, 112, 100), width=3)

    # 4. Bottom-Right Upper (px=1024..2048, py=1024..1536): 3 Distinct Weathered Mediterranean Roof Tile Zones
    # Zone A (px=1024..1365, u=0.50..0.666): Sun-bleached barrel clay terracotta tiles
    d.rectangle([1024, 1024, 1365, 1536], fill=(144, 84, 60))
    for ry in range(1024, 1536, 32):
        d.line([(1024, ry), (1365, ry)], fill=(96, 52, 36), width=4)
        for tx in range(1024, 1365, 28):
            sh = int(rng.integers(-14, 15))
            d.rectangle([tx + 2, ry + 3, min(1364, tx + 24), ry + 28],
                        fill=(max(80, min(182, 146 + sh)), max(48, min(115, 86 + sh // 2)), max(34, min(88, 60 + sh // 3))))
            d.line([(tx, ry), (tx, ry + 32)], fill=(88, 46, 32), width=3)

    # Zone B (px=1365..1706, u=0.666..0.833): Aged russet-umber weathered terracotta tiles
    d.rectangle([1365, 1024, 1706, 1536], fill=(114, 62, 46))
    for ry in range(1024, 1536, 32):
        d.line([(1365, ry), (1706, ry)], fill=(72, 38, 28), width=4)
        for tx in range(1365, 1706, 28):
            sh = int(rng.integers(-14, 14))
            d.rectangle([tx + 2, ry + 3, min(1705, tx + 24), ry + 28],
                        fill=(max(62, min(150, 114 + sh)), max(34, min(92, 62 + sh // 2)), max(24, min(72, 46 + sh // 3))))
            d.line([(tx, ry), (tx, ry + 32)], fill=(68, 36, 26), width=3)

    # Zone C (px=1706..2048, u=0.833..1.00): Mediterranean limestone stone-terrace roof tiles
    d.rectangle([1706, 1024, 2048, 1536], fill=(176, 168, 152))
    for row_i, ry in enumerate(range(1024, 1536, 48)):
        off = 32 if (row_i % 2 == 1) else 0
        for tx in range(1706, 2048, 64):
            sh = int(rng.integers(-12, 13))
            d.rectangle([tx + 2, ry + 2, min(2047, tx + 61), min(1535, ry + 45)],
                        fill=(176 + sh, 168 + sh, 152 + sh))
        d.line([(1706, ry), (2048, ry)], fill=(134, 126, 112), width=3)
        for tx in range(1706 + off, 2048, 64):
            d.line([(tx, ry), (tx, ry + 48)], fill=(134, 126, 112), width=3)

    # 5. Bottom-Right Lower (px=1024..2048, py=1536..2048): Mosque Limestone Ashlar + Dome Lead
    d.rectangle([1024, 1536, 1536, 2048], fill=(220, 210, 190))
    for ry in range(1536, 2048, 64):
        d.line([(1024, ry), (1536, ry)], fill=(182, 172, 152), width=3)
        for rx in range(1024 + (32 if ((ry // 64) % 2) else 0), 1536, 96):
            d.line([(rx, ry), (rx, ry + 64)], fill=(184, 174, 154), width=2)
    for ax in [1140, 1340]:
        d.pieslice([ax, 1620, ax + 96, 1716], 180, 360, fill=(32, 46, 62))
        d.rectangle([ax, 1668, ax + 96, 1840], fill=(32, 46, 62), outline=(176, 166, 146), width=4)
    # Right half: weathered lead/zinc mosque dome panels
    d.rectangle([1536, 1536, 2048, 2048], fill=(104, 112, 120))
    for rx in range(1536, 2048, 48):
        d.line([(rx, 1536), (rx, 2048)], fill=(72, 80, 88), width=4)
        d.line([(rx + 3, 1536), (rx + 3, 2048)], fill=(132, 140, 148), width=2)

    # Multiply subtle organic plaster, mortar & weathering variation across entire building atlas
    tex_noise = (_periodic_fbm(W, W, 24, 4, seed=778) - 0.5) * 24.0 + rng.normal(0.0, 3.5, (W, W))
    atlas_arr = np.asarray(img, dtype=np.float32) + tex_noise[:, :, None]
    Image.fromarray(atlas_arr.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "building_facade_atlas.png")
    print("Generated 2K Mediterranean building_facade_atlas.png (cream/travertine stucco, dark mullions & 3 roof zones).")


def build_tcg_anadolu_deck():
    """4K-long (2048x4096) TCG Anadolu flight deck texture with non-skid asphalt, skid marks & arresting plates."""
    W, H = 2048, 4096
    rng = np.random.default_rng(7)
    grit = rng.normal(0.0, 5.2, (H, W)).astype(np.float32)
    wear_fbm = _periodic_fbm(H, W, 16, 4, seed=77) - 0.5
    deck = np.zeros((H, W, 3), dtype=np.float32)
    deck[:, :, 0] = 48.0 + grit + wear_fbm * 14.0
    deck[:, :, 1] = 51.0 + grit + wear_fbm * 14.0
    deck[:, :, 2] = 55.0 + grit + wear_fbm * 15.0

    # Heavy rubber tire touchdown skid marks along port recovery corridor (x_m = -2.5 -> u = 0.422)
    xx = np.arange(W, dtype=np.float32)[None, :]
    yy = np.arange(H, dtype=np.float32)[:, None]
    cx = int(W * 0.422)
    lane_dist = np.abs(xx - cx)
    # Main touchdown skid + wheel track streaks
    td_zone = np.exp(-((yy - 3080.0) ** 2) / (2.0 * 440.0 ** 2)) + 0.55 * np.exp(-((yy - 2100.0) ** 2) / (2.0 * 780.0 ** 2))
    tire_tracks = (
        np.exp(-(lane_dist ** 2) / (2.0 * 65.0 ** 2)) * 0.65
        + np.exp(-((np.abs(lane_dist - 88.0)) ** 2) / (2.0 * 24.0 ** 2)) * 0.90
    )
    skid = tire_tracks * td_zone * ((yy > 700) & (yy < 3880))
    deck -= skid[:, :, None] * 24.0

    img = Image.fromarray(deck.clip(0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(img)

    # Tie-down padeye grids across deck
    for py in range(420, H - 180, 128):
        for px in range(140, W - 140, 128):
            d.ellipse([px - 4, py - 4, px + 4, py + 4], fill=(34, 36, 40))

    # Outer safety perimeter lines (red & white edge markers)
    d.rectangle([52, 48, W - 52, H - 48], outline=(220, 224, 228), width=12)
    d.rectangle([76, 72, W - 76, H - 72], outline=(196, 42, 36), width=8)

    # Starboard foul line (separating recovery corridor from starboard parked UCAVs at x = +4.8m -> px ~ 1330)
    foul_x = int(W * 0.65)
    d.line([(foul_x, 380), (foul_x, H - 140)], fill=(224, 184, 42), width=10)
    for fy in range(420, H - 180, 96):
        d.rectangle([foul_x + 12, fy, foul_x + 26, fy + 48], fill=(228, 232, 236))

    # Deck Elevator outlines on starboard/aft with yellow-black hazard edge
    for ey0, ey1 in [(1350, 1780), (3180, 3620)]:
        d.rectangle([foul_x + 70, ey0, W - 110, ey1], outline=(218, 176, 42), width=8)

    # Ski-jump & Runway White/Yellow Tramlines + Dashed Centerline (skipping L-400 text & spot circles!)
    d.line([(cx - 245, 110), (cx - 245, H - 120)], fill=(228, 184, 42), width=11)
    d.line([(cx + 245, 110), (cx + 245, H - 120)], fill=(228, 184, 42), width=11)
    d.line([(cx - 268, 110), (cx - 268, 920)], fill=(238, 240, 244), width=8)
    d.line([(cx + 268, 110), (cx + 268, 920)], fill=(238, 240, 244), width=8)
    spot_ys = list(range(820, 3520, 520))
    for y in range(510, H - 160, 150):
        # Leave clean gap around landing spot circles
        if any(abs((y + 42) - sy) < 130 for sy in spot_ys):
            continue
        d.rectangle([cx - 18, y, cx + 18, y + 84], fill=(236, 238, 242))

    # 4 Arresting Wire Metal Deck Plates aligned 1:1 with y_m = -75, -60, -45, -30
    for wire_y_m in [-75.0, -60.0, -45.0, -30.0]:
        py = int(round(((114.0 - wire_y_m) / 229.0) * (H - 1)))
        d.rectangle([160, py - 20, foul_x - 30, py + 20], fill=(82, 88, 96), outline=(34, 36, 42), width=4)
        for bx in range(200, foul_x - 60, 72):
            d.rectangle([bx, py - 10, bx + 26, py + 10], fill=(116, 122, 130))

    # Threshold landing target box near stern
    d.rectangle([cx - 200, H - 480, cx + 200, H - 180], outline=(240, 242, 244), width=12)
    f_spot = _get_font(74)
    for idx, sy in enumerate(spot_ys, start=1):
        d.ellipse([cx - 115, sy - 115, cx + 115, sy + 115], outline=(228, 230, 234), width=10)
        d.text((cx - 22, sy - 42), str(idx), fill=(232, 234, 238), font=f_spot)

    # Bow "L-400" deck marking near ski-jump top
    d.text((cx - 195, 220), "L-400", fill=(242, 244, 246), font=_get_font(148))
    d.text((cx - 218, 392), "TCG ANADOLU", fill=(228, 188, 48), font=_get_font(62))

    img.save(TEX_DIR / "tcg_anadolu_deck.png")
    rough = np.full((H, W), 214.0, dtype=np.float32) - skid * 45.0
    Image.fromarray(rough.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "tcg_anadolu_deck_rough.png")
    print("Generated 4K-long (2048x4096) TCG Anadolu deck textures.")


def build_airbase_runway():
    """4K-long (2048x4096) Coastal Airbase Runway with crisp tarmac aggregate + seamless middle tiling zone."""
    W, H = 2048, 4096
    rng = np.random.default_rng(19)
    grit_hi = rng.normal(0.0, 6.2, (H, W)).astype(np.float32)
    grit_mid = _periodic_fbm(H, W, 64, 3, seed=192) - 0.5
    tar_fbm = _periodic_fbm(H, W, 16, 4, seed=191) - 0.5
    asp = np.zeros((H, W, 3), dtype=np.float32)
    asp[:, :, 0] = 56.0 + grit_hi + grit_mid * 18.0 + tar_fbm * 12.0
    asp[:, :, 1] = 58.0 + grit_hi + grit_mid * 18.0 + tar_fbm * 12.0
    asp[:, :, 2] = 61.0 + grit_hi + grit_mid * 18.0 + tar_fbm * 12.0

    # Concrete threshold aprons at both runway ends
    asp[:340, :, :] += 32.0
    asp[H - 340:, :, :] += 32.0

    xx = np.arange(W, dtype=np.float32)[None, :]
    yy = np.arange(H, dtype=np.float32)[:, None]
    td_zone = np.exp(-((yy - 780.0) ** 2) / (2.0 * 320.0 ** 2)) + np.exp(-((yy - (H - 780.0)) ** 2) / (2.0 * 320.0 ** 2))
    tracks = np.exp(-((xx - W * 0.5) ** 2) / (2.0 * 140.0 ** 2)) + 0.8 * np.exp(-((np.abs(xx - W * 0.5) - 110.0) ** 2) / (2.0 * 42.0 ** 2))
    mid_wear = np.exp(-((xx - W * 0.5) ** 2) / (2.0 * 90.0 ** 2)) * 0.25
    skid = np.maximum(tracks * td_zone, mid_wear)
    asp -= skid[:, :, None] * 22.0

    img = Image.fromarray(asp.clip(0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(img)

    # Edge stripes & paved shoulder ticks (period 128px -> seamless across middle v=0.25..0.75!)
    d.rectangle([82, 0, 114, H], fill=(236, 238, 240))
    d.rectangle([W - 114, 0, W - 82, H], fill=(236, 238, 240))
    for y_sh in range(0, H, 128):
        d.line([(0, y_sh), (82, y_sh + 32)], fill=(210, 174, 48), width=7)
        d.line([(W - 82, y_sh + 32), (W, y_sh)], fill=(210, 174, 48), width=7)

    # Piano key thresholds at both ends (18 & 36)
    for kx in range(175, W - 210, 142):
        if abs(kx + 42 - W // 2) < 95:
            continue
        d.rectangle([kx, 72, kx + 76, 310], fill=(240, 242, 244))
        d.rectangle([kx, H - 310, kx + 76, H - 72], fill=(240, 242, 244))

    # Runway numbers 18 / 36
    f_rw = _get_font(230)
    d.text((W // 2 - 138, 355), "18", fill=(240, 242, 244), font=f_rw)
    d.text((W // 2 - 138, H - 620), "36", fill=(240, 242, 244), font=f_rw)

    # Touchdown aiming point blocks & distance bars (kept strictly in y < 1024 and y > 3072 so [1024..3072] tiles cleanly!)
    for bar_y in [640, 860, H - 985, H - 765]:
        d.rectangle([W // 2 - 420, bar_y, W // 2 - 270, bar_y + 125], fill=(236, 238, 240))
        d.rectangle([W // 2 + 270, bar_y, W // 2 + 420, bar_y + 125], fill=(236, 238, 240))

    # Centerline dashes with exact 256px period (1024px middle slice = exact 4 dashes, seamless 4x repeat!)
    for y in range(640, H - 640, 256):
        d.rectangle([W // 2 - 24, y, W // 2 + 24, y + 128], fill=(240, 242, 244))

    img.save(TEX_DIR / "airbase_runway.png")
    rough = np.full((H, W), 218.0, dtype=np.float32) - skid * 45.0
    Image.fromarray(rough.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "airbase_runway_rough.png")
    print("Generated 4K-long (2048x4096) airbase runway textures.")


if __name__ == "__main__":
    build_kaan_textures()
    build_cockpit_interior_textures()
    build_terrain_detail_maps()
    build_cloud_puff_atlas()
    build_cloud_layer_noise()
    build_noise_1k()
    build_building_facade_atlas()
    build_tcg_anadolu_deck()
    build_airbase_runway()
