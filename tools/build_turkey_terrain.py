"""Build real Turkish coastal mountain terrain (Kemer / Tahtalı Dağı, Antalya)
from AWS Terrarium DEM tiles + Esri World Imagery satellite tiles.

V2 Upgrade:
  - Smooth SDF shoreline transition eliminating rocky coastal triangle spikes
  - Reuses cached raw_dem_f32.bin & satellite_4k.jpg when present
  - Computes & saves exact 3D landmark sites: summit_pos, kemer_town_pos, marina_pos, viaduct_pos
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

LAT_MIN, LAT_MAX = 36.430, 36.720
LON_MIN, LON_MAX = 30.360, 30.720
WORLD_SIZE = 32000.0
HM_RES = 1025
SAT_RES = 4096
MAP_RES = 2048

SESSION = requests.Session()
SESSION.headers.update({"User-Agent": "KAAN-FlightSim-TerrainBuilder/2.0"})


def latlon_to_tile_xy(lat_deg: float, lon_deg: float, zoom: int):
    lat_rad = math.radians(lat_deg)
    n = 2.0 ** zoom
    x = (lon_deg + 180.0) / 360.0 * n
    y = (1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n
    return x, y


def fetch_tile(url: str) -> Image.Image:
    for _ in range(3):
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
    res = elev.shape[0]
    m_per_px = WORLD_SIZE / (res - 1)
    best_score = 1e18
    best_rc = (int(res * 0.71), int(res * 0.47))

    r_lo, r_hi = int(res * 0.25), int(res * 0.75)
    c_lo, c_hi = int(res * 0.30), int(res * 0.75)
    half_len_px = int(1400.0 / m_per_px)
    half_wid_px = int(300.0 / m_per_px)

    for r in range(r_lo, r_hi, 8):
        for c in range(c_lo, c_hi, 8):
            patch = elev[r - half_len_px : r + half_len_px, c - half_wid_px : c + half_wid_px]
            if patch.size == 0 or float(np.min(patch)) < 0.2:
                continue
            mean_h = float(np.mean(patch))
            if mean_h < 2.5 or mean_h > 45.0:
                continue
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
    raw_dem_path = OUT_DIR / "raw_dem_f32.bin"
    sat_path = OUT_DIR / "satellite_4k.jpg"
    reused_sat = sat_path.exists() and sat_path.stat().st_size > 500_000

    if raw_dem_path.exists() and raw_dem_path.stat().st_size == HM_RES * HM_RES * 4:
        elev = np.fromfile(raw_dem_path, dtype=np.float32).reshape((HM_RES, HM_RES))
        print(f"Loaded cached raw DEM: min={elev.min():.1f}m, max={elev.max():.1f}m")
        real_dem = True
    else:
        try:
            dem_img = stitch_web_mercator(
                12,
                "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png",
                HM_RES,
                Image.BILINEAR,
            )
            elev = decode_terrarium(dem_img)
            elev.astype(np.float32).tofile(raw_dem_path)
            print(f"Real Terrarium DEM downloaded & cached: min={elev.min():.1f}m, max={elev.max():.1f}m")
            real_dem = True
        except Exception as e:
            print(f"Terrarium fallback triggered: {e}")
            elev = build_procedural_fallback_dem(HM_RES)
            real_dem = False

    if reused_sat:
        sat_img = Image.open(sat_path).convert("RGB")
        print("Reusing existing satellite_4k.jpg cleanly.")
    else:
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

    # V2 Smooth SDF Coastline Transition (morphological cleanup + smoothed zero-crossing eliminates coastal puddles!)
    raw_water = elev <= 0.35
    labeled, _ = ndimage.label(raw_water)
    east_labels = set(np.unique(labeled[:, -8:])) - {0}
    ocean_mask = np.isin(labeled, list(east_labels)) | (elev <= 0.05)
    ocean_clean = ndimage.binary_closing(ocean_mask, iterations=2)
    ocean_clean = ndimage.binary_opening(ocean_clean, iterations=2)

    m_per_px = WORLD_SIZE / (HM_RES - 1)
    dist_land_m = ndimage.distance_transform_edt(~ocean_clean) * m_per_px
    dist_sea_m = ndimage.distance_transform_edt(ocean_clean) * m_per_px
    sdf_m = ndimage.gaussian_filter(dist_land_m - dist_sea_m, sigma=1.6)

    elev_pos = np.maximum(0.0, elev)
    elev_s = ndimage.gaussian_filter(elev_pos, sigma=1.6)
    elev_c = ndimage.gaussian_filter(elev_pos, sigma=3.8)

    shore_t = np.clip((sdf_m + 35.0) / 210.0, 0.0, 1.0)
    shore_t = shore_t * shore_t * (3.0 - 2.0 * shore_t)
    deep_sea = -np.minimum(55.0, 1.4 + 0.06 * np.maximum(0.0, -sdf_m))
    elev_land = np.where(sdf_m < 260.0, elev_c * 0.80 + elev_s * 0.20, elev_s * 0.72 + elev * 0.28)
    elev = (deep_sea * (1.0 - shore_t) + np.maximum(0.85, elev_land) * shore_t).astype(np.float32)

    # Strict ocean/land separation on smoothed SDF zero-crossing so zero jagged coves or inland puddles appear
    elev = np.where(sdf_m < 0.0, np.minimum(elev, -1.8), np.maximum(elev, 0.90)).astype(np.float32)

    # Coastal Airbase plateau: align to existing satellite_4k concrete pad if reusing image
    runway_y = 14.0
    if reused_sat:
        ab_wx, ab_wz = -906.25, 6750.0
    else:
        ab_r, ab_c = find_coastal_airbase_site(elev)
        ab_wx, ab_wz = rc_to_world(ab_r, ab_c, HM_RES)

    yy, xx = np.mgrid[0:HM_RES, 0:HM_RES].astype(np.float32)
    wx_grid = (xx / (HM_RES - 1) - 0.5) * WORLD_SIZE
    wz_grid = (yy / (HM_RES - 1) - 0.5) * WORLD_SIZE

    dx = np.abs(wx_grid - ab_wx)
    dz = np.abs(wz_grid - ab_wz)
    plat_dx = np.maximum(0.0, dx - 270.0)
    plat_dz = np.maximum(0.0, dz - 1425.0)
    plat_dist = np.hypot(plat_dx, plat_dz)
    blend = np.clip(1.0 - plat_dist / 380.0, 0.0, 1.0)
    blend = blend * blend * (3.0 - 2.0 * blend)
    elev = (elev * (1.0 - blend) + runway_y * blend).astype(np.float32)

    # Deep ocean spot for TCG Anadolu Task Group
    carrier_wx = min(13000.0, ab_wx + 6800.0)
    carrier_wz = ab_wz - 1200.0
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

    # Compute Exact Landmark Coordinates: Summit, Kemer Town, Marina, and Viaduct!
    # 1. Tahtalı Dağı Highest Peak
    sr_i, sc_i = np.unravel_index(np.argmax(elev), elev.shape)
    sum_wx, sum_wz = rc_to_world(float(sr_i), float(sc_i), HM_RES)
    sum_wy = float(elev[sr_i, sc_i])

    # 2. Kemer Coastal Town (flat coastal zone z in [-3200..+1200], sdf_m in [140..700])
    best_km = 1e18
    kemer_rc = (int(HM_RES * 0.44), int(HM_RES * 0.56))
    for r in range(80, HM_RES - 80, 4):
        _, wz = rc_to_world(r, 0, HM_RES)
        if wz < -3200.0 or wz > 1200.0:
            continue
        for c in range(80, HM_RES - 80, 4):
            if sdf_m[r, c] < 140.0 or sdf_m[r, c] > 700.0:
                continue
            h_v = float(elev[r, c])
            if h_v < 2.5 or h_v > 26.0:
                continue
            sl = float(np.std(elev[r - 4 : r + 5, c - 4 : c + 5]))
            score = sl + abs(sdf_m[r, c] - 320.0) * 0.015 + abs(wz + 1200.0) * 0.002
            if score < best_km:
                best_km = score
                kemer_rc = (r, c)
    kem_wx, kem_wz = rc_to_world(kemer_rc[0], kemer_rc[1], HM_RES)
    kem_wy = float(elev[kemer_rc[0], kemer_rc[1]])

    # 3. Kemer Marina facing open Mediterranean East off kemer_town_pos (sdf_m ~ -45 m)
    best_mr = 1e18
    mar_rc = (kemer_rc[0], kemer_rc[1] + 10)
    for r in range(max(10, kemer_rc[0] - 25), min(HM_RES - 10, kemer_rc[0] + 25)):
        for c in range(kemer_rc[1], min(HM_RES - 10, kemer_rc[1] + 45)):
            if elev[r, c] >= -0.4:
                continue
            err = abs(sdf_m[r, c] + 45.0) + abs(r - kemer_rc[0]) * 0.35
            if err < best_mr:
                best_mr = err
                mar_rc = (r, c)
    mar_wx, mar_wz = rc_to_world(mar_rc[0], mar_rc[1], HM_RES)

    # 4. Monumental Coastal Viaduct Bridge crossing bay/headland with unobstructed N-S 1.5km fly-under corridor!
    best_vd = 1e18
    vd_rc = (int(HM_RES * 0.64), int(HM_RES * 0.58))
    for r in range(80, HM_RES - 80, 4):
        _, wz = rc_to_world(r, 0, HM_RES)
        if wz < 800.0 or wz > 4600.0:
            continue
        for c in range(470, min(HM_RES - 60, 680), 2):
            corridor = elev[max(0, r - 50) : min(HM_RES, r + 51), max(0, c - 3) : min(HM_RES, c + 4)]
            under = elev[max(0, r - 3) : min(HM_RES, r + 4), max(0, c - 10) : min(HM_RES, c + 11)]
            west_end = elev[max(0, r - 2) : min(HM_RES, r + 3), max(0, c - 11) : max(1, c - 6)]
            center_sea = elev[max(0, r - 2) : min(HM_RES, r + 3), max(0, c - 2) : min(HM_RES, c + 3)]
            if np.max(corridor) < 16.0 and np.max(under) < 20.0 and np.max(west_end) > 1.8 and np.min(center_sea) < 0.5:
                sc = float(np.max(corridor)) + abs(float(np.mean(west_end)) - 10.0) * 0.4
                if sc < best_vd:
                    best_vd = sc
                    vd_rc = (r, c)
    vd_wx, vd_wz = rc_to_world(vd_rc[0], vd_rc[1], HM_RES)

    # Air start pose looking NNE toward airbase, Kemer, Viaduct, and TCG Anadolu
    air_start_wx = ab_wx - 2800.0
    air_start_wz = ab_wz + 6200.0
    air_start_y = 1450.0
    air_start_yaw = -18.0

    print(f"Airbase plateau: ({ab_wx:.0f}, {runway_y:.1f}, {ab_wz:.0f})")
    print(f"TCG Anadolu:     ({carrier_wx:.0f}, 0.0, {carrier_wz:.0f})")
    print(f"Tahtali Summit:  ({sum_wx:.0f}, {sum_wy:.1f}, {sum_wz:.0f})")
    print(f"Kemer Town:      ({kem_wx:.0f}, {kem_wy:.1f}, {kem_wz:.0f})")
    print(f"Kemer Marina:    ({mar_wx:.0f}, 0.0, {mar_wz:.0f})")
    print(f"Coastal Viaduct: ({vd_wx:.0f}, 0.0, {vd_wz:.0f})")

    elev.astype(np.float32).tofile(OUT_DIR / "heightmap_f32.bin")
    h_min = float(elev.min())
    h_max = float(elev.max())
    norm16 = np.clip((elev - h_min) / max(1e-3, h_max - h_min), 0.0, 1.0)
    Image.fromarray((norm16 * 65535.0).astype(np.uint16)).save(OUT_DIR / "heightmap_1025.png")

    elev_2k = np.array(
        Image.fromarray(elev).resize((MAP_RES, MAP_RES), Image.BILINEAR),
        dtype=np.float32,
    )
    step_m = WORLD_SIZE / (MAP_RES - 1)
    dz_dy, dx_dy = np.gradient(elev_2k, step_m, step_m)
    nx = -dx_dy
    nz = -dz_dy
    ny = np.ones_like(nx)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx /= nlen
    ny /= nlen
    nz /= nlen
    norm_rgb = np.stack([
        (nx * 0.5 + 0.5) * 255.0,
        (-nz * 0.5 + 0.5) * 255.0,
        (ny * 0.5 + 0.5) * 255.0,
    ], axis=-1).clip(0, 255).astype(np.uint8)
    Image.fromarray(norm_rgb, mode="RGB").save(OUT_DIR / "normal_2k.png")

    sat_2k = np.asarray(sat_img.resize((MAP_RES, MAP_RES), Image.BILINEAR), dtype=np.float32) / 255.0
    slope = np.clip(1.0 - ny, 0.0, 1.0)
    rock = np.clip((slope - 0.16) * 4.5 + np.clip((elev_2k - 900.0) / 800.0, 0.0, 0.8), 0.0, 1.0)
    rock = ndimage.gaussian_filter(rock, sigma=1.4)
    green_dom = np.clip((sat_2k[:, :, 1] - sat_2k[:, :, 0] * 0.92) * 5.5 + 0.35, 0.0, 1.0)
    veg = np.where(elev_2k > 0.5, green_dom * (1.0 - rock * 0.8), 0.0)
    yy2, xx2 = np.mgrid[0:MAP_RES, 0:MAP_RES].astype(np.float32)
    wx2 = (xx2 / (MAP_RES - 1) - 0.5) * WORLD_SIZE
    wz2 = (yy2 / (MAP_RES - 1) - 0.5) * WORLD_SIZE
    ab_mask = np.clip(1.0 - np.hypot(np.maximum(0.0, np.abs(wx2 - ab_wx) - 240.0), np.maximum(0.0, np.abs(wz2 - ab_wz) - 1380.0)) / 120.0, 0.0, 1.0)
    coastal_sand = np.clip(1.0 - np.abs(elev_2k - 1.5) / 6.0, 0.0, 1.0)
    sand_or_pad = np.clip(np.maximum(coastal_sand * 0.7, ab_mask), 0.0, 1.0)
    water_depth = ndimage.gaussian_filter(np.clip(-elev_2k / 38.0, 0.0, 1.0), sigma=2.4)
    splat = np.stack([rock, veg, sand_or_pad, water_depth], axis=-1)
    Image.fromarray((splat * 255.0).clip(0, 255).astype(np.uint8), mode="RGBA").save(OUT_DIR / "splat_2k.png")

    if not reused_sat:
        sat_np = np.asarray(sat_img, dtype=np.float32)
        yy4, xx4 = np.mgrid[0:SAT_RES, 0:SAT_RES].astype(np.float32)
        wx4 = (xx4 / (SAT_RES - 1) - 0.5) * WORLD_SIZE
        wz4 = (yy4 / (SAT_RES - 1) - 0.5) * WORLD_SIZE
        pad4 = np.clip(1.0 - np.hypot(np.maximum(0.0, np.abs(wx4 - ab_wx) - 210.0), np.maximum(0.0, np.abs(wz4 - ab_wz) - 1350.0)) / 140.0, 0.0, 1.0)
        concrete = np.array([108.0, 110.0, 106.0], dtype=np.float32)
        sat_np = sat_np * (1.0 - pad4[:, :, None] * 0.82) + concrete * (pad4[:, :, None] * 0.82)
        sat_final = Image.fromarray(sat_np.clip(0, 255).astype(np.uint8), mode="RGB")
        sat_final.save(sat_path, quality=92)
    else:
        sat_final = sat_img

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
        "summit_pos": [round(sum_wx, 2), round(sum_wy, 2), round(sum_wz, 2)],
        "kemer_town_pos": [round(kem_wx, 2), round(kem_wy, 2), round(kem_wz, 2)],
        "marina_pos": [round(mar_wx, 2), 0.0, round(mar_wz, 2)],
        "viaduct_pos": [round(vd_wx, 2), 0.0, round(vd_wz, 2)],
        "viaduct_yaw_deg": 0.0,
    }
    (OUT_DIR / "terrain_meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")

    # Preview map with all landmarks plotted
    sat_prev = np.asarray(sat_final.resize((1025, 1025), Image.BILINEAR), dtype=np.float32)
    hillshade = np.clip((nx * (-0.5) + ny * 0.75 + nz * (-0.42)), 0.25, 1.15)
    hs_small = np.asarray(Image.fromarray((hillshade * 200).clip(0, 255).astype(np.uint8)).resize((1025, 1025))) / 200.0
    prev = sat_prev * hs_small[:, :, None]
    sea_mask_1k = elev < 0.0
    prev[sea_mask_1k] = prev[sea_mask_1k] * 0.45 + np.array([15.0, 62.0, 105.0]) * 0.55
    px_arr = np.asarray(Image.fromarray(prev.clip(0, 255).astype(np.uint8))).copy()
    markers = [
        (ab_wx, ab_wz, [50, 255, 100]),
        (carrier_wx, carrier_wz, [255, 70, 70]),
        (air_start_wx, air_start_wz, [255, 220, 40]),
        (sum_wx, sum_wz, [255, 255, 255]),
        (kem_wx, kem_wz, [255, 140, 40]),
        (mar_wx, mar_wz, [60, 210, 255]),
        (vd_wx, vd_wz, [255, 90, 240]),
    ]
    for mx, mz, col in markers:
        rr, cc_m = world_to_rc(mx, mz, HM_RES)
        r0, c0 = int(rr), int(cc_m)
        px_arr[max(0, r0 - 7):min(HM_RES, r0 + 7), max(0, c0 - 7):min(HM_RES, c0 + 7)] = col
    Image.fromarray(px_arr).save(PREVIEW_DIR / "terrain_preview_map.png")
    print("DONE! Updated terrain & landmark coordinates saved.")


if __name__ == "__main__":
    main()
