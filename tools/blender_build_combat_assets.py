"""Build Coastal Airbase, Target Drone, and Gökdoğan BVR Missile in Blender 4.5 -> GLBs."""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
TEX_DIR = ROOT / "assets" / "textures"
MOD_DIR = ROOT / "assets" / "models"
QA_DIR = ROOT / "screenshots" / "qa"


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
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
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


def build_airbase():
    clear_scene()
    root = bpy.data.objects.new("Airbase_Root", None)
    bpy.context.collection.objects.link(root)

    # Runway textured material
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

    m_conc = make_mat("Airbase_Concrete", (0.44, 0.44, 0.42, 1.0), 0.85, 0.0)
    m_hangar = make_mat("Airbase_Hangar", (0.36, 0.39, 0.41, 1.0), 0.72, 0.25)
    m_door = make_mat("Airbase_Door", (0.14, 0.16, 0.18, 1.0), 0.65, 0.45)
    m_glass = make_mat("Airbase_Glass", (0.05, 0.12, 0.18, 1.0), 0.12, 0.2)
    m_red = make_mat("Airbase_Red", (0.80, 0.07, 0.12, 1.0), 0.6, 0.0)
    m_led_w = make_mat("RunwayLED_White", (1.0, 0.95, 0.82, 1.0), 0.2, 0.0, (1.0, 0.95, 0.82, 1.0), 5.0)
    m_led_r = make_mat("RunwayLED_Red", (1.0, 0.15, 0.1, 1.0), 0.2, 0.0, (1.0, 0.15, 0.1, 1.0), 5.0)
    m_led_g = make_mat("RunwayLED_Green", (0.15, 1.0, 0.3, 1.0), 0.2, 0.0, (0.15, 1.0, 0.3, 1.0), 5.0)

    # Main Runway 2500m x 46m slightly elevated (+0.08m) above flattened plateau (y=14.0m)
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

    # Parallel taxiway + apron on west side (-X)
    add_box("TaxiwayMain", (18.0, 2400.0, 0.12), (-95.0, 0.0, 0.04), m_conc, root)
    add_box("ApronPad", (110.0, 420.0, 0.12), (-150.0, -180.0, 0.04), m_conc, root)
    for ty in [-1150.0, -520.0, -180.0, 350.0, 1150.0]:
        add_box(f"Connector_{int(ty)}", (75.0, 20.0, 0.11), (-58.0, ty, 0.04), m_conc, root)

    # 3 Hardened Aircraft Hangars facing east toward runway
    for idx, hy in enumerate([-320.0, -180.0, -40.0]):
        add_box(f"Hangar_{idx}", (34.0, 42.0, 14.0), (-212.0, hy, 7.0), m_hangar, root)
        add_box(f"HangarDoor_{idx}", (0.8, 28.0, 10.5), (-194.8, hy, 5.25), m_door, root)

    # ATC Control Tower + Rotating Radar
    add_box("ATCTowerShaft", (9.5, 9.5, 28.0), (-192.0, 95.0, 14.0), m_conc, root)
    add_box("ATCCab", (13.0, 13.0, 5.2), (-192.0, 95.0, 30.6), m_glass, root)
    add_box("ATCRoof", (14.2, 14.2, 1.5), (-192.0, 95.0, 33.8), m_hangar, root)
    add_box("ATCRadar", (5.5, 1.8, 2.2), (-192.0, 95.0, 36.2), m_led_w, root)

    # Flag Pole
    add_box("BaseFlagPole", (0.25, 0.25, 22.0), (-170.0, 120.0, 11.0), m_door, root)
    add_box("BaseFlag", (0.1, 6.0, 3.8), (-170.0, 117.0, 19.5), m_red, root)

    # Runway Edge Lights + Threshold & PAPI lights
    for ly in range(-1220, 1221, 100):
        add_box(f"EdgeL_{ly}", (0.7, 0.7, 0.6), (-25.0, float(ly), 0.3), m_led_w, root)
        add_box(f"EdgeR_{ly}", (0.7, 0.7, 0.6), (25.0, float(ly), 0.3), m_led_w, root)
    for lx in range(-20, 21, 8):
        add_box(f"ThreshS_{lx}", (0.7, 0.7, 0.5), (float(lx), -1252.0, 0.25), m_led_g, root)
        add_box(f"ThreshN_{lx}", (0.7, 0.7, 0.5), (float(lx), 1252.0, 0.25), m_led_r, root)
    for px in range(4):
        col_m = m_led_w if px < 2 else m_led_r
        add_box(f"PAPI_{px}", (1.2, 1.2, 0.8), (-32.0 - px * 4.5, -980.0, 0.4), col_m, root)

    bpy.ops.export_scene.gltf(filepath=str(MOD_DIR / "airbase.glb"), export_format="GLB", export_yup=True)
    print("Exported airbase.glb")


def build_target_drone():
    clear_scene()
    root = bpy.data.objects.new("TargetDrone_Root", None)
    bpy.context.collection.objects.link(root)

    m_body = make_mat("Drone_RedAggressor", (0.72, 0.16, 0.14, 1.0), 0.38, 0.25)
    m_stripe = make_mat("Drone_Dark", (0.14, 0.15, 0.17, 1.0), 0.5, 0.3)
    m_glow = make_mat("Drone_Jet", (1.0, 0.45, 0.1, 1.0), 0.2, 0.0, (1.0, 0.5, 0.15, 1.0), 5.0)

    # 6.5m sleek delta-wing aggressor jet target drone (+Y forward)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=14, radius1=0.45, radius2=0.04, depth=6.4)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix())
    bmesh.ops.scale(bm, vec=(1.1, 1.0, 0.72), verts=bm.verts)
    mesh = bpy.data.meshes.new("DroneBody")
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("DroneBody", mesh)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m_body)
    o.parent = root

    # Swept delta wings (span 5.2m)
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

    # 3.7m sleek BVR missile body (+Y forward)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.11, radius2=0.11, depth=3.1)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix())
    mesh = bpy.data.meshes.new("MissileBody")
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("MissileBody", mesh)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m_white)
    o.parent = root

    # Ogive nose cone
    bm_n = bmesh.new()
    bmesh.ops.create_cone(bm_n, cap_ends=True, segments=16, radius1=0.11, radius2=0.01, depth=0.62)
    bmesh.ops.rotate(bm_n, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix())
    bmesh.ops.translate(bm_n, vec=(0.0, 1.85, 0.0), verts=bm_n.verts)
    nm = bpy.data.meshes.new("MissileNose")
    bm_n.to_mesh(nm)
    bm_n.free()
    no = bpy.data.objects.new("MissileNose", nm)
    bpy.context.collection.objects.link(no)
    no.data.materials.append(m_fin)
    no.parent = root

    # Yellow warhead band + 4 cruciform tail fins + 4 mid strakes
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
