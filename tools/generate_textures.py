"""Generate high-resolution PBR texture atlases for KAAN, TCG Anadolu, and Coastal Airbase."""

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


def _draw_turkish_flag(draw: ImageDraw.ImageDraw, cx: int, cy: int, h: int):
    w = int(h * 1.5)
    x0, y0 = cx - w // 2, cy - h // 2
    draw.rectangle([x0, y0, x0 + w, y0 + h], fill=(212, 16, 36))
    ocx, ocy = x0 + int(w * 0.36), cy
    r_out = max(4, int(h * 0.25))
    r_in = max(3, int(h * 0.20))
    draw.ellipse([ocx - r_out, ocy - r_out, ocx + r_out, ocy + r_out], fill=(242, 244, 246))
    icx = ocx + max(2, int(h * 0.07))
    draw.ellipse([icx - r_in, ocy - r_in, icx + r_in, ocy + r_in], fill=(212, 16, 36))
    scx = x0 + int(w * 0.62)
    sr_out = max(3, int(h * 0.125))
    sr_in = max(2, int(h * 0.05))
    pts = []
    for i in range(10):
        ang = math.radians(-18 + i * 36)
        r = sr_out if i % 2 == 0 else sr_in
        pts.append((scx + math.cos(ang) * r, cy + math.sin(ang) * r))
    draw.polygon(pts, fill=(242, 244, 246))


def _draw_turaf_roundel(draw: ImageDraw.ImageDraw, cx: int, cy: int, s: int):
    h = s // 2
    draw.rectangle([cx - h, cy - h, cx + h, cy + h], fill=(200, 22, 38))
    h2 = int(h * 0.64)
    draw.rectangle([cx - h2, cy - h2, cx + h2, cy + h2], fill=(238, 240, 242))
    h3 = int(h * 0.30)
    draw.rectangle([cx - h3, cy - h3, cx + h3, cy + h3], fill=(200, 22, 38))


def _meter_to_px(x_m: float, y_m: float, W: int):
    """Map aircraft coordinates (X in [-7.0..+7.0], Y in [-10.5..+10.5]) to 4K PIL pixels."""
    u = (x_m + 7.0) / 14.0
    v = (y_m + 10.5) / 21.0
    return int(round(u * (W - 1))), int(round((1.0 - v) * (W - 1)))


def _draw_sym_polygon(draw, pts_xy_meters, fill_col, W: int, outline_col=None, width=2):
    """Draw mirrored left/right polygon in aircraft meter space."""
    for sx in (-1.0, 1.0):
        px_pts = [_meter_to_px(sx * xm, ym, W) for xm, ym in pts_xy_meters]
        draw.polygon(px_pts, fill=fill_col, outline=outline_col, width=width)


def build_kaan_textures():
    """
    Generate 4096x4096 PBR livery aligned 1:1 to KAAN meters (X=[-7..+7], Y=[-10.5..+10.5]),
    2048x2048 tail fin texture, and 1024x1024 heat-tempered F110 titanium nozzle PBR textures.
    """
    W = 4096
    rng = np.random.default_rng(42)
    noise = rng.normal(0.0, 2.2, (W, W)).astype(np.float32)
    base = np.zeros((W, W, 3), dtype=np.float32)
    # TUSAŞ KAAN Prototype Have-Glass V satin air-superiority grey
    base[:, :, 0] = 108.0 + noise
    base[:, :, 1] = 115.0 + noise
    base[:, :, 2] = 124.0 + noise

    img = Image.fromarray(base.clip(0, 255).astype(np.uint8), mode="RGB")
    draw = ImageDraw.Draw(img)
    h_img = Image.new("L", (W, W), 128)
    h_draw = ImageDraw.Draw(h_img)
    rough_img = Image.new("L", (W, W), 118)
    r_draw = ImageDraw.Draw(rough_img)
    metal_img = Image.new("L", (W, W), 58)
    m_draw = ImageDraw.Draw(metal_img)

    dark_camo = (78, 86, 96)
    mid_camo = (94, 102, 112)
    ram_trim = (62, 68, 76)
    seam_col = (46, 51, 58)

    # 1. Symmetric Two-Tone Geometric Stealth Splinter Camouflage
    _draw_sym_polygon(draw, [(0.0, 6.2), (1.35, 4.4), (2.25, 2.2), (0.85, 0.2), (0.0, 1.5)], dark_camo, W)
    _draw_sym_polygon(draw, [(1.9, 1.8), (4.85, -0.5), (4.15, -2.9), (1.55, -2.0)], dark_camo, W)
    _draw_sym_polygon(draw, [(0.0, -2.4), (1.45, -3.5), (1.75, -6.4), (0.45, -7.8), (0.0, -7.2)], dark_camo, W)
    _draw_sym_polygon(draw, [(4.7, -2.2), (6.7, -3.6), (6.7, -4.6), (3.8, -3.9)], mid_camo, W)
    _draw_sym_polygon(draw, [(1.6, -7.0), (4.35, -8.7), (4.35, -9.8), (1.45, -9.4)], dark_camo, W)

    # Dark RAM leading-edge stealth trim along wing & stabilator edges
    _draw_sym_polygon(draw, [(1.45, 3.25), (6.75, -2.05), (6.75, -2.38), (1.45, 2.82)], ram_trim, W)
    _draw_sym_polygon(draw, [(1.45, -7.20), (4.35, -8.78), (4.35, -9.00), (1.45, -7.48)], ram_trim, W)

    # Sawtooth radome collar strip around y = 8.9m
    saw_pts = []
    for k in range(13):
        xm = -0.65 + (1.30 * k / 12.0)
        ym = 8.90 + (0.22 if k % 2 == 0 else -0.14)
        saw_pts.append(_meter_to_px(xm, ym, W))
    draw.line(saw_pts, fill=seam_col, width=5)
    h_draw.line(saw_pts, fill=35, width=6)

    # 2. Panel lines & weapon bay sawtooth hatches (symmetric & clean)
    for xm in [-2.8, -1.65, -0.82, 0.0, 0.82, 1.65, 2.8]:
        p0 = _meter_to_px(xm, 9.2, W)
        p1 = _meter_to_px(xm, -9.6, W)
        draw.line([p0, p1], fill=seam_col, width=3)
        h_draw.line([p0, p1], fill=48, width=4)
        r_draw.line([p0, p1], fill=175, width=4)

    for ym in [8.1, 6.8, 5.2, 3.4, 1.6, -0.2, -2.0, -3.8, -5.6, -7.4, -8.6]:
        p0 = _meter_to_px(-6.8, ym, W)
        p1 = _meter_to_px(6.8, ym, W)
        draw.line([p0, p1], fill=seam_col, width=3)
        h_draw.line([p0, p1], fill=48, width=4)
        r_draw.line([p0, p1], fill=175, width=4)

    # Crisp sawtooth ventral & dorsal avionics access hatches + metallic fasteners
    hatch_boxes = [
        (-0.55, 2.2, 0.55, -2.2),
        (-0.95, -2.8, -0.35, -5.8),
        (0.35, -2.8, 0.95, -5.8),
        (-3.2, -1.2, -2.1, -2.6),
        (2.1, -1.2, 3.2, -2.6),
    ]
    for x0m, y0m, x1m, y1m in hatch_boxes:
        x0p, y0p = _meter_to_px(x0m, y0m, W)
        x1p, y1p = _meter_to_px(x1m, y1m, W)
        draw.rectangle([x0p, y0p, x1p, y1p], outline=(40, 44, 52), width=4)
        h_draw.rectangle([x0p, y0p, x1p, y1p], outline=30, width=4)
        # Subtle panel corner fasteners
        for fx, fy in [(x0p + 12, y0p + 12), (x1p - 12, y0p + 12), (x0p + 12, y1p - 12), (x1p - 12, y1p - 12)]:
            draw.ellipse([fx - 3, fy - 3, fx + 3, fy + 3], fill=(145, 150, 158))

    # Wing flap / aileron hinge lines cleanly aligned to Wing Y coordinates
    for sx in (-1.0, 1.0):
        draw.line([_meter_to_px(sx * 1.4, -3.9, W), _meter_to_px(sx * 6.7, -3.3, W)], fill=seam_col, width=4)
        h_draw.line([_meter_to_px(sx * 1.4, -3.9, W), _meter_to_px(sx * 6.7, -3.3, W)], fill=35, width=4)

    # TurAF Square Wing Roundels on upper/outer clipped delta wings
    for wx in (-4.15, 4.15):
        rx, ry = _meter_to_px(wx, -1.95, W)
        _draw_turaf_roundel(draw, rx, ry, 210)

    # Subtle soot / service sheen along rear engine nacelles (y = -6.8 .. -9.2)
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
    x_m_grid = (xx / (W - 1) - 0.5) * 14.0
    y_m_grid = (1.0 - yy / (W - 1)) * 21.0 - 10.5
    nac_wear = (
        np.exp(-((np.abs(x_m_grid) - 0.76) ** 2) / (2.0 * 0.42 ** 2))
        * np.clip((-6.5 - y_m_grid) / 2.5, 0.0, 1.0)
        * np.clip((y_m_grid + 9.2) / 1.0, 0.0, 1.0)
    )
    albedo_arr = np.asarray(img, dtype=np.float32) - nac_wear[:, :, None] * 14.0
    Image.fromarray(albedo_arr.clip(0, 255).astype(np.uint8), mode="RGB").save(TEX_DIR / "kaan_albedo.png")

    rough_arr = np.asarray(rough_img, dtype=np.float32)
    rough_arr = np.where(nac_wear > 0.25, np.minimum(165.0, rough_arr + nac_wear * 38.0), rough_arr)
    Image.fromarray(rough_arr.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "kaan_roughness.png")
    metal_img.save(TEX_DIR / "kaan_metallic.png")

    # Crisp 4K Normal Map from panel height field
    h_arr = np.asarray(h_img, dtype=np.float32) / 255.0
    gy_h, gx_h = np.gradient(h_arr)
    nx = np.clip((-gx_h * 4.2) * 0.5 + 0.5, 0.0, 1.0) * 255.0
    ny = np.clip((-gy_h * 4.2) * 0.5 + 0.5, 0.0, 1.0) * 255.0
    nz = np.full((W, W), 252.0, dtype=np.float32)
    Image.fromarray(np.stack([nx, ny, nz], axis=-1).astype(np.uint8), mode="RGB").save(TEX_DIR / "kaan_normal.png")

    # Dedicated Titanium F110 Exhaust Nozzle PBR Textures (1024x1024)
    # UV: v=1 (top py=0) is nozzle hinge root, v=0 (bottom py=1023) is hot exhaust trailing lip!
    NW = 1024
    nyy, nxx = np.mgrid[0:NW, 0:NW].astype(np.float32) / (NW - 1)
    u_edge = np.abs(nxx - 0.5) * 2.0  # 0 at petal center spine, 1 at petal sides
    groove = np.exp(-((u_edge - 0.88) ** 2) / 0.004)
    spine_rib = np.exp(-(u_edge ** 2) / 0.008)
    streak = rng.normal(0.0, 4.0, (1, NW)).repeat(NW, axis=0)

    # Heat-temper gradient: steel titanium -> golden-bronze heat zone -> blued violet -> charred soot rim
    r_ch = 112.0 - 46.0 * (nyy ** 1.6) + 18.0 * np.exp(-((nyy - 0.52) ** 2) / 0.05) + spine_rib * 16.0 - groove * 38.0 + streak
    g_ch = 114.0 - 52.0 * (nyy ** 1.5) + 6.0 * np.exp(-((nyy - 0.45) ** 2) / 0.04) + spine_rib * 14.0 - groove * 38.0 + streak
    b_ch = 120.0 - 50.0 * (nyy ** 1.4) + 14.0 * np.exp(-((nyy - 0.68) ** 2) / 0.04) + spine_rib * 16.0 - groove * 38.0 + streak

    noz_alb = np.stack([r_ch, g_ch, b_ch], axis=-1).clip(18, 220).astype(np.uint8)
    Image.fromarray(noz_alb, mode="RGB").save(TEX_DIR / "kaan_nozzle_albedo.png")

    noz_rgh = (58.0 + 62.0 * (nyy ** 1.8) + groove * 55.0 - spine_rib * 14.0).clip(35, 210).astype(np.uint8)
    Image.fromarray(noz_rgh, mode="L").save(TEX_DIR / "kaan_nozzle_rough.png")

    noz_met = (238.0 - 58.0 * (nyy ** 2.0) - groove * 40.0).clip(140, 248).astype(np.uint8)
    Image.fromarray(noz_met, mode="L").save(TEX_DIR / "kaan_nozzle_metal.png")

    # Dedicated Tail Fin Texture (2048x2048) aligned to proportioned KAAN tail UVs
    tw = 2048
    t_rng = np.random.default_rng(99)
    t_noise = t_rng.normal(0.0, 2.0, (tw, tw)).astype(np.float32)
    t_base = np.zeros((tw, tw, 3), dtype=np.float32)
    t_base[:, :, 0] = 104.0 + t_noise
    t_base[:, :, 1] = 112.0 + t_noise
    t_base[:, :, 2] = 121.0 + t_noise
    tail_img = Image.fromarray(t_base.clip(0, 255).astype(np.uint8), mode="RGB")
    td = ImageDraw.Draw(tail_img)
    # Darker rudder section on trailing 32%
    td.rectangle([int(tw * 0.68), 0, tw, tw], fill=(82, 89, 98))
    td.line([(int(tw * 0.68), 0), (int(tw * 0.68), tw)], fill=(44, 48, 55), width=8)
    td.line([(0, int(tw * 0.42)), (tw, int(tw * 0.42))], fill=(50, 55, 62), width=5)
    td.line([(0, int(tw * 0.72)), (tw, int(tw * 0.72))], fill=(50, 55, 62), width=4)
    # Turkish Flag cleanly framed upper-mid fin
    _draw_turkish_flag(td, int(tw * 0.56), int(tw * 0.25), 270)
    # Authentic low-vis KAAN 02 tail stencil
    f_big = _get_font(180)
    f_sub = _get_font(88)
    td.text((int(tw * 0.36), int(tw * 0.49)), "02", fill=(218, 224, 232), font=f_big)
    td.text((int(tw * 0.34), int(tw * 0.64)), "KAAN", fill=(182, 190, 200), font=f_sub)
    tail_img.save(TEX_DIR / "kaan_tail.png")

    print("Generated 4K KAAN livery, titanium nozzle, and 2K tail textures.")


def build_tcg_anadolu_deck():
    """2048x2048 flight deck texture (length along Y=0..2048, width along X=0..2048)."""
    W, H = 1024, 4096
    rng = np.random.default_rng(7)
    noise = rng.normal(0.0, 5.5, (H, W)).astype(np.float32)
    deck = np.zeros((H, W, 3), dtype=np.float32)
    deck[:, :, 0] = 52.0 + noise
    deck[:, :, 1] = 56.0 + noise
    deck[:, :, 2] = 60.0 + noise
    # Rubber tire skid marks in landing corridor (slightly left of center because island is starboard/right)
    xx = np.arange(W, dtype=np.float32)[None, :]
    yy = np.arange(H, dtype=np.float32)[:, None]
    lane_dist = np.abs(xx - W * 0.42)
    skid = np.exp(-(lane_dist ** 2) / (2.0 * 38.0 ** 2)) * ((yy > 1100) & (yy < 3650))
    deck -= skid[:, :, None] * 16.0

    img = Image.fromarray(deck.clip(0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(img)

    # Outer safety perimeter lines (red & white edge markers)
    d.rectangle([28, 40, W - 28, H - 40], outline=(210, 214, 218), width=8)
    d.rectangle([42, 55, W - 42, H - 55], outline=(192, 42, 36), width=5)

    # Runway lane centerline (centered at x = 0.42 * W so aircraft avoids starboard island!)
    cx = int(W * 0.42)
    # Dashed white centerline + yellow tramlines
    d.line([(cx - 125, 160), (cx - 125, H - 140)], fill=(218, 178, 45), width=6)
    d.line([(cx + 125, 160), (cx + 125, H - 140)], fill=(218, 178, 45), width=6)
    for y in range(180, H - 180, 140):
        d.rectangle([cx - 12, y, cx + 12, y + 78], fill=(232, 236, 240))

    # Threshold landing target box near stern (bottom of texture = stern)
    d.rectangle([cx - 105, H - 520, cx + 105, H - 220], outline=(235, 235, 235), width=8)
    # 6 landing spot circles along runway
    f_spot = _get_font(42)
    for idx, sy in enumerate(range(820, 3520, 520), start=1):
        d.ellipse([cx - 64, sy - 64, cx + 64, sy + 64], outline=(228, 228, 228), width=6)
        d.text((cx - 12, sy - 24), str(idx), fill=(232, 232, 232), font=f_spot)

    # Bow "L-400" deck marking near ski-jump top (top of texture = bow)
    f_bow = _get_font(86)
    d.text((cx - 108, 260), "L-400", fill=(236, 236, 236), font=f_bow)
    d.text((cx - 142, 365), "TCG ANADOLU", fill=(224, 185, 48), font=_get_font(38))

    img.save(TEX_DIR / "tcg_anadolu_deck.png")
    rough = np.full((H, W), 210.0, dtype=np.float32) - skid * 35.0
    Image.fromarray(rough.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "tcg_anadolu_deck_rough.png")
    print("Generated TCG Anadolu deck textures.")


def build_airbase_runway():
    W, H = 1024, 4096
    rng = np.random.default_rng(19)
    noise = rng.normal(0.0, 6.0, (H, W)).astype(np.float32)
    asp = np.zeros((H, W, 3), dtype=np.float32)
    asp[:, :, 0] = 64.0 + noise
    asp[:, :, 1] = 66.0 + noise
    asp[:, :, 2] = 69.0 + noise

    xx = np.arange(W, dtype=np.float32)[None, :]
    yy = np.arange(H, dtype=np.float32)[:, None]
    td_zone = ((yy > 350) & (yy < 1050)) | ((yy > H - 1050) & (yy < H - 350))
    skid = np.exp(-((xx - W * 0.5) ** 2) / (2.0 * 75.0 ** 2)) * td_zone
    asp -= skid[:, :, None] * 22.0

    img = Image.fromarray(asp.clip(0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(img)

    # Edge stripes
    d.rectangle([42, 40, 60, H - 40], fill=(234, 236, 238))
    d.rectangle([W - 60, 40, W - 42, H - 40], fill=(234, 236, 238))

    # Piano key thresholds at both ends
    for kx in range(95, W - 110, 82):
        if abs(kx + 22 - W // 2) < 55:
            continue
        d.rectangle([kx, 80, kx + 44, 290], fill=(238, 240, 242))
        d.rectangle([kx, H - 290, kx + 44, H - 80], fill=(238, 240, 242))

    # Runway numbers 18 / 36 (North-South coastal runway)
    f_rw = _get_font(130)
    d.text((W // 2 - 78, 330), "18", fill=(238, 240, 242), font=f_rw)
    d.text((W // 2 - 78, H - 490), "36", fill=(238, 240, 242), font=f_rw)

    # Touchdown zone aiming bars
    for bar_y in [640, 920, H - 980, H - 700]:
        d.rectangle([W // 2 - 220, bar_y, W // 2 - 140, bar_y + 110], fill=(235, 235, 235))
        d.rectangle([W // 2 + 140, bar_y, W // 2 + 220, bar_y + 110], fill=(235, 235, 235))

    # Centerline dashes
    for y in range(520, H - 520, 170):
        d.rectangle([W // 2 - 14, y, W // 2 + 14, y + 95], fill=(238, 240, 242))

    img.save(TEX_DIR / "airbase_runway.png")
    rough = np.full((H, W), 215.0, dtype=np.float32) - skid * 40.0
    Image.fromarray(rough.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "airbase_runway_rough.png")
    print("Generated airbase runway textures.")


if __name__ == "__main__":
    build_kaan_textures()
    build_tcg_anadolu_deck()
    build_airbase_runway()
