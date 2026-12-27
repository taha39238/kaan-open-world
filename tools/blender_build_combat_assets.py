"""Build Upgraded Coastal Airbase, Target Drone, and Gökdoğan BVR Missile in Blender 4.5 -> GLBs."""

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


def make_mat(name, color, rough=0.55, metal=0.2, emit=None, emit_s=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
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


def build_has_shelter(idx, loc_xyz, mat_conc, mat_door, parent):
    """Build arched reinforced concrete Hardened Aircraft Shelter (HAS) opening East (+X)."""
    bm = bmesh.new()
    w, d, h = 28.0, 38.0, 11.5
    n_arc = 12
    secs_x = [-d * 0.5, d * 0.5]
    rings = []
    for lx in secs_x:
        pts = [(lx, -w * 0.5, 0.0)]
        for k in range(n_arc + 1):
            ang = math.pi * (1.0 - k / float(n_arc))
            py = -math.cos(ang) * (w * 0.5)
            pz = math.sin(ang) * h
            pts.append((lx, py, max(0.0, pz)))
        pts.append((lx, w * 0.5, 0.0))
        rings.append([bm.verts.new(p) for p in pts])
    n_r = len(rings[0])
    for j in range(n_r):
        jn = (j + 1) % n_r
        bm.faces.new((rings[0][j], rings[0][jn], rings[1][jn], rings[1][j]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[1])))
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
    add_box(f"HASDoor_{idx}", (0.8, 22.0, 7.5), (loc_xyz[0] + d * 0.5 + 0.3, loc_xyz[1], 3.75), mat_door, parent)


def build_static_kaan_parked(name, loc_xyz, mat_jet, mat_glass, parent, yaw_deg=90.0):
    """Add low-poly static parked KAAN fighter silhouette on ApronPad."""
    holder = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(holder)
    holder.parent = parent
    holder.location = Vector(loc_xyz)
    holder.rotation_euler = Euler((0, 0, math.radians(yaw_deg)), "XYZ")

    add_cyl(f"{name}_Fuse", 1.1, 0.25, 19.0, 10, (0.0, 0.0, 1.5), mat_jet, holder, (-90.0, 0.0, 0.0))
    add_box(f"{name}_Canopy", (0.9, 3.2, 0.75), (0.0, 4.2, 2.2), mat_glass, holder)
    # Clipped delta wings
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

    m_conc = make_mat("Airbase_Concrete", (0.48, 0.48, 0.46, 1.0), 0.85, 0.0)
    m_has = make_mat("Airbase_HASConcrete", (0.42, 0.44, 0.42, 1.0), 0.84, 0.08)
    m_door = make_mat("Airbase_Door", (0.14, 0.16, 0.18, 1.0), 0.60, 0.50)
    m_glass = make_mat("Airbase_Glass", (0.05, 0.14, 0.22, 1.0), 0.10, 0.25)
    m_jet = make_mat("Airbase_StaticKAAN", (0.42, 0.45, 0.49, 1.0), 0.42, 0.25)
    m_white = make_mat("Airbase_WhiteTank", (0.88, 0.89, 0.90, 1.0), 0.48, 0.10)
    m_red = make_mat("Airbase_Red", (0.82, 0.08, 0.12, 1.0), 0.55, 0.0)
    m_led_w = make_mat("RunwayLED_White", (1.0, 0.95, 0.82, 1.0), 0.2, 0.0, (1.0, 0.95, 0.82, 1.0), 5.0)
    m_led_r = make_mat("RunwayLED_Red", (1.0, 0.15, 0.1, 1.0), 0.2, 0.0, (1.0, 0.15, 0.1, 1.0), 5.0)
    m_led_g = make_mat("RunwayLED_Green", (0.15, 1.0, 0.3, 1.0), 0.2, 0.0, (0.15, 1.0, 0.3, 1.0), 5.0)

    # Main Runway 2500m x 46m (+0.08m above flattened y=14m plateau)
    bm_r = bmesh.new()
    hw, hl = 23.0, 1250.0
    v0 = bm_r.verts.new((-hw, -hl, 0.08))
    v1 = bm_r.verts.new((-hw, hl, 0.08))
    v2 = bm_r.verts.new((hw, hl, 0.08))
    v3 = bm_r.verts.new((hw, -hl, 0.08))
    f = bm_r.faces.new((v0, v3, v2, v1))
    uv_l = bm_r.loops.layers.uv.verify()
    for lp, uv in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
        lp[uv_l].uv = uv
    bmesh.ops.recalc_face_normals(bm_r, faces=bm_r.faces)
    rmesh = bpy.data.meshes.new("MainRunway")
    bm_r.to_mesh(rmesh)
    bm_r.free()
    ro = bpy.data.objects.new("MainRunway", rmesh)
    bpy.context.collection.objects.link(ro)
    ro.data.materials.append(m_rw)
    ro.parent = root

    add_box("TaxiwayMain", (18.0, 2400.0, 0.12), (-95.0, 0.0, 0.04), m_conc, root)
    add_box("ApronPad", (125.0, 520.0, 0.12), (-155.0, -180.0, 0.04), m_conc, root)
    for ty in [-1150.0, -520.0, -180.0, 350.0, 1150.0]:
        add_box(f"Connector_{int(ty)}", (75.0, 20.0, 0.11), (-58.0, ty, 0.04), m_conc, root)

    # 5 Arched Concrete Hardened Aircraft Shelters (HAS) facing East toward apron/runway
    for idx, hy in enumerate([-360.0, -270.0, -180.0, -90.0, 0.0]):
        build_has_shelter(idx, (-228.0, hy, 0.0), m_has, m_door, root)

    # 2 Static Parked KAAN Silhouettes + Protective Sunshades on Western ApronPad
    build_static_kaan_parked("ParkedKAAN_1", (-145.0, -230.0, 0.15), m_jet, m_glass, root, -72.0)
    build_static_kaan_parked("ParkedKAAN_2", (-145.0, -130.0, 0.15), m_jet, m_glass, root, -72.0)

    # Octagonal Glass-Cab ATC Control Tower + ASR Rotating Radar
    add_cyl("ATCTowerShaft", 6.2, 5.2, 28.0, 8, (-192.0, 110.0, 14.0), m_conc, root, smooth=False)
    add_cyl("ATCCatwalk", 9.0, 8.2, 1.4, 8, (-192.0, 110.0, 28.2), m_has, root, smooth=False)
    add_cyl("ATCCab", 7.8, 8.8, 5.2, 8, (-192.0, 110.0, 31.2), m_glass, root, smooth=False)
    add_cyl("ATCRoof", 9.4, 4.0, 2.2, 8, (-192.0, 110.0, 34.8), m_has, root, smooth=False)
    add_box("ATCRadar", (7.5, 1.4, 2.0), (-192.0, 110.0, 37.2), m_led_w, root)

    # 4 White Cylindrical JP-8 Fuel Farm Tanks + Red Safety Stripes + Base Geodesic Radome
    for fi, fy in enumerate([165.0, 185.0]):
        for fj, fx in enumerate([-195.0, -216.0]):
            add_cyl(f"FuelTank_{fi}_{fj}", 6.5, 6.5, 8.5, 18, (fx, fy, 4.25), m_white, root)
            add_cyl(f"FuelBand_{fi}_{fj}", 6.62, 6.62, 1.2, 18, (fx, fy, 6.5), m_red, root)

    bm_rd = bmesh.new()
    bmesh.ops.create_icosphere(bm_rd, subdivisions=2, radius=6.8)
    rdm = bpy.data.meshes.new("BaseRadome")
    bm_rd.to_mesh(rdm)
    bm_rd.free()
    rdo = bpy.data.objects.new("BaseRadome", rdm)
    bpy.context.collection.objects.link(rdo)
    rdo.location = Vector((-210.0, 240.0, 9.5))
    rdo.data.materials.append(m_white)
    rdo.parent = root
    add_cyl("BaseRadomePedestal", 5.2, 5.2, 5.5, 14, (-210.0, 240.0, 2.75), m_conc, root)

    # Turkish Base Flagpole
    add_cyl("BaseFlagPole", 0.25, 0.16, 24.0, 8, (-170.0, 138.0, 12.0), m_door, root)
    add_box("BaseFlag", (0.1, 6.5, 4.0), (-170.0, 134.8, 21.8), m_red, root)

    # Runway Edge, Threshold, Approach Gantry & PAPI Lights
    for ly in range(-1220, 1221, 100):
        add_box(f"EdgeL_{ly}", (0.7, 0.7, 0.6), (-25.0, float(ly), 0.3), m_led_w, root)
        add_box(f"EdgeR_{ly}", (0.7, 0.7, 0.6), (25.0, float(ly), 0.3), m_led_w, root)
    for lx in range(-20, 21, 8):
        add_box(f"ThreshS_{lx}", (0.7, 0.7, 0.5), (float(lx), -1252.0, 0.25), m_led_g, root)
        add_box(f"ThreshN_{lx}", (0.7, 0.7, 0.5), (float(lx), 1252.0, 0.25), m_led_r, root)
    for ay in [-1320.0, -1380.0, -1440.0, 1320.0, 1380.0, 1440.0]:
        add_box(f"AppBar_{int(ay)}", (22.0, 0.6, 0.6), (0.0, ay, 0.6), m_led_w, root)
    for px in range(4):
        col_m = m_led_w if px < 2 else m_led_r
        add_box(f"PAPI_{px}", (1.2, 1.2, 0.8), (-32.0 - px * 4.5, -980.0, 0.4), col_m, root)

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
    clear_scene()
    root = bpy.data.objects.new("Gokdogan_Root", None)
    bpy.context.collection.objects.link(root)

    m_white = make_mat("Missile_White", (0.88, 0.89, 0.90, 1.0), 0.35, 0.15)
    m_fin = make_mat("Missile_Fin", (0.20, 0.22, 0.24, 1.0), 0.45, 0.4)
    m_band = make_mat("Missile_YellowBand", (0.92, 0.72, 0.08, 1.0), 0.4, 0.1)

    bm = bmesh.new()
    ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.11, radius2=0.11, depth=3.1)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret["verts"])
    mesh = bpy.data.meshes.new("MissileBody")
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("MissileBody", mesh)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m_white)
    o.parent = root

    bm_n = bmesh.new()
    ret_n = bmesh.ops.create_cone(bm_n, cap_ends=True, segments=16, radius1=0.11, radius2=0.01, depth=0.62)
    bmesh.ops.rotate(bm_n, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret_n["verts"])
    bmesh.ops.translate(bm_n, vec=(0.0, 1.85, 0.0), verts=ret_n["verts"])
    nm = bpy.data.meshes.new("MissileNose")
    bm_n.to_mesh(nm)
    bm_n.free()
    no = bpy.data.objects.new("MissileNose", nm)
    bpy.context.collection.objects.link(no)
    no.data.materials.append(m_fin)
    no.parent = root

    add_box("WarheadBand", (0.23, 0.14, 0.23), (0.0, 0.85, 0.0), m_band, root)
    for ang in (45.0, 135.0):
        add_box(f"TailFin_{int(ang)}", (0.72, 0.48, 0.02), (0.0, -1.25, 0.0), m_fin, root, (0.0, ang, 0.0))
        add_box(f"MidFin_{int(ang)}", (0.48, 0.55, 0.02), (0.0, 0.10, 0.0), m_fin, root, (0.0, ang, 0.0))

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "gokdogan.glb"), export_format="GLB", export_yup=True)
    print("Exported gokdogan.glb")


if __name__ == "__main__":
    build_airbase()
    build_target_drone()
    build_gokdogan_missile()
