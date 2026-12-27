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
    # Crescent
    ocx, ocy = x0 + int(w * 0.36), cy
    r_out = max(4, int(h * 0.25))
    r_in = max(3, int(h * 0.20))
    draw.ellipse([ocx - r_out, ocy - r_out, ocx + r_out, ocy + r_out], fill=(242, 244, 246))
    icx = ocx + max(2, int(h * 0.07))
    draw.ellipse([icx - r_in, ocy - r_in, icx + r_in, ocy + r_in], fill=(212, 16, 36))
    # Star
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
    # Turkish Air Force square-in-square roundel (red outer, white inner, red core)
    h = s // 2
    draw.rectangle([cx - h, cy - h, cx + h, cy + h], fill=(200, 22, 38))
    h2 = int(h * 0.64)
    draw.rectangle([cx - h2, cy - h2, cx + h2, cy + h2], fill=(238, 240, 242))
    h3 = int(h * 0.30)
    draw.rectangle([cx - h3, cy - h3, cx + h3, cy + h3], fill=(200, 22, 38))


def build_kaan_textures():
    """
    UV layout convention used by blender_build_kaan.py:
      - Fuselage & Wings mapped cleanly onto [0..1, 0..1] planar/box projection where:
        U in [0.05..0.95], V in [0.05..0.95] across fuselage/wings
        Special UV bands:
          V in [0.00..0.15]: Exhaust metallic titanium & dark intake
          V in [0.85..1.00]: Twin vertical tail outer face (with Turkish flag + 02 stencil)
    Wait: simpler & razor-sharp: we assign clean dedicated materials in Blender using
    a unified 2048x2048 fuselage+wing texture + separate material slots for:
      - Fuselage/Wing stealth camo with panel lines & normal map (planar top/side UV)
      - Tail insignia decal / panel (UV mapped 0..1 on outer fin faces!)
      - Exhaust Titanium (metallic/rough PBR)
      - Canopy Tinted Gold-Smoke Glass
      - Cockpit Dark Matte + Illuminated accents
    Splitting crisp decals onto clean UV-mapped tail/fuselage regions ensures zero stretching!
    """
    W = 2048
    rng = np.random.default_rng(42)
    # Base Have Glass V stealth grey with subtle tonal noise
    noise = rng.normal(0.0, 2.5, (W, W)).astype(np.float32)
    base = np.zeros((W, W, 3), dtype=np.float32)
    base[:, :, 0] = 86.0 + noise
    base[:, :, 1] = 93.0 + noise
    base[:, :, 2] = 100.0 + noise

    # Subtle 2-tone splinter stealth camouflage regions
    yy, xx = np.mgrid[0:W, 0:W]
    splinter = (
        ((xx * 0.55 + yy * 0.82) % 900 < 360) ^ ((xx * -0.35 + yy * 0.65) % 1100 < 410)
    )
    base[splinter] -= 14.0

    # Normal height field for panel lines
    height = np.full((W, W), 128.0, dtype=np.float32)

    img = Image.fromarray(base.clip(0, 255).astype(np.uint8), mode="RGB")
    draw = ImageDraw.Draw(img)
    h_img = Image.fromarray(height.astype(np.uint8), mode="L")
    h_draw = ImageDraw.Draw(h_img)

    # Panel grid lines & sawtooth stealth seams
    for y in range(64, W, 160):
        draw.line([(0, y), (W, y)], fill=(54, 59, 66), width=3)
        h_draw.line([(0, y), (W, y)], fill=40, width=3)
    for x in range(96, W, 192):
        draw.line([(x, 0), (x, W)], fill=(56, 61, 68), width=3)
        h_draw.line([(x, 0), (x, W)], fill=45, width=3)

    # Access hatch rectangles & subtle rivets
    for gy in range(140, W - 180, 320):
        for gx in range(180, W - 180, 384):
            draw.rectangle([gx, gy, gx + 96, gy + 58], outline=(48, 53, 59), width=2)
            h_draw.rectangle([gx, gy, gx + 96, gy + 58], outline=30, width=2)
            # Small maintenance stencil ticks
            draw.line([(gx + 10, gy + 12), (gx + 34, gy + 12)], fill=(120, 126, 134), width=2)

    # Wing roundels (centered inside left & right diamond wings)
    _draw_turaf_roundel(draw, 426, 1170, 104)
    _draw_turaf_roundel(draw, 1622, 1170, 104)

    img.save(TEX_DIR / "kaan_albedo.png")

    # Roughness map (matte stealth RAM ~0.52, panel seams rougher)
    h_arr = np.asarray(h_img, dtype=np.float32)
    rough = np.full((W, W), 132.0, dtype=np.float32)
    rough[splinter] = 116.0
    rough[h_arr < 100] = 190.0
    Image.fromarray(rough.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "kaan_roughness.png")

    # Metallic map (Have Glass RAM has faint metallic sheen ~0.18)
    metal = np.full((W, W), 48.0, dtype=np.float32)
    metal[splinter] = 62.0
    Image.fromarray(metal.clip(0, 255).astype(np.uint8), mode="L").save(TEX_DIR / "kaan_metallic.png")

    # Normal map from panel height field
    gy_h, gx_h = np.gradient(h_arr / 255.0)
    nx = np.clip((-gx_h * 3.5) * 0.5 + 0.5, 0.0, 1.0) * 255.0
    ny = np.clip((-gy_h * 3.5) * 0.5 + 0.5, 0.0, 1.0) * 255.0
    nz = np.full((W, W), 250.0, dtype=np.float32)
    Image.fromarray(np.stack([nx, ny, nz], axis=-1).astype(np.uint8), mode="RGB").save(TEX_DIR / "kaan_normal.png")

    # Dedicated Tail Fin Texture (1024x1024) for crisp Turkish Flag + "KAAN 02"
    tw = 1024
    tail_img = Image.new("RGB", (tw, tw), (82, 89, 97))
    td = ImageDraw.Draw(tail_img)
    # Two-tone rudder seam
    td.rectangle([int(tw * 0.72), 0, tw, tw], fill=(68, 74, 82))
    td.line([(int(tw * 0.72), 0), (int(tw * 0.72), tw)], fill=(42, 46, 52), width=5)
    td.line([(0, int(tw * 0.38)), (tw, int(tw * 0.38))], fill=(46, 50, 56), width=3)
    # Turkish Flag safely aft of swept leading edge
    _draw_turkish_flag(td, int(tw * 0.57), int(tw * 0.25), 140)
    # "KAAN" & "02" stencil cleanly inside mid fin chord
    f_big = _get_font(92)
    f_sub = _get_font(48)
    td.text((int(tw * 0.43), int(tw * 0.52)), "02", fill=(215, 220, 226), font=f_big)
    td.text((int(tw * 0.40), int(tw * 0.67)), "KAAN", fill=(185, 192, 200), font=f_sub)
    tail_img.save(TEX_DIR / "kaan_tail.png")

    # Rescue decal strip for nose sides
    rw, rh = 512, 256
    r_img = Image.new("RGBA", (rw, rh), (0, 0, 0, 0))
    rd = ImageDraw.Draw(r_img)
    rd.polygon([(40, 128), (140, 70), (140, 102), (380, 102), (380, 154), (140, 154), (140, 186)], fill=(232, 182, 24, 235))
    rd.text((152, 108), "KURTARMA", fill=(25, 25, 25, 245), font=_get_font(34))
    r_img.save(TEX_DIR / "kaan_rescue_decal.png")
    print("Generated KAAN textures.")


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
