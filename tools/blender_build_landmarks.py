"""Build Turkish Open-World Landmarks + NEW Kemer Buildings Kit & Mediterranean Trees Kit in Blender 4.5 -> GLBs:
  1. viaduct.glb                 (580 m East-West Cable-Stayed Coastal Viaduct Bridge, deck +72 m, 204 m clear arch)
  2. marina.glb                  (Kemer L-breakwater, red-white lighthouse, stone promenade, pontoons, 14 detailed yachts)
  3. summit_radar.glb            (Tahtali 2,330 m mountain-cap platform, buttresses, 2 geodesic radomes, 36 m truss mast)
  4. escort_frigate.glb          (115 m Turkish Ada/TF-2000 Stealth Frigate + i-mast, VLS, Atmaca, 76mm, helipad, wake)
  5. kemer_buildings_kit.glb     (Villa_Mesh, Apartment_Mesh, Hotel_Mesh, Mosque_Landmark w/ 1.5m foundation skirts)
  6. mediterranean_trees_kit.glb (Pine_Tree_Mesh, Cypress_Tree_Mesh multi-material organic foliage)
"""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
TEX_DIR = ROOT / "assets" / "textures"
MOD_DIR = ROOT / "assets" / "models"
MOD_DIR.mkdir(parents=True, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_img(path: Path, cs="sRGB"):
    img = bpy.data.images.load(str(path), check_existing=True)
    try:
        img.colorspace_settings.name = cs
    except Exception:
        pass
    return img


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


def make_atlas_mat(name, rough=0.80, metal=0.05):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = load_img(TEX_DIR / "building_facade_atlas.png", "sRGB")
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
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
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=height)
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
    bmesh.ops.create_cone(bm, cap_ends=False, segments=8, radius1=radius, radius2=radius, depth=length)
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
    m_trim = make_mat("Viaduct_TrimConc", (0.58, 0.59, 0.58, 1.0), 0.82, 0.05)
    m_asph = make_mat("Viaduct_Asphalt", (0.16, 0.17, 0.18, 1.0), 0.90, 0.0)
    m_white = make_mat("Viaduct_Lines", (0.92, 0.92, 0.90, 1.0), 0.55, 0.0)
    m_steel = make_mat("Viaduct_Cables", (0.28, 0.30, 0.33, 1.0), 0.35, 0.85)
    m_lamp = make_mat("Viaduct_AmberLamp", (1.0, 0.75, 0.32, 1.0), 0.2, 0.0, (1.0, 0.74, 0.30, 1.0), 5.5)
    m_warn = make_mat("Viaduct_RedBeacon", (1.0, 0.14, 0.10, 1.0), 0.2, 0.0, (1.0, 0.15, 0.10, 1.0), 7.0)

    # Main 4-lane Deck + Box-girder Spine + Edge Parapets
    add_box("ViaductDeck", (580.0, 22.0, 2.6), (0.0, 0.0, 72.0), m_conc, root)
    add_box("ViaductGirderSpine", (580.0, 12.0, 2.2), (0.0, 0.0, 69.8), m_trim, root)
    add_box("ViaductRoadway", (580.0, 19.2, 0.16), (0.0, 0.0, 73.38), m_asph, root)
    for ybar in (-10.4, 10.4):
        add_box(f"BridgeBarrier_{int(ybar)}", (580.0, 1.1, 1.3), (0.0, ybar, 74.0), m_conc, root)
        add_box(f"BridgeRail_{int(ybar)}", (580.0, 0.16, 0.16), (0.0, ybar, 75.0), m_steel, root)
    for lx in range(-280, 282, 16):
        add_box(f"Dash_{lx}", (7.5, 0.35, 0.06), (float(lx), 0.0, 73.49), m_white, root)
    for rx in range(-260, 265, 24):
        add_box(f"DeckRib_{rx}", (1.2, 19.6, 0.8), (float(rx), 0.0, 70.3), m_trim, root)

    # Twin 128m A-Frame Cable-Stayed Pylons at x = -110m & x = +110m (204m open portal!)
    for pname, px in [("W", -110.0), ("E", 110.0)]:
        add_box(f"CaissonBase_{pname}", (16.0, 28.0, 32.0), (px, 0.0, -10.0), m_conc, root)
        for leg_s, ly_bot, ly_top in [("S", -11.5, -2.2), ("N", 11.5, 2.2)]:
            add_cable(f"PylonLeg_{pname}_{leg_s}", Vector((px, ly_bot, 4.0)), Vector((px, ly_top, 128.0)), 2.1, m_conc, root)
        add_box(f"PylonLowerBeam_{pname}", (6.5, 22.0, 4.0), (px, 0.0, 68.5), m_conc, root)
        add_box(f"PylonUpperBeam_{pname}", (5.5, 9.0, 4.2), (px, 0.0, 108.0), m_conc, root)
        add_box(f"PylonCrown_{pname}", (5.8, 7.0, 6.0), (px, 0.0, 127.0), m_conc, root)
        add_cyl(f"PylonBeacon_{pname}", 0.9, 0.9, 1.8, 12, (px, 0.0, 131.5), m_warn, root)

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
                        add_cyl(f"CableAnchor_{pname}_{si}_{int(d_sign)}_{int(edge_y)}", 0.42, 0.36, 1.4, 8, (tx, edge_y, 73.8), m_trim, root)

    for ax in (-275.0, -200.0, 200.0, 275.0):
        add_box(f"ApproachPier_{int(ax)}", (5.5, 16.0, 96.0), (ax, 0.0, 22.5), m_conc, root)

    for sx in range(-266, 267, 38):
        for sy in (-10.2, 10.2):
            add_cyl(f"LampPole_{sx}_{int(sy)}", 0.18, 0.12, 7.2, 6, (float(sx), sy, 77.5), m_steel, root)
            add_box(f"LampHead_{sx}_{int(sy)}", (1.4, 0.7, 0.35), (float(sx), sy * 0.92, 81.1), m_lamp, root)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "viaduct.glb"), export_format="GLB", export_yup=True)
    print("Exported upgraded viaduct.glb")


def build_marina():
    """Kemer Breakwater Marina: L-jetty, red-white lighthouse, stone promenade, floating pontoons & 14 detailed yachts."""
    clear_scene()
    root = bpy.data.objects.new("Marina_Root", None)
    bpy.context.collection.objects.link(root)

    m_rock = make_mat("Marina_Breakwater", (0.56, 0.54, 0.50, 1.0), 0.90, 0.0)
    m_pier = make_mat("Marina_Concrete", (0.76, 0.76, 0.74, 1.0), 0.78, 0.0)
    m_wood = make_mat("Marina_WoodDock", (0.48, 0.33, 0.21, 1.0), 0.78, 0.0)
    m_hull = make_mat("Marina_YachtWhite", (0.94, 0.95, 0.96, 1.0), 0.26, 0.1)
    m_navy = make_mat("Marina_YachtNavy", (0.10, 0.18, 0.32, 1.0), 0.28, 0.18)
    m_glass = make_mat("Marina_DarkGlass", (0.05, 0.10, 0.16, 1.0), 0.08, 0.3)
    m_red = make_mat("Marina_RedBand", (0.86, 0.12, 0.14, 1.0), 0.5, 0.0)
    m_roof = make_mat("Marina_Terracotta", (0.52, 0.27, 0.19, 1.0), 0.78, 0.0)
    m_palm = make_mat("Marina_PalmGreen", (0.16, 0.38, 0.14, 1.0), 0.80, 0.0)
    m_glow = make_mat("Marina_WarmLight", (1.0, 0.85, 0.45, 1.0), 0.2, 0.0, (1.0, 0.85, 0.42, 1.0), 6.0)

    # Outer L-shaped Breakwater Jetty + Harbor Stone Quay Promenade
    add_box("BreakwaterSouth", (310.0, 16.0, 14.0), (35.0, -80.0, -4.2), m_rock, root)
    add_box("BreakwaterSouthDeck", (306.0, 11.0, 0.8), (35.0, -80.0, 2.9), m_pier, root)
    add_box("BreakwaterEast", (16.0, 180.0, 14.0), (185.0, 6.0, -4.2), m_rock, root)
    add_box("BreakwaterEastDeck", (11.0, 176.0, 0.8), (185.0, 6.0, 2.9), m_pier, root)

    # Red-White Striped Lighthouse with Gallery Rail
    lh_x, lh_y = 185.0, 92.0
    add_cyl("LH_Base", 5.5, 5.5, 4.5, 16, (lh_x, lh_y, 2.5), m_pier, root)
    add_cyl("LH_Band1", 3.6, 3.2, 5.0, 16, (lh_x, lh_y, 7.2), m_hull, root)
    add_cyl("LH_Band2", 3.2, 2.8, 5.0, 16, (lh_x, lh_y, 12.2), m_red, root)
    add_cyl("LH_Band3", 2.8, 2.5, 4.0, 16, (lh_x, lh_y, 16.7), m_hull, root)
    add_cyl("LH_Gallery", 3.4, 3.4, 0.4, 16, (lh_x, lh_y, 18.6), m_pier, root)
    add_cyl("LH_Lantern", 2.2, 2.2, 2.6, 12, (lh_x, lh_y, 19.9), m_glow, root)
    add_cyl("LH_Cap", 2.8, 0.2, 2.2, 12, (lh_x, lh_y, 22.2), m_red, root)

    # Harbor Promenade Quay Apron with Planters, Palm Trees, Bollards & Club House
    add_box("QuayApron", (48.0, 168.0, 10.0), (-95.0, 0.0, -2.5), m_pier, root)
    add_box("PromenadeWalk", (14.0, 164.0, 0.4), (-78.0, 0.0, 2.7), m_wood, root)
    for by in range(-72, 74, 18):
        add_cyl(f"PromBollard_{by}", 0.22, 0.18, 1.3, 8, (-72.5, float(by), 3.3), m_glow, root)
        add_box(f"PlanterBox_{by}", (3.2, 3.2, 0.9), (-84.0, float(by), 3.1), m_pier, root)
        add_cyl(f"PalmTrunk_{by}", 0.32, 0.22, 5.5, 6, (-84.0, float(by), 6.1), m_wood, root)
        add_cyl(f"PalmCrown_{by}", 2.6, 0.4, 1.6, 7, (-84.0, float(by), 9.2), m_palm, root)

    add_box("ClubHouse", (18.0, 32.0, 7.5), (-98.0, -18.0, 6.2), m_hull, root)
    add_box("ClubRoof", (20.0, 34.0, 2.2), (-98.0, -18.0, 11.0), m_roof, root)
    add_box("ClubWindows", (18.3, 24.0, 2.2), (-98.0, -18.0, 7.0), m_glow, root)
    add_box("ClubCanopy", (7.0, 26.0, 0.3), (-86.0, -18.0, 5.4), m_red, root)

    # 3 Timber Marina Pontoons + 14 Detailed Two-Tier Luxury Yachts & Sailboats
    yacht_idx = 0
    for py in [-34.0, 6.0, 46.0]:
        add_box(f"Pontoon_{int(py)}", (145.0, 4.2, 1.4), (10.0, py, 0.35), m_wood, root)
        for ix, yx in enumerate([-40.0, -10.0, 20.0, 50.0, 76.0]):
            if yacht_idx >= 14:
                break
            side = 1.0 if (ix % 2 == 0) else -1.0
            yc_y = py + side * 12.5
            # Mooring finger pier
            add_box(f"Finger_{yacht_idx}", (1.8, 12.0, 0.8), (yx - 3.6, py + side * 7.5, 0.45), m_wood, root)
            bm_y = bmesh.new()
            ret = bmesh.ops.create_cone(bm_y, cap_ends=True, segments=12, radius1=2.5, radius2=0.35, depth=17.5)
            bmesh.ops.rotate(bm_y, cent=(0, 0, 0), matrix=Euler((math.radians(-90 * side), 0, 0)).to_matrix(), verts=ret["verts"])
            bmesh.ops.scale(bm_y, vec=(1.0, 1.0, 0.45), verts=ret["verts"])
            ymesh = bpy.data.meshes.new(f"YachtHull_{yacht_idx}")
            bm_y.to_mesh(ymesh)
            bm_y.free()
            yo = bpy.data.objects.new(f"Yacht_{yacht_idx}", ymesh)
            bpy.context.collection.objects.link(yo)
            yo.location = Vector((yx, yc_y, 0.72))
            yo.data.materials.append(m_navy if yacht_idx % 3 == 0 else m_hull)
            yo.parent = root
            # Teak aft deck + main deckhouse + tinted windshield + flybridge + radar arch
            add_box(f"YachtTeak_{yacht_idx}", (3.2, 5.2, 0.25), (yx, yc_y - side * 4.5, 1.35), m_wood, root)
            add_box(f"YachtDeckhouse_{yacht_idx}", (3.1, 8.2, 1.5), (yx, yc_y - side * 0.8, 1.95), m_hull, root)
            add_box(f"YachtGlass_{yacht_idx}", (3.25, 6.2, 0.85), (yx, yc_y - side * 0.2, 2.05), m_glass, root)
            add_box(f"YachtFlybridge_{yacht_idx}", (2.4, 4.8, 1.0), (yx, yc_y - side * 1.4, 3.0), m_hull, root)
            if yacht_idx % 2 == 0:
                add_cyl(f"YachtMast_{yacht_idx}", 0.12, 0.07, 13.5, 6, (yx, yc_y, 8.8), m_hull, root)
            else:
                add_box(f"YachtRadarArch_{yacht_idx}", (2.6, 0.45, 1.2), (yx, yc_y - side * 2.2, 3.9), m_hull, root)
            yacht_idx += 1

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "marina.glb"), export_format="GLB", export_yup=True)
    print("Exported upgraded marina.glb")


def build_summit_radar():
    """Tahtali 2,330m Summit Radar Station: deep 14m battered retaining bunker/plinth (z=-12..+2m), buttresses, 2 geodesic radomes, 36m mast."""
    clear_scene()
    root = bpy.data.objects.new("SummitRadar_Root", None)
    bpy.context.collection.objects.link(root)

    m_conc = make_mat("Summit_Concrete", (0.31, 0.32, 0.34, 1.0), 0.92, 0.0)
    m_plinth = make_mat("Summit_BunkerRock", (0.27, 0.28, 0.30, 1.0), 0.94, 0.0)
    m_dome = make_mat("Summit_RadomeWhite", (0.92, 0.93, 0.94, 1.0), 0.34, 0.05)
    m_bldg = make_mat("Summit_OpsWall", (0.34, 0.36, 0.39, 1.0), 0.72, 0.22)
    m_steel = make_mat("Summit_SteelMast", (0.76, 0.18, 0.16, 1.0), 0.45, 0.65)
    m_warn = make_mat("Summit_RedBeacon", (1.0, 0.12, 0.08, 1.0), 0.2, 0.0, (1.0, 0.12, 0.08, 1.0), 8.0)
    m_hel = make_mat("Summit_HelipadYellow", (0.95, 0.78, 0.12, 1.0), 0.55, 0.0)
    m_win = make_mat("Summit_WarmWin", (1.0, 0.80, 0.36, 1.0), 0.2, 0.0, (1.0, 0.78, 0.32, 1.0), 5.0)

    # Deep 14m battered concrete retaining plinth/bunker (z = -12.5 .. +2.0m) flared at bottom so summit never overhangs cliff edges!
    bm_pl = bmesh.new()
    v_bot = [bm_pl.verts.new(p) for p in [(-33.0, -29.0, -12.5), (33.0, -29.0, -12.5), (33.0, 29.0, -12.5), (-33.0, 29.0, -12.5)]]
    v_top = [bm_pl.verts.new(p) for p in [(-28.0, -24.0, 2.0), (28.0, -24.0, 2.0), (28.0, 24.0, 2.0), (-28.0, 24.0, 2.0)]]
    for j in range(4):
        jn = (j + 1) % 4
        bm_pl.faces.new((v_bot[j], v_bot[jn], v_top[jn], v_top[j]))
    bm_pl.faces.new(list(reversed(v_bot)))
    bm_pl.faces.new(v_top)
    bmesh.ops.recalc_face_normals(bm_pl, faces=bm_pl.faces)
    pm = bpy.data.meshes.new("SummitRetainingBase")
    bm_pl.to_mesh(pm)
    bm_pl.free()
    po = bpy.data.objects.new("SummitRetainingBase", pm)
    bpy.context.collection.objects.link(po)
    po.data.materials.append(m_plinth)
    po.parent = root

    add_box("SummitBunkerApron", (57.0, 49.0, 0.6), (0.0, 0.0, 2.1), m_conc, root)
    for bx in (-24.0, -8.0, 8.0, 24.0):
        add_box(f"RetainingButtress_{int(bx)}", (2.6, 54.0, 15.0), (bx, 0.0, -5.5), m_bldg, root)

    # Deep helipad pier extending to z = -12.5m so helipad anchors cleanly into mountain slope
    add_box("HelipadDeck", (24.0, 24.0, 14.5), (-36.0, 0.0, -5.4), m_plinth, root)
    add_box("HelipadApron", (24.6, 24.6, 0.4), (-36.0, 0.0, 1.85), m_conc, root)
    add_cyl("HelipadCircle", 9.0, 9.0, 0.15, 24, (-36.0, 0.0, 2.05), m_hel, root)
    add_box("Helipad_H1", (1.2, 6.2, 0.18), (-38.2, 0.0, 2.10), m_dome, root)
    add_box("Helipad_H2", (1.2, 6.2, 0.18), (-33.8, 0.0, 2.10), m_dome, root)
    add_box("Helipad_HBar", (4.4, 1.2, 0.18), (-36.0, 0.0, 2.10), m_dome, root)

    add_box("OpsBuilding", (26.0, 14.0, 8.5), (-4.0, -12.0, 6.2), m_bldg, root)
    add_box("OpsRoofHVAC", (10.0, 6.0, 1.6), (-4.0, -12.0, 11.2), m_conc, root)
    add_box("OpsWindows", (22.0, 14.3, 2.5), (-4.0, -12.0, 7.2), m_win, root)

    add_cyl("RadomePedestal1", 6.8, 6.8, 6.0, 20, (12.0, 8.0, 5.0), m_conc, root)
    add_cyl("RadomeCollar1", 7.2, 7.2, 0.8, 20, (12.0, 8.0, 8.2), m_bldg, root)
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

    add_cyl("CommMastTower", 2.8, 0.9, 36.0, 8, (22.0, -14.0, 20.0), m_steel, root, smooth=False)
    for mz in (14.0, 22.0, 30.0):
        add_box(f"MastPlatform_{int(mz)}", (3.8, 3.8, 0.4), (22.0, -14.0, mz), m_bldg, root)
    add_cyl("MicrowaveDrum1", 2.2, 2.2, 1.4, 16, (22.0, -12.0, 28.0), m_dome, root, (90.0, 0.0, 0.0))
    add_cyl("MicrowaveDrum2", 1.7, 1.7, 1.2, 16, (20.2, -14.0, 22.5), m_dome, root, (0.0, 90.0, 0.0))
    add_cyl("AviationBeaconTop", 0.9, 0.9, 1.8, 12, (22.0, -14.0, 38.6), m_warn, root)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "summit_radar.glb"), export_format="GLB", export_yup=True)
    print("Exported upgraded summit_radar.glb")


def build_escort_frigate():
    """115m Ada-Class / TF-2000 Stealth Escort Frigate (+Y forward -> -Z in Godot) + stern foam wake."""
    clear_scene()
    root = bpy.data.objects.new("Frigate_Root", None)
    bpy.context.collection.objects.link(root)

    m_hull = make_mat("Frigate_HullGrey", (0.40, 0.44, 0.49, 1.0), 0.58, 0.25)
    m_deck = make_mat("Frigate_DeckDark", (0.20, 0.22, 0.25, 1.0), 0.78, 0.12)
    m_glass = make_mat("Frigate_BridgeGlass", (0.04, 0.08, 0.13, 1.0), 0.10, 0.3)
    m_white = make_mat("Frigate_LineWhite", (0.90, 0.92, 0.94, 1.0), 0.45, 0.05)
    m_red = bpy.data.materials.new("Frigate_TurkishFlag")
    m_red.use_nodes = True
    nt_ff = m_red.node_tree
    bsdf_ff = nt_ff.nodes["Principled BSDF"]
    t_ff = nt_ff.nodes.new("ShaderNodeTexImage")
    t_ff.image = load_img(TEX_DIR / "tcg_flag.png", "sRGB")
    t_ff.extension = "EXTEND"
    nt_ff.links.new(t_ff.outputs["Color"], bsdf_ff.inputs["Base Color"])
    bsdf_ff.inputs["Roughness"].default_value = 0.72
    bsdf_ff.inputs["Metallic"].default_value = 0.0
    m_wake = make_mat("Frigate_WakeFoam", (0.86, 0.92, 0.96, 1.0), 0.65, 0.0, alpha=0.58)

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
        pts = [(-hw_d, y, zd), (hw_d, y, zd), (hw_w, y, 2.2), (hw_w * 0.78, y, -4.2), (-hw_w * 0.78, y, -4.2), (-hw_w, y, 2.2)]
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

    add_box("HelipadDeck", (11.2, 24.0, 0.4), (0.0, -45.0, 5.05), m_deck, root)
    add_cyl("HelipadMark", 4.2, 4.2, 0.1, 20, (0.0, -45.0, 5.26), m_white, root)
    add_box("HangarBlock", (11.8, 22.0, 6.4), (0.0, -21.0, 8.2), m_hull, root)
    add_cyl("GokdenizCIWS", 1.3, 1.0, 1.8, 10, (0.0, -28.0, 12.2), m_white, root)
    add_box("BridgeBlock", (12.4, 24.0, 8.2), (0.0, 4.0, 9.6), m_hull, root)
    add_box("BridgeWings", (15.4, 3.6, 1.2), (0.0, 12.5, 11.4), m_hull, root)
    add_box("BridgeWindows", (12.7, 5.0, 1.8), (0.0, 13.8, 12.2), m_glass, root)
    add_box("MainMast", (5.5, 8.0, 13.5), (0.0, 3.0, 20.4), m_hull, root)
    add_box("MainRadarArray", (4.5, 1.4, 2.2), (0.0, 3.0, 28.0), m_white, root)
    add_box("AftMast", (4.2, 5.5, 9.5), (0.0, -15.0, 16.0), m_hull, root)
    # Turkish Naval Ensign Flag with [0..1] UVs on both sides
    bm_ff = bmesh.new()
    uv_ff = bm_ff.loops.layers.uv.verify()
    fv = [
        bm_ff.verts.new((-0.04, -15.0, 20.9)), bm_ff.verts.new((-0.04, -18.6, 20.9)),
        bm_ff.verts.new((-0.04, -18.6, 23.1)), bm_ff.verts.new((-0.04, -15.0, 23.1)),
        bm_ff.verts.new((0.04, -15.0, 20.9)), bm_ff.verts.new((0.04, -18.6, 20.9)),
        bm_ff.verts.new((0.04, -18.6, 23.1)), bm_ff.verts.new((0.04, -15.0, 23.1)),
    ]
    ff1 = bm_ff.faces.new((fv[0], fv[1], fv[2], fv[3]))
    for lp, uv in zip(ff1.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
        lp[uv_ff].uv = uv
    ff2 = bm_ff.faces.new((fv[5], fv[4], fv[7], fv[6]))
    for lp, uv in zip(ff2.loops, [(1.0, 0.0), (0.0, 0.0), (0.0, 1.0), (1.0, 1.0)]):
        lp[uv_ff].uv = uv
    bmesh.ops.recalc_face_normals(bm_ff, faces=bm_ff.faces)
    ff_m = bpy.data.meshes.new("TurkishFlag")
    bm_ff.to_mesh(ff_m)
    bm_ff.free()
    ff_o = bpy.data.objects.new("TurkishFlag", ff_m)
    bpy.context.collection.objects.link(ff_o)
    ff_o.data.materials.append(m_red)
    ff_o.parent = root

    # Atmaca Anti-Ship Missile Canister Launchers + MIDLAS VLS + 76mm Stealth Naval Gun
    for sx in (-1.0, 1.0):
        add_box(f"AtmacaLauncher_{int(sx)}", (2.2, 4.5, 1.4), (sx * 2.4, -7.5, 11.8), m_deck, root, (26.0, 0.0, sx * 30.0))
    add_box("VLS_Deck", (5.6, 8.5, 0.6), (0.0, 24.0, 6.4), m_deck, root)
    add_cyl("BowGunTurret", 2.2, 1.4, 2.0, 8, (0.0, 36.0, 7.2), m_hull, root)
    add_cyl("BowGunBarrel", 0.18, 0.14, 5.2, 8, (0.0, 39.2, 7.5), m_deck, root, (80.0, 0.0, 0.0))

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
    print("Exported upgraded escort_frigate.glb")


def _add_uv_box(bm: bmesh.types.BMesh, uv_layer, cx, cy, z0, sx, sy, sz, mat_idx,
                u_range=(0.0, 1.0), v_range=(0.0, 1.0), u_tiles=1.0, v_tiles=1.0):
    """Add an axis-aligned box with clean per-face UVs mapped into a building_facade_atlas.png region."""
    hx, hy = sx * 0.5, sy * 0.5
    x0, x1 = cx - hx, cx + hx
    y0, y1 = cy - hy, cy + hy
    z1 = z0 + sz
    p = [
        Vector((x0, y0, z0)), Vector((x1, y0, z0)), Vector((x1, y1, z0)), Vector((x0, y1, z0)),
        Vector((x0, y0, z1)), Vector((x1, y0, z1)), Vector((x1, y1, z1)), Vector((x0, y1, z1)),
    ]
    verts = [bm.verts.new(pt) for pt in p]
    quads = [
        (0, 1, 5, 4),  # -Y front
        (2, 3, 7, 6),  # +Y back
        (1, 2, 6, 5),  # +X right
        (3, 0, 4, 7),  # -X left
        (4, 5, 6, 7),  # +Z top
        (3, 2, 1, 0),  # -Z bottom
    ]
    u0, u1 = u_range
    v0, v1 = v_range
    du, dv = u1 - u0, v1 - v0
    for q_idx, q in enumerate(quads):
        f = bm.faces.new([verts[i] for i in q])
        f.material_index = mat_idx
        for lp, (su, sv) in zip(f.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
            ut = su * u_tiles
            vt = sv * v_tiles
            uu_frac = ut if ut <= 1.0 else (ut % 1.0)
            vv_frac = vt if vt <= 1.0 else (vt % 1.0)
            if ut >= 1.0 and abs(uu_frac) < 1e-4:
                uu_frac = 1.0
            if vt >= 1.0 and abs(vv_frac) < 1e-4:
                vv_frac = 1.0
            uu = u0 + uu_frac * du
            vv = v0 + vv_frac * dv
            lp[uv_layer].uv = (min(u1, max(u0, uu)), min(v1, max(v0, vv)))


def _add_uv_pitched_roof(bm: bmesh.types.BMesh, uv_layer, cx, cy, z_eave, sx, sy, ridge_h, mat_roof, mat_wall,
                         u_range=(0.51, 0.66), v_range=(0.26, 0.49)):
    """Add gabled/hipped Mediterranean terracotta roof with overhangs mapped to chosen roof tile zone."""
    hx, hy = sx * 0.5, sy * 0.5
    u0, u1 = u_range
    v0, v1 = v_range
    um = (u0 + u1) * 0.5
    ui0 = u0 + (u1 - u0) * 0.14
    ui1 = u1 - (u1 - u0) * 0.14

    p_fl = bm.verts.new((cx - hx, cy - hy, z_eave))
    p_fr = bm.verts.new((cx + hx, cy - hy, z_eave))
    p_br = bm.verts.new((cx + hx, cy + hy, z_eave))
    p_bl = bm.verts.new((cx - hx, cy + hy, z_eave))
    r_l = bm.verts.new((cx - hx * 0.72, cy, z_eave + ridge_h))
    r_r = bm.verts.new((cx + hx * 0.72, cy, z_eave + ridge_h))

    roof_faces = [
        ((p_fl, p_fr, r_r, r_l), [(u0, v0), (u1, v0), (ui1, v1), (ui0, v1)]),
        ((p_br, p_bl, r_l, r_r), [(u0, v0), (u1, v0), (ui1, v1), (ui0, v1)]),
        ((p_fr, p_br, r_r), [(u0, v0), (u1, v0), (um, v1)]),
        ((p_bl, p_fl, r_l), [(u0, v0), (u1, v0), (um, v1)]),
    ]
    for verts, uvs in roof_faces:
        f = bm.faces.new(verts)
        f.material_index = mat_roof
        for lp, uv in zip(f.loops, uvs):
            lp[uv_layer].uv = uv
    f_bot = bm.faces.new((p_bl, p_br, p_fr, p_fl))
    f_bot.material_index = mat_wall
    for lp in f_bot.loops:
        lp[uv_layer].uv = (0.05, 0.95)


def _finalize_kit_obj(name: str, bm: bmesh.types.BMesh, mats_list: list, smooth_layer=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table()
    smooth_flags = [bool(f[smooth_layer]) for f in bm.faces] if smooth_layer is not None else None
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth_flags is not None and len(smooth_flags) == len(mesh.polygons):
        for poly, flag in zip(mesh.polygons, smooth_flags):
            poly.use_smooth = flag
    for m in mats_list:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector((0.0, 0.0, 0.0))
    return obj


def _split_sharp_smooth_edges(bm: bmesh.types.BMesh, smooth_layer, angle_deg: float = 45.0):
    """Split >angle_deg edges on smooth-flagged faces so curved domes/cylinders keep crisp caps."""
    thresh = math.radians(angle_deg)
    to_split = []
    for e in bm.edges:
        if e.is_boundary:
            continue
        if any(f[smooth_layer] for f in e.link_faces) and e.calc_face_angle(0.0) > thresh:
            to_split.append(e)
    if to_split:
        bmesh.ops.split_edges(bm, edges=to_split)


def build_kemer_buildings_kit():
    """Export NEW assets/models/kemer_buildings_kit.glb with exact names:
    Villa_Mesh, Apartment_Mesh, Hotel_Mesh, Mosque_Landmark (all w/ 1.5m foundation skirts below z=0).
    """
    clear_scene()
    m_atlas = make_atlas_mat("Kemer_FacadeAtlas", rough=0.82, metal=0.04)
    m_trim = make_mat("Kemer_LimestoneTrim", (0.86, 0.83, 0.77, 1.0), 0.80, 0.0)
    m_dark_rail = make_mat("Kemer_BalconyIron", (0.14, 0.15, 0.17, 1.0), 0.55, 0.45)
    m_gold = make_mat("Kemer_MosqueGold", (0.90, 0.72, 0.22, 1.0), 0.24, 0.86)
    kit_mats = [m_atlas, m_trim, m_dark_rail, m_gold]

    # 1. Villa_Mesh (12x10m, z=-1.5..+9.8m)
    bm_v = bmesh.new()
    uv_v = bm_v.loops.layers.uv.verify()
    _add_uv_box(bm_v, uv_v, 0.0, 0.0, -1.5, 12.2, 10.2, 1.65, 0, (0.02, 0.48), (0.02, 0.20))
    _add_uv_box(bm_v, uv_v, 0.0, 0.0, 0.15, 11.6, 9.6, 6.4, 0, (0.02, 0.48), (0.52, 0.98))
    # Protruding Stone Balcony Slab, Iron Railings & Porch Columns
    _add_uv_box(bm_v, uv_v, 0.0, -5.2, 3.2, 6.4, 1.6, 0.30, 1)
    _add_uv_box(bm_v, uv_v, 0.0, -5.9, 3.5, 6.4, 0.14, 0.85, 2)
    _add_uv_box(bm_v, uv_v, -2.6, -5.6, 0.15, 0.45, 0.45, 3.05, 1)
    _add_uv_box(bm_v, uv_v, 2.6, -5.6, 0.15, 0.45, 0.45, 3.05, 1)
    _add_uv_pitched_roof(bm_v, uv_v, 0.0, 0.0, 6.55, 12.8, 10.8, 2.9, 0, 1, u_range=(0.51, 0.66))
    _add_uv_box(bm_v, uv_v, 3.2, 1.8, 7.6, 0.9, 0.9, 2.2, 1)
    _finalize_kit_obj("Villa_Mesh", bm_v, kit_mats)

    # 2. Apartment_Mesh (16x12m, z=-1.5..+16.5m)
    bm_a = bmesh.new()
    uv_a = bm_a.loops.layers.uv.verify()
    _add_uv_box(bm_a, uv_a, 0.0, 0.0, -1.5, 16.4, 12.4, 1.70, 0, (0.02, 0.48), (0.02, 0.20))
    _add_uv_box(bm_a, uv_a, 0.0, 0.0, 0.20, 15.8, 11.8, 3.4, 0, (0.02, 0.48), (0.24, 0.48))
    _add_uv_box(bm_a, uv_a, 0.0, 0.0, 3.60, 15.4, 11.4, 9.8, 0, (0.02, 0.48), (0.52, 0.98))
    # Wrap-around Architectural Balcony Slabs + Iron Balustrade Rails
    for bz in (3.5, 6.8, 10.1):
        _add_uv_box(bm_a, uv_a, 0.0, -6.1, bz, 16.2, 1.4, 0.28, 1)
        _add_uv_box(bm_a, uv_a, 0.0, -6.7, bz + 0.28, 16.2, 0.14, 0.78, 2)
        _add_uv_box(bm_a, uv_a, 0.0, 6.1, bz, 16.2, 1.4, 0.28, 1)
        _add_uv_box(bm_a, uv_a, 0.0, 6.7, bz + 0.28, 16.2, 0.14, 0.78, 2)
    _add_uv_pitched_roof(bm_a, uv_a, 0.0, 0.0, 13.4, 16.8, 12.8, 3.1, 0, 1, u_range=(0.67, 0.83))
    _finalize_kit_obj("Apartment_Mesh", bm_a, kit_mats)

    # 3. Hotel_Mesh (25x17m, z=-1.5..+22.0m)
    bm_h = bmesh.new()
    uv_h = bm_h.loops.layers.uv.verify()
    _add_uv_box(bm_h, uv_h, 0.0, 0.0, -1.5, 25.4, 17.4, 2.0, 0, (0.02, 0.48), (0.02, 0.20))
    _add_uv_box(bm_h, uv_h, 0.0, 0.0, 0.50, 24.8, 16.8, 3.8, 0, (0.02, 0.48), (0.24, 0.48))
    _add_uv_box(bm_h, uv_h, 0.0, 0.0, 4.30, 24.0, 16.0, 14.2, 0, (0.52, 0.98), (0.52, 0.98))
    for bz in (4.2, 7.1, 10.0, 12.9, 15.8):
        _add_uv_box(bm_h, uv_h, 0.0, 0.0, bz, 25.2, 17.2, 0.34, 1)
        _add_uv_box(bm_h, uv_h, 0.0, -8.52, bz + 0.34, 25.2, 0.14, 0.65, 2)
        _add_uv_box(bm_h, uv_h, 0.0, 8.52, bz + 0.34, 25.2, 0.14, 0.65, 2)
    for px in (-12.0, 0.0, 12.0):
        for py in (-8.1, 8.1):
            _add_uv_box(bm_h, uv_h, px, py, 0.5, 1.8, 1.4, 18.2, 1)
    _add_uv_box(bm_h, uv_h, 0.0, 0.0, 18.5, 25.6, 17.6, 0.9, 0, (0.84, 0.99), (0.26, 0.48))
    _add_uv_box(bm_h, uv_h, 0.0, 0.0, 19.4, 11.0, 7.5, 2.2, 0, (0.52, 0.98), (0.80, 0.98))
    _add_uv_pitched_roof(bm_h, uv_h, 0.0, 0.0, 21.6, 12.0, 8.4, 1.8, 0, 1, u_range=(0.51, 0.66))
    _finalize_kit_obj("Hotel_Mesh", bm_h, kit_mats)

    # 4. Mosque_Landmark — unmistakable Ottoman coastal mosque (smooth domes, drums, minaret shafts/spires)
    bm_m = bmesh.new()
    uv_m = bm_m.loops.layers.uv.verify()
    smooth_m = bm_m.faces.layers.int.new("smooth_flag")
    # Courtyard Stone Plinth (26x26m, z=-2.0..+0.8m) + Low Courtyard Perimeter Walls & Entrance Portico
    _add_uv_box(bm_m, uv_m, 0.0, 0.0, -2.0, 26.0, 26.0, 2.8, 0, (0.02, 0.48), (0.02, 0.20))
    for wy in (-12.4, 12.4):
        _add_uv_box(bm_m, uv_m, 0.0, wy, 0.8, 25.6, 0.9, 1.4, 1)
    for wx in (-12.4, 12.4):
        _add_uv_box(bm_m, uv_m, wx, 0.0, 0.8, 0.9, 25.6, 1.4, 1)
    # Entrance Portico Arcade on front (-Y)
    _add_uv_box(bm_m, uv_m, 0.0, -9.2, 0.8, 12.0, 3.2, 4.4, 0, (0.51, 0.74), (0.02, 0.24))
    for px in (-4.8, -1.6, 1.6, 4.8):
        _add_uv_box(bm_m, uv_m, px, -10.5, 0.8, 0.8, 0.8, 4.4, 1)
    for px in (-3.2, 0.0, 3.2):
        ret_pd = bmesh.ops.create_uvsphere(bm_m, u_segments=14, v_segments=10, radius=1.45)
        bmesh.ops.scale(bm_m, vec=(1.0, 1.0, 0.65), verts=ret_pd["verts"])
        bmesh.ops.translate(bm_m, vec=(px, -9.2, 5.3), verts=ret_pd["verts"])
        for v in ret_pd["verts"]:
            for f in v.link_faces:
                f.material_index = 0
                f[smooth_m] = 1
                for lp in f.loops:
                    lp[uv_m].uv = (0.88, 0.12)

    # Main Prayer Hall Cube (16x16x10.0m) mapped to Mosque Limestone & Arched Windows
    _add_uv_box(bm_m, uv_m, 0.0, 0.0, 0.8, 16.0, 16.0, 10.0, 0, (0.51, 0.74), (0.02, 0.24))
    for cx in (-7.8, 7.8):
        for cy in (-7.8, 7.8):
            _add_uv_box(bm_m, uv_m, cx, cy, 0.8, 1.8, 1.8, 10.4, 1)

    # Cylindrical Clerestory Drum + Large Central Lead Dome (r=6.52m) + Gold Alem Finial
    ret_dr = bmesh.ops.create_cone(bm_m, cap_ends=True, segments=28, radius1=6.52, radius2=6.38, depth=2.4)
    bmesh.ops.translate(bm_m, vec=(0.0, 0.0, 11.9), verts=ret_dr["verts"])
    for v in ret_dr["verts"]:
        for f in v.link_faces:
            f.material_index = 1
            f[smooth_m] = 1

    ret_d = bmesh.ops.create_uvsphere(bm_m, u_segments=28, v_segments=16, radius=6.46)
    bmesh.ops.scale(bm_m, vec=(1.0, 1.0, 0.82), verts=ret_d["verts"])
    bmesh.ops.translate(bm_m, vec=(0.0, 0.0, 13.05), verts=ret_d["verts"])
    for v in ret_d["verts"]:
        for f in v.link_faces:
            f.material_index = 0
            f[smooth_m] = 1
            for lp in f.loops:
                lp[uv_m].uv = (0.88, 0.12)

    # 4 Distinct Cascading Half-Domes flanking Central Drum
    for sx, sy in [(-6.2, 0.0), (6.2, 0.0), (0.0, -6.2), (0.0, 6.2)]:
        ret_sd = bmesh.ops.create_uvsphere(bm_m, u_segments=16, v_segments=10, radius=3.1)
        bmesh.ops.scale(bm_m, vec=(1.0, 1.0, 0.78), verts=ret_sd["verts"])
        bmesh.ops.translate(bm_m, vec=(sx, sy, 10.8), verts=ret_sd["verts"])
        for v in ret_sd["verts"]:
            for f in v.link_faces:
                f.material_index = 0
                f[smooth_m] = 1
                for lp in f.loops:
                    lp[uv_m].uv = (0.88, 0.12)

    # Gold Alem Finial atop Main Dome
    _add_uv_box(bm_m, uv_m, 0.0, 0.0, 18.2, 0.34, 0.34, 2.8, 3)

    # Twin Slender Turkish Pencil Minarets (with twin serefe balconies & tall conical lead spires)
    for mx in (-10.4, 10.4):
        my = -8.2
        _add_uv_box(bm_m, uv_m, mx, my, 0.8, 3.0, 3.0, 6.2, 1)
        ret_sh = bmesh.ops.create_cone(bm_m, cap_ends=True, segments=16, radius1=1.20, radius2=0.92, depth=20.0)
        bmesh.ops.translate(bm_m, vec=(mx, my, 17.0), verts=ret_sh["verts"])
        for v in ret_sh["verts"]:
            for f in v.link_faces:
                f.material_index = 1
                f[smooth_m] = 1
        # Twin Serefe Balconies with crisp overhang rings
        for bz in (17.2, 23.2):
            ret_bal = bmesh.ops.create_cone(bm_m, cap_ends=True, segments=16, radius1=1.72, radius2=1.62, depth=0.75)
            bmesh.ops.translate(bm_m, vec=(mx, my, bz), verts=ret_bal["verts"])
            for v in ret_bal["verts"]:
                for f in v.link_faces:
                    f.material_index = 1
                    f[smooth_m] = 1
        # Conical lead spire + gold spire alem
        ret_sp = bmesh.ops.create_cone(bm_m, cap_ends=True, segments=16, radius1=0.98, radius2=0.06, depth=6.2)
        bmesh.ops.translate(bm_m, vec=(mx, my, 30.0), verts=ret_sp["verts"])
        for v in ret_sp["verts"]:
            for f in v.link_faces:
                f.material_index = 0
                f[smooth_m] = 1
                for lp in f.loops:
                    lp[uv_m].uv = (0.88, 0.12)
        _add_uv_box(bm_m, uv_m, mx, my, 33.1, 0.20, 0.20, 1.8, 3)

    bmesh.ops.recalc_face_normals(bm_m, faces=bm_m.faces)
    _split_sharp_smooth_edges(bm_m, smooth_m, angle_deg=45.0)
    _finalize_kit_obj("Mosque_Landmark", bm_m, kit_mats, smooth_layer=smooth_m)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "kemer_buildings_kit.glb"), export_format="GLB", export_yup=True)
    print("Exported new kemer_buildings_kit.glb (Villa_Mesh, Apartment_Mesh, Hotel_Mesh, Mosque_Landmark)")


def _add_contact_shadow_disc(bm: bmesh.types.BMesh, radius: float, z_pos: float = 0.08, segs: int = 8, mat_i: int = 4):
    """Flat slightly crowned circular AO contact shadow disc so trees sit grounded with cast_shadow=OFF."""
    v_ctr = bm.verts.new((0.0, 0.0, z_pos + 0.006))
    rim = []
    for k in range(segs):
        ang = (k / float(segs)) * math.tau
        rim.append(bm.verts.new((math.cos(ang) * radius, math.sin(ang) * radius, z_pos - 0.004)))
    for k in range(segs):
        kn = (k + 1) % segs
        f = bm.faces.new((v_ctr, rim[k], rim[kn]))
        f.material_index = mat_i


def _add_stone_pine_umbrella(bm: bmesh.types.BMesh, cx: float, cy: float, z_bot: float, z_mid: float, z_top: float,
                             r_rim: float, segs: int, mat_i: int, seed: float, two_ring: bool = True):
    """Sculpted low-poly Mediterranean stone-pine umbrella crown (32 tris if two_ring, 16 tris if single)."""
    v_bot = bm.verts.new((cx, cy, z_bot))
    v_top = bm.verts.new((cx, cy, z_top))
    rim_ring = []
    sh_ring = []
    for k in range(segs):
        ang = (k / float(segs)) * math.tau
        lobe = 1.0 + 0.10 * math.sin(ang * 3.0 + seed) + 0.06 * math.cos(ang * 5.0 - seed)
        z_und = 0.16 * math.sin(ang * 3.0 + seed * 1.4)
        rx = cx + math.cos(ang) * r_rim * lobe
        ry = cy + math.sin(ang) * r_rim * lobe
        rim_ring.append(bm.verts.new((rx, ry, z_mid + z_und)))
        if two_ring:
            sx = cx + math.cos(ang) * r_rim * 0.66 * lobe
            sy = cy + math.sin(ang) * r_rim * 0.66 * lobe
            sz = z_mid + (z_top - z_mid) * 0.62 + z_und * 0.55
            sh_ring.append(bm.verts.new((sx, sy, sz)))

    for k in range(segs):
        kn = (k + 1) % segs
        f_under = bm.faces.new((v_bot, rim_ring[kn], rim_ring[k]))
        f_under.material_index = mat_i
        if two_ring:
            f_skirt = bm.faces.new((rim_ring[k], rim_ring[kn], sh_ring[kn], sh_ring[k]))
            f_skirt.material_index = mat_i
            f_cap = bm.faces.new((sh_ring[k], sh_ring[kn], v_top))
            f_cap.material_index = mat_i
        else:
            f_cap = bm.faces.new((rim_ring[k], rim_ring[kn], v_top))
            f_cap.material_index = mat_i


def _add_cypress_tier(bm: bmesh.types.BMesh, cx: float, cy: float, z_bot: float, z_belly: float, z_top: float,
                      r_belly: float, segs: int, mat_i: int, seed: float, cap_bottom: bool = True):
    """Sculpted 7-segment tapered flame-cypress tier (14 tris with bottom cap, 7 tris top spire)."""
    v_top = bm.verts.new((cx, cy, z_top))
    v_bot = bm.verts.new((cx, cy, z_bot)) if cap_bottom else None
    ring = []
    for k in range(segs):
        ang = (k / float(segs)) * math.tau
        lobe = 1.0 + 0.08 * math.sin(ang * 3.0 + seed)
        ring.append(bm.verts.new((
            cx + math.cos(ang) * r_belly * lobe,
            cy + math.sin(ang) * r_belly * lobe,
            z_belly + 0.14 * math.cos(ang * 2.0 + seed),
        )))
    for k in range(segs):
        kn = (k + 1) % segs
        f_top = bm.faces.new((ring[k], ring[kn], v_top))
        f_top.material_index = mat_i
        if cap_bottom:
            f_bot = bm.faces.new((v_bot, ring[kn], ring[k]))
            f_bot.material_index = mat_i


def build_mediterranean_trees_kit():
    """Export 9x lighter smooth assets/models/mediterranean_trees_kit.glb:
    Pine_Tree_Mesh (~68 tris) & Cypress_Tree_Mesh (~56 tris), each with Tree_BaseShadow contact disc.
    """
    clear_scene()
    m_bark = make_mat("Tree_Bark", (0.24, 0.16, 0.10, 1.0), 0.94, 0.0)
    m_pine_a = make_mat("Tree_PineDark", (0.055, 0.145, 0.048, 1.0), 0.90, 0.0)
    m_pine_b = make_mat("Tree_PineOlive", (0.085, 0.185, 0.062, 1.0), 0.88, 0.0)
    m_cyp = make_mat("Tree_Cypress", (0.042, 0.115, 0.045, 1.0), 0.90, 0.0)
    m_base_shadow = make_mat("Tree_BaseShadow", (0.14, 0.15, 0.10, 1.0), 0.98, 0.0)
    tree_mats = [m_bark, m_pine_a, m_pine_b, m_cyp, m_base_shadow]

    # 1. Pine_Tree_Mesh: 6-sided trunk (12 tris) + 2 stacked 8-seg sculpted umbrella crowns (32 + 16 tris) + tucked root flare (8 tris) = 68 tris
    bm_p = bmesh.new()
    ret_tr = bmesh.ops.create_cone(bm_p, cap_ends=False, segments=6, radius1=0.62, radius2=0.24, depth=12.0)
    bmesh.ops.translate(bm_p, vec=(0.0, 0.0, 5.05), verts=ret_tr["verts"])
    for v in ret_tr["verts"]:
        for f in v.link_faces:
            f.material_index = 0

    _add_stone_pine_umbrella(bm_p, 0.0, 0.0, z_bot=10.2, z_mid=11.0, z_top=13.0, r_rim=4.4, segs=8, mat_i=1, seed=0.4, two_ring=True)
    _add_stone_pine_umbrella(bm_p, 0.45, -0.35, z_bot=12.3, z_mid=12.8, z_top=14.4, r_rim=2.85, segs=8, mat_i=2, seed=2.1, two_ring=False)
    _add_contact_shadow_disc(bm_p, radius=0.95, z_pos=0.06, segs=8, mat_i=4)

    bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces)
    sharp_p = [e for e in bm_p.edges if not e.is_boundary and e.calc_face_angle(0.0) > math.radians(68.0)]
    if sharp_p:
        bmesh.ops.split_edges(bm_p, edges=sharp_p)
    pine_obj = _finalize_kit_obj("Pine_Tree_Mesh", bm_p, tree_mats)
    for poly in pine_obj.data.polygons:
        poly.use_smooth = True

    # 2. Cypress_Tree_Mesh: 6-sided trunk (12 tris) + 3 tapered 7-seg flame tiers (14 + 14 + 7 = 35 tris) + 9-seg contact shadow (9 tris) = 56 tris
    bm_c = bmesh.new()
    ret_ct = bmesh.ops.create_cone(bm_c, cap_ends=False, segments=6, radius1=0.44, radius2=0.18, depth=5.6)
    bmesh.ops.translate(bm_c, vec=(0.0, 0.0, 1.85), verts=ret_ct["verts"])
    for v in ret_ct["verts"]:
        for f in v.link_faces:
            f.material_index = 0

    _add_cypress_tier(bm_c, 0.0, 0.0, z_bot=3.3, z_belly=4.8, z_top=9.6, r_belly=1.62, segs=7, mat_i=3, seed=0.5, cap_bottom=True)
    _add_cypress_tier(bm_c, 0.08, -0.06, z_bot=7.6, z_belly=9.4, z_top=14.4, r_belly=1.36, segs=7, mat_i=3, seed=2.2, cap_bottom=True)
    _add_cypress_tier(bm_c, -0.04, 0.04, z_bot=10.8, z_belly=11.1, z_top=19.0, r_belly=0.76, segs=7, mat_i=3, seed=4.1, cap_bottom=False)
    _add_contact_shadow_disc(bm_c, radius=0.65, z_pos=0.06, segs=9, mat_i=4)

    bmesh.ops.recalc_face_normals(bm_c, faces=bm_c.faces)
    sharp_c = [e for e in bm_c.edges if not e.is_boundary and e.calc_face_angle(0.0) > math.radians(68.0)]
    if sharp_c:
        bmesh.ops.split_edges(bm_c, edges=sharp_c)
    cyp_obj = _finalize_kit_obj("Cypress_Tree_Mesh", bm_c, tree_mats)
    for poly in cyp_obj.data.polygons:
        poly.use_smooth = True

    pine_tris = sum(len(p.vertices) - 2 for p in pine_obj.data.polygons)
    cyp_tris = sum(len(p.vertices) - 2 for p in cyp_obj.data.polygons)
    print(f"Tree kit poly count -> Pine_Tree_Mesh: {pine_tris} tris, Cypress_Tree_Mesh: {cyp_tris} tris")

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "mediterranean_trees_kit.glb"), export_format="GLB", export_yup=True)
    print("Exported new mediterranean_trees_kit.glb (Pine_Tree_Mesh, Cypress_Tree_Mesh)")


if __name__ == "__main__":
    build_viaduct()
    build_marina()
    build_summit_radar()
    build_escort_frigate()
    build_kemer_buildings_kit()
    build_mediterranean_trees_kit()
