"""Build 4 detailed Turkish open-world landmarks in Blender 4.5 -> GLBs:
  1. viaduct.glb         (580 m East-West Cable-Stayed Coastal Viaduct Bridge, deck at +72 m, 204 m clear arch!)
  2. marina.glb          (Kemer L-breakwater, red-white lighthouse, floating pontoons, 14 moored yachts)
  3. summit_radar.glb    (Tahtali 2,330 m mountain-cap concrete platform, 2 geodesic radomes, 36 m lattice mast, helipad)
  4. escort_frigate.glb  (115 m Turkish Ada/TF-2000 Stealth Frigate + 76 mm turret, VLS, helipad, wake)
"""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
MOD_DIR = ROOT / "assets" / "models"
MOD_DIR.mkdir(parents=True, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, rough=0.65, metal=0.15, emit=None, emit_s=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if alpha < 0.99:
        m.blend_method = "BLEND" if hasattr(m, "blend_method") else "HASHED"
        b.inputs["Alpha"].default_value = alpha
    if emit and "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = emit
        b.inputs["Emission Strength"].default_value = emit_s
    return m


def add_box(name, size, loc, mat, parent, rot_deg=(0, 0, 0)):
    bm = bmesh.new()
    ret = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=ret["verts"])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def add_cyl(name, r1, r2, height, segs, loc, mat, parent, rot_deg=(0, 0, 0), smooth=True):
    bm = bmesh.new()
    ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=height)
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def add_cable(name, p0: Vector, p1: Vector, radius: float, mat, parent):
    dv = p1 - p0
    length = dv.length
    if length < 0.1:
        return None
    mid = (p0 + p1) * 0.5
    q = Vector((0, 0, 1)).rotation_difference(dv.normalized()).to_euler()
    bm = bmesh.new()
    ret = bmesh.ops.create_cone(bm, cap_ends=False, segments=8, radius1=radius, radius2=radius, depth=length)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = mid
    obj.rotation_euler = q
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def build_viaduct():
    """East-West 580m cable-stayed viaduct bridge (X = -290..+290, deck Z = +72m, 204m open fly-under!)."""
    clear_scene()
    root = bpy.data.objects.new("Viaduct_Root", None)
    bpy.context.collection.objects.link(root)

    m_conc = make_mat("Viaduct_Concrete", (0.72, 0.72, 0.70, 1.0), 0.85, 0.0)
    m_asph = make_mat("Viaduct_Asphalt", (0.16, 0.17, 0.18, 1.0), 0.90, 0.0)
    m_white = make_mat("Viaduct_Lines", (0.92, 0.92, 0.90, 1.0), 0.55, 0.0)
    m_steel = make_mat("Viaduct_Cables", (0.28, 0.30, 0.33, 1.0), 0.35, 0.85)
    m_lamp = make_mat("Viaduct_AmberLamp", (1.0, 0.75, 0.32, 1.0), 0.2, 0.0, (1.0, 0.74, 0.30, 1.0), 5.5)
    m_warn = make_mat("Viaduct_RedBeacon", (1.0, 0.14, 0.10, 1.0), 0.2, 0.0, (1.0, 0.15, 0.10, 1.0), 7.0)

    # Main 4-lane Deck (x=-290..+290, y=-11..+11, z=+72)
    add_box("ViaductDeck", (580.0, 22.0, 2.8), (0.0, 0.0, 72.0), m_conc, root)
    add_box("ViaductRoadway", (580.0, 19.2, 0.16), (0.0, 0.0, 73.46), m_asph, root)
    for ybar in (-10.4, 10.4):
        add_box(f"BridgeBarrier_{int(ybar)}", (580.0, 1.1, 1.3), (0.0, ybar, 74.1), m_conc, root)
    # Center dashed highway stripe
    for lx in range(-280, 282, 16):
        add_box(f"Dash_{lx}", (7.5, 0.35, 0.06), (float(lx), 0.0, 73.57), m_white, root)

    # Twin 128m A-Frame Cable-Stayed Pylons at x = -110m & x = +110m (204m open portal!)
    for pname, px in [("W", -110.0), ("E", 110.0)]:
        # Wide submerged caisson pier extending to -26m depth so zero float
        add_box(f"CaissonBase_{pname}", (16.0, 28.0, 32.0), (px, 0.0, -10.0), m_conc, root)
        for leg_s, ly_bot, ly_top in [("S", -11.5, -2.2), ("N", 11.5, 2.2)]:
            p0 = Vector((px, ly_bot, 4.0))
            p1 = Vector((px, ly_top, 128.0))
            add_cable(f"PylonLeg_{pname}_{leg_s}", p0, p1, 2.1, m_conc, root)
        # Deck crossbeam & upper pylon tie beam + pinnacle cap
        add_box(f"PylonLowerBeam_{pname}", (6.5, 22.0, 4.0), (px, 0.0, 68.5), m_conc, root)
        add_box(f"PylonUpperBeam_{pname}", (5.5, 9.0, 4.2), (px, 0.0, 108.0), m_conc, root)
        add_box(f"PylonCrown_{pname}", (5.8, 7.0, 6.0), (px, 0.0, 127.0), m_conc, root)
        add_cyl(f"PylonBeacon_{pname}", 0.9, 0.9, 1.8, 12, (px, 0.0, 131.5), m_warn, root)

        # Stay Cables fanning symmetrically both directions along deck edges
        for si, off_x in enumerate([24.0, 40.0, 56.0, 72.0, 88.0]):
            top_z = 112.0 + si * 3.0
            for d_sign in (-1.0, 1.0):
                tx = px + d_sign * off_x
                if abs(tx) < 282.0:
                    for edge_y in (-9.4, 9.4):
                        add_cable(
                            f"Cable_{pname}_{si}_{int(d_sign)}_{int(edge_y)}",
                            Vector((px, edge_y * 0.25, top_z)),
                            Vector((tx, edge_y, 73.5)),
                            0.18,
                            m_steel,
                            root,
                        )

    # Approach Piers at x = +-200, +-275 extending -26m deep
    for ax in (-275.0, -200.0, 200.0, 275.0):
        add_box(f"ApproachPier_{int(ax)}", (5.5, 16.0, 96.0), (ax, 0.0, 22.5), m_conc, root)

    # Warm Amber Streetlamps every 38m along deck
    for sx in range(-266, 267, 38):
        for sy in (-10.2, 10.2):
            add_cyl(f"LampPole_{sx}_{int(sy)}", 0.18, 0.12, 7.2, 6, (float(sx), sy, 77.5), m_steel, root)
            add_box(f"LampHead_{sx}_{int(sy)}", (1.4, 0.7, 0.35), (float(sx), sy * 0.92, 81.1), m_lamp, root)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "viaduct.glb"), export_format="GLB", export_yup=True)
    print("Exported viaduct.glb")


def build_marina():
    """Kemer Breakwater Marina: L-jetty, red-white lighthouse, floating pontoons & 14 moored yachts."""
    clear_scene()
    root = bpy.data.objects.new("Marina_Root", None)
    bpy.context.collection.objects.link(root)

    m_rock = make_mat("Marina_Breakwater", (0.56, 0.54, 0.50, 1.0), 0.90, 0.0)
    m_pier = make_mat("Marina_Concrete", (0.76, 0.76, 0.74, 1.0), 0.78, 0.0)
    m_wood = make_mat("Marina_WoodDock", (0.48, 0.33, 0.21, 1.0), 0.78, 0.0)
    m_hull = make_mat("Marina_YachtWhite", (0.94, 0.95, 0.96, 1.0), 0.28, 0.1)
    m_glass = make_mat("Marina_DarkGlass", (0.06, 0.10, 0.15, 1.0), 0.12, 0.2)
    m_red = make_mat("Marina_RedBand", (0.86, 0.12, 0.14, 1.0), 0.5, 0.0)
    m_roof = make_mat("Marina_Terracotta", (0.72, 0.29, 0.18, 1.0), 0.72, 0.0)
    m_glow = make_mat("Marina_WarmLight", (1.0, 0.85, 0.45, 1.0), 0.2, 0.0, (1.0, 0.85, 0.42, 1.0), 6.0)

    # Outer L-shaped Concrete/Stone Breakwater Jetty (x=-120..+185, turning North y=-80..+90)
    add_box("BreakwaterSouth", (310.0, 16.0, 14.0), (35.0, -80.0, -4.2), m_rock, root)
    add_box("BreakwaterSouthDeck", (306.0, 11.0, 0.8), (35.0, -80.0, 2.9), m_pier, root)
    add_box("BreakwaterEast", (16.0, 180.0, 14.0), (185.0, 6.0, -4.2), m_rock, root)
    add_box("BreakwaterEastDeck", (11.0, 176.0, 0.8), (185.0, 6.0, 2.9), m_pier, root)

    # Red-White Striped Lighthouse at Pier Tip (x=185, y=94)
    lh_x, lh_y = 185.0, 92.0
    add_cyl("LH_Base", 5.5, 5.5, 4.5, 16, (lh_x, lh_y, 2.5), m_pier, root)
    add_cyl("LH_Band1", 3.6, 3.2, 5.0, 16, (lh_x, lh_y, 7.2), m_hull, root)
    add_cyl("LH_Band2", 3.2, 2.8, 5.0, 16, (lh_x, lh_y, 12.2), m_red, root)
    add_cyl("LH_Band3", 2.8, 2.5, 4.0, 16, (lh_x, lh_y, 16.7), m_hull, root)
    add_cyl("LH_Lantern", 2.2, 2.2, 2.6, 12, (lh_x, lh_y, 19.8), m_glow, root)
    add_cyl("LH_Cap", 2.8, 0.2, 2.2, 12, (lh_x, lh_y, 22.1), m_red, root)

    # Harbor Master Club House on Landward Quay
    add_box("QuayApron", (45.0, 160.0, 10.0), (-95.0, 0.0, -2.5), m_pier, root)
    add_box("ClubHouse", (18.0, 32.0, 7.5), (-96.0, -18.0, 6.2), m_hull, root)
    add_box("ClubRoof", (20.0, 34.0, 2.2), (-96.0, -18.0, 11.0), m_roof, root)
    add_box("ClubWindows", (18.3, 24.0, 2.2), (-96.0, -18.0, 7.0), m_glow, root)

    # 3 Timber Marina Pontoons inside Sheltered Basin + 14 Moored Yachts
    yacht_idx = 0
    for py in [-34.0, 6.0, 46.0]:
        add_box(f"Pontoon_{int(py)}", (145.0, 4.2, 1.4), (10.0, py, 0.35), m_wood, root)
        for ix, yx in enumerate([-40.0, -10.0, 20.0, 50.0, 76.0]):
            if yacht_idx >= 14:
                break
            side = 1.0 if (ix % 2 == 0) else -1.0
            yc_y = py + side * 12.5
            # Sleek pointed white yacht hull + dark cabin + tall white mast
            bm_y = bmesh.new()
            ret = bmesh.ops.create_cone(bm_y, cap_ends=True, segments=10, radius1=2.4, radius2=0.4, depth=17.0)
            bmesh.ops.rotate(bm_y, cent=(0, 0, 0), matrix=Euler((math.radians(-90 * side), 0, 0)).to_matrix(), verts=ret["verts"])
            bmesh.ops.scale(bm_y, vec=(1.0, 1.0, 0.42), verts=ret["verts"])
            ymesh = bpy.data.meshes.new(f"YachtHull_{yacht_idx}")
            bm_y.to_mesh(ymesh)
            bm_y.free()
            yo = bpy.data.objects.new(f"Yacht_{yacht_idx}", ymesh)
            bpy.context.collection.objects.link(yo)
            yo.location = Vector((yx, yc_y, 0.7))
            yo.data.materials.append(m_hull)
            yo.parent = root
            add_box(f"YachtCabin_{yacht_idx}", (2.6, 7.0, 1.8), (yx, yc_y - side * 1.0, 1.8), m_glass, root)
            if yacht_idx % 2 == 0:
                add_cyl(f"YachtMast_{yacht_idx}", 0.12, 0.08, 13.0, 6, (yx, yc_y, 8.2), m_hull, root)
            yacht_idx += 1

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "marina.glb"), export_format="GLB", export_yup=True)
    print("Exported marina.glb")


def build_summit_radar():
    """Tahtali 2,330m Summit Radar Station: concrete apron extending -22m into peak, 2 geodesic radomes, 36m mast."""
    clear_scene()
    root = bpy.data.objects.new("SummitRadar_Root", None)
    bpy.context.collection.objects.link(root)

    m_conc = make_mat("Summit_Concrete", (0.34, 0.36, 0.38, 1.0), 0.90, 0.0)
    m_dome = make_mat("Summit_RadomeWhite", (0.94, 0.95, 0.96, 1.0), 0.34, 0.05)
    m_bldg = make_mat("Summit_OpsWall", (0.34, 0.36, 0.39, 1.0), 0.70, 0.25)
    m_steel = make_mat("Summit_SteelMast", (0.76, 0.18, 0.16, 1.0), 0.45, 0.65)
    m_warn = make_mat("Summit_RedBeacon", (1.0, 0.12, 0.08, 1.0), 0.2, 0.0, (1.0, 0.12, 0.08, 1.0), 8.0)
    m_hel = make_mat("Summit_HelipadYellow", (0.95, 0.78, 0.12, 1.0), 0.55, 0.0)
    m_win = make_mat("Summit_WarmWin", (1.0, 0.80, 0.36, 1.0), 0.2, 0.0, (1.0, 0.78, 0.32, 1.0), 5.0)

    # Massive terraced foundation retaining skirt extending -22m downward into mountain ridge
    add_box("SummitRetainingBase", (56.0, 48.0, 25.0), (0.0, 0.0, -10.5), m_conc, root)
    add_box("HelipadDeck", (24.0, 24.0, 22.0), (-36.0, 0.0, -9.2), m_conc, root)
    add_cyl("HelipadCircle", 9.0, 9.0, 0.15, 24, (-36.0, 0.0, 1.85), m_hel, root)

    # Main Operations / Teleferik Control Building
    add_box("OpsBuilding", (26.0, 14.0, 8.5), (-4.0, -12.0, 6.2), m_bldg, root)
    add_box("OpsWindows", (22.0, 14.3, 2.5), (-4.0, -12.0, 7.2), m_win, root)

    # Primary Large Geodesic Radome (r=9.0m) + Secondary Radome (r=5.5m)
    add_cyl("RadomePedestal1", 6.8, 6.8, 6.0, 20, (12.0, 8.0, 5.0), m_conc, root)
    bm_d1 = bmesh.new()
    bmesh.ops.create_icosphere(bm_d1, subdivisions=3, radius=8.8)
    dm1 = bpy.data.meshes.new("GeodesicRadome_Main")
    bm_d1.to_mesh(dm1)
    bm_d1.free()
    o1 = bpy.data.objects.new("GeodesicRadome_Main", dm1)
    bpy.context.collection.objects.link(o1)
    o1.location = Vector((12.0, 8.0, 14.8))
    o1.data.materials.append(m_dome)
    o1.parent = root

    add_cyl("RadomePedestal2", 4.2, 4.2, 5.0, 18, (-12.0, 11.0, 4.5), m_conc, root)
    bm_d2 = bmesh.new()
    bmesh.ops.create_icosphere(bm_d2, subdivisions=2, radius=5.4)
    dm2 = bpy.data.meshes.new("GeodesicRadome_Aux")
    bm_d2.to_mesh(dm2)
    bm_d2.free()
    o2 = bpy.data.objects.new("GeodesicRadome_Aux", dm2)
    bpy.context.collection.objects.link(o2)
    o2.location = Vector((-12.0, 11.0, 11.2))
    o2.data.materials.append(m_dome)
    o2.parent = root

    # 36m Red-Painted Aviation Radar & Microwave Lattice Mast + Bright Red Strobe Beacon
    add_cyl("CommMastTower", 2.8, 0.9, 36.0, 8, (22.0, -14.0, 20.0), m_steel, root, smooth=False)
    add_cyl("MicrowaveDrum1", 2.2, 2.2, 1.4, 16, (22.0, -12.0, 28.0), m_dome, root, (90.0, 0.0, 0.0))
    add_cyl("AviationBeaconTop", 0.9, 0.9, 1.8, 12, (22.0, -14.0, 38.6), m_warn, root)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "summit_radar.glb"), export_format="GLB", export_yup=True)
    print("Exported summit_radar.glb")


def build_escort_frigate():
    """115m Ada-Class / TF-2000 Stealth Escort Frigate (+Y forward -> -Z in Godot) + stern foam wake."""
    clear_scene()
    root = bpy.data.objects.new("Frigate_Root", None)
    bpy.context.collection.objects.link(root)

    m_hull = make_mat("Frigate_HullGrey", (0.40, 0.44, 0.49, 1.0), 0.58, 0.25)
    m_deck = make_mat("Frigate_DeckDark", (0.20, 0.22, 0.25, 1.0), 0.78, 0.12)
    m_glass = make_mat("Frigate_BridgeGlass", (0.04, 0.08, 0.13, 1.0), 0.10, 0.3)
    m_white = make_mat("Frigate_LineWhite", (0.90, 0.92, 0.94, 1.0), 0.45, 0.05)
    m_red = make_mat("Frigate_FlagRed", (0.82, 0.08, 0.12, 1.0), 0.65, 0.0)
    m_wake = make_mat("Frigate_WakeFoam", (0.86, 0.92, 0.96, 1.0), 0.65, 0.0, alpha=0.58)

    # Faceted Tumblehome Stealth Hull (y = -57.5 stern .. +57.5 bow)
    bm_h = bmesh.new()
    secs = [
        (-57.5, 5.8, 6.2, 4.8),
        (-32.0, 7.2, 7.6, 5.0),
        (5.0,   7.5, 7.8, 5.6),
        (32.0,  5.6, 6.2, 6.2),
        (49.0,  2.4, 3.0, 7.0),
        (57.5,  0.15, 0.4, 7.8),
    ]
    rings = []
    for y, hw_d, hw_w, zd in secs:
        pts = [
            (-hw_d, y, zd),
            (hw_d, y, zd),
            (hw_w, y, 2.2),
            (hw_w * 0.78, y, -4.2),
            (-hw_w * 0.78, y, -4.2),
            (-hw_w, y, 2.2),
        ]
        rings.append([bm_h.verts.new(p) for p in pts])
    for i in range(len(rings) - 1):
        for j in range(6):
            jn = (j + 1) % 6
            bm_h.faces.new((rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]))
    bm_h.faces.new(rings[0])
    bm_h.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm_h, faces=bm_h.faces)
    hmesh = bpy.data.meshes.new("FrigateHull")
    bm_h.to_mesh(hmesh)
    bm_h.free()
    ho = bpy.data.objects.new("FrigateHull", hmesh)
    bpy.context.collection.objects.link(ho)
    ho.data.materials.append(m_hull)
    ho.parent = root

    # Helipad Aft Deck + Hangar + Tumblehome Stealth Superstructure & Twin Masts
    add_box("HelipadDeck", (11.2, 24.0, 0.4), (0.0, -45.0, 5.05), m_deck, root)
    add_cyl("HelipadMark", 4.2, 4.2, 0.1, 20, (0.0, -45.0, 5.26), m_white, root)
    add_box("HangarBlock", (11.8, 22.0, 6.4), (0.0, -21.0, 8.2), m_hull, root)
    add_box("BridgeBlock", (12.4, 24.0, 8.2), (0.0, 4.0, 9.6), m_hull, root)
    add_box("BridgeWindows", (12.7, 5.0, 1.8), (0.0, 13.8, 12.2), m_glass, root)
    add_box("MainMast", (5.5, 8.0, 13.5), (0.0, 3.0, 20.4), m_hull, root)
    add_box("MainRadarArray", (4.5, 1.4, 2.2), (0.0, 3.0, 28.0), m_white, root)
    add_box("AftMast", (4.2, 5.5, 9.5), (0.0, -15.0, 16.0), m_hull, root)
    add_box("TurkishFlag", (0.1, 3.6, 2.2), (0.0, -15.0, 22.0), m_red, root)

    # VLS Vertical Launch System + 76mm Stealth Naval Gun Turret at Bow
    add_box("VLS_Deck", (5.6, 8.5, 0.6), (0.0, 24.0, 6.4), m_deck, root)
    add_cyl("BowGunTurret", 2.2, 1.4, 2.0, 8, (0.0, 36.0, 7.2), m_hull, root)
    add_cyl("BowGunBarrel", 0.18, 0.14, 5.2, 8, (0.0, 39.2, 7.5), m_deck, root, (80.0, 0.0, 0.0))

    # Sculpted Stern Sea Wake quad with exact [0..1] UVs for feathered wave shader
    bm_w = bmesh.new()
    uv_lay = bm_w.loops.layers.uv.new("UVMap")
    v0 = bm_w.verts.new((-4.5, -56.0, 0.22))
    v1 = bm_w.verts.new((4.5, -56.0, 0.22))
    v2 = bm_w.verts.new((12.5, -165.0, 0.22))
    v3 = bm_w.verts.new((-12.5, -165.0, 0.22))
    face_w = bm_w.faces.new((v0, v1, v2, v3))
    for loop, uv_co in zip(face_w.loops, [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]):
        loop[uv_lay].uv = uv_co
    wmesh = bpy.data.meshes.new("FrigateWake")
    bm_w.to_mesh(wmesh)
    bm_w.free()
    wo = bpy.data.objects.new("FrigateWake", wmesh)
    bpy.context.collection.objects.link(wo)
    wo.data.materials.append(m_wake)
    wo.parent = root

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "escort_frigate.glb"), export_format="GLB", export_yup=True)
    print("Exported escort_frigate.glb")


if __name__ == "__main__":
    build_viaduct()
    build_marina()
    build_summit_radar()
    build_escort_frigate()
