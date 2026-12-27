"""Build real Turkish coastal mountain terrain (Kemer / Tahtalı Dağı, Antalya)
from AWS Terrarium DEM tiles + Esri World Imagery satellite tiles.

Outputs into assets/terrain/:
  - heightmap_f32.bin (1025x1025 float32 meters)
  - heightmap_1025.png (16-bit PNG preview/reference)
  - satellite_4k.jpg (4096x4096 stitched Esri satellite albedo)
  - normal_2k.png (2048x2048 tangent/world normal map)
  - splat_2k.png (2048x2048 RGBA biome/depth mask)
  - terrain_meta.json
"""

import concurrent.futures
import io
import json
import math
from pathlib import Path

import numpy as np
import requests
from PIL import Image
from scipy import ndimage

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
OUT_DIR = ROOT / "assets" / "terrain"
PREVIEW_DIR = ROOT / "screenshots" / "qa"
OUT_DIR.mkdir(parents=True, exist_ok=True)
PREVIEW_DIR.mkdir(parents=True, exist_ok=True)

# Kemer / Tahtali Dagi (Olympos) Antalya coastline (~32 km x 32 km)
# West: 2365m Taurus limestone peaks; Center-East: Mediterranean Sea
LAT_MIN, LAT_MAX = 36.430, 36.720
LON_MIN, LON_MAX = 30.360, 30.720
WORLD_SIZE = 32000.0
HM_RES = 1025
SAT_RES = 4096
MAP_RES = 2048

SESSION = requests.Session()
SESSION.headers.update({"User-Agent": "KAAN-FlightSim-TerrainBuilder/1.0"})


def latlon_to_tile_xy(lat_deg: float, lon_deg: float, zoom: int):
    lat_rad = math.radians(lat_deg)
    n = 2.0 ** zoom
    x = (lon_deg + 180.0) / 360.0 * n
    y = (1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n
    return x, y


def fetch_tile(url: str) -> Image.Image:
    for attempt in range(3):
        try:
            r = SESSION.get(url, timeout=12)
            if r.status_code == 200:
                return Image.open(io.BytesIO(r.content)).convert("RGB")
        except Exception:
            pass
    raise RuntimeError(f"Failed tile: {url}")


def stitch_web_mercator(zoom: int, url_template: str, target_size: int, resample=Image.BILINEAR) -> Image.Image:
    x0_f, y0_f = latlon_to_tile_xy(LAT_MAX, LON_MIN, zoom)
    x1_f, y1_f = latlon_to_tile_xy(LAT_MIN, LON_MAX, zoom)
    tx_min, tx_max = int(math.floor(x0_f)), int(math.floor(x1_f))
    ty_min, ty_max = int(math.floor(y0_f)), int(math.floor(y1_f))

    cols = tx_max - tx_min + 1
    rows = ty_max - ty_min + 1
    print(f"[z={zoom}] Fetching {cols}x{rows} = {cols*rows} tiles...")

    tasks = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        for ty in range(ty_min, ty_max + 1):
            for tx in range(tx_min, tx_max + 1):
                url = url_template.format(z=zoom, x=tx, y=ty)
                tasks.append((tx, ty, pool.submit(fetch_tile, url)))

        canvas = Image.new("RGB", (cols * 256, rows * 256))
        for tx, ty, fut in tasks:
            tile_img = fut.result()
            canvas.paste(tile_img, ((tx - tx_min) * 256, (ty - ty_min) * 256))

    px_left = (x0_f - tx_min) * 256.0
    px_top = (y0_f - ty_min) * 256.0
    px_right = (x1_f - tx_min) * 256.0
    px_bottom = (y1_f - ty_min) * 256.0
    cropped = canvas.crop((px_left, px_top, px_right, px_bottom))
    return cropped.resize((target_size, target_size), resample)


def decode_terrarium(img: Image.Image) -> np.ndarray:
    arr = np.asarray(img, dtype=np.float32)
    return (arr[:, :, 0] * 256.0 + arr[:, :, 1] + arr[:, :, 2] / 256.0) - 32768.0


def build_procedural_fallback_dem(res: int) -> np.ndarray:
    yy, xx = np.mgrid[0:res, 0:res].astype(np.float32) / (res - 1)
    coast = 0.56 + 0.06 * np.sin(yy * 7.0) + 0.03 * np.cos(yy * 15.0)
    dist_west = coast - xx
    ridge = (
        np.maximum(0.0, dist_west) * 3200.0
        + 420.0 * np.sin(xx * 18.0 + yy * 11.0) * np.maximum(0.0, dist_west)
        + 260.0 * np.cos(xx * 31.0 - yy * 23.0) * np.maximum(0.0, dist_west)
    )
    sea = np.minimum(0.0, dist_west) * 180.0
    return np.where(dist_west > 0.0, ridge, sea).astype(np.float32)


def find_coastal_airbase_site(elev: np.ndarray):
    """Find a flat coastal strip near the central coast suitable for a 2.6km runway."""
    res = elev.shape[0]
    m_per_px = WORLD_SIZE / (res - 1)
    best_score = 1e18
    best_rc = (int(res * 0.48), int(res * 0.52))

    # Search central vertical band where land meets sea
    r_lo, r_hi = int(res * 0.25), int(res * 0.75)
    c_lo, c_hi = int(res * 0.30), int(res * 0.75)
    half_len_px = int(1400.0 / m_per_px)
    half_wid_px = int(300.0 / m_per_px)

    for r in range(r_lo, r_hi, 8):
        for c in range(c_lo, c_hi, 8):
            patch = elev[r - half_len_px : r + half_len_px, c - half_wid_px : c + half_wid_px]
            if patch.size == 0:
                continue
            mean_h = float(np.mean(patch))
            if mean_h < 2.5 or mean_h > 45.0:
                continue
            if float(np.min(patch)) < 0.2:
                continue
            # Prefer flat terrain near ~14m elevation and close to water on east
            east_patch = elev[r, min(res - 1, c + int(1200.0 / m_per_px)) : min(res, c + int(4000.0 / m_per_px))]
            sea_frac = float(np.mean(east_patch <= 0.3)) if east_patch.size > 0 else 0.0
            if sea_frac < 0.45:
                continue
            roughness = float(np.std(patch))
            score = roughness + abs(mean_h - 14.0) * 0.7 - sea_frac * 20.0
            if score < best_score:
                best_score = score
                best_rc = (r, c)
    return best_rc


def world_to_rc(wx: float, wz: float, res: int):
    u = (wx + WORLD_SIZE * 0.5) / WORLD_SIZE
    v = (wz + WORLD_SIZE * 0.5) / WORLD_SIZE
    return v * (res - 1), u * (res - 1)


def rc_to_world(r: float, c: float, res: int):
    u = c / (res - 1)
    v = r / (res - 1)
    wx = (u - 0.5) * WORLD_SIZE
    wz = (v - 0.5) * WORLD_SIZE
    return wx, wz


def main():
    try:
        dem_img = stitch_web_mercator(
            12,
            "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png",
            HM_RES,
            Image.BILINEAR,
        )
        elev = decode_terrarium(dem_img)
        print(f"Real Terrarium DEM downloaded: min={elev.min():.1f}m, max={elev.max():.1f}m")
        real_dem = True
    except Exception as e:
        print(f"Terrarium fallback triggered: {e}")
        elev = build_procedural_fallback_dem(HM_RES)
        real_dem = False

    try:
        sat_img = stitch_web_mercator(
            14,
            "https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}",
            SAT_RES,
            Image.BICUBIC,
        )
        print("Real Esri 4K satellite image stitched.")
    except Exception as e:
        print(f"Satellite fallback triggered: {e}")
        sat_img = Image.new("RGB", (SAT_RES, SAT_RES), (85, 105, 78))

    # Clean sea floor: depress connected water & <=0.3m offshore pixels to -45m smoothly so zero Z-fighting
    raw_water = elev <= 0.35
    # Label water components and keep main ocean + large coastal water
    labeled, ncomp = ndimage.label(raw_water)
    # Eastern border pixels belong to Mediterranean Sea
    east_labels = set(np.unique(labeled[:, -8:])) - {0}
    ocean_mask = np.isin(labeled, list(east_labels)) | (elev <= 0.05)

    # Smooth shoreline depression using EDT (gentle slope from -0.35m so zero blocky cliffs)
    dist_into_sea_px = ndimage.distance_transform_edt(ocean_mask)
    m_per_px = WORLD_SIZE / (HM_RES - 1)
    dist_into_sea_m = dist_into_sea_px * m_per_px
    sea_depth = -np.minimum(55.0, 0.35 + 0.055 * dist_into_sea_m)
    elev = np.where(ocean_mask, sea_depth, np.maximum(0.25, elev)).astype(np.float32)

    # Smooth raw Terrarium quantization & coastal shoreline transition (eliminates jagged pixel cliffs)
    elev_smooth = ndimage.gaussian_filter(elev, sigma=1.2)
    elev_coastal = ndimage.gaussian_filter(elev, sigma=2.2)
    coastal_zone = (elev < 65.0) & (~ocean_mask | (dist_into_sea_m < 140.0))
    elev = np.where(ocean_mask, elev, elev * 0.35 + elev_smooth * 0.65).astype(np.float32)
    elev = np.where(coastal_zone, elev * 0.25 + elev_coastal * 0.75, elev).astype(np.float32)
    # Keep sea strictly <= -0.35m so zero Z-fighting with y=0 ocean
    elev = np.where(ocean_mask, np.minimum(elev, -0.35), np.maximum(elev, 0.20)).astype(np.float32)

    # Pick coastal airbase site & flatten a 2800m x 520m runway plateau at y = 14.0m (North-South)
    ab_r, ab_c = find_coastal_airbase_site(elev)
    ab_wx, ab_wz = rc_to_world(ab_r, ab_c, HM_RES)
    runway_y = 14.0

    yy, xx = np.mgrid[0:HM_RES, 0:HM_RES].astype(np.float32)
    wx_grid = (xx / (HM_RES - 1) - 0.5) * WORLD_SIZE
    wz_grid = (yy / (HM_RES - 1) - 0.5) * WORLD_SIZE

    dx = np.abs(wx_grid - ab_wx)
    dz = np.abs(wz_grid - ab_wz)
    # Rectangular plateau 540m wide (X) x 2850m long (Z) with smooth 380m cosine blend
    plat_dx = np.maximum(0.0, dx - 270.0)
    plat_dz = np.maximum(0.0, dz - 1425.0)
    plat_dist = np.hypot(plat_dx, plat_dz)
    blend = np.clip(1.0 - plat_dist / 380.0, 0.0, 1.0)
    blend = blend * blend * (3.0 - 2.0 * blend)
    elev = elev * (1.0 - blend) + runway_y * blend

    # Find deep ocean spot for TCG Anadolu (~6.5 km offshore east of airbase, plenty of open sea)
    carrier_wx = min(13000.0, ab_wx + 6800.0)
    carrier_wz = ab_wz - 1200.0
    cr, cc = world_to_rc(carrier_wx, carrier_wz, HM_RES)
    # Nudge east if needed until deep water (<-20m) within 3km radius
    for step_x in range(0, 8000, 400):
        cand_x = carrier_wx + step_x
        if cand_x > 13500.0:
            break
        r_i, c_i = world_to_rc(cand_x, carrier_wz, HM_RES)
        r_i = int(np.clip(r_i, 40, HM_RES - 41))
        c_i = int(np.clip(c_i, 40, HM_RES - 41))
        patch = elev[r_i - 35 : r_i + 35, c_i - 35 : c_i + 35]
        if np.max(patch) < -12.0:
            carrier_wx = cand_x
            break

    # Air start pose: South-West over coast/sea looking North-North-East toward airbase, mountains, and TCG Anadolu
    air_start_wx = ab_wx - 2800.0
    air_start_wz = ab_wz + 6200.0
    air_start_y = 1450.0
    air_start_yaw = -18.0  # slightly east of North (-Z)

    print(f"Airbase plateau at world ({ab_wx:.0f}, {runway_y:.1f}, {ab_wz:.0f})")
    print(f"TCG Anadolu at world ({carrier_wx:.0f}, 0.0, {carrier_wz:.0f})")

    # Save float32 heightmap binary (row-major z outer, x inner)
    elev.astype(np.float32).tofile(OUT_DIR / "heightmap_f32.bin")

    # Save 16-bit PNG normalized [min_h, max_h]
    h_min = float(elev.min())
    h_max = float(elev.max())
    norm16 = np.clip((elev - h_min) / max(1e-3, h_max - h_min), 0.0, 1.0)
    Image.fromarray((norm16 * 65535.0).astype(np.uint16)).save(OUT_DIR / "heightmap_1025.png")

    # Generate 2K Normal Map from DEM
    elev_2k = np.array(
        Image.fromarray(elev).resize((MAP_RES, MAP_RES), Image.BILINEAR),
        dtype=np.float32,
    )
    step_m = WORLD_SIZE / (MAP_RES - 1)
    dz_dy, dx_dy = np.gradient(elev_2k, step_m, step_m)
    # Normal in tangent space for terrain surface (X=East, Y=Up, Z=South) -> Godot RGB normal map
    nx = -dx_dy
    nz = -dz_dy
    ny = np.ones_like(nx)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx /= nlen
    ny /= nlen
    nz /= nlen
    # Tangent normal (R=X, G=-Z for OpenGL Y-up texture V, B=Up)
    norm_rgb = np.stack([
        (nx * 0.5 + 0.5) * 255.0,
        (-nz * 0.5 + 0.5) * 255.0,
        (ny * 0.5 + 0.5) * 255.0,
    ], axis=-1).clip(0, 255).astype(np.uint8)
    Image.fromarray(norm_rgb, mode="RGB").save(OUT_DIR / "normal_2k.png")

    # Generate 2K Splat Map: R=rock(slope), G=forest/veg, B=sand/gravel/airbase, A=water depth(0=land, 255=deep)
    sat_2k = np.asarray(sat_img.resize((MAP_RES, MAP_RES), Image.BILINEAR), dtype=np.float32) / 255.0
    slope = np.clip(1.0 - ny, 0.0, 1.0)
    rock = np.clip((slope - 0.06) * 5.0 + np.clip((elev_2k - 900.0) / 800.0, 0.0, 0.8), 0.0, 1.0)
    green_dom = np.clip((sat_2k[:, :, 1] - sat_2k[:, :, 0] * 0.92) * 5.5 + 0.35, 0.0, 1.0)
    veg = np.where(elev_2k > 0.5, green_dom * (1.0 - rock * 0.8), 0.0)
    # Airbase apron & coastal sand
    yy2, xx2 = np.mgrid[0:MAP_RES, 0:MAP_RES].astype(np.float32)
    wx2 = (xx2 / (MAP_RES - 1) - 0.5) * WORLD_SIZE
    wz2 = (yy2 / (MAP_RES - 1) - 0.5) * WORLD_SIZE
    ab_mask = np.clip(1.0 - np.hypot(np.maximum(0.0, np.abs(wx2 - ab_wx) - 240.0), np.maximum(0.0, np.abs(wz2 - ab_wz) - 1380.0)) / 120.0, 0.0, 1.0)
    coastal_sand = np.clip(1.0 - np.abs(elev_2k - 1.5) / 6.0, 0.0, 1.0)
    sand_or_pad = np.clip(np.maximum(coastal_sand * 0.7, ab_mask), 0.0, 1.0)
    water_depth = np.clip(-elev_2k / 40.0, 0.0, 1.0)
    splat = np.stack([rock, veg, sand_or_pad, water_depth], axis=-1)
    Image.fromarray((splat * 255.0).clip(0, 255).astype(np.uint8), mode="RGBA").save(OUT_DIR / "splat_2k.png")

    # Blend subtle clean concrete apron onto satellite_4k near airbase so runway integrates cleanly
    sat_np = np.asarray(sat_img, dtype=np.float32)
    yy4, xx4 = np.mgrid[0:SAT_RES, 0:SAT_RES].astype(np.float32)
    wx4 = (xx4 / (SAT_RES - 1) - 0.5) * WORLD_SIZE
    wz4 = (yy4 / (SAT_RES - 1) - 0.5) * WORLD_SIZE
    pad4 = np.clip(1.0 - np.hypot(np.maximum(0.0, np.abs(wx4 - ab_wx) - 210.0), np.maximum(0.0, np.abs(wz4 - ab_wz) - 1350.0)) / 140.0, 0.0, 1.0)
    concrete = np.array([108.0, 110.0, 106.0], dtype=np.float32)
    sat_np = sat_np * (1.0 - pad4[:, :, None] * 0.82) + concrete * (pad4[:, :, None] * 0.82)
    sat_final = Image.fromarray(sat_np.clip(0, 255).astype(np.uint8), mode="RGB")
    sat_final.save(OUT_DIR / "satellite_4k.jpg", quality=92)

    meta = {
        "region": "Kemer / Tahtali Dagi (Olympos), Antalya - Turkey",
        "real_dem": real_dem,
        "lat_min": LAT_MIN,
        "lat_max": LAT_MAX,
        "lon_min": LON_MIN,
        "lon_max": LON_MAX,
        "world_size_m": WORLD_SIZE,
        "hm_res": HM_RES,
        "min_height_m": h_min,
        "max_height_m": h_max,
        "airbase_pos": [round(ab_wx, 2), runway_y, round(ab_wz, 2)],
        "airbase_yaw_deg": 0.0,
        "carrier_pos": [round(carrier_wx, 2), 0.0, round(carrier_wz, 2)],
        "carrier_yaw_deg": 0.0,
        "air_start_pos": [round(air_start_wx, 2), air_start_y, round(air_start_wz, 2)],
        "air_start_yaw_deg": air_start_yaw,
    }
    (OUT_DIR / "terrain_meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")

    # Save shaded relief + satellite visual preview
    sat_prev = np.asarray(sat_final.resize((1025, 1025), Image.BILINEAR), dtype=np.float32)
    hillshade = np.clip((nx * (-0.5) + ny * 0.75 + nz * (-0.42)), 0.25, 1.15)
    hs_small = np.asarray(Image.fromarray((hillshade * 200).clip(0, 255).astype(np.uint8)).resize((1025, 1025))) / 200.0
    prev = sat_prev * hs_small[:, :, None]
    # Tint sea blue cleanly for preview check
    sea_mask_1k = elev < 0.0
    prev[sea_mask_1k] = prev[sea_mask_1k] * 0.45 + np.array([15.0, 62.0, 105.0]) * 0.55
    prev_img = Image.fromarray(prev.clip(0, 255).astype(np.uint8))
    # Mark airbase (green square) and carrier (red square)
    px_arr = np.asarray(prev_img).copy()
    for (mx, mz, col) in [(ab_wx, ab_wz, [50, 255, 100]), (carrier_wx, carrier_wz, [255, 70, 70]), (air_start_wx, air_start_wz, [255, 220, 40])]:
        rr, cc_m = world_to_rc(mx, mz, HM_RES)
        r0, c0 = int(rr), int(cc_m)
        px_arr[max(0, r0 - 8):min(HM_RES, r0 + 8), max(0, c0 - 8):min(HM_RES, c0 + 8)] = col
    Image.fromarray(px_arr).save(PREVIEW_DIR / "terrain_preview_map.png")
    print("DONE! Terrain files written to assets/terrain/.")


if __name__ == "__main__":
    main()
