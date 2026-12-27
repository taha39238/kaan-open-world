"""Build Upgraded Coastal Airbase, Target Drone, Gökdoğan, NEW Bozdoğan & NEW Aggressor Jet in Blender 4.5 -> GLBs.

Orientation convention:
  - Blender +Y is forward (nose) -> exports as Godot -Z forward (export_yup=True).
  - Blender +Z is up -> Godot +Y up.
"""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
TEX_DIR = ROOT / "assets" / "textures"
MOD_DIR = ROOT / "assets" / "models"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, rough=0.55, metal=0.2, emit=None, emit_s=0.0, alpha=1.0):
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


def build_has_shelter(idx, loc_xyz, mat_conc, mat_door, mat_dark, mat_yellow, mat_led, parent):
    """Build hollow arched concrete Hardened Aircraft Shelter (HAS) opening East (+X) with interior bay details."""
    w, d, h = 28.0, 38.0, 11.5
    wall_t = 1.6
    n_arc = 14
    bm = bmesh.new()

    # Build thick hollow arched vault along X = [-d/2 .. +d/2] (rear wall closed at -d/2, open mouth at +d/2!)
    rings_x = [-d * 0.5, d * 0.5]
    outer_rings, inner_rings = [], []
    for lx in rings_x:
        ro, ri = [], []
        for k in range(n_arc + 1):
            ang = math.pi * (1.0 - k / float(n_arc))
            co, sn = -math.cos(ang), max(0.0, math.sin(ang))
            ro.append(bm.verts.new((lx, co * (w * 0.5), sn * h)))
            ri.append(bm.verts.new((lx, co * (w * 0.5 - wall_t), max(0.0, sn * (h - wall_t)))))
        outer_rings.append(ro)
        inner_rings.append(ri)

    for k in range(n_arc):
        # Outer barrel shell
        bm.faces.new((outer_rings[0][k], outer_rings[0][k + 1], outer_rings[1][k + 1], outer_rings[1][k]))
        # Inner vault ceiling
        bm.faces.new((inner_rings[0][k], inner_rings[1][k], inner_rings[1][k + 1], inner_rings[0][k + 1]))
        # Front mouth arch thickness face (+X)
        bm.faces.new((outer_rings[1][k], outer_rings[1][k + 1], inner_rings[1][k + 1], inner_rings[1][k]))
        # Rear arch thickness face (-X)
        bm.faces.new((outer_rings[0][k], inner_rings[0][k], inner_rings[0][k + 1], outer_rings[0][k + 1]))

    # Cap base feet of the arch sides
    bm.faces.new((outer_rings[0][0], inner_rings[0][0], inner_rings[1][0], outer_rings[1][0]))
    bm.faces.new((outer_rings[0][-1], outer_rings[1][-1], inner_rings[1][-1], inner_rings[0][-1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"HAS_{idx}")
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    ho = bpy.data.objects.new(f"Hangar_HAS_{idx}", mesh)
    bpy.context.collection.objects.link(ho)
    ho.location = Vector(loc_xyz)
    ho.data.materials.append(mat_conc)
    ho.parent = parent

    # Rear blast wall solid cap & floor slab
    add_box(f"HASRearWall_{idx}", (1.4, w - 1.2, h - 0.5), (loc_xyz[0] - d * 0.5 + 0.7, loc_xyz[1], (h - 0.5) * 0.5), mat_conc, parent)
    add_box(f"HASFloor_{idx}", (d, w - 2.0, 0.16), (loc_xyz[0], loc_xyz[1], 0.08), mat_dark, parent)
    # Yellow centerline taxi stripe inside open hangar bay
    add_box(f"HASTaxiLine_{idx}", (d - 2.0, 0.45, 0.06), (loc_xyz[0], loc_xyz[1], 0.18), mat_yellow, parent)
    # Overhead warm bay lights & steel support ribs inside hangar
    for rx in (-10.0, 0.0, 10.0):
        add_box(f"HASBayLight_{idx}_{int(rx)}", (3.2, 1.2, 0.25), (loc_xyz[0] + rx, loc_xyz[1], h - 2.1), mat_led, parent)
    add_box(f"HASToolRack_{idx}", (5.0, 1.6, 2.1), (loc_xyz[0] - 8.0, loc_xyz[1] - 9.8, 1.1), mat_yellow, parent)

    # Open blast doors slid cleanly to the sides on bays 0, 2, 4; closed on 1, 3
    if idx in (0, 2, 4):
        for sgn in (-1.0, 1.0):
            add_box(f"HASOpenDoor_{idx}_{int(sgn)}", (1.1, 9.5, 7.6), (loc_xyz[0] + d * 0.5 + 0.6, loc_xyz[1] + sgn * 14.5, 3.8), mat_door, parent)
    else:
        add_box(f"HASDoor_{idx}", (0.9, 24.0, 7.6), (loc_xyz[0] + d * 0.5 + 0.4, loc_xyz[1], 3.8), mat_door, parent)


def build_static_kaan_parked(name, loc_xyz, mat_jet, mat_glass, parent, yaw_deg=90.0):
    holder = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(holder)
    holder.parent = parent
    holder.location = Vector(loc_xyz)
    holder.rotation_euler = Euler((0, 0, math.radians(yaw_deg)), "XYZ")

    add_cyl(f"{name}_Fuse", 1.1, 0.25, 19.0, 10, (0.0, 0.0, 1.5), mat_jet, holder, (-90.0, 0.0, 0.0))
    add_box(f"{name}_Canopy", (0.9, 3.2, 0.75), (0.0, 4.2, 2.2), mat_glass, holder)
    bm_w = bmesh.new()
    pts = [(-6.6, -2.5, 1.45), (0.0, 3.0, 1.45), (6.6, -2.5, 1.45), (6.6, -4.0, 1.45), (-6.6, -4.0, 1.45)]
    vt = [bm_w.verts.new((x, y, z + 0.08)) for x, y, z in pts]
    vb = [bm_w.verts.new((x, y, z - 0.08)) for x, y, z in pts]
    bm_w.faces.new(vt)
    bm_w.faces.new(list(reversed(vb)))
    for j in range(5):
        jn = (j + 1) % 5
        bm_w.faces.new((vt[j], vb[j], vb[jn], vt[jn]))
    bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces)
    wm = bpy.data.meshes.new(f"{name}_Wing")
    bm_w.to_mesh(wm)
    bm_w.free()
    wo = bpy.data.objects.new(f"{name}_Wing", wm)
    bpy.context.collection.objects.link(wo)
    wo.data.materials.append(mat_jet)
    wo.parent = holder
    for sx in (-1.0, 1.0):
        add_box(f"{name}_Tail_{int(sx)}", (0.12, 2.2, 2.1), (sx * 1.4, -7.2, 2.6), mat_jet, holder, (0.0, sx * 24.0, 0.0))


def build_fuel_truck(name, loc_xyz, yaw_deg, mats, parent):
    holder = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(holder)
    holder.parent = parent
    holder.location = Vector(loc_xyz)
    holder.rotation_euler = Euler((0, 0, math.radians(yaw_deg)), "XYZ")

    add_box(f"{name}_Chassis", (2.6, 8.8, 0.55), (0.0, 0.0, 0.72), mats["dark"], holder)
    add_box(f"{name}_Cab", (2.5, 2.2, 2.1), (0.0, 3.1, 1.85), mats["yellow"], holder)
    add_box(f"{name}_Windshield", (2.2, 0.15, 0.9), (0.0, 4.18, 2.15), mats["glass"], holder)
    add_cyl(f"{name}_Tank", 1.15, 1.15, 5.6, 14, (0.0, -0.9, 2.05), mats["white"], holder, (90.0, 0.0, 0.0))
    add_cyl(f"{name}_TankStripe", 1.18, 1.18, 0.65, 14, (0.0, -0.9, 2.05), mats["red"], holder, (90.0, 0.0, 0.0))
    for wy in (-2.8, -1.2, 2.8):
        for wx in (-1.22, 1.22):
            add_cyl(f"{name}_Wheel_{int(wy * 10)}_{int(wx * 10)}", 0.52, 0.52, 0.36, 12, (wx, wy, 0.52), mats["dark"], holder, (0.0, 90.0, 0.0))


def build_guard_tower(name, loc_xyz, mats, parent):
    holder = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(holder)
    holder.parent = parent
    holder.location = Vector(loc_xyz)

    add_box(f"{name}_Shaft", (3.6, 3.6, 10.5), (0.0, 0.0, 5.25), mats["conc"], holder)
    add_box(f"{name}_Platform", (5.4, 5.4, 0.6), (0.0, 0.0, 10.8), mats["has"], holder)
    add_box(f"{name}_CabGlass", (4.2, 4.2, 2.4), (0.0, 0.0, 12.2), mats["glass"], holder)
    add_box(f"{name}_Roof", (5.6, 5.6, 0.8), (0.0, 0.0, 13.8), mats["has"], holder)
    add_box(f"{name}_Spot", (0.7, 0.7, 0.5), (2.2, 0.0, 14.4), mats["led_w"], holder)


def build_airbase():
    clear_scene()
    root = bpy.data.objects.new("Airbase_Root", None)
    bpy.context.collection.objects.link(root)

    m_rw = bpy.data.materials.new("Airbase_Runway")
    m_rw.use_nodes = True
    nt = m_rw.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = bpy.data.images.load(str(TEX_DIR / "airbase_runway.png"), check_existing=True)
    nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    tr = nt.nodes.new("ShaderNodeTexImage")
    tr.image = bpy.data.images.load(str(TEX_DIR / "airbase_runway_rough.png"), check_existing=True)
    try:
        tr.image.colorspace_settings.name = "Non-Color"
    except Exception:
        pass
    nt.links.new(tr.outputs["Color"], bsdf.inputs["Roughness"])

    m_flag = bpy.data.materials.new("Airbase_TurkishFlag")
    m_flag.use_nodes = True
    nt_fl = m_flag.node_tree
    bsdf_fl = nt_fl.nodes["Principled BSDF"]
    t_fl = nt_fl.nodes.new("ShaderNodeTexImage")
    t_fl.image = bpy.data.images.load(str(TEX_DIR / "tcg_flag.png"), check_existing=True)
    t_fl.extension = "EXTEND"
    nt_fl.links.new(t_fl.outputs["Color"], bsdf_fl.inputs["Base Color"])
    bsdf_fl.inputs["Roughness"].default_value = 0.72
    bsdf_fl.inputs["Metallic"].default_value = 0.0

    mats = {
        "conc": make_mat("Airbase_Concrete", (0.48, 0.48, 0.46, 1.0), 0.85, 0.0),
        "has": make_mat("Airbase_HASConcrete", (0.42, 0.44, 0.42, 1.0), 0.84, 0.08),
        "door": make_mat("Airbase_Door", (0.14, 0.16, 0.18, 1.0), 0.60, 0.50),
        "dark": make_mat("Airbase_Dark", (0.09, 0.10, 0.11, 1.0), 0.76, 0.25),
        "glass": make_mat("Airbase_Glass", (0.06, 0.18, 0.24, 1.0), 0.08, 0.25, alpha=0.38),
        "jet": make_mat("Airbase_StaticKAAN", (0.42, 0.45, 0.49, 1.0), 0.42, 0.25),
        "white": make_mat("Airbase_WhiteTank", (0.88, 0.89, 0.90, 1.0), 0.48, 0.10),
        "red": make_mat("Airbase_Red", (0.82, 0.08, 0.12, 1.0), 0.55, 0.0),
        "flag": m_flag,
        "orange": make_mat("Airbase_Orange", (0.94, 0.36, 0.08, 1.0), 0.65, 0.0),
        "yellow": make_mat("Airbase_Yellow", (0.92, 0.74, 0.12, 1.0), 0.50, 0.05),
        "led_w": make_mat("RunwayLED_White", (1.0, 0.95, 0.82, 1.0), 0.2, 0.0, (1.0, 0.95, 0.82, 1.0), 2.8),
        "led_r": make_mat("RunwayLED_Red", (1.0, 0.15, 0.1, 1.0), 0.2, 0.0, (1.0, 0.15, 0.1, 1.0), 3.0),
        "led_g": make_mat("RunwayLED_Green", (0.15, 1.0, 0.3, 1.0), 0.2, 0.0, (0.15, 1.0, 0.3, 1.0), 3.0),
        "led_c": make_mat("ATC_ConsoleGlow", (0.14, 0.86, 0.68, 1.0), 0.2, 0.0, (0.18, 0.90, 0.72, 1.0), 2.4),
    }

    # Main Runway 2500m x 46m — 4x longitudinal repeat in middle tarmac section (split-vert UV strips)
    bm_r = bmesh.new()
    uv_l = bm_r.loops.layers.uv.verify()
    hw = 23.0
    runway_strips = [
        (-1250.0, -1000.0, 0.00, 0.25),
        (-1000.0,  -500.0, 0.25, 0.75),
        ( -500.0,     0.0, 0.25, 0.75),
        (    0.0,   500.0, 0.25, 0.75),
        (  500.0,  1000.0, 0.25, 0.75),
        ( 1000.0,  1250.0, 0.75, 1.00),
    ]
    for y0, y1, v0_uv, v1_uv in runway_strips:
        v0 = bm_r.verts.new((-hw, y0, 0.08))
        v1 = bm_r.verts.new((-hw, y1, 0.08))
        v2 = bm_r.verts.new((hw, y1, 0.08))
        v3 = bm_r.verts.new((hw, y0, 0.08))
        f = bm_r.faces.new((v0, v3, v2, v1))
        for lp, uv in zip(f.loops, [(0.0, v0_uv), (1.0, v0_uv), (1.0, v1_uv), (0.0, v1_uv)]):
            lp[uv_l].uv = uv
    bmesh.ops.recalc_face_normals(bm_r, faces=bm_r.faces)
    rmesh = bpy.data.meshes.new("MainRunway")
    bm_r.to_mesh(rmesh)
    bm_r.free()
    ro = bpy.data.objects.new("MainRunway", rmesh)
    bpy.context.collection.objects.link(ro)
    ro.data.materials.append(m_rw)
    ro.parent = root

    add_box("TaxiwayMain", (18.0, 2400.0, 0.12), (-95.0, 0.0, 0.04), mats["conc"], root)
    add_box("ApronPad", (125.0, 520.0, 0.12), (-155.0, -180.0, 0.04), mats["conc"], root)
    for ty in [-1150.0, -520.0, -180.0, 350.0, 1150.0]:
        add_box(f"Connector_{int(ty)}", (75.0, 20.0, 0.11), (-58.0, ty, 0.04), mats["conc"], root)

    # 5 Hollow Arched Concrete Hardened Aircraft Shelters (HAS) with open interior bay details
    for idx, hy in enumerate([-360.0, -270.0, -180.0, -90.0, 0.0]):
        build_has_shelter(idx, (-228.0, hy, 0.0), mats["has"], mats["door"], mats["dark"], mats["yellow"], mats["led_w"], root)

    # 2 Static Parked KAAN Silhouettes + 3 JP-8 Fuel Trucks on Apron & Fuel Farm
    build_static_kaan_parked("ParkedKAAN_1", (-145.0, -230.0, 0.15), mats["jet"], mats["glass"], root, -72.0)
    build_static_kaan_parked("ParkedKAAN_2", (-145.0, -130.0, 0.15), mats["jet"], mats["glass"], root, -72.0)
    build_fuel_truck("FuelTruck_1", (-128.0, -205.0, 0.12), -35.0, mats, root)
    build_fuel_truck("FuelTruck_2", (-128.0, -110.0, 0.12), 145.0, mats, root)
    build_fuel_truck("FuelTruck_3", (-172.0, 145.0, 0.12), 15.0, mats, root)

    # Octagonal Glass-Cab ATC Control Tower with Interior Radar Consoles + Rotating ATCRadar
    add_cyl("ATCTowerShaft", 6.2, 5.2, 28.0, 8, (-192.0, 110.0, 14.0), mats["conc"], root, smooth=False)
    add_cyl("ATCCatwalk", 9.2, 8.4, 1.4, 8, (-192.0, 110.0, 28.2), mats["has"], root, smooth=False)
    # Interior ATC Radar Consoles visible inside translucent cab glass
    add_cyl("ATCCab_Core", 3.2, 3.2, 2.2, 8, (-192.0, 110.0, 29.8), mats["dark"], root, smooth=False)
    for ci in range(4):
        ang = ci * math.pi * 0.5
        add_box(f"ATC_Console_{ci}", (2.4, 0.9, 1.4), (-192.0 + math.cos(ang) * 4.4, 110.0 + math.sin(ang) * 4.4, 30.2), mats["led_c"], root, (0.0, 0.0, math.degrees(ang) + 90.0))
    # Corner window mullions + translucent glass cab
    for mi in range(8):
        ang = mi * math.tau / 8.0 + math.pi / 8.0
        add_box(f"ATC_Mullion_{mi}", (0.28, 0.28, 5.3), (-192.0 + math.cos(ang) * 8.1, 110.0 + math.sin(ang) * 8.1, 31.2), mats["dark"], root)
    add_cyl("ATCCab", 7.8, 8.8, 5.2, 8, (-192.0, 110.0, 31.2), mats["glass"], root, smooth=False)
    add_cyl("ATCRoof", 9.5, 4.0, 2.2, 8, (-192.0, 110.0, 34.8), mats["has"], root, smooth=False)

    # Preserved ATCRadar rotating node
    atc_radar = bpy.data.objects.new("ATCRadar", None)
    bpy.context.collection.objects.link(atc_radar)
    atc_radar.parent = root
    atc_radar.location = Vector((-192.0, 110.0, 37.2))
    add_cyl("ATCRadar_Ped", 0.75, 0.65, 1.5, 8, (0.0, 0.0, -0.8), mats["dark"], atc_radar)
    add_box("ATCRadar_Reflector", (8.2, 1.35, 2.1), (0.0, 0.0, 0.2), mats["white"], atc_radar)
    add_box("ATCRadar_FeedHorn", (1.2, 2.2, 0.5), (0.0, 1.1, 0.0), mats["orange"], atc_radar)

    # Named Windsock node near runway edge/apron
    windsock = bpy.data.objects.new("Windsock", None)
    bpy.context.collection.objects.link(windsock)
    windsock.parent = root
    windsock.location = Vector((-42.0, -780.0, 0.0))
    add_cyl("Windsock_Mast", 0.14, 0.09, 6.2, 8, (0.0, 0.0, 3.1), mats["white"], windsock)
    for si in range(5):
        r0 = 0.42 - si * 0.055
        r1 = 0.42 - (si + 1) * 0.055
        mat_s = mats["orange"] if (si % 2 == 0) else mats["white"]
        add_cyl(f"Windsock_Seg_{si}", r0, r1, 0.58, 12, (0.0, -0.45 - si * 0.58, 5.95), mat_s, windsock, (82.0, 0.0, 0.0))

    # 4 Perimeter Guard Towers
    for gi, (gx, gy) in enumerate([(-268.0, -440.0), (-268.0, 260.0), (62.0, -440.0), (62.0, 260.0)]):
        build_guard_tower(f"GuardTower_{gi}", (gx, gy, 0.0), mats, root)

    # 4 White Cylindrical JP-8 Fuel Farm Tanks + Red Safety Stripes + Base Geodesic Radome
    for fi, fy in enumerate([165.0, 185.0]):
        for fj, fx in enumerate([-195.0, -216.0]):
            add_cyl(f"FuelTank_{fi}_{fj}", 6.5, 6.5, 8.5, 18, (fx, fy, 4.25), mats["white"], root)
            add_cyl(f"FuelBand_{fi}_{fj}", 6.62, 6.62, 1.2, 18, (fx, fy, 6.5), mats["red"], root)

    bm_rd = bmesh.new()
    bmesh.ops.create_icosphere(bm_rd, subdivisions=2, radius=6.8)
    rdm = bpy.data.meshes.new("BaseRadome")
    bm_rd.to_mesh(rdm)
    bm_rd.free()
    rdo = bpy.data.objects.new("BaseRadome", rdm)
    bpy.context.collection.objects.link(rdo)
    rdo.location = Vector((-210.0, 240.0, 9.5))
    rdo.data.materials.append(mats["white"])
    rdo.parent = root
    add_cyl("BaseRadomePedestal", 5.2, 5.2, 5.5, 14, (-210.0, 240.0, 2.75), mats["conc"], root)

    # Turkish Base Flagpole + Textured Turkish Ensign Flag
    add_cyl("BaseFlagPole", 0.25, 0.16, 24.0, 8, (-170.0, 138.0, 12.0), mats["door"], root)
    bm_bf = bmesh.new()
    uv_bf = bm_bf.loops.layers.uv.verify()
    bv = [
        bm_bf.verts.new((-170.05, 138.0, 19.8)), bm_bf.verts.new((-170.05, 131.5, 19.8)),
        bm_bf.verts.new((-170.05, 131.5, 23.8)), bm_bf.verts.new((-170.05, 138.0, 23.8)),
        bm_bf.verts.new((-169.95, 138.0, 19.8)), bm_bf.verts.new((-169.95, 131.5, 19.8)),
        bm_bf.verts.new((-169.95, 131.5, 23.8)), bm_bf.verts.new((-169.95, 138.0, 23.8)),
    ]
    bf1 = bm_bf.faces.new((bv[0], bv[1], bv[2], bv[3]))
    for lp, uv in zip(bf1.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
        lp[uv_bf].uv = uv
    bf2 = bm_bf.faces.new((bv[5], bv[4], bv[7], bv[6]))
    for lp, uv in zip(bf2.loops, [(1.0, 0.0), (0.0, 0.0), (0.0, 1.0), (1.0, 1.0)]):
        lp[uv_bf].uv = uv
    bmesh.ops.recalc_face_normals(bm_bf, faces=bm_bf.faces)
    bf_m = bpy.data.meshes.new("BaseFlag")
    bm_bf.to_mesh(bf_m)
    bm_bf.free()
    bf_o = bpy.data.objects.new("BaseFlag", bf_m)
    bpy.context.collection.objects.link(bf_o)
    bf_o.data.materials.append(mats["flag"])
    bf_o.parent = root

    # Low-profile Inset Runway Edge, Threshold, Approach Gantry & PAPI Lights (height = 0.28m!)
    for ly in range(-1220, 1221, 100):
        add_box(f"EdgeLBase_{ly}", (0.36, 0.36, 0.14), (-25.0, float(ly), 0.07), mats["dark"], root)
        add_box(f"EdgeL_{ly}", (0.26, 0.26, 0.14), (-25.0, float(ly), 0.21), mats["led_w"], root)
        add_box(f"EdgeRBase_{ly}", (0.36, 0.36, 0.14), (25.0, float(ly), 0.07), mats["dark"], root)
        add_box(f"EdgeR_{ly}", (0.26, 0.26, 0.14), (25.0, float(ly), 0.21), mats["led_w"], root)
    for lx in range(-20, 21, 8):
        add_box(f"ThreshS_{lx}", (0.38, 0.38, 0.24), (float(lx), -1252.0, 0.12), mats["led_g"], root)
        add_box(f"ThreshN_{lx}", (0.38, 0.38, 0.24), (float(lx), 1252.0, 0.12), mats["led_r"], root)
    for ay in [-1320.0, -1380.0, -1440.0, 1320.0, 1380.0, 1440.0]:
        add_box(f"AppBar_{int(ay)}", (22.0, 0.45, 0.32), (0.0, ay, 0.32), mats["led_w"], root)
    for px in range(4):
        col_m = mats["led_w"] if px < 2 else mats["led_r"]
        add_box(f"PAPI_{px}", (0.85, 0.85, 0.46), (-32.0 - px * 4.5, -980.0, 0.23), col_m, root)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "airbase.glb"), export_format="GLB", export_yup=True)
    print("Exported upgraded airbase.glb")


def build_target_drone():
    clear_scene()
    root = bpy.data.objects.new("TargetDrone_Root", None)
    bpy.context.collection.objects.link(root)

    m_body = make_mat("Drone_RedAggressor", (0.72, 0.16, 0.14, 1.0), 0.38, 0.25)
    m_stripe = make_mat("Drone_Dark", (0.14, 0.15, 0.17, 1.0), 0.5, 0.3)
    m_glow = make_mat("Drone_Jet", (1.0, 0.45, 0.1, 1.0), 0.2, 0.0, (1.0, 0.5, 0.15, 1.0), 5.0)

    bm = bmesh.new()
    ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=14, radius1=0.45, radius2=0.04, depth=6.4)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret["verts"])
    bmesh.ops.scale(bm, vec=(1.1, 1.0, 0.72), verts=ret["verts"])
    mesh = bpy.data.meshes.new("DroneBody")
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("DroneBody", mesh)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m_body)
    o.parent = root

    bm_w = bmesh.new()
    pts = [(-2.6, -1.8, 0.0), (0.0, 1.3, 0.0), (2.6, -1.8, 0.0), (2.6, -2.5, 0.0), (-2.6, -2.5, 0.0)]
    vt = [bm_w.verts.new((x, y, 0.06)) for x, y, _ in pts]
    vb = [bm_w.verts.new((x, y, -0.06)) for x, y, _ in pts]
    bm_w.faces.new(vt)
    bm_w.faces.new(list(reversed(vb)))
    for i in range(5):
        inext = (i + 1) % 5
        bm_w.faces.new((vt[i], vb[i], vb[inext], vt[inext]))
    bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces)
    wm = bpy.data.meshes.new("DroneWing")
    bm_w.to_mesh(wm)
    bm_w.free()
    wo = bpy.data.objects.new("DroneWing", wm)
    bpy.context.collection.objects.link(wo)
    wo.data.materials.append(m_stripe)
    wo.parent = root

    add_box("DroneTail", (0.10, 1.4, 1.35), (0.0, -2.2, 0.75), m_body, root)
    add_box("DroneNozzle", (0.48, 0.4, 0.48), (0.0, -3.2, 0.0), m_glow, root)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "target_drone.glb"), export_format="GLB", export_yup=True)
    print("Exported target_drone.glb")


def build_gokdogan_missile():
    """Upgraded TUBITAK SAGE Gokdogan BVR air-to-air missile (+Y forward)."""
    clear_scene()
    root = bpy.data.objects.new("Gokdogan_Root", None)
    bpy.context.collection.objects.link(root)

    m_white = make_mat("Gokdogan_White", (0.88, 0.89, 0.91, 1.0), 0.34, 0.16)
    m_fin = make_mat("Gokdogan_FinTi", (0.24, 0.26, 0.29, 1.0), 0.40, 0.55)
    m_radome = make_mat("Gokdogan_Radome", (0.84, 0.82, 0.76, 1.0), 0.28, 0.05)
    m_yellow = make_mat("Gokdogan_YellowBand", (0.94, 0.72, 0.08, 1.0), 0.40, 0.10)
    m_brown = make_mat("Gokdogan_MotorBand", (0.44, 0.22, 0.12, 1.0), 0.45, 0.10)
    m_noz = make_mat("Gokdogan_Nozzle", (0.12, 0.13, 0.14, 1.0), 0.35, 0.85)

    # Main cylindrical body (L = 3.1m, r = 0.105m) + Dorsal conduit spine
    add_cyl("MissileBody", 0.105, 0.105, 3.10, 20, (0.0, 0.0, 0.0), m_white, root, (-90.0, 0.0, 0.0))
    add_box("UmbilicalConduit", (0.036, 2.35, 0.032), (0.0, -0.15, 0.108), m_white, root)

    # Smooth Ogive Nose Radome (y = +1.55 .. +2.22)
    bm_n = bmesh.new()
    n_secs = [(0.0, 0.105), (0.18, 0.094), (0.36, 0.072), (0.52, 0.042), (0.66, 0.008)]
    rings_n = []
    for dy, rad in n_secs:
        rings_n.append([bm_n.verts.new((math.cos(i * math.tau / 20) * rad, 1.55 + dy, math.sin(i * math.tau / 20) * rad)) for i in range(20)])
    for i in range(len(rings_n) - 1):
        for j in range(20):
            jn = (j + 1) % 20
            bm_n.faces.new((rings_n[i][j], rings_n[i][jn], rings_n[i + 1][jn], rings_n[i + 1][j]))
    bm_n.faces.new(rings_n[-1])
    bmesh.ops.recalc_face_normals(bm_n, faces=bm_n.faces)
    nm = bpy.data.meshes.new("MissileNose")
    bm_n.to_mesh(nm)
    bm_n.free()
    for p in nm.polygons:
        p.use_smooth = True
    no = bpy.data.objects.new("MissileNose", nm)
    bpy.context.collection.objects.link(no)
    no.data.materials.append(m_radome)
    no.parent = root

    add_cyl("WarheadBand", 0.107, 0.107, 0.14, 20, (0.0, 0.92, 0.0), m_yellow, root, (-90.0, 0.0, 0.0))
    add_cyl("MotorBand", 0.107, 0.107, 0.12, 20, (0.0, -0.58, 0.0), m_brown, root, (-90.0, 0.0, 0.0))
    add_cyl("MotorNozzle", 0.092, 0.068, 0.22, 16, (0.0, -1.62, 0.0), m_noz, root, (-90.0, 0.0, 0.0))

    # Swept Cruciform Mid-Body Wings & Rear Control Fins
    for ang in (45.0, 135.0):
        add_box(f"MidWing_{int(ang)}", (0.64, 0.62, 0.018), (0.0, 0.05, 0.0), m_fin, root, (0.0, ang, 0.0))
        add_box(f"TailFin_{int(ang)}", (0.76, 0.44, 0.018), (0.0, -1.28, 0.0), m_fin, root, (0.0, ang, 0.0))

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "gokdogan.glb"), export_format="GLB", export_yup=True)
    print("Exported upgraded gokdogan.glb")


def build_bozdogan_missile():
    """NEW TUBITAK SAGE Bozdogan WVR Imaging-IR dogfight missile (+Y forward)."""
    clear_scene()
    root = bpy.data.objects.new("Bozdogan_Root", None)
    bpy.context.collection.objects.link(root)

    m_white = make_mat("Bozdogan_White", (0.90, 0.91, 0.92, 1.0), 0.30, 0.15)
    m_ti = make_mat("Bozdogan_Titanium", (0.34, 0.36, 0.40, 1.0), 0.32, 0.78)
    m_dome = make_mat("Bozdogan_SeekerDome", (0.12, 0.22, 0.28, 1.0), 0.05, 0.25, alpha=0.45)
    m_eye = make_mat("Bozdogan_IR_Eye", (0.06, 0.08, 0.10, 1.0), 0.08, 0.92)
    m_yellow = make_mat("Bozdogan_YellowBand", (0.95, 0.74, 0.08, 1.0), 0.40, 0.10)
    m_brown = make_mat("Bozdogan_MotorBand", (0.44, 0.22, 0.12, 1.0), 0.45, 0.10)

    # Slender airframe (L = 3.0m, r = 0.082m) + IR Seeker Dome + Gimbal Eye
    add_cyl("Bozdogan_Body", 0.082, 0.082, 2.95, 20, (0.0, -0.05, 0.0), m_white, root, (-90.0, 0.0, 0.0))
    add_cyl("Bozdogan_SeekerCollar", 0.083, 0.082, 0.16, 20, (0.0, 1.48, 0.0), m_ti, root, (-90.0, 0.0, 0.0))

    bm_eye = bmesh.new()
    bmesh.ops.create_uvsphere(bm_eye, u_segments=12, v_segments=8, radius=0.052)
    em = bpy.data.meshes.new("Bozdogan_IRGimbal")
    bm_eye.to_mesh(em)
    bm_eye.free()
    eo = bpy.data.objects.new("Bozdogan_IRGimbal", em)
    bpy.context.collection.objects.link(eo)
    eo.location = Vector((0.0, 1.56, 0.0))
    eo.data.materials.append(m_eye)
    eo.parent = root

    bm_d = bmesh.new()
    bmesh.ops.create_uvsphere(bm_d, u_segments=18, v_segments=12, radius=0.081)
    dm = bpy.data.meshes.new("Bozdogan_SeekerDome")
    bm_d.to_mesh(dm)
    bm_d.free()
    for p in dm.polygons:
        p.use_smooth = True
    do = bpy.data.objects.new("Bozdogan_SeekerDome", dm)
    bpy.context.collection.objects.link(do)
    do.location = Vector((0.0, 1.56, 0.0))
    do.scale = Vector((1.0, 1.35, 1.0))
    do.data.materials.append(m_dome)
    do.parent = root

    add_cyl("Bozdogan_WarheadBand", 0.084, 0.084, 0.12, 20, (0.0, 0.72, 0.0), m_yellow, root, (-90.0, 0.0, 0.0))
    add_cyl("Bozdogan_MotorBand", 0.084, 0.084, 0.10, 20, (0.0, -0.52, 0.0), m_brown, root, (-90.0, 0.0, 0.0))
    add_cyl("Bozdogan_Nozzle", 0.078, 0.058, 0.20, 18, (0.0, -1.60, 0.0), m_ti, root, (-90.0, 0.0, 0.0))

    # Forward Cruciform Canards + Long Mid Strakes + Clipped Swept Tail Fins
    for ang in (45.0, 135.0):
        add_box(f"Bozdogan_Canard_{int(ang)}", (0.42, 0.28, 0.015), (0.0, 1.06, 0.0), m_ti, root, (0.0, ang, 0.0))
        add_box(f"Bozdogan_Strake_{int(ang)}", (0.26, 1.35, 0.014), (0.0, -0.15, 0.0), m_white, root, (0.0, ang, 0.0))
        add_box(f"Bozdogan_TailFin_{int(ang)}", (0.62, 0.42, 0.016), (0.0, -1.28, 0.0), m_ti, root, (0.0, ang, 0.0))

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "bozdogan.glb"), export_format="GLB", export_yup=True)
    print("Exported new bozdogan.glb")


def build_aggressor_jet():
    """NEW Sleek dark-crimson/charcoal twin-tail supersonic aggressor fighter/UCAV (+Y nose -> Godot -Z)."""
    clear_scene()
    root = bpy.data.objects.new("AggressorJet_Root", None)
    bpy.context.collection.objects.link(root)

    m_charcoal = make_mat("Aggressor_Charcoal", (0.12, 0.13, 0.15, 1.0), 0.38, 0.35)
    m_crimson = make_mat("Aggressor_Crimson", (0.58, 0.07, 0.09, 1.0), 0.36, 0.22)
    m_canopy = make_mat("Aggressor_Canopy", (0.42, 0.26, 0.08, 1.0), 0.06, 0.35, alpha=0.35)
    m_glow = make_mat("Aggressor_NozzleGlow", (1.0, 0.42, 0.08, 1.0), 0.25, 0.0, (1.0, 0.46, 0.10, 1.0), 5.5)
    m_ti = make_mat("Aggressor_NozzleTi", (0.20, 0.21, 0.24, 1.0), 0.30, 0.85)
    m_nav_r = make_mat("Aggressor_NavR", (1.0, 0.12, 0.10, 1.0), 0.2, 0.0, (1.0, 0.12, 0.10, 1.0), 4.0)
    m_nav_g = make_mat("Aggressor_NavG", (0.12, 1.0, 0.32, 1.0), 0.2, 0.0, (0.12, 1.0, 0.32, 1.0), 4.0)

    # Chined Stealth Fuselage Loft (L = 15.6m: y = +8.0 nose .. -7.6 tail)
    bm_f = bmesh.new()
    secs = [
        (8.0,  0.03, 0.02, -0.02),
        (7.1,  0.34, 0.24, -0.20),
        (5.6,  0.66, 0.56, -0.38),
        (3.8,  0.96, 0.68, -0.44),
        (1.6,  1.48, 0.64, -0.46),
        (-1.4, 1.44, 0.60, -0.44),
        (-4.5, 1.30, 0.54, -0.42),
        (-6.8, 1.12, 0.48, -0.38),
    ]
    rings = []
    for y, hw, zt, zb in secs:
        pts = [(0.0, y, zt), (hw * 0.65, y, zt * 0.7), (hw, y, 0.0), (hw * 0.65, y, zb), (-hw * 0.65, y, zb), (-hw, y, 0.0), (-hw * 0.65, y, zt * 0.7)]
        rings.append([bm_f.verts.new(p) for p in pts])
    for i in range(len(rings) - 1):
        for j in range(7):
            jn = (j + 1) % 7
            bm_f.faces.new((rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]))
    bm_f.faces.new(rings[0])
    bm_f.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm_f, faces=bm_f.faces)
    fm = bpy.data.meshes.new("AggressorFuse")
    bm_f.to_mesh(fm)
    bm_f.free()
    for p in fm.polygons:
        p.use_smooth = True
    fo = bpy.data.objects.new("AggressorFuse", fm)
    bpy.context.collection.objects.link(fo)
    fo.data.materials.append(m_charcoal)
    fo.parent = root

    # Teardrop Aggressor Canopy
    bm_c = bmesh.new()
    ret_c = bmesh.ops.create_uvsphere(bm_c, u_segments=14, v_segments=10, radius=1.0)
    bmesh.ops.scale(bm_c, vec=(0.42, 1.65, 0.42), verts=ret_c["verts"])
    bmesh.ops.translate(bm_c, vec=(0.0, 4.45, 0.66), verts=ret_c["verts"])
    cm = bpy.data.meshes.new("AggressorCanopy")
    bm_c.to_mesh(cm)
    bm_c.free()
    for p in cm.polygons:
        p.use_smooth = True
    co = bpy.data.objects.new("AggressorCanopy", cm)
    bpy.context.collection.objects.link(co)
    co.data.materials.append(m_canopy)
    co.parent = root

    # Swept Clipped Delta Wings (span = 10.2m -> ±5.1m) + Crimson Tactical Stripes + Intakes + Canted Twin Tails
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        bm_w = bmesh.new()
        pts_w = [
            (sx * 1.15, 2.35, 0.04),
            (sx * 5.10, -1.65, 0.02),
            (sx * 5.10, -2.95, 0.02),
            (sx * 1.15, -3.25, 0.04),
        ]
        vt = [bm_w.verts.new((x, y, z + 0.07)) for x, y, z in pts_w]
        vb = [bm_w.verts.new((x, y, z - 0.05)) for x, y, z in pts_w]
        if sx < 0:
            bm_w.faces.new(list(reversed(vt)))
            bm_w.faces.new(vb)
        else:
            bm_w.faces.new(vt)
            bm_w.faces.new(list(reversed(vb)))
        for k in range(4):
            kn = (k + 1) % 4
            bm_w.faces.new((vt[k], vb[k], vb[kn], vt[kn]))
        bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces)
        wm = bpy.data.meshes.new(f"AggressorWing_{side}")
        bm_w.to_mesh(wm)
        bm_w.free()
        wo = bpy.data.objects.new(f"AggressorWing_{side}", wm)
        bpy.context.collection.objects.link(wo)
        wo.data.materials.append(m_charcoal)
        wo.parent = root

        # Crimson Aggressor Wing Accent Panel, DSI Intake, Stabilator, Canted Twin Tail & Glowing Exhaust
        add_box(f"AggressorCrimsonWing_{side}", (1.5, 1.35, 0.14), (sx * 3.15, -1.55, 0.04), m_crimson, root, (0.0, 0.0, sx * -32.0))
        add_box(f"AggressorIntake_{side}", (0.48, 4.6, 0.54), (sx * 1.05, 1.3, -0.04), m_charcoal, root)
        add_box(f"AggressorStab_{side}", (1.95, 1.45, 0.08), (sx * 2.05, -6.45, 0.04), m_crimson, root, (0.0, 0.0, sx * -28.0))
        add_box(f"AggressorTail_{side}", (0.08, 1.85, 1.80), (sx * 1.15, -5.65, 1.10), m_crimson, root, (0.0, sx * 24.0, 0.0))
        add_box(f"AggressorNav_{side}", (0.08, 0.30, 0.05), (sx * 5.12, -2.10, 0.04), m_nav_r if sx < 0 else m_nav_g, root)

        # Twin Glowing Exhaust Nozzles
        add_cyl(f"AggressorNozzle_{side}", 0.42, 0.36, 0.72, 16, (sx * 0.58, -7.12, 0.04), m_ti, root, (90.0, 0.0, 0.0))
        add_cyl(f"AggressorGlow_{side}", 0.32, 0.24, 0.45, 16, (sx * 0.58, -7.28, 0.04), m_glow, root, (90.0, 0.0, 0.0))

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "aggressor_jet.glb"), export_format="GLB", export_yup=True)
    print("Exported new aggressor_jet.glb")


if __name__ == "__main__":
    build_airbase()
    build_target_drone()
    build_gokdogan_missile()
    build_bozdogan_missile()
    build_aggressor_jet()
