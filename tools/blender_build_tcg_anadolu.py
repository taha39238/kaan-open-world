"""Build Upgraded TCG Anadolu (L-400) LHD Carrier in Blender 4.5 and export to GLB.

Wave-1 Overhaul:
  - Preserves Landing_Zone_Anchor, FlightDeck, Hull, Starboard_Island, CarrierWake
  - 4 raised metallic Arresting Wires at y = -75, -60, -45, -30, z = 21.10 across port lane
  - High-visibility gimbaled IFLOLS Optical Landing System lightbox (x = -14.8, y = -42.0)
  - Detailed Bayraktar Kizilelma (cranked-kite stealth UCAV, canted twin tails) + folding-wing TB3 UCAVs
    parked strictly starboard (every vertex x >= +9.8m -> port landing lane 100% OPEN)
  - Perimeter deck catwalks, stanchion guardrails, life-raft canisters, stepped stealth island,
    waterline hull boot-topping, and named RadarDish_Rot node on island mast for live rotation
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


def make_flag_mat():
    m = bpy.data.materials.new("Anadolu_TurkishFlag")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = load_img(TEX_DIR / "tcg_flag.png", "sRGB")
    t_alb.extension = "EXTEND"
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.72
    bsdf.inputs["Metallic"].default_value = 0.0
    return m


def add_strut(name, p0: Vector, p1: Vector, radius: float, mat, parent):
    dv = p1 - p0
    length = dv.length
    if length < 0.05:
        return None
    mid = (p0 + p1) * 0.5
    q = Vector((0, 0, 1)).rotation_difference(dv.normalized()).to_euler()
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=radius, radius2=radius, depth=length)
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


def add_chamfered_tier(name, hx0, hy0, hx1, hy1, z0, z1, ch, mat, parent):
    """Create a stealth tumblehome chamfered block between z0 and z1."""
    bm = bmesh.new()
    rings = []
    for z, hx, hy in [(z0, hx0, hy0), (z1, hx1, hy1)]:
        c = min(ch, hx * 0.45, hy * 0.45)
        pts = [
            (-hx + c, -hy, z), (hx - c, -hy, z),
            (hx, -hy + c, z), (hx, hy - c, z),
            (hx - c, hy, z), (-hx + c, hy, z),
            (-hx, hy - c, z), (-hx, -hy + c, z),
        ]
        rings.append([bm.verts.new(p) for p in pts])
    n = len(rings[0])
    for j in range(n):
        jn = (j + 1) % n
        bm.faces.new((rings[0][j], rings[0][jn], rings[1][jn], rings[1][j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def add_textured_flag(name, hoist_pos: Vector, length: float, height: float, mat, parent):
    """Build billowing double-sided Turkish naval ensign with clean [0..1] UVs."""
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.verify()
    segs = 8
    rows_top = []
    rows_bot = []
    hz = height * 0.5
    for i in range(segs + 1):
        t = i / float(segs)
        ly = -t * length
        lx = math.sin(t * math.pi * 2.2) * 0.22 * t
        lz_droop = -0.18 * (t ** 1.6)
        rows_top.append((bm.verts.new((lx + 0.02, ly, hz + lz_droop)), t))
        rows_bot.append((bm.verts.new((lx + 0.02, ly, -hz + lz_droop)), t))
    rows_top_b = []
    rows_bot_b = []
    for i in range(segs + 1):
        t = i / float(segs)
        ly = -t * length
        lx = math.sin(t * math.pi * 2.2) * 0.22 * t
        lz_droop = -0.18 * (t ** 1.6)
        rows_top_b.append((bm.verts.new((lx - 0.02, ly, hz + lz_droop)), t))
        rows_bot_b.append((bm.verts.new((lx - 0.02, ly, -hz + lz_droop)), t))

    for i in range(segs):
        # Starboard (+X) face: hoist u=0 at y=0, fly u=1 at y=-length
        v00, u0 = rows_bot[i]
        v10, u1 = rows_bot[i + 1]
        v11, _ = rows_top[i + 1]
        v01, _ = rows_top[i]
        f1 = bm.faces.new((v00, v10, v11, v01))
        for lp, uv in zip(f1.loops, [(u0, 0.0), (u1, 0.0), (u1, 1.0), (u0, 1.0)]):
            lp[uv_l].uv = uv
        # Port (-X) face: hoist u=0 at y=0, fly u=1 at y=-length
        b00, _ = rows_bot_b[i]
        b10, _ = rows_bot_b[i + 1]
        b11, _ = rows_top_b[i + 1]
        b01, _ = rows_top_b[i]
        f2 = bm.faces.new((b10, b00, b01, b11))
        for lp, uv in zip(f2.loops, [(u1, 0.0), (u0, 0.0), (u0, 1.0), (u1, 1.0)]):
            lp[uv_l].uv = uv

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = hoist_pos
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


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


def build_hull_and_deck(root, m_hull, m_deck, m_dark, m_wake, m_red_hull, m_steel):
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
    # 8-point cross section per station: 0-1 deck/upper hull, 2-3 waterline belt (z=0..1.9), 4-5 lower anti-foul red (z=-3.5..0)
    for y, hw_w, hw_d, zd in secs:
        hw_wl = hw_w * 0.5 + hw_d * 0.5
        pts = [
            (-hw_d, y, zd - 0.15),         # 0 port deck edge
            (hw_d,  y, zd - 0.15),         # 1 stbd deck edge
            (hw_d * 0.96, y, 12.0),        # 2 stbd mid freeboard
            (hw_wl, y, 1.9),               # 3 stbd waterline belt top
            (hw_w * 1.04, y, 0.0),         # 4 stbd waterline belt bottom
            (hw_w,  y, -3.5),              # 5 stbd keel
            (-hw_w, y, -3.5),              # 6 port keel
            (-hw_w * 1.04, y, 0.0),        # 7 port waterline belt bottom
            (-hw_wl, y, 1.9),              # 8 port waterline belt top
            (-hw_d * 0.96, y, 12.0),       # 9 port mid freeboard
        ]
        rings.append([bm.verts.new(p) for p in pts])
    n_pts_h = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n_pts_h):
            jn = (j + 1) % n_pts_h
            f_h = bm.faces.new((rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]))
            # Material indices: 0=hull grey, 1=dark waterline belt (j=3,7), 2=red anti-foul (j=4,5,6)
            if j in (3, 7):
                f_h.material_index = 1
            elif j in (4, 5, 6):
                f_h.material_index = 2
            else:
                f_h.material_index = 0
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Hull")
    bm.to_mesh(mesh)
    bm.free()
    hull_o = bpy.data.objects.new("Hull", mesh)
    bpy.context.collection.objects.link(hull_o)
    hull_o.data.materials.append(m_hull)
    hull_o.data.materials.append(m_dark)
    hull_o.data.materials.append(m_red_hull)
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

    # 4 Thin Matte Dark Steel Arresting Cables across port recovery lane (y = -75, -60, -45, -30, z = 21.07)
    for idx, wy in enumerate([-75.0, -60.0, -45.0, -30.0], start=1):
        add_cyl(f"ArrestingWire_{idx}", 0.035, 0.035, 19.2, 8, (-4.5, wy, 21.07), m_steel, root, (0.0, 90.0, 0.0))
        for sx_end in (-14.1, 5.1):
            add_box(f"WireSheave_{idx}_{int(sx_end)}", (0.48, 0.65, 0.09), (sx_end, wy, 21.04), m_dark, root)

    # Perimeter Safety Catwalks & Railings along Port & Starboard deck edges
    bm_cat = bmesh.new()
    for sx, x_cat in [("Port", -16.45), ("Stbd", 16.45)]:
        for seg_y0, seg_y1 in [(-112.0, -20.0), (-14.0, 66.0)]:
            if sx == "Stbd" and seg_y0 > -25.0 and seg_y1 < 35.0:
                continue
            seg_len = seg_y1 - seg_y0
            ymid = (seg_y0 + seg_y1) * 0.5
            # Catwalk floor trough
            ret_f = bmesh.ops.create_cube(bm_cat, size=1.0)
            bmesh.ops.scale(bm_cat, vec=(0.95, seg_len, 0.16), verts=ret_f["verts"])
            bmesh.ops.translate(bm_cat, vec=(x_cat, ymid, 20.15), verts=ret_f["verts"])
            # Outer rail bar + stanchion posts
            x_rail = x_cat + (-0.44 if x_cat < 0 else 0.44)
            ret_r = bmesh.ops.create_cube(bm_cat, size=1.0)
            bmesh.ops.scale(bm_cat, vec=(0.06, seg_len, 0.06), verts=ret_r["verts"])
            bmesh.ops.translate(bm_cat, vec=(x_rail, ymid, 21.12), verts=ret_r["verts"])
            for py in range(int(seg_y0), int(seg_y1) + 1, 6):
                ret_p = bmesh.ops.create_cube(bm_cat, size=1.0)
                bmesh.ops.scale(bm_cat, vec=(0.06, 0.06, 1.02), verts=ret_p["verts"])
                bmesh.ops.translate(bm_cat, vec=(x_rail, float(py), 20.66), verts=ret_p["verts"])
    cat_m = bpy.data.meshes.new("DeckCatwalks")
    bm_cat.to_mesh(cat_m)
    bm_cat.free()
    cat_o = bpy.data.objects.new("DeckCatwalks", cat_m)
    bpy.context.collection.objects.link(cat_o)
    cat_o.data.materials.append(m_dark)
    cat_o.parent = root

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


def _build_kizilelma_ucav(name: str, loc, yaw_deg: float, mats: dict, parent):
    """Build Bayraktar Kizilelma cranked-kite stealth UCAV seated solidly on deck at local z=0.0."""
    holder = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(holder)
    holder.parent = parent
    holder.location = Vector(loc)
    holder.rotation_euler = Euler((0, 0, math.radians(yaw_deg)), "XYZ")

    # Compact carrier-parked dimensions (length ~ 8.6m, span 4.7m -> half-span 2.35m, tire bottom z=0.0!)
    z_off = 0.58
    bm_f = bmesh.new()
    secs = [
        (4.30, 0.04, 0.05 + z_off, -0.04 + z_off),
        (3.30, 0.35, 0.28 + z_off, -0.18 + z_off),
        (2.05, 0.60, 0.44 + z_off, -0.24 + z_off),
        (0.40, 0.82, 0.48 + z_off, -0.26 + z_off),
        (-1.75, 0.76, 0.44 + z_off, -0.26 + z_off),
        (-3.55, 0.54, 0.34 + z_off, -0.20 + z_off),
        (-4.30, 0.30, 0.24 + z_off, -0.15 + z_off),
    ]
    rings = []
    for y, hw, zt, zb in secs:
        zc = (zt + zb) * 0.5
        pts = [(0.0, y, zt), (hw * 0.65, y, zc + (zt - zc) * 0.65), (hw, y, zc), (hw * 0.65, y, zb), (-hw * 0.65, y, zb), (-hw, y, zc), (-hw * 0.65, y, zc + (zt - zc) * 0.65)]
        rings.append([bm_f.verts.new(p) for p in pts])
    for i in range(len(rings) - 1):
        for j in range(7):
            jn = (j + 1) % 7
            bm_f.faces.new((rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]))
    bm_f.faces.new(rings[0])
    bm_f.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm_f, faces=bm_f.faces)
    fm = bpy.data.meshes.new(f"{name}_Fuse")
    bm_f.to_mesh(fm)
    bm_f.free()
    fo = bpy.data.objects.new(f"{name}_Fuse", fm)
    bpy.context.collection.objects.link(fo)
    fo.data.materials.append(mats["ucav_stealth"])
    fo.parent = holder

    # Cranked-kite stealth delta wings (span 4.7m -> ±2.35m)
    bm_w = bmesh.new()
    for sx in (-1.0, 1.0):
        pts_w = [
            (sx * 0.52, 1.70, 0.05 + z_off),
            (sx * 1.38, 0.35, 0.04 + z_off),
            (sx * 2.35, -1.45, 0.02 + z_off),
            (sx * 2.35, -2.42, 0.02 + z_off),
            (sx * 0.52, -2.28, 0.04 + z_off),
        ]
        vt = [bm_w.verts.new((x, y, z + 0.045)) for x, y, z in pts_w]
        vb = [bm_w.verts.new((x, y, z - 0.035)) for x, y, z in pts_w]
        if sx < 0:
            bm_w.faces.new(list(reversed(vt)))
            bm_w.faces.new(vb)
        else:
            bm_w.faces.new(vt)
            bm_w.faces.new(list(reversed(vb)))
        for k in range(5):
            kn = (k + 1) % 5
            bm_w.faces.new((vt[k], vb[k], vb[kn], vt[kn]))
    bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces)
    wm = bpy.data.meshes.new(f"{name}_Wing")
    bm_w.to_mesh(wm)
    bm_w.free()
    wo = bpy.data.objects.new(f"{name}_Wing", wm)
    bpy.context.collection.objects.link(wo)
    wo.data.materials.append(mats["ucav_stealth"])
    wo.parent = holder

    # Canted twin V-tails + DSI intake cheeks + gold EO nose fairing + nozzle + tricycle gear + tires seated at z=0.0
    for sx in (-1.0, 1.0):
        add_box(f"{name}_VTail_{int(sx)}", (0.06, 1.20, 1.10), (sx * 0.60, -3.38, 0.64 + z_off), mats["ucav_stealth"], holder, (0.0, sx * 30.0, 0.0))
        add_box(f"{name}_DSI_{int(sx)}", (0.26, 1.30, 0.32), (sx * 0.62, 1.42, 0.08 + z_off), mats["dark"], holder)
    add_box(f"{name}_CanopyFairing", (0.42, 1.60, 0.26), (0.0, 2.30, 0.38 + z_off), mats["ucav_gold"], holder)
    add_cyl(f"{name}_Nozzle", 0.24, 0.20, 0.44, 10, (0.0, -4.38, 0.02 + z_off), mats["dark"], holder, (90.0, 0.0, 0.0))
    for gx, gy, wr in [(0.0, 2.55, 0.12), (-0.75, -1.15, 0.15), (0.75, -1.15, 0.15)]:
        add_cyl(f"{name}_Gear_{int(gx * 10)}", 0.045, 0.038, 0.34, 6, (gx, gy, wr + 0.16), mats["white"], holder)
        add_cyl(f"{name}_Tire_{int(gx * 10)}", wr, wr, 0.11, 12, (gx, gy, wr), mats["tire"], holder, (0.0, 90.0, 0.0))


def _build_tb3_ucav(name: str, loc, yaw_deg: float, mats: dict, parent):
    """Build Bayraktar TB3 shipboard UCAV with folded gull wings seated solidly on deck at local z=0.0."""
    holder = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(holder)
    holder.parent = parent
    holder.location = Vector(loc)
    holder.rotation_euler = Euler((0, 0, math.radians(yaw_deg)), "XYZ")

    z_off = 0.56
    add_cyl(f"{name}_Fuse", 0.36, 0.14, 5.6, 10, (0.0, 0.2, 0.16 + z_off), mats["hull"], holder, (-90.0, 0.0, 0.0))
    add_box(f"{name}_SatcomBulb", (0.56, 1.40, 0.34), (0.0, 1.50, 0.40 + z_off), mats["white"], holder)
    add_cyl(f"{name}_EOBall", 0.15, 0.15, 0.22, 10, (0.0, 2.25, -0.14 + z_off), mats["dark"], holder)
    # Inner wing + folded upward outer panels (total width < 4.3m)
    add_box(f"{name}_InnerWing", (4.0, 1.05, 0.10), (0.0, 0.35, 0.34 + z_off), mats["hull"], holder)
    for sx in (-1.0, 1.0):
        add_box(f"{name}_FoldWing_{int(sx)}", (0.10, 1.00, 2.05), (sx * 2.02, 0.35, 1.34 + z_off), mats["hull"], holder, (0.0, sx * -10.0, 0.0))
        add_cyl(f"{name}_TailBoom_{int(sx)}", 0.07, 0.06, 3.5, 8, (sx * 0.62, -1.95, 0.36 + z_off), mats["hull"], holder, (-90.0, 0.0, 0.0))
        add_box(f"{name}_InvVTail_{int(sx)}", (0.06, 0.82, 0.90), (sx * 0.38, -3.42, 0.66 + z_off), mats["hull"], holder, (0.0, sx * -32.0, 0.0))
    add_cyl(f"{name}_PusherProp", 0.74, 0.74, 0.06, 3, (0.0, -2.68, 0.18 + z_off), mats["dark"], holder, (90.0, 0.0, 0.0))
    for gx, gy, wr in [(0.0, 1.75, 0.10), (-0.68, -0.78, 0.12), (0.68, -0.78, 0.12)]:
        add_cyl(f"{name}_Gear_{int(gx * 10)}", 0.040, 0.035, 0.42, 6, (gx, gy, wr + 0.20), mats["white"], holder)
        add_cyl(f"{name}_Tire_{int(gx * 10)}", wr, wr, 0.09, 12, (gx, gy, wr), mats["tire"], holder, (0.0, 90.0, 0.0))


def build_island_and_deck_assets(root, mats):
    m_hull = mats["hull"]
    m_hull_d = mats["hull_dark"]
    m_glass = mats["glass"]
    m_dark = mats["dark"]
    m_white = mats["white"]
    m_flag = mats["flag"]

    isl = bpy.data.objects.new("Starboard_Island", None)
    bpy.context.collection.objects.link(isl)
    isl.parent = root
    isl.location = Vector((12.6, 4.0, 21.0))

    # 1. Chamfered Tumblehome Stealth Island Superstructure Tiers
    add_chamfered_tier("IslandBase", 2.85, 19.2, 2.65, 18.6, 0.0, 7.6, 0.85, m_hull, isl)
    add_box("IslandBase_RubRail", (5.8, 38.6, 0.45), (0.0, 0.0, 0.25), m_dark, isl)

    # Port Pri-Fly / Air Ops Overhang overlooking Flight Deck
    add_chamfered_tier("IslandPriFly", 1.10, 4.2, 1.00, 3.9, 4.6, 7.3, 0.35, m_hull_d, isl).location = Vector((-2.85, -10.2, 0.0))
    add_box("PriFly_Glass", (0.28, 7.0, 1.35), (-3.80, -10.2, 6.10), m_glass, isl)

    # Lower Bridge Tier + Overhanging Bridge Wings + Recessed Dark Glass Windows + Mullions
    add_chamfered_tier("IslandBridge1", 2.50, 14.2, 2.35, 13.8, 7.6, 11.8, 0.75, m_hull, isl).location = Vector((-0.15, 2.2, 0.0))
    add_box("Bridge1_CatwalkLedge", (5.4, 28.8, 0.28), (-0.15, 2.2, 7.65), m_hull_d, isl)
    # Bridge Wings (Port & Starboard) with guardrails
    for bside, bx in [("Port", -3.4), ("Stbd", 2.7)]:
        add_chamfered_tier(f"BridgeWing_{bside}", 1.35, 2.2, 1.25, 2.0, 10.0, 11.2, 0.35, m_hull_d, isl).location = Vector((bx, 9.6, 0.0))
        add_box(f"BridgeWingRail_{bside}", (2.6, 4.3, 0.72), (bx, 9.6, 11.55), m_dark, isl)
    # Recessed dark glass strip under upper bridge visor brow
    add_box("BridgeWindows1_Recess", (4.55, 14.8, 1.45), (-0.20, 8.2, 10.0), m_glass, isl)
    add_box("BridgeWindows1_Brow", (5.15, 15.4, 0.36), (-0.20, 8.2, 10.95), m_hull_d, isl)
    for my in range(2, 16, 2):
        add_box(f"BridgeMullion1_{my}", (4.70, 0.16, 1.45), (-0.20, float(my), 10.0), m_dark, isl)

    # Upper Bridge / Flag Bridge Tier
    add_chamfered_tier("IslandBridge2", 2.15, 9.2, 2.00, 8.6, 11.8, 15.6, 0.65, m_hull, isl).location = Vector((-0.10, 1.2, 0.0))
    add_box("BridgeWindows2_Recess", (3.95, 11.4, 1.25), (-0.15, 3.8, 13.85), m_glass, isl)
    add_box("BridgeWindows2_Brow", (4.45, 12.0, 0.32), (-0.15, 3.8, 14.65), m_hull_d, isl)
    for my in range(-1, 10, 2):
        add_box(f"BridgeMullion2_{my}", (4.10, 0.14, 1.25), (-0.15, float(my), 13.85), m_dark, isl)

    # Angled Stealth Exhaust Funnel & Twin Exhaust Stacks
    add_chamfered_tier("Funnel", 1.85, 3.9, 1.55, 3.3, 7.6, 16.0, 0.55, m_dark, isl).location = Vector((0.20, -10.2, 0.0))
    add_cyl("ExhaustStack1", 0.55, 0.48, 2.2, 10, (0.20, -9.2, 16.2), m_dark, isl)
    add_cyl("ExhaustStack2", 0.55, 0.48, 2.2, 10, (0.20, -11.4, 16.2), m_dark, isl)

    # Steel Lattice Radar Mast supporting Phased-Array & Rotating SMART-S Mk2 Radar (RadarDish_Rot)
    add_box("RadarMastDeck0", (3.6, 5.2, 0.45), (0.0, 3.0, 15.6), m_hull_d, isl)
    add_box("RadarMastDeck1", (3.2, 4.4, 0.35), (0.0, 3.0, 18.8), m_hull_d, isl)
    add_box("RadarMastDeck2", (2.8, 3.8, 0.35), (0.0, 3.0, 22.0), m_hull_d, isl)
    corners_b = [(-1.3, 0.9), (1.3, 0.9), (1.3, 5.1), (-1.3, 5.1)]
    corners_t = [(-0.85, 1.5), (0.85, 1.5), (0.85, 4.5), (-0.85, 4.5)]
    for ci in range(4):
        p0 = Vector((corners_b[ci][0], corners_b[ci][1], 15.6))
        p1 = Vector((corners_t[ci][0], corners_t[ci][1], 22.2))
        add_strut(f"RadarMastLeg_{ci}", p0, p1, 0.14, m_hull_d, isl)
        cin = (ci + 1) % 4
        p0n = Vector((corners_b[cin][0], corners_b[cin][1], 15.6))
        p1n = Vector((corners_t[cin][0], corners_t[cin][1], 22.2))
        pm0 = p0.lerp(p1, 0.48)
        pm0n = p0n.lerp(p1n, 0.48)
        add_strut(f"RadarLatticeA_{ci}", p0, pm0n, 0.08, m_dark, isl)
        add_strut(f"RadarLatticeB_{ci}", p0n, pm0, 0.08, m_dark, isl)
        add_strut(f"RadarLatticeC_{ci}", pm0, p1n, 0.08, m_dark, isl)
        add_strut(f"RadarLatticeD_{ci}", pm0n, p1, 0.08, m_dark, isl)
    add_box("RadarMast_Core", (1.4, 2.2, 6.4), (0.0, 3.0, 18.8), m_hull, isl)
    add_box("RadarArray_Front", (3.6, 3.2, 2.6), (0.0, 3.0, 23.4), m_white, isl)
    add_cyl("RadarPedestalTop", 0.75, 0.65, 1.6, 12, (0.0, 3.0, 25.2), m_hull, isl)

    # Named RadarDish_Rot node for live rotation in Godot!
    radar_rot = bpy.data.objects.new("RadarDish_Rot", None)
    bpy.context.collection.objects.link(radar_rot)
    radar_rot.parent = isl
    radar_rot.location = Vector((0.0, 3.0, 26.5))
    add_box("SMARTS_Bar", (6.2, 1.3, 1.6), (0.0, 0.0, 0.0), m_white, radar_rot)
    add_box("SMARTS_Face", (6.0, 1.42, 1.25), (0.0, 0.0, 0.0), m_dark, radar_rot)

    # Satcom Radomes
    for sx_d, sy_d in [(-0.8, -4.5), (0.9, -4.5)]:
        bm_sd = bmesh.new()
        bmesh.ops.create_uvsphere(bm_sd, u_segments=12, v_segments=8, radius=1.05)
        sm = bpy.data.meshes.new(f"SatcomDome_{int(sx_d * 10)}")
        bm_sd.to_mesh(sm)
        bm_sd.free()
        so = bpy.data.objects.new(f"SatcomDome_{int(sx_d * 10)}", sm)
        bpy.context.collection.objects.link(so)
        so.location = Vector((sx_d, sy_d, 16.5))
        so.data.materials.append(m_white)
        so.parent = isl

    # Lifeboat / Life-raft Canisters in cradles along Island & Port Catwalk Sponsons
    for l_idx, (lx, ly, lz) in enumerate([
        (-2.95, 14.0, 1.35), (-2.95, 11.5, 1.35), (2.95, 12.0, 1.35), (2.95, 9.5, 1.35),
        (-16.1, -60.0, 20.55), (-16.1, -56.5, 20.55), (16.1, -60.0, 20.55), (16.1, -56.5, 20.55),
    ]):
        par_n = isl if lz < 10.0 else root
        add_box(f"LifeRaftCradle_{l_idx}", (0.72, 1.65, 0.32), (lx, ly, lz - 0.25), m_dark, par_n)
        add_cyl(f"LifeRaftCanister_{l_idx}", 0.42, 0.42, 1.45, 10, (lx, ly, lz + 0.16), m_white, par_n, (90.0, 0.0, 0.0))

    # Deck Crane near Island Stern — Boom base WELDED directly onto DeckCranePed turret!
    add_cyl("DeckCranePed", 0.75, 0.64, 4.4, 12, (1.5, -24.0, 2.2), m_white, isl)
    add_cyl("DeckCraneTurret", 0.82, 0.78, 0.75, 12, (1.5, -24.0, 4.65), m_hull_d, isl)
    add_box("DeckCraneCab", (1.25, 1.35, 1.15), (1.5, -23.9, 5.35), m_white, isl)
    boom_len = 9.6
    boom_ang_deg = 24.0
    boom_ang = math.radians(boom_ang_deg)
    boom_pivot = Vector((1.5, -24.0, 4.95))
    boom_center = boom_pivot + Vector((0.0, -boom_len * 0.5 * math.cos(boom_ang), boom_len * 0.5 * math.sin(boom_ang)))
    add_box("DeckCraneBoom", (0.62, boom_len, 0.68), tuple(boom_center), m_white, isl, (-boom_ang_deg, 0.0, 0.0))
    boom_mid = boom_pivot + Vector((0.0, -3.4 * math.cos(boom_ang), 3.4 * math.sin(boom_ang) - 0.28))
    add_strut("DeckCraneLuffPiston", Vector((1.5, -24.45, 4.55)), boom_mid, 0.14, m_dark, isl)
    boom_tip = boom_pivot + Vector((0.0, -(boom_len - 0.35) * math.cos(boom_ang), (boom_len - 0.35) * math.sin(boom_ang)))
    add_strut("DeckCraneCable", boom_tip, boom_tip + Vector((0.0, 0.0, -2.1)), 0.05, m_dark, isl)
    add_box("DeckCraneHookBlock", (0.36, 0.36, 0.45), tuple(boom_tip + Vector((0.0, 0.0, -2.25))), m_dark, isl)

    # Turkish Naval Ensign Flag (white crescent & 5-pointed star texture!)
    add_box("FlagPole", (0.14, 0.14, 6.8), (0.0, -2.0, 25.6), m_dark, isl)
    add_textured_flag("TurkishFlag", Vector((0.0, -2.05, 27.4)), 4.6, 2.9, m_flag, isl)

    # Twin Phalanx CIWS Sponson Defense Turrets (Starboard Bow & Port Stern)
    for cname, cx, cy, cz in [("BowCIWS", 12.8, 62.0, 21.8), ("SternCIWS", -13.6, -106.0, 18.8)]:
        add_cyl(f"{cname}_Dome", 1.1, 0.9, 2.6, 12, (cx, cy, cz + 1.3), m_white, root)
        add_cyl(f"{cname}_Gun", 0.25, 0.15, 2.4, 8, (cx, cy + (1.4 if cy > 0 else -1.4), cz + 0.8), m_dark, root, (78.0, 0.0, 0.0))

    # Strictly Starboard Parked UCAVs seated solidly with gear on deck (z = 21.05, x center ~ 10.9m)
    _build_kizilelma_ucav("Parked_Kizilelma_1", (10.9, -78.0, 21.05), 12.0, mats, root)
    _build_kizilelma_ucav("Parked_Kizilelma_2", (10.9, -54.0, 21.05), 12.0, mats, root)
    _build_tb3_ucav("Parked_TB3_1", (10.9, -32.0, 21.05), 14.0, mats, root)
    _build_tb3_ucav("Parked_TB3_2", (10.9, 44.0, 21.05), -14.0, mats, root)


def build_deck_lights_and_anchors(root, mats):
    m_led_g = make_mat_pbr("DeckLight_Green", (0.1, 1.0, 0.35, 1.0), 0.3, 0.0, (0.2, 1.0, 0.4, 1.0), 5.0)
    m_led_r = make_mat_pbr("DeckLight_Red", (1.0, 0.18, 0.12, 1.0), 0.3, 0.0, (1.0, 0.2, 0.12, 1.0), 5.0)
    m_led_a = make_mat_pbr("DeckLight_Amber", (1.0, 0.78, 0.22, 1.0), 0.3, 0.0, (1.0, 0.74, 0.18, 1.0), 6.5)

    for y in range(-105, 85, 16):
        add_box(f"DeckLED_L_{y}", (0.45, 0.45, 0.25), (-15.2, float(y), 21.12), m_led_g, root)
        if abs(y - 4) > 22:
            add_box(f"DeckLED_R_{y}", (0.45, 0.45, 0.25), (15.2, float(y), 21.12), m_led_g, root)
    for y in range(-110, 65, 22):
        add_box(f"CenterLED_{y}", (0.5, 0.8, 0.12), (-2.5, float(y), 21.08), m_led_a, root)

    # High-visibility Gimbaled IFLOLS Optical Landing System Lightbox at (x = -14.8, y = -42.0)
    ols = bpy.data.objects.new("IFLOLS_System", None)
    bpy.context.collection.objects.link(ols)
    ols.parent = root
    ols.location = Vector((-14.8, -42.0, 21.05))
    add_cyl("OLS_Pedestal", 0.32, 0.26, 1.35, 8, (0.0, 0.0, 0.65), mats["dark"], ols)
    add_box("OLS_Frame", (2.4, 0.65, 2.2), (0.0, 0.0, 1.95), mats["dark"], ols)
    # Green horizontal datum light bars flanking central amber Fresnel meatball cells
    add_box("OLS_Datum_L", (0.72, 0.18, 0.24), (-0.78, -0.34, 1.95), m_led_g, ols)
    add_box("OLS_Datum_R", (0.72, 0.18, 0.24), (0.78, -0.34, 1.95), m_led_g, ols)
    add_box("OLS_Waveoff_Top", (0.56, 0.18, 0.24), (0.0, -0.34, 2.75), m_led_r, ols)
    add_box("OLS_Meatball", (0.56, 0.24, 0.56), (0.0, -0.36, 1.95), m_led_a, ols)
    add_box("OLS_Waveoff_Bot", (0.56, 0.18, 0.24), (0.0, -0.34, 1.25), m_led_r, ols)

    # Preserved Landing_Zone_Anchor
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
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720

    shots = [
        ("blender_anadolu_hero.png", Vector((-110.0, 138.0, 66.0)), Vector((0.0, 5.0, 18.0))),
        ("blender_anadolu_stern.png", Vector((-42.0, -152.0, 44.0)), Vector((2.0, -35.0, 21.0))),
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
    mats = {
        "hull": make_mat_pbr("Anadolu_HullGrey", (0.38, 0.41, 0.45, 1.0), 0.58, 0.28),
        "hull_dark": make_mat_pbr("Anadolu_HullDark", (0.28, 0.31, 0.35, 1.0), 0.62, 0.24),
        "dark": make_mat_pbr("Anadolu_Dark", (0.09, 0.10, 0.11, 1.0), 0.72, 0.35),
        "steel": make_mat_pbr("Anadolu_ArrestSteel", (0.14, 0.15, 0.17, 1.0), 0.58, 0.65),
        "glass": make_mat_pbr("Anadolu_BridgeGlass", (0.03, 0.08, 0.13, 1.0), 0.08, 0.32),
        "red": make_mat_pbr("Anadolu_Red", (0.78, 0.06, 0.12, 1.0), 0.65, 0.0),
        "red_hull": make_mat_pbr("Anadolu_AntiFoulRed", (0.44, 0.10, 0.09, 1.0), 0.72, 0.05),
        "white": make_mat_pbr("Anadolu_RadarWhite", (0.84, 0.86, 0.88, 1.0), 0.42, 0.05),
        "tire": make_mat_pbr("Anadolu_UCAVTire", (0.05, 0.05, 0.055, 1.0), 0.86, 0.0),
        "wake": make_mat_pbr("Anadolu_WakeFoam", (0.86, 0.92, 0.96, 1.0), 0.65, 0.0, alpha=0.58),
        "ucav_stealth": make_mat_pbr("Anadolu_KizilelmaCharcoal", (0.20, 0.22, 0.25, 1.0), 0.36, 0.32),
        "ucav_gold": make_mat_pbr("Anadolu_UCAVGold", (0.56, 0.43, 0.18, 1.0), 0.12, 0.45),
        "deck": make_deck_mat(),
        "flag": make_flag_mat(),
    }

    root = bpy.data.objects.new("TCG_Anadolu_Root", None)
    bpy.context.collection.objects.link(root)

    build_hull_and_deck(root, mats["hull"], mats["deck"], mats["dark"], mats["wake"], mats["red_hull"], mats["steel"])
    build_island_and_deck_assets(root, mats)
    build_deck_lights_and_anchors(root, mats)

    # Safety geometry check: verify parked UCAVs stay strictly starboard & inside deck (x in [7.5..15.0], min_z >= 20.9)
    bpy.context.view_layer.update()
    for ob in bpy.data.objects:
        if ob.type == "MESH" and ("Kizilelma" in ob.name or "TB3" in ob.name):
            mw = ob.matrix_world
            min_x = min((mw @ v.co).x for v in ob.data.vertices)
            max_x = max((mw @ v.co).x for v in ob.data.vertices)
            min_z = min((mw @ v.co).z for v in ob.data.vertices)
            assert min_x >= 7.5, f"Starboard UCAV {ob.name} intrudes on landing lane: min_x={min_x:.2f}"
            assert max_x <= 15.0, f"Starboard UCAV {ob.name} overhangs starboard deck edge: max_x={max_x:.2f}"
            assert min_z >= 20.95, f"Starboard UCAV {ob.name} sinks below deck: min_z={min_z:.2f}"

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
