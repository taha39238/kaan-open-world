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

    # Have-Glass V low-observability TurAF air-superiority matte-satin grey (no copper specular blow-out)
    base = np.zeros((W, W, 3), dtype=np.float32)
    base[:, :, 0] = 114.0 + fine_grain + panel_fbm * 6.0
    base[:, :, 1] = 120.0 + fine_grain + panel_fbm * 6.0
    base[:, :, 2] = 128.0 + fine_grain + panel_fbm * 6.5

    img = Image.fromarray(base.clip(0, 255).astype(np.uint8), mode="RGB")
    draw = ImageDraw.Draw(img)
    h_img = Image.new("L", (W, W), 128)
    h_draw = ImageDraw.Draw(h_img)
    rough_img = Image.new("L", (W, W), 156)  # ~0.61 roughness
    r_draw = ImageDraw.Draw(rough_img)
    metal_img = Image.new("L", (W, W), 28)   # ~0.11 metallic (<= 0.14 stealth RAM)
    m_draw = ImageDraw.Draw(metal_img)

    dark_splinter = (76, 82, 91)
    mid_splinter = (96, 102, 111)
    light_splinter = (130, 136, 144)
    ram_tape = (62, 67, 74)
    seam_col = (46, 51, 58)

    # 1. Low-Observability Turkish Air Force 3-Tone Geometric Splinter Scheme
    _draw_sym_polygon(draw, [(0.0, 7.2), (0.95, 5.1), (2.25, 2.2), (0.90, 0.2), (0.0, 1.8)], dark_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(0.0, 7.2), (0.95, 5.1), (2.25, 2.2), (0.90, 0.2), (0.0, 1.8)], 164, W, width=0)

    _draw_sym_polygon(draw, [(2.05, 2.0), (5.05, -0.55), (4.20, -2.95), (1.45, -2.05)], dark_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(2.05, 2.0), (5.05, -0.55), (4.20, -2.95), (1.45, -2.05)], 164, W, width=0)

    _draw_sym_polygon(draw, [(0.0, -2.1), (1.55, -3.5), (1.78, -6.7), (0.45, -8.2), (0.0, -7.4)], dark_splinter, W, width=0)
    _draw_sym_polygon(draw, [(4.70, -2.1), (6.70, -3.5), (6.70, -4.6), (3.65, -3.95)], mid_splinter, W, width=0)
    _draw_sym_polygon(draw, [(1.65, -7.0), (4.35, -8.6), (4.35, -9.85), (1.45, -9.45)], dark_splinter, W, width=0)
    _draw_sym_polygon(draw, [(1.45, 3.25), (3.60, 1.05), (2.60, -0.40), (1.10, 1.25)], light_splinter, W, width=0)
    _draw_sym_polygon(r_draw, [(1.45, 3.25), (3.60, 1.05), (2.60, -0.40), (1.10, 1.25)], 146, W, width=0)

    # 2. Dark RAM Leading-Edge & Trailing-Edge Radar-Absorbent Sealant Strips
    _draw_sym_polygon(draw, [(1.40, 3.30), (6.75, -2.00), (6.75, -2.38), (1.40, 2.84)], ram_tape, W, width=0)
    _draw_sym_polygon(r_draw, [(1.40, 3.30), (6.75, -2.00), (6.75, -2.38), (1.40, 2.84)], 172, W, width=0)
    _draw_sym_polygon(m_draw, [(1.40, 3.30), (6.75, -2.00), (6.75, -2.38), (1.40, 2.84)], 18, W, width=0)

    _draw_sym_polygon(draw, [(1.45, -7.15), (4.38, -8.75), (4.38, -9.02), (1.45, -7.48)], ram_tape, W, width=0)
    _draw_sym_polygon(r_draw, [(1.45, -7.15), (4.38, -8.75), (4.38, -9.02), (1.45, -7.48)], 172, W, width=0)
    _draw_sym_polygon(m_draw, [(1.45, -7.15), (4.38, -8.75), (4.38, -9.02), (1.45, -7.48)], 18, W, width=0)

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

    # 6. Rear Nacelle Heat & Airflow Service Streaks
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
    x_m_grid = (xx / (W - 1) - 0.5) * 14.0
    y_m_grid = (1.0 - yy / (W - 1)) * 21.0 - 10.5
    nac_wear = (
        np.exp(-((np.abs(x_m_grid) - 0.76) ** 2) / (2.0 * 0.44 ** 2))
        * np.clip((-6.3 - y_m_grid) / 2.6, 0.0, 1.0)
        * np.clip((y_m_grid + 9.4) / 1.0, 0.0, 1.0)
    )
    albedo_arr = np.asarray(img, dtype=np.float32) - nac_wear[:, :, None] * 18.0
    Image.fromarray(albedo_arr.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "kaan_albedo.png")

    rough_arr = np.asarray(rough_img, dtype=np.float32)
    rough_arr = np.where(nac_wear > 0.2, np.minimum(172.0, rough_arr + nac_wear * 42.0), rough_arr)
    Image.fromarray(rough_arr.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "kaan_roughness.png")
    metal_img.save(TEX_DIR / "kaan_metallic.png")

    # Crisp 4K Normal Map from panel height field
    h_arr = np.asarray(h_img, dtype=np.float32) / 255.0
    gy_h, gx_h = np.gradient(h_arr)
    nx = np.clip((-gx_h * 4.8) * 0.5 + 0.5, 0.0, 1.0) * 255.0
    ny = np.clip((-gy_h * 4.8) * 0.5 + 0.5, 0.0, 1.0) * 255.0
    nz = np.full((W, W), 252.0, dtype=np.float32)
    Image.fromarray(np.stack([nx, ny, nz], axis=-1).astype(np.uint8), mode="RGB").save(TEX_DIR / "kaan_normal.png")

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

    # Dedicated Tail Fin Texture (2048x2048)
    tw = 2048
    t_rng = np.random.default_rng(99)
    t_noise = t_rng.normal(0.0, 1.6, (tw, tw)).astype(np.float32)
    t_base = np.zeros((tw, tw, 3), dtype=np.float32)
    t_base[:, :, 0] = 104.0 + t_noise
    t_base[:, :, 1] = 112.0 + t_noise
    t_base[:, :, 2] = 121.0 + t_noise
    tail_img = Image.fromarray(t_base.clip(0, 255).astype(np.uint8), mode="RGB")
    td = ImageDraw.Draw(tail_img)
    td.rectangle([int(tw * 0.68), 0, tw, tw], fill=(80, 87, 96))
    td.rectangle([0, 0, int(tw * 0.08), tw], fill=(58, 63, 71))
    td.line([(int(tw * 0.68), 0), (int(tw * 0.68), tw)], fill=(40, 44, 50), width=8)
    td.line([(0, int(tw * 0.42)), (tw, int(tw * 0.42))], fill=(46, 51, 58), width=5)
    td.line([(0, int(tw * 0.72)), (tw, int(tw * 0.72))], fill=(46, 51, 58), width=4)
    _draw_turkish_flag(td, int(tw * 0.54), int(tw * 0.25), 250,
                       red_col=(166, 38, 44), white_col=(216, 222, 228))
    td.text((int(tw * 0.35), int(tw * 0.49)), "02", fill=(214, 220, 228), font=_get_font(180))
    td.text((int(tw * 0.33), int(tw * 0.64)), "KAAN", fill=(182, 190, 200), font=_get_font(88))
    tail_img.save(TEX_DIR / "kaan_tail.png")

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
    """Generate 3 seamless 1024x1024 tileable terrain detail maps (scrub, rock, urban)."""
    W = 1024
    rng = np.random.default_rng(314)

    # 1. Scrub Detail: Mediterranean maquis foliage + pine needles + sandy limestone dust
    f1 = _periodic_fbm(W, W, 8, 5, seed=314)
    f2 = _periodic_fbm(W, W, 24, 4, seed=315)
    speck = rng.normal(0.0, 0.04, (W, W)).astype(np.float32)
    dry_mask = np.clip((f1 - 0.45) * 2.2, 0.0, 1.0)
    scrub = np.zeros((W, W, 3), dtype=np.float32)
    scrub[:, :, 0] = (0.16 + 0.14 * dry_mask + 0.08 * f2 + speck) * 255.0
    scrub[:, :, 1] = (0.24 + 0.09 * (1.0 - dry_mask) + 0.10 * f2 + speck) * 255.0
    scrub[:, :, 2] = (0.11 + 0.07 * dry_mask + 0.04 * f2 + speck) * 255.0
    Image.fromarray(scrub.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "terrain_scrub_detail.png")

    # 2. Rock Detail: Taurus karst limestone strata & fractured crags
    s_macro = _periodic_fbm(W, W, 6, 5, seed=414)
    # Horizontal geological strata distorted by periodic fBm
    yy = np.linspace(0.0, 2.0 * math.pi * 10.0, W, endpoint=False)[:, None]
    strata = 0.5 + 0.5 * np.sin(yy + s_macro * 9.0)
    cracks = np.abs(_periodic_fbm(W, W, 16, 4, seed=415) - 0.5) * 2.0
    crevice = np.clip(1.0 - cracks * 4.5, 0.0, 1.0)
    r_tone = 0.44 + 0.24 * strata + 0.12 * s_macro - 0.22 * crevice + rng.normal(0.0, 0.025, (W, W))
    rock = np.stack([r_tone * 1.04, r_tone * 1.00, r_tone * 0.94], axis=-1) * 255.0
    Image.fromarray(rock.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "terrain_rock_detail.png")

    # 3. Urban Detail: coastal Mediterranean paving, blocks & road grid
    u_noise = _periodic_fbm(W, W, 12, 4, seed=514)
    urb = np.zeros((W, W, 3), dtype=np.float32)
    urb[:, :, 0] = (0.48 + 0.12 * u_noise) * 255.0
    urb[:, :, 1] = (0.46 + 0.11 * u_noise) * 255.0
    urb[:, :, 2] = (0.42 + 0.10 * u_noise) * 255.0
    # Tileable 8x8 road / courtyard paver grid
    cell = W // 8
    for g in range(0, W, cell):
        urb[max(0, g - 6):min(W, g + 6), :, :] *= 0.72
        urb[:, max(0, g - 6):min(W, g + 6), :] *= 0.72
        urb[max(0, g - 1):min(W, g + 1), :, :] = 175.0
    Image.fromarray(urb.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "terrain_urban_detail.png")
    print("Generated 3 seamless 1024x1024 terrain detail textures.")


def build_building_facade_atlas():
    """
    2048x2048 Mediterranean Building Facade Atlas:
      - Top-Left  (u=0.0..0.5, v=0.5..1.0): Villa/Apartment warm stucco, shutters, balconies, lit/unlit windows
      - Top-Right (u=0.5..1.0, v=0.5..1.0): Resort Hotel travertine slabs, turquoise curtain glass & balconies
      - Bot-Left  (u=0.0..0.5, v=0.0..0.5): Storefronts, cafe awnings & limestone plinth base
      - Bot-Right (u=0.5..1.0, v=0.25..0.5): Terracotta barrel roof tiles
      - Bot-Right (u=0.5..1.0, v=0.0..0.25): Mosque limestone ashlar & lead dome tiles
    """
    W = 2048
    rng = np.random.default_rng(777)
    stucco = rng.normal(0.0, 4.5, (W, W, 1)).repeat(3, axis=2).astype(np.float32)
    base = np.full((W, W, 3), 226.0, dtype=np.float32) + stucco
    img = Image.fromarray(base.clip(0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(img)

    # 1. Top-Left (px=0..1024, py=0..1024): Whitewashed Villa & Apartment Facades (4 floors x 5 bays)
    d.rectangle([0, 0, 1024, 1024], fill=(230, 222, 208))
    for fl in range(4):
        y_top = 48 + fl * 248
        d.rectangle([0, y_top + 206, 1024, y_top + 220], fill=(204, 194, 178))
        for bay in range(5):
            x0 = 36 + bay * 196
            is_lit = ((fl * 5 + bay * 3) % 7) in (1, 4)
            glass_col = (198, 166, 114) if is_lit else (38, 56, 74)
            d.rectangle([x0 - 16, y_top, x0 + 144, y_top + 142], fill=(162, 148, 130))
            d.rectangle([x0, y_top + 8, x0 + 128, y_top + 134], fill=(238, 235, 228))
            d.rectangle([x0 + 8, y_top + 16, x0 + 60, y_top + 126], fill=glass_col)
            d.rectangle([x0 + 68, y_top + 16, x0 + 120, y_top + 126], fill=glass_col)
            if fl > 0 and (bay % 2 == 0):
                d.rectangle([x0 - 14, y_top + 128, x0 + 142, y_top + 196], fill=(208, 200, 188), outline=(142, 135, 124), width=3)
                for rx in range(x0 - 6, x0 + 138, 14):
                    d.line([(rx, y_top + 134), (rx, y_top + 192)], fill=(54, 58, 64), width=3)

    # 2. Top-Right (px=1024..2048, py=0..1024): Resort Hotel Curtain Wall + Balcony Slabs
    d.rectangle([1024, 0, 2048, 1024], fill=(224, 218, 206))
    for fl in range(5):
        y0 = 16 + fl * 202
        d.rectangle([1024, y0 + 146, 2048, y0 + 194], fill=(232, 228, 218))
        d.rectangle([1024, y0 + 120, 2048, y0 + 146], fill=(86, 130, 148))
        for bay in range(6):
            bx = 1044 + bay * 164
            is_lit = ((fl * 7 + bay * 5) % 6) in (2, 5)
            win_c = (204, 170, 118) if is_lit else (36, 78, 102)
            d.rectangle([bx, y0 + 10, bx + 142, y0 + 118], fill=win_c, outline=(214, 208, 198), width=4)
            d.line([(bx + 71, y0 + 10), (bx + 71, y0 + 118)], fill=(214, 208, 198), width=3)
        for px in [1024, 1528, 2024]:
            d.rectangle([px, y0, px + 24, y0 + 202], fill=(212, 204, 190))

    # 3. Bottom-Left (px=0..1024, py=1024..2048): Storefronts (top) & Limestone Plinth (bottom)
    d.rectangle([0, 1024, 1024, 1600], fill=(220, 210, 192))
    for shop in range(4):
        sx = 28 + shop * 246
        d.rectangle([sx, 1140, sx + 218, 1520], fill=(186, 152, 102) if shop % 2 == 0 else (46, 64, 80),
                    outline=(72, 62, 54), width=8)
        for st_i in range(8):
            col_a = (154, 62, 48) if (st_i % 2 == 0) else (232, 226, 214)
            ax0 = sx - 8 + st_i * 29
            d.rectangle([ax0, 1068, ax0 + 29, 1142], fill=col_a)
        d.rectangle([sx - 8, 1142, sx + 224, 1152], fill=(88, 44, 34))

    # Limestone / Travertine Foundation Skirt Zone (py=1600..2048)
    d.rectangle([0, 1600, 1024, 2048], fill=(164, 154, 138))
    for row_i, ry in enumerate(range(1600, 2048, 56)):
        d.line([(0, ry), (1024, ry)], fill=(120, 112, 100), width=4)
        off = 64 if (row_i % 2 == 1) else 0
        for rx in range(off, 1024, 128):
            d.line([(rx, ry), (rx, ry + 56)], fill=(124, 116, 104), width=3)

    # 4. Bottom-Right Upper (px=1024..2048, py=1024..1536): Natural Weathered Mediterranean Clay Roof Tiles (~0.52, 0.27, 0.19)
    d.rectangle([1024, 1024, 2048, 1536], fill=(132, 69, 48))
    for row_i, ry in enumerate(range(1024, 1536, 32)):
        d.line([(1024, ry), (2048, ry)], fill=(86, 42, 30), width=4)
        for tx in range(1024, 2048, 32):
            shade = int(rng.integers(-14, 14))
            col_t = (max(60, min(175, 132 + shade)), max(35, min(105, 69 + shade // 2)), max(25, min(85, 48 + shade // 3)))
            d.rectangle([tx + 2, ry + 3, tx + 29, ry + 28], fill=col_t)
            d.line([(tx, ry), (tx, ry + 32)], fill=(78, 38, 26), width=3)

    # 5. Bottom-Right Lower (px=1024..2048, py=1536..2048): Mosque Limestone Ashlar + Dome Lead
    # Left half: carved cream Antalya limestone + arched window
    d.rectangle([1024, 1536, 1536, 2048], fill=(224, 214, 194))
    for ry in range(1536, 2048, 64):
        d.line([(1024, ry), (1536, ry)], fill=(188, 178, 158), width=3)
    for ax in [1140, 1340]:
        d.pieslice([ax, 1620, ax + 96, 1716], 180, 360, fill=(42, 62, 82))
        d.rectangle([ax, 1668, ax + 96, 1840], fill=(42, 62, 82), outline=(182, 170, 150), width=4)
    # Right half: weathered lead/zinc mosque dome panels
    d.rectangle([1536, 1536, 2048, 2048], fill=(104, 114, 124))
    for rx in range(1536, 2048, 48):
        d.line([(rx, 1536), (rx, 2048)], fill=(74, 82, 92), width=4)
        d.line([(rx + 3, 1536), (rx + 3, 2048)], fill=(134, 144, 154), width=2)

    # Multiply organic Mediterranean plaster & grime variation back over building atlas
    tex_noise = (_periodic_fbm(W, W, 24, 4, seed=778) - 0.5) * 26.0 + rng.normal(0.0, 4.0, (W, W))
    atlas_arr = np.asarray(img, dtype=np.float32) + tex_noise[:, :, None]
    Image.fromarray(atlas_arr.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "building_facade_atlas.png")
    print("Generated 2K Mediterranean building_facade_atlas.png.")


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
    build_building_facade_atlas()
    build_tcg_anadolu_deck()
    build_airbase_runway()
