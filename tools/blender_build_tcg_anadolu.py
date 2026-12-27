"""Build Upgraded TCG Anadolu (L-400) LHD Carrier in Blender 4.5 and export to GLB.

V2 Upgrade:
  - Detailed SMART-S stealth radar array, twin Phalanx CIWS turrets, deck crane
  - 3 compact TB3 UCAVs parked strictly starboard (x = +8..+12m), leaving port lane 100% open
  - 180m translucent foamy sea wake behind stern
"""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
TEX_DIR = ROOT / "assets" / "textures"
OUT_GLB = ROOT / "assets" / "models" / "tcg_anadolu.glb"
QA_DIR = ROOT / "screenshots" / "qa"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_img(path: Path, cs="sRGB"):
    img = bpy.data.images.load(str(path), check_existing=True)
    try:
        img.colorspace_settings.name = cs
    except Exception:
        pass
    return img


def make_mat_pbr(name, color, rough=0.65, metal=0.25, emit=None, emit_strength=0.0, alpha=1.0):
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
        b.inputs["Emission Strength"].default_value = emit_strength
    return m


def make_deck_mat():
    m = bpy.data.materials.new("Anadolu_FlightDeck")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = load_img(TEX_DIR / "tcg_anadolu_deck.png", "sRGB")
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    t_rgh = nt.nodes.new("ShaderNodeTexImage")
    t_rgh.image = load_img(TEX_DIR / "tcg_anadolu_deck_rough.png", "Non-Color")
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = 0.08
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


def add_cyl(name, r1, r2, height, segs, loc, mat, parent, rot_deg=(0, 0, 0)):
    bm = bmesh.new()
    ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=height)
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


def build_hull_and_deck(root, m_hull, m_deck, m_dark, m_wake):
    bm = bmesh.new()
    secs = [
        (-115.0, 12.2, 15.6, 20.4),
        (-90.0,  14.2, 16.0, 20.4),
        (-30.0,  14.8, 16.0, 20.4),
        (45.0,   14.2, 16.0, 20.4),
        (68.0,   12.8, 16.0, 20.4),
        (78.0,   11.2, 15.6, 21.05),
        (90.0,   9.2,  14.7, 22.55),
        (102.0,  6.4,  13.4, 24.45),
        (114.0,  3.2,  12.1, 26.60),
    ]
    rings = []
    for y, hw_w, hw_d, zd in secs:
        pts = [
            (-hw_d, y, zd - 0.15),
            (hw_d,  y, zd - 0.15),
            (hw_d * 0.96, y, 12.0),
            (hw_w,  y, -3.5),
            (-hw_w, y, -3.5),
            (-hw_d * 0.96, y, 12.0),
        ]
        rings.append([bm.verts.new(p) for p in pts])
    for i in range(len(rings) - 1):
        for j in range(6):
            jn = (j + 1) % 6
            bm.faces.new((rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Hull")
    bm.to_mesh(mesh)
    bm.free()
    hull_o = bpy.data.objects.new("Hull", mesh)
    bpy.context.collection.objects.link(hull_o)
    hull_o.data.materials.append(m_hull)
    hull_o.parent = root

    bm_d = bmesh.new()
    deck_secs = [
        (114.0, 12.2, 27.25),
        (102.0, 13.5, 25.10),
        (90.0,  14.8, 23.20),
        (78.0,  15.7, 21.70),
        (68.0,  16.0, 21.02),
        (-20.0, 16.0, 21.02),
        (-115.0, 15.6, 21.02),
    ]
    d_rows = []
    for y, hw, z in deck_secs:
        row = [bm_d.verts.new((-hw, y, z)), bm_d.verts.new((hw, y, z))]
        d_rows.append((y, row))
    uv_l = bm_d.loops.layers.uv.verify()
    for i in range(len(d_rows) - 1):
        y0, r0 = d_rows[i]
        y1, r1 = d_rows[i + 1]
        f = bm_d.faces.new((r0[0], r1[0], r1[1], r0[1]))
        v0 = (114.0 - y0) / 229.0
        v1 = (114.0 - y1) / 229.0
        uvs = [(0.0, 1.0 - v0), (0.0, 1.0 - v1), (1.0, 1.0 - v1), (1.0, 1.0 - v0)]
        for lp, uv in zip(f.loops, uvs):
            lp[uv_l].uv = uv
    bmesh.ops.recalc_face_normals(bm_d, faces=bm_d.faces)
    dmesh = bpy.data.meshes.new("FlightDeck")
    bm_d.to_mesh(dmesh)
    bm_d.free()
    deck_o = bpy.data.objects.new("FlightDeck", dmesh)
    bpy.context.collection.objects.link(deck_o)
    deck_o.data.materials.append(m_deck)
    deck_o.parent = root

    add_box("SternGate", (12.0, 1.0, 7.5), (0.0, -114.6, 5.5), m_dark, root)

    # Sculpted Stern Sea Wake quad with exact [0..1] UVs for feathered wave shader
    bm_w = bmesh.new()
    uv_lay = bm_w.loops.layers.uv.new("UVMap")
    v0 = bm_w.verts.new((-9.5, -114.0, 0.22))
    v1 = bm_w.verts.new((9.5, -114.0, 0.22))
    v2 = bm_w.verts.new((22.0, -245.0, 0.22))
    v3 = bm_w.verts.new((-22.0, -245.0, 0.22))
    face_w = bm_w.faces.new((v0, v1, v2, v3))
    for loop, uv_co in zip(face_w.loops, [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]):
        loop[uv_lay].uv = uv_co
    wmesh = bpy.data.meshes.new("CarrierWake")
    bm_w.to_mesh(wmesh)
    bm_w.free()
    wo = bpy.data.objects.new("CarrierWake", wmesh)
    bpy.context.collection.objects.link(wo)
    wo.data.materials.append(m_wake)
    wo.parent = root


def build_island_and_deck_assets(root, m_hull, m_glass, m_dark, m_red, m_white):
    isl = bpy.data.objects.new("Starboard_Island", None)
    bpy.context.collection.objects.link(isl)
    isl.parent = root
    isl.location = Vector((12.6, 4.0, 21.0))

    add_box("IslandBase", (5.4, 38.0, 7.5), (0.0, 0.0, 3.75), m_hull, isl)
    add_box("IslandBridge1", (4.8, 28.0, 4.2), (-0.2, 2.5, 9.6), m_hull, isl)
    add_box("BridgeWindows1", (5.0, 14.0, 1.5), (-0.3, 8.0, 9.8), m_glass, isl)
    add_box("IslandBridge2", (4.2, 18.0, 3.8), (-0.1, 1.0, 13.6), m_hull, isl)
    add_box("BridgeWindows2", (4.4, 11.0, 1.3), (-0.2, 3.5, 13.8), m_glass, isl)

    add_box("Funnel", (3.6, 7.5, 6.2), (0.2, -10.0, 12.2), m_dark, isl)
    add_box("RadarMast", (2.4, 4.0, 7.5), (0.0, 3.0, 19.2), m_hull, isl)
    add_box("RadarArray", (3.6, 3.2, 2.6), (0.0, 3.0, 23.6), m_white, isl)
    add_box("SMARTS_Dish", (5.8, 1.6, 1.8), (0.0, 3.0, 26.2), m_white, isl)

    # Deck Crane near Island Stern
    add_cyl("DeckCranePed", 0.7, 0.6, 4.2, 8, (1.5, -24.0, 2.1), m_white, isl)
    add_box("DeckCraneBoom", (0.7, 9.5, 0.7), (1.5, -28.0, 5.8), m_white, isl, (22.0, 0.0, 0.0))

    # Turkish Flag on mast
    add_box("FlagPole", (0.14, 0.14, 6.5), (0.0, -2.0, 25.5), m_dark, isl)
    add_box("TurkishFlag", (0.06, 4.5, 2.8), (0.0, -4.3, 27.2), m_red, isl)

    # Twin Phalanx CIWS Sponson Defense Turrets (Starboard Bow & Port Stern)
    for cname, cx, cy, cz in [("BowCIWS", 12.8, 62.0, 21.8), ("SternCIWS", -13.6, -106.0, 18.8)]:
        add_cyl(f"{cname}_Dome", 1.1, 0.9, 2.6, 10, (cx, cy, cz + 1.3), m_white, root)
        add_cyl(f"{cname}_Gun", 0.25, 0.15, 2.4, 6, (cx, cy + (1.4 if cy > 0 else -1.4), cz + 0.8), m_dark, root, (78.0, 0.0, 0.0))

    # 3 Compact Starboard-Parked TB3 UCAVs (strictly x = +10.2 .. +11.6m -> port landing lane 100% OPEN!)
    for idx, py in enumerate([-62.0, -42.0, 48.0]):
        ux = 10.6
        add_cyl(f"TB3_Fuse_{idx}", 0.55, 0.15, 7.6, 8, (ux, py, 21.6), m_hull, root, (-90.0, 0.0, 0.0))
        add_box(f"TB3_Wing_{idx}", (11.0, 1.4, 0.12), (ux, py + 0.2, 21.75), m_hull, root)


def build_deck_lights_and_anchors(root):
    m_led_g = make_mat_pbr("DeckLight_Green", (0.1, 1.0, 0.35, 1.0), 0.3, 0.0, (0.2, 1.0, 0.4, 1.0), 4.5)
    m_led_r = make_mat_pbr("DeckLight_Red", (1.0, 0.18, 0.12, 1.0), 0.3, 0.0, (1.0, 0.2, 0.12, 1.0), 4.5)
    m_led_w = make_mat_pbr("DeckLight_Amber", (1.0, 0.85, 0.45, 1.0), 0.3, 0.0, (1.0, 0.82, 0.4, 1.0), 4.0)

    for y in range(-105, 85, 16):
        add_box(f"DeckLED_L_{y}", (0.45, 0.45, 0.25), (-15.2, float(y), 21.12), m_led_g, root)
        if abs(y - 4) > 22:
            add_box(f"DeckLED_R_{y}", (0.45, 0.45, 0.25), (15.2, float(y), 21.12), m_led_g, root)
    for y in range(-110, 65, 22):
        add_box(f"CenterLED_{y}", (0.5, 0.8, 0.12), (-2.5, float(y), 21.08), m_led_w, root)
    add_box("OLS_Frame", (1.6, 0.4, 2.2), (-14.8, -42.0, 22.3), m_led_r, root)
    add_box("OLS_Meatball", (0.7, 0.5, 0.7), (-14.8, -42.2, 22.3), m_led_g, root)

    lza = bpy.data.objects.new("Landing_Zone_Anchor", None)
    bpy.context.collection.objects.link(lza)
    lza.parent = root
    lza.location = Vector((-2.5, -35.0, 21.05))


def render_qa_shots():
    world = bpy.data.worlds.new("QAWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.45, 0.62, 1.0)
    sun = bpy.data.lights.new("QASun", type="SUN")
    sun.energy = 3.2
    sun_o = bpy.data.objects.new("QASun", sun)
    bpy.context.collection.objects.link(sun_o)
    sun_o.rotation_euler = Euler((math.radians(45), 0, math.radians(38)), "XYZ")

    cam = bpy.data.cameras.new("QACam")
    cam.clip_end = 2000.0
    cam_o = bpy.data.objects.new("QACam", cam)
    bpy.context.collection.objects.link(cam_o)
    bpy.context.scene.camera = cam_o
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items else "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540

    shots = [
        ("blender_anadolu_hero.png", Vector((-115.0, 145.0, 68.0)), Vector((0.0, 10.0, 16.0))),
        ("blender_anadolu_stern.png", Vector((-65.0, -165.0, 52.0)), Vector((0.0, -15.0, 20.0))),
    ]
    for fname, cpos, target in shots:
        cam_o.location = cpos
        cam_o.rotation_euler = (target - cpos).normalized().to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(QA_DIR / fname)
        bpy.ops.render.render(write_still=True)

    bpy.data.objects.remove(cam_o, do_unlink=True)
    bpy.data.objects.remove(sun_o, do_unlink=True)


def main():
    clear_scene()
    m_hull = make_mat_pbr("Anadolu_HullGrey", (0.38, 0.41, 0.45, 1.0), 0.60, 0.28)
    m_dark = make_mat_pbr("Anadolu_Dark", (0.10, 0.11, 0.12, 1.0), 0.72, 0.35)
    m_glass = make_mat_pbr("Anadolu_BridgeGlass", (0.04, 0.08, 0.12, 1.0), 0.12, 0.25)
    m_red = make_mat_pbr("Anadolu_Red", (0.78, 0.06, 0.12, 1.0), 0.65, 0.0)
    m_white = make_mat_pbr("Anadolu_RadarWhite", (0.82, 0.84, 0.86, 1.0), 0.45, 0.05)
    m_wake = make_mat_pbr("Anadolu_WakeFoam", (0.86, 0.92, 0.96, 1.0), 0.65, 0.0, alpha=0.58)
    m_deck = make_deck_mat()

    root = bpy.data.objects.new("TCG_Anadolu_Root", None)
    bpy.context.collection.objects.link(root)

    build_hull_and_deck(root, m_hull, m_deck, m_dark, m_wake)
    build_island_and_deck_assets(root, m_hull, m_glass, m_dark, m_red, m_white)
    build_deck_lights_and_anchors(root)

    render_qa_shots()

    bpy.ops.export_scene.gltf(
        filepath=str(OUT_GLB),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    print(f"Exported upgraded TCG Anadolu GLB to {OUT_GLB}")


if __name__ == "__main__":
    main()
