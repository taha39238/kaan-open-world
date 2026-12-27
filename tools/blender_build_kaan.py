"""Build museum-grade articulated TUSAŞ KAAN (TF-X) hero model in Blender 4.5 -> GLB.

Official TUSAŞ KAAN dimensions:
  - Length: 20.30 m (nose +10.45 m to tail -9.85 m)
  - Wingspan: 13.40 m (x = -6.70 m to +6.70 m)
  - Height: ~4.95 m (gears to vertical tail tips)

Orientation convention:
  - Nose points +Y in Blender -> exports as -Z forward in Godot (export_yup=True).
  - Wings span along X (+X right, -X left).
  - Up is +Z in Blender -> exports as +Y up in Godot.

Articulated child node names preserved in GLB:
  - Canopy_Pivot (front-hinged at y=+7.50, z=+0.86)
  - Aileron_L, Aileron_R, Flap_L, Flap_R
  - Stabilator_L, Stabilator_R, Rudder_L, Rudder_R, SpeedBrake
  - Gear_Nose, Gear_Left, Gear_Right
  - Nozzle_L, Nozzle_R, NozzleGlow_L, NozzleGlow_R, Afterburner_Anchor_L, Afterburner_Anchor_R
  - Cockpit_Camera_Anchor, HUD_Glass_Quad, MFD_Left, MFD_Center, MFD_Right
  - Stick_Pivot, Throttle_Pivot, Pilot_Body
"""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
TEX_DIR = ROOT / "assets" / "textures"
OUT_GLB = ROOT / "assets" / "models" / "kaan.glb"
QA_DIR = ROOT / "screenshots" / "qa"
OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
QA_DIR.mkdir(parents=True, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_image(path: Path, colorspace="sRGB"):
    img = bpy.data.images.load(str(path), check_existing=True)
    try:
        img.colorspace_settings.name = colorspace
    except Exception:
        pass
    return img


def make_kaan_materials():
    mats = {}

    # 1. Fuselage & Wings Have-Glass V Stealth Coating (4K PBR)
    m_body = bpy.data.materials.new("KAAN_Stealth_Body")
    m_body.use_nodes = True
    nt = m_body.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = load_image(TEX_DIR / "kaan_albedo.png", "sRGB")
    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

    tex_rgh = nt.nodes.new("ShaderNodeTexImage")
    tex_rgh.image = load_image(TEX_DIR / "kaan_roughness.png", "Non-Color")
    nt.links.new(tex_rgh.outputs["Color"], bsdf.inputs["Roughness"])

    tex_met = nt.nodes.new("ShaderNodeTexImage")
    tex_met.image = load_image(TEX_DIR / "kaan_metallic.png", "Non-Color")
    nt.links.new(tex_met.outputs["Color"], bsdf.inputs["Metallic"])

    tex_nrm = nt.nodes.new("ShaderNodeTexImage")
    tex_nrm.image = load_image(TEX_DIR / "kaan_normal.png", "Non-Color")
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = 0.65
    nt.links.new(tex_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])
    mats["body"] = m_body

    # 2. Tail Fin with Turkish Flag + 02 KAAN (2K texture)
    m_tail = bpy.data.materials.new("KAAN_Tail_Decal")
    m_tail.use_nodes = True
    nt = m_tail.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex_t = nt.nodes.new("ShaderNodeTexImage")
    tex_t.image = load_image(TEX_DIR / "kaan_tail.png", "sRGB")
    tex_t.extension = "EXTEND"
    nt.links.new(tex_t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = 0.22
    bsdf.inputs["Roughness"].default_value = 0.44
    mats["tail"] = m_tail

    # 3. Darker Composite Radome Nose Cone
    m_rad = bpy.data.materials.new("KAAN_Radome")
    m_rad.use_nodes = True
    b = m_rad.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.18, 0.20, 0.22, 1.0)
    b.inputs["Roughness"].default_value = 0.34
    b.inputs["Metallic"].default_value = 0.12
    mats["radome"] = m_rad

    # 4. Carbon Matte Cockpit Tub / S-Duct / Interior
    m_dark = bpy.data.materials.new("KAAN_Dark_Matte")
    m_dark.use_nodes = True
    b = m_dark.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.042, 0.046, 0.052, 1.0)
    b.inputs["Roughness"].default_value = 0.80
    b.inputs["Metallic"].default_value = 0.14
    mats["dark"] = m_dark

    # 5. Deep Gunmetal Shroud / Collar / Flameholders
    m_gun = bpy.data.materials.new("KAAN_Titanium_Dark")
    m_gun.use_nodes = True
    b = m_gun.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.14, 0.15, 0.17, 1.0)
    b.inputs["Metallic"].default_value = 0.88
    b.inputs["Roughness"].default_value = 0.34
    mats["gunmetal"] = m_gun

    # 6. Heat-Tempered Titanium F110 Exhaust Petals (1K PBR)
    m_ti = bpy.data.materials.new("KAAN_Nozzle_Titanium")
    m_ti.use_nodes = True
    nt_ti = m_ti.node_tree
    b_ti = nt_ti.nodes["Principled BSDF"]
    t_na = nt_ti.nodes.new("ShaderNodeTexImage")
    t_na.image = load_image(TEX_DIR / "kaan_nozzle_albedo.png", "sRGB")
    t_na.extension = "EXTEND"
    nt_ti.links.new(t_na.outputs["Color"], b_ti.inputs["Base Color"])
    t_nr = nt_ti.nodes.new("ShaderNodeTexImage")
    t_nr.image = load_image(TEX_DIR / "kaan_nozzle_rough.png", "Non-Color")
    t_nr.extension = "EXTEND"
    nt_ti.links.new(t_nr.outputs["Color"], b_ti.inputs["Roughness"])
    t_nm = nt_ti.nodes.new("ShaderNodeTexImage")
    t_nm.image = load_image(TEX_DIR / "kaan_nozzle_metal.png", "Non-Color")
    t_nm.extension = "EXTEND"
    nt_ti.links.new(t_nm.outputs["Color"], b_ti.inputs["Metallic"])
    mats["nozzle_ti"] = m_ti

    # 7. Inner Nozzle Divergent Ceramic Liner (subtle glow, overridden/driven dynamically in Godot VFX)
    m_nglow = bpy.data.materials.new("KAAN_Nozzle_InnerGlow")
    m_nglow.use_nodes = True
    b_ng = m_nglow.node_tree.nodes["Principled BSDF"]
    b_ng.inputs["Base Color"].default_value = (0.055, 0.050, 0.048, 1.0)
    b_ng.inputs["Metallic"].default_value = 0.65
    b_ng.inputs["Roughness"].default_value = 0.55
    if "Emission Color" in b_ng.inputs:
        b_ng.inputs["Emission Color"].default_value = (0.85, 0.25, 0.04, 1.0)
        b_ng.inputs["Emission Strength"].default_value = 0.05
    mats["nozzle_glow"] = m_nglow

    # 8. Stealth Gold-Amber ITO Tinted Canopy Glass
    m_glass = bpy.data.materials.new("KAAN_Canopy_Glass")
    m_glass.use_nodes = True
    m_glass.blend_method = "BLEND" if hasattr(m_glass, "blend_method") else "HASHED"
    b = m_glass.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.56, 0.43, 0.18, 1.0)
    b.inputs["Metallic"].default_value = 0.12
    b.inputs["Roughness"].default_value = 0.04
    b.inputs["Alpha"].default_value = 0.18
    mats["glass"] = m_glass

    # 9. HUD Combiner & MFD Screens
    m_hud = bpy.data.materials.new("KAAN_HUD_Glass")
    m_hud.use_nodes = True
    m_hud.blend_method = "BLEND" if hasattr(m_hud, "blend_method") else "HASHED"
    b = m_hud.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.12, 0.90, 0.42, 1.0)
    b.inputs["Alpha"].default_value = 0.02
    b.inputs["Roughness"].default_value = 0.04
    mats["hud"] = m_hud

    m_mfd = bpy.data.materials.new("KAAN_MFD_Screen")
    m_mfd.use_nodes = True
    b = m_mfd.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.04, 0.24, 0.22, 1.0)
    b.inputs["Roughness"].default_value = 0.12
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = (0.14, 0.85, 0.62, 1.0)
        b.inputs["Emission Strength"].default_value = 2.0
    mats["mfd"] = m_mfd

    # 10. Pilot Flight Suit, Dark Visor, Gear Chrome & Tire
    m_suit = bpy.data.materials.new("KAAN_Pilot_Suit")
    m_suit.use_nodes = True
    b = m_suit.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.16, 0.19, 0.16, 1.0)
    b.inputs["Roughness"].default_value = 0.82
    mats["suit"] = m_suit

    m_chrome = bpy.data.materials.new("KAAN_Gear_Strut")
    m_chrome.use_nodes = True
    b = m_chrome.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.68, 0.70, 0.72, 1.0)
    b.inputs["Metallic"].default_value = 0.94
    b.inputs["Roughness"].default_value = 0.20
    mats["chrome"] = m_chrome

    m_tire = bpy.data.materials.new("KAAN_Tire_Rubber")
    m_tire.use_nodes = True
    b = m_tire.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.055, 0.055, 0.06, 1.0)
    b.inputs["Roughness"].default_value = 0.86
    mats["tire"] = m_tire

    m_nav_r = bpy.data.materials.new("KAAN_Nav_Red")
    m_nav_r.use_nodes = True
    b = m_nav_r.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (1.0, 0.15, 0.12, 1.0)
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = (1.0, 0.15, 0.10, 1.0)
        b.inputs["Emission Strength"].default_value = 4.0
    mats["nav_r"] = m_nav_r

    m_nav_g = bpy.data.materials.new("KAAN_Nav_Green")
    m_nav_g.use_nodes = True
    b = m_nav_g.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.15, 1.0, 0.35, 1.0)
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = (0.15, 1.0, 0.35, 1.0)
        b.inputs["Emission Strength"].default_value = 4.0
    mats["nav_g"] = m_nav_g

    m_yellow = bpy.data.materials.new("KAAN_Warn_Yellow")
    m_yellow.use_nodes = True
    b = m_yellow.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.95, 0.78, 0.08, 1.0)
    b.inputs["Roughness"].default_value = 0.45
    mats["yellow"] = m_yellow

    return mats


def create_mesh_obj(name: str, bm: bmesh.types.BMesh, mat=None, parent=None, location=(0, 0, 0), smooth=True):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(location)
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj


def assign_planar_uv(bm: bmesh.types.BMesh, x_range=(-7.0, 7.0), y_range=(-10.5, 10.5)):
    uv_layer = bm.loops.layers.uv.verify()
    dx = max(0.001, x_range[1] - x_range[0])
    dy = max(0.001, y_range[1] - y_range[0])
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            u = max(0.002, min(0.998, (co.x - x_range[0]) / dx))
            v = max(0.002, min(0.998, (co.y - y_range[0]) / dy))
            loop[uv_layer].uv = (u, v)


def _eval_fuselage_ring_points(st: tuple):
    """Return 36 smooth clockwise (x, y, z) points around fuselage cross section."""
    y, hw, zt, zc, zb, nac_blend, c_w, c_fz = st
    n_half = 18
    pts = []

    for k in range(n_half):
        t = k / float(n_half)
        ang = t * math.pi
        s = math.cos(ang)  # +1 .. -1
        x = s * hw
        arch = math.sin(ang)
        z_smooth = zc + (zt - zc) * (arch ** 0.78)

        if nac_blend > 0.001:
            d_nac = abs(abs(x) - 0.76) / 0.62
            nac_hump = math.exp(-(d_nac ** 2) * 1.65)
            d_ctr = abs(x) / 0.42
            ctr_trough = math.exp(-(d_ctr ** 2) * 1.85)
            z_nac = zc + (zt - zc) * (0.28 * arch + 0.78 * nac_hump - 0.46 * ctr_trough)
            z = z_smooth * (1.0 - nac_blend) + z_nac * nac_blend
        elif c_w > 0.01:
            if abs(x) <= c_w:
                tc = abs(x) / c_w
                z = c_fz + (zt - c_fz) * (tc ** 2.6)
            else:
                to_c = (abs(x) - c_w) / max(0.05, hw - c_w)
                z = zt * (1.0 - to_c ** 1.15) + zc * (to_c ** 1.15)
        else:
            z = z_smooth
        pts.append((x, y, z))

    for k in range(n_half):
        t = k / float(n_half)
        ang = t * math.pi
        s = -math.cos(ang)  # -1 .. +1
        x = s * hw
        arch = math.sin(ang)
        z_smooth = zc - (zc - zb) * (arch ** 0.72)

        if nac_blend > 0.001:
            d_nac = abs(abs(x) - 0.76) / 0.62
            nac_belly = math.exp(-(d_nac ** 2) * 1.55)
            d_ctr = abs(x) / 0.38
            ctr_recess = math.exp(-(d_ctr ** 2) * 2.0)
            z_nac = zc - (zc - zb) * (0.24 * arch + 0.80 * nac_belly - 0.48 * ctr_recess)
            z = z_smooth * (1.0 - nac_blend) + z_nac * nac_blend
        else:
            z = z_smooth
        pts.append((x, y, z))

    return pts


def build_fuselage_and_nacelles(root_empty, mats):
    """Build 20.3m 5th-gen blended chined fuselage with cockpit tub, DSI intakes, twin tailbooms & 16-petal nozzles."""
    bm = bmesh.new()

    stations = [
        (10.45, 0.04, 0.02, 0.00, -0.02, 0.0, 0.0, 0.0),
        (10.22, 0.14, 0.11, 0.01, -0.10, 0.0, 0.0, 0.0),
        (9.75,  0.34, 0.24, 0.03, -0.22, 0.0, 0.0, 0.0),
        (9.05,  0.58, 0.42, 0.06, -0.36, 0.0, 0.0, 0.0),
        (8.25,  0.78, 0.62, 0.09, -0.48, 0.0, 0.0, 0.0),
        (7.65,  0.90, 0.84, 0.12, -0.54, 0.0, 0.0, 0.0),
        # Long smooth cockpit bay
        (7.32,  0.96, 0.90, 0.14, -0.58, 0.0, 0.42, 0.26),
        (6.55,  1.06, 0.92, 0.16, -0.62, 0.0, 0.48, 0.22),
        (5.70,  1.20, 0.92, 0.17, -0.64, 0.0, 0.48, 0.22),
        (4.85,  1.42, 0.92, 0.17, -0.66, 0.0, 0.45, 0.26),
        (4.18,  1.72, 0.94, 0.16, -0.68, 0.0, 0.36, 0.38),
        # Swept dorsal spine & LERX wing root
        (3.82,  1.92, 0.96, 0.16, -0.68, 0.0, 0.0, 0.0),
        (2.85,  2.22, 0.92, 0.14, -0.68, 0.05, 0.0, 0.0),
        (1.40,  2.18, 0.86, 0.12, -0.66, 0.22, 0.0, 0.0),
        (-0.40, 2.08, 0.82, 0.10, -0.64, 0.48, 0.0, 0.0),
        (-2.40, 1.98, 0.78, 0.09, -0.62, 0.75, 0.0, 0.0),
        (-4.50, 1.88, 0.72, 0.08, -0.60, 0.94, 0.0, 0.0),
        (-6.40, 1.72, 0.68, 0.07, -0.58, 1.00, 0.0, 0.0),
        (-7.85, 1.54, 0.65, 0.06, -0.56, 1.00, 0.0, 0.0),
        (-8.62, 1.46, 0.62, 0.04, -0.54, 1.00, 0.0, 0.0),
    ]

    rings = [[bm.verts.new(p) for p in _eval_fuselage_ring_points(st)] for st in stations]
    n_pts = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(n_pts):
            jn = (j + 1) % n_pts
            try:
                bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            except ValueError:
                pass

    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    assign_planar_uv(bm)

    fuse = create_mesh_obj("Fuselage", bm, mat=mats["body"], parent=root_empty, smooth=True)
    fuse.data.materials.append(mats["radome"])
    fuse.data.materials.append(mats["dark"])
    for poly in fuse.data.polygons:
        verts = [fuse.data.vertices[vi].co for vi in poly.vertices]
        cy = sum(v.y for v in verts) / len(verts)
        cx = sum(v.x for v in verts) / len(verts)
        cz = sum(v.z for v in verts) / len(verts)
        if cy >= 8.92:
            poly.material_index = 1
        elif 4.10 <= cy <= 7.42 and abs(cx) < 0.50 and cz > 0.15:
            poly.material_index = 2

    # Central Aft Tail Sting / Beavertail between twin nozzles
    bm_st = bmesh.new()
    sting_secs = [
        (-7.60, 0.34, 0.40, -0.32),
        (-8.45, 0.32, 0.28, -0.24),
        (-9.15, 0.22, 0.12, -0.09),
        (-9.72, 0.08, 0.04, -0.02),
    ]
    st_rings = []
    for sy, shw, szt, szb in sting_secs:
        spts = [
            (-shw, sy, (szt + szb) * 0.5),
            (-shw * 0.6, sy, szt),
            (0.0, sy, szt + 0.02),
            (shw * 0.6, sy, szt),
            (shw, sy, (szt + szb) * 0.5),
            (shw * 0.6, sy, szb),
            (0.0, sy, szb - 0.01),
            (-shw * 0.6, sy, szb),
        ]
        st_rings.append([bm_st.verts.new(p) for p in spts])
    for i in range(len(st_rings) - 1):
        for j in range(8):
            jn = (j + 1) % 8
            bm_st.faces.new((st_rings[i][j], st_rings[i][jn], st_rings[i + 1][jn], st_rings[i + 1][j]))
    bm_st.faces.new(st_rings[0])
    bm_st.faces.new(list(reversed(st_rings[-1])))
    bmesh.ops.recalc_face_normals(bm_st, faces=bm_st.faces)
    assign_planar_uv(bm_st)
    create_mesh_obj("CentralTailSting", bm_st, mat=mats["body"], parent=fuse)

    # Outer Angular Stealth Tailbooms flanking nozzles
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        bm_tb = bmesh.new()
        tb_secs = [
            (-5.40, 1.18, 1.62, 0.34, -0.26),
            (-6.80, 1.24, 1.78, 0.36, -0.20),
            (-8.30, 1.26, 1.76, 0.30, -0.14),
            (-9.60, 1.28, 1.56, 0.14, -0.05),
        ]
        t_rings = []
        for ty, xi, xo, zt, zb in tb_secs:
            tpts = [
                (sx * xi, ty, zt),
                (sx * ((xi + xo) * 0.5), ty, zt + 0.06),
                (sx * xo, ty, (zt + zb) * 0.5 + 0.04),
                (sx * xo * 0.96, ty, zb),
                (sx * xi, ty, zb),
            ]
            t_rings.append([bm_tb.verts.new(p) for p in tpts])
        for i in range(len(t_rings) - 1):
            for j in range(5):
                jn = (j + 1) % 5
                bm_tb.faces.new((t_rings[i][j], t_rings[i][jn], t_rings[i + 1][jn], t_rings[i + 1][j]))
        bm_tb.faces.new(t_rings[0])
        bm_tb.faces.new(list(reversed(t_rings[-1])))
        bmesh.ops.recalc_face_normals(bm_tb, faces=bm_tb.faces)
        assign_planar_uv(bm_tb)
        create_mesh_obj(f"TailBoom_{side}", bm_tb, mat=mats["body"], parent=fuse)

    # Swept Trapezoidal DSI Side Intakes + Aerodynamic Compression Bump + Deep S-Duct
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        bm_in = bmesh.new()
        in_secs = [
            [(sx * 0.96, 4.55, 0.16), (sx * 1.48, 4.25, 0.12), (sx * 1.40, 4.08, -0.52), (sx * 0.92, 4.22, -0.54)],
            [(sx * 0.90, 3.00, 0.22), (sx * 1.56, 3.00, 0.15), (sx * 1.46, 3.00, -0.58), (sx * 0.88, 3.00, -0.58)],
            [(sx * 0.84, 0.20, 0.34), (sx * 1.52, 0.20, 0.18), (sx * 1.42, 0.20, -0.58), (sx * 0.82, 0.20, -0.58)],
            [(sx * 0.78, -4.20, 0.44), (sx * 1.42, -4.20, 0.24), (sx * 1.34, -4.20, -0.52), (sx * 0.76, -4.20, -0.52)],
            [(sx * 0.72, -7.80, 0.42), (sx * 1.28, -7.80, 0.22), (sx * 1.22, -7.80, -0.44), (sx * 0.70, -7.80, -0.44)],
        ]
        i_rings = [[bm_in.verts.new(p) for p in sec] for sec in in_secs]
        for k in range(len(i_rings) - 1):
            for j in range(4):
                jn = (j + 1) % 4
                bm_in.faces.new((i_rings[k][j], i_rings[k][jn], i_rings[k + 1][jn], i_rings[k + 1][j]))
        bm_in.faces.new(i_rings[0])
        bm_in.faces.new(list(reversed(i_rings[-1])))
        bmesh.ops.recalc_face_normals(bm_in, faces=bm_in.faces)
        assign_planar_uv(bm_in)
        create_mesh_obj(f"IntakeCowl_{side}", bm_in, mat=mats["body"], parent=fuse)

        # Smooth DSI Bump tucked neatly inside the intake opening
        bm_dsi = bmesh.new()
        ret_dsi = bmesh.ops.create_uvsphere(bm_dsi, u_segments=14, v_segments=10, radius=1.0)
        bmesh.ops.scale(bm_dsi, vec=(0.22, 0.78, 0.30), verts=ret_dsi["verts"])
        bmesh.ops.translate(bm_dsi, vec=(sx * 0.96, 4.18, -0.18), verts=ret_dsi["verts"])
        assign_planar_uv(bm_dsi)
        create_mesh_obj(f"DSIBump_{side}", bm_dsi, mat=mats["body"], parent=fuse)

        bm_cav = bmesh.new()
        ret_cav = bmesh.ops.create_cube(bm_cav, size=1.0)
        bmesh.ops.scale(bm_cav, vec=(0.40, 1.85, 0.52), verts=ret_cav["verts"])
        bmesh.ops.translate(bm_cav, vec=(sx * 1.22, 3.30, -0.20), verts=ret_cav["verts"])
        create_mesh_obj(f"IntakeDuct_{side}", bm_cav, mat=mats["dark"], parent=fuse)

    # HERO REAR ENGINE ASSEMBLY: Sawtooth Stealth Collar + 16-Petal F110 Nozzles + Open Flameholder Tunnel
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        nz_pivot = bpy.data.objects.new(f"Nozzle_{side}", None)
        bpy.context.collection.objects.link(nz_pivot)
        nz_pivot.parent = fuse
        nz_pivot.location = Vector((sx * 0.76, -8.58, 0.04))

        # 1. Compact Sawtooth Nacelle Collar (flush with 0.56m nacelle radius -> zero ugly drum bulge!)
        bm_sh = bmesh.new()
        n_sh = 24
        r_f, r_b = 0.56, 0.54
        ring_f = [bm_sh.verts.new((math.cos(i * math.tau / n_sh) * r_f, 0.42, math.sin(i * math.tau / n_sh) * r_f)) for i in range(n_sh)]
        ring_b = []
        for i in range(n_sh):
            ang = i * math.tau / n_sh
            teeth = 0.11 if (i % 2 == 0) else -0.02
            ring_b.append(bm_sh.verts.new((math.cos(ang) * r_b, -0.06 - teeth, math.sin(ang) * r_b)))
        for i in range(n_sh):
            inext = (i + 1) % n_sh
            bm_sh.faces.new((ring_f[i], ring_b[i], ring_b[inext], ring_f[inext]))
        bmesh.ops.recalc_face_normals(bm_sh, faces=bm_sh.faces)
        assign_planar_uv(bm_sh)
        create_mesh_obj(f"NozzleCollar_{side}", bm_sh, mat=mats["gunmetal"], parent=nz_pivot)

        # 2. Outer Titanium 16-Petal Overlapping Turkey Feathers (heat-tempered PBR + hinge actuators)
        bm_petals = bmesh.new()
        uv_p = bm_petals.loops.layers.uv.verify()
        n_petals = 16
        for k in range(n_petals):
            a_center = (k / float(n_petals)) * math.tau
            is_outer = (k % 2 == 0)
            r0 = 0.545 if is_outer else 0.520
            r1 = 0.445 if is_outer else 0.420
            half_ang0 = math.radians(13.5 if is_outer else 12.0)
            half_ang1 = math.radians(11.0 if is_outer else 9.8)
            y0, y_mid, y1 = 0.02, -0.44, -0.90
            r_mid = r0 * 0.48 + r1 * 0.52
            half_ang_mid = half_ang0 * 0.5 + half_ang1 * 0.5
            t_wall = 0.018

            rows_spec = [
                (y0, r0, half_ang0, 1.0),
                (y_mid, r_mid, half_ang_mid, 0.5),
                (y1, r1, half_ang1, 0.0),
            ]
            top_rows = []
            bot_rows = []
            for yv, rv, ha, v_uv in rows_spec:
                tr, br = [], []
                for li, s_u in enumerate([-1.0, 0.0, 1.0]):
                    ang = a_center + s_u * ha
                    crown = 0.010 if li == 1 else 0.0
                    cx_o, cz_o = math.cos(ang) * (rv + crown), math.sin(ang) * (rv + crown)
                    cx_i, cz_i = math.cos(ang) * (rv - t_wall), math.sin(ang) * (rv - t_wall)
                    tr.append((bm_petals.verts.new((cx_o, yv, cz_o)), li * 0.5, v_uv))
                    br.append((bm_petals.verts.new((cx_i, yv, cz_i)), li * 0.5, v_uv))
                top_rows.append(tr)
                bot_rows.append(br)

            for ri in range(2):
                for ci in range(2):
                    f_out = bm_petals.faces.new((top_rows[ri][ci][0], top_rows[ri + 1][ci][0], top_rows[ri + 1][ci + 1][0], top_rows[ri][ci + 1][0]))
                    uvs_o = [(top_rows[ri][ci][1], top_rows[ri][ci][2]), (top_rows[ri + 1][ci][1], top_rows[ri + 1][ci][2]), (top_rows[ri + 1][ci + 1][1], top_rows[ri + 1][ci + 1][2]), (top_rows[ri][ci + 1][1], top_rows[ri][ci + 1][2])]
                    for lp, uv in zip(f_out.loops, uvs_o):
                        lp[uv_p].uv = uv
                    f_in = bm_petals.faces.new((bot_rows[ri][ci][0], bot_rows[ri][ci + 1][0], bot_rows[ri + 1][ci + 1][0], bot_rows[ri + 1][ci][0]))
                    for lp, uv in zip(f_in.loops, uvs_o):
                        lp[uv_p].uv = uv
            for ci in range(2):
                bm_petals.faces.new((top_rows[2][ci][0], bot_rows[2][ci][0], bot_rows[2][ci + 1][0], top_rows[2][ci + 1][0]))

            if is_outer:
                ax, az = math.cos(a_center) * (r0 + 0.018), math.sin(a_center) * (r0 + 0.018)
                ret_a = bmesh.ops.create_cube(bm_petals, size=0.045)
                for v in ret_a["verts"]:
                    v.co = Vector((ax + v.co.x * 0.8, -0.04 + v.co.y * 4.2, az + v.co.z * 0.8))

        bmesh.ops.recalc_face_normals(bm_petals, faces=bm_petals.faces)
        create_mesh_obj(f"OuterPetals_{side}", bm_petals, mat=mats["nozzle_ti"], parent=nz_pivot, smooth=False)

        # 3. Inner Divergent Ceramic Liner (shorter liner so flameholders + turbine cone clearly shine!)
        bm_in_nz = bmesh.new()
        ret_in = bmesh.ops.create_cone(bm_in_nz, cap_ends=False, segments=24, radius1=0.45, radius2=0.39, depth=0.62)
        bmesh.ops.rotate(bm_in_nz, cent=(0, 0, 0), matrix=Euler((math.radians(90), 0, 0)).to_matrix(), verts=ret_in["verts"])
        bmesh.ops.translate(bm_in_nz, vec=(0.0, -0.52, 0.0), verts=ret_in["verts"])
        bmesh.ops.recalc_face_normals(bm_in_nz, faces=bm_in_nz.faces)
        create_mesh_obj(f"NozzleGlow_{side}", bm_in_nz, mat=mats["nozzle_glow"], parent=nz_pivot)

        # 4. Deep Augmentor Tunnel (open rear, capped deep forward) + Turbine Exhaust Cone
        bm_deep = bmesh.new()
        # Open cylinder barrel along Y from y=+1.10 down to y=0.00
        n_aug = 24
        r_aug = 0.45
        aug_f = [bm_deep.verts.new((math.cos(i * math.tau / n_aug) * r_aug, 1.15, math.sin(i * math.tau / n_aug) * r_aug)) for i in range(n_aug)]
        aug_b = [bm_deep.verts.new((math.cos(i * math.tau / n_aug) * r_aug, -0.02, math.sin(i * math.tau / n_aug) * r_aug)) for i in range(n_aug)]
        for i in range(n_aug):
            inext = (i + 1) % n_aug
            bm_deep.faces.new((aug_f[i], aug_b[i], aug_b[inext], aug_f[inext]))
        bm_deep.faces.new(list(reversed(aug_f)))  # Forward turbine bulkhead only (rear wide open!)

        # Central turbine bullet cone pointing AFT (-Y) cleanly along nozzle centerline!
        ret_cone = bmesh.ops.create_cone(bm_deep, cap_ends=True, segments=16, radius1=0.17, radius2=0.03, depth=0.52)
        bmesh.ops.rotate(bm_deep, cent=(0, 0, 0), matrix=Euler((math.radians(90), 0, 0)).to_matrix(), verts=ret_cone["verts"])
        bmesh.ops.translate(bm_deep, vec=(0.0, 0.25, 0.0), verts=ret_cone["verts"])
        bmesh.ops.recalc_face_normals(bm_deep, faces=bm_deep.faces)
        create_mesh_obj(f"TurbineAugmentor_{side}", bm_deep, mat=mats["dark"], parent=nz_pivot)

        # Metallic Flameholder Concentric Rings + 12 Radial Spraybars visible inside throat
        bm_fh = bmesh.new()
        for fr in [0.22, 0.34]:
            n_f = 20
            rv0 = [bm_fh.verts.new((math.cos(i * math.tau / n_f) * fr, 0.10, math.sin(i * math.tau / n_f) * fr)) for i in range(n_f)]
            rv1 = [bm_fh.verts.new((math.cos(i * math.tau / n_f) * (fr + 0.022), 0.10, math.sin(i * math.tau / n_f) * (fr + 0.022))) for i in range(n_f)]
            for i in range(n_f):
                inext = (i + 1) % n_f
                bm_fh.faces.new((rv0[i], rv1[i], rv1[inext], rv0[inext]))
        for sp_i in range(12):
            ang = sp_i * math.tau / 12.0
            ret_sp = bmesh.ops.create_cube(bm_fh, size=1.0)
            for v in ret_sp["verts"]:
                local_p = Vector((v.co.x * 0.28 + 0.28, v.co.y * 0.03 + 0.12, v.co.z * 0.018))
                v.co = Euler((0.0, -ang, 0.0)).to_matrix() @ local_p
        bmesh.ops.recalc_face_normals(bm_fh, faces=bm_fh.faces)
        create_mesh_obj(f"FlameholderRings_{side}", bm_fh, mat=mats["gunmetal"], parent=nz_pivot)

        # Afterburner plume origin deep inside divergent nozzle throat
        ab_anchor = bpy.data.objects.new(f"Afterburner_Anchor_{side}", None)
        bpy.context.collection.objects.link(ab_anchor)
        ab_anchor.parent = nz_pivot
        ab_anchor.location = Vector((0.0, -0.68, 0.0))

    # Chin EO-DAS sapphire sensor prism + Dorsal IRST turret
    bm_eo = bmesh.new()
    ret_eo = bmesh.ops.create_cone(bm_eo, cap_ends=True, segments=6, radius1=0.14, radius2=0.05, depth=0.28)
    bmesh.ops.scale(bm_eo, vec=(1.0, 1.8, 0.65), verts=ret_eo["verts"])
    bmesh.ops.translate(bm_eo, vec=(0.0, 7.98, -0.58), verts=ret_eo["verts"])
    create_mesh_obj("EODAS_Sensor", bm_eo, mat=mats["glass"], parent=fuse)

    bm_ir = bmesh.new()
    ret_ir = bmesh.ops.create_uvsphere(bm_ir, u_segments=12, v_segments=8, radius=0.055)
    bmesh.ops.translate(bm_ir, vec=(0.0, 7.72, 0.72), verts=ret_ir["verts"])
    create_mesh_obj("IRST_Sensor", bm_ir, mat=mats["dark"], parent=fuse)

    # Dorsal SpeedBrake behind spine
    sb_pivot = bpy.data.objects.new("SpeedBrake", None)
    bpy.context.collection.objects.link(sb_pivot)
    sb_pivot.parent = fuse
    sb_pivot.location = Vector((0.0, 1.80, 0.87))
    bm_sb = bmesh.new()
    ret_sb = bmesh.ops.create_cube(bm_sb, size=1.0)
    bmesh.ops.scale(bm_sb, vec=(0.76, 1.45, 0.045), verts=ret_sb["verts"])
    bmesh.ops.translate(bm_sb, vec=(0.0, -0.72, 0.02), verts=ret_sb["verts"])
    assign_planar_uv(bm_sb)
    create_mesh_obj("SpeedBrakePanel", bm_sb, mat=mats["body"], parent=sb_pivot)

    return fuse


def build_airfoil_wing(name: str, ribs: list, parent, mat):
    """Build multi-rib thin cambered diamond supersonic airfoil wing."""
    bm = bmesh.new()
    profile_t = [0.0, 0.14, 0.35, 0.65, 0.88, 1.0]
    profile_h = [0.0, 0.58, 1.00, 0.85, 0.35, 0.0]

    sec_rings = []
    for rx, y_le, y_te, z_c, thick in ribs:
        chord = y_le - y_te
        ht = thick * 0.5
        v_top, v_bot = [bm.verts.new((rx, y_le, z_c))], []
        for pt, ph in zip(profile_t[1:-1], profile_h[1:-1]):
            py = y_le - chord * pt
            v_top.append(bm.verts.new((rx, py, z_c + ht * ph * 1.12)))
            v_bot.append(bm.verts.new((rx, py, z_c - ht * ph * 0.82)))
        v_top.append(bm.verts.new((rx, y_te, z_c)))
        sec_rings.append(v_top + list(reversed(v_bot)))

    n_p = len(sec_rings[0])
    for i in range(len(sec_rings) - 1):
        r0, r1 = sec_rings[i], sec_rings[i + 1]
        for j in range(n_p):
            jn = (j + 1) % n_p
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bm.faces.new(sec_rings[0])
    bm.faces.new(list(reversed(sec_rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    assign_planar_uv(bm)
    return create_mesh_obj(name, bm, mat=mat, parent=parent)


def build_wings_and_tails(fuse, mats):
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        wing_ribs = [
            (sx * 1.42, 3.25, -4.05, 0.14, 0.24),
            (sx * 3.10, 1.55, -3.70, 0.14, 0.18),
            (sx * 5.25, -0.58, -3.40, 0.12, 0.11),
            (sx * 6.70, -1.98, -3.60, 0.10, 0.055),
        ]
        build_airfoil_wing(f"Wing_{side}", wing_ribs, fuse, mats["body"])

        bm_nav = bmesh.new()
        ret_nav = bmesh.ops.create_cube(bm_nav, size=1.0)
        bmesh.ops.scale(bm_nav, vec=(0.08, 0.36, 0.05), verts=ret_nav["verts"])
        bmesh.ops.translate(bm_nav, vec=(sx * 6.71, -2.18, 0.10), verts=ret_nav["verts"])
        create_mesh_obj(f"NavLight_{side}", bm_nav, mat=mats["nav_r"] if sx < 0 else mats["nav_g"], parent=fuse)

        flap_piv = bpy.data.objects.new(f"Flap_{side}", None)
        bpy.context.collection.objects.link(flap_piv)
        flap_piv.parent = fuse
        flap_piv.location = Vector((sx * 2.70, -3.82, 0.13))
        flap_ribs = [
            (sx * -1.12, 0.08, -0.56, 0.0, 0.10),
            (sx * 1.22,  0.22, -0.40, 0.0, 0.08),
        ]
        build_airfoil_wing(f"FlapMesh_{side}", flap_ribs, flap_piv, mats["body"])

        ail_piv = bpy.data.objects.new(f"Aileron_{side}", None)
        bpy.context.collection.objects.link(ail_piv)
        ail_piv.parent = fuse
        ail_piv.location = Vector((sx * 5.20, -3.44, 0.12))
        ail_ribs = [
            (sx * -1.18, 0.08, -0.42, 0.0, 0.08),
            (sx * 1.38,  0.18, -0.28, 0.0, 0.045),
        ]
        build_airfoil_wing(f"AileronMesh_{side}", ail_ribs, ail_piv, mats["body"])

        stab_piv = bpy.data.objects.new(f"Stabilator_{side}", None)
        bpy.context.collection.objects.link(stab_piv)
        stab_piv.parent = fuse
        stab_piv.location = Vector((sx * 1.72, -8.25, 0.08))
        stab_ribs = [
            (0.0,       1.25, -1.28, 0.0, 0.13),
            (sx * 1.40, 0.45, -1.42, 0.0, 0.09),
            (sx * 2.65, -0.38, -1.52, 0.0, 0.045),
        ]
        build_airfoil_wing(f"StabilatorMesh_{side}", stab_ribs, stab_piv, mats["body"])

        fin_root = bpy.data.objects.new(f"VerticalTailRoot_{side}", None)
        bpy.context.collection.objects.link(fin_root)
        fin_root.parent = fuse
        fin_root.location = Vector((sx * 1.44, -6.70, 0.34))
        fin_root.rotation_euler = Euler((0.0, math.radians(sx * 26.0), 0.0), "XYZ")

        bm_fin = bmesh.new()
        fin_h = 2.22
        fin_secs = [
            (0.00, 1.70, -0.95, 0.075),
            (1.12, 0.62, -1.32, 0.052),
            (fin_h, -0.45, -1.62, 0.030),
        ]
        f_rings = []
        for fz, yle, yte, ht in fin_secs:
            ymid = yle * 0.55 + yte * 0.45
            ymid2 = yle * 0.25 + yte * 0.75
            pts_f = [
                (0.0, yle, fz),
                (ht, ymid, fz),
                (ht * 0.75, ymid2, fz),
                (0.0, yte, fz),
                (-ht * 0.75, ymid2, fz),
                (-ht, ymid, fz),
            ]
            f_rings.append([bm_fin.verts.new(p) for p in pts_f])
        for i in range(len(f_rings) - 1):
            for j in range(6):
                jn = (j + 1) % 6
                bm_fin.faces.new((f_rings[i][j], f_rings[i + 1][j], f_rings[i + 1][jn], f_rings[i][jn]))
        bm_fin.faces.new(f_rings[0])
        bm_fin.faces.new(list(reversed(f_rings[-1])))
        bmesh.ops.recalc_face_normals(bm_fin, faces=bm_fin.faces)

        uv_layer = bm_fin.loops.layers.uv.verify()
        for f in bm_fin.faces:
            flip_u = (f.normal.x > 0.0)
            for lp in f.loops:
                co = lp.vert.co
                u = (co.y + 1.65) / 3.35 if flip_u else (1.70 - co.y) / 3.35
                v = co.z / fin_h
                lp[uv_layer].uv = (max(0.02, min(0.98, u)), max(0.02, min(0.98, v)))
        create_mesh_obj(f"VerticalTail_{side}", bm_fin, mat=mats["tail"], parent=fin_root)

        rud_piv = bpy.data.objects.new(f"Rudder_{side}", None)
        bpy.context.collection.objects.link(rud_piv)
        rud_piv.parent = fin_root
        rud_piv.location = Vector((0.0, -0.96, 0.08))
        bm_rud = bmesh.new()
        r_secs = [
            (0.00, 0.02, -0.52, 0.048),
            (1.98, -0.58, -0.92, 0.024),
        ]
        r_rings = []
        for rz, yle, yte, ht in r_secs:
            rpts = [(0.0, yle, rz), (ht, (yle + yte) * 0.5, rz), (0.0, yte, rz), (-ht, (yle + yte) * 0.5, rz)]
            r_rings.append([bm_rud.verts.new(p) for p in rpts])
        for j in range(4):
            jn = (j + 1) % 4
            bm_rud.faces.new((r_rings[0][j], r_rings[1][j], r_rings[1][jn], r_rings[0][jn]))
        bmesh.ops.recalc_face_normals(bm_rud, faces=bm_rud.faces)
        assign_planar_uv(bm_rud, (-0.1, 0.1), (-1.2, 0.2))
        create_mesh_obj(f"RudderMesh_{side}", bm_rud, mat=mats["body"], parent=rud_piv)


def build_canopy_and_cockpit(fuse, mats):
    # Front-hinged smooth teardrop Canopy_Pivot at y=+7.40, z=+0.88
    canopy_piv = bpy.data.objects.new("Canopy_Pivot", None)
    bpy.context.collection.objects.link(canopy_piv)
    canopy_piv.parent = fuse
    canopy_piv.location = Vector((0.0, 7.40, 0.88))

    bm_can = bmesh.new()
    # Sleek arch tapering tightly onto cockpit sill (no horizontal rails protruding outside!)
    c_secs = [
        (0.00,  0.30, 0.00, 0.06),
        (-0.38, 0.42, 0.02, 0.36),
        (-0.90, 0.47, 0.03, 0.60),
        (-1.50, 0.49, 0.04, 0.72),
        (-2.10, 0.47, 0.04, 0.68),
        (-2.65, 0.42, 0.04, 0.48),
        (-3.08, 0.34, 0.04, 0.22),
        (-3.36, 0.20, 0.04, 0.06),
    ]
    n_arc = 13
    c_rings = []
    for ly, hw, zb, zt in c_secs:
        row = []
        for ai in range(n_arc):
            ang = math.pi * (1.0 - ai / float(n_arc - 1))
            px = -math.cos(ang) * hw
            pz = zb + (zt - zb) * (math.sin(ang) ** 0.82)
            row.append(bm_can.verts.new((px, ly, pz)))
        c_rings.append(row)

    for i in range(len(c_rings) - 1):
        for j in range(n_arc - 1):
            bm_can.faces.new((c_rings[i][j], c_rings[i][j + 1], c_rings[i + 1][j + 1], c_rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm_can, faces=bm_can.faces)
    create_mesh_obj("CanopyGlass", bm_can, mat=mats["glass"], parent=canopy_piv)

    # Tucked slim perimeter rim recessed neatly along canopy base
    bm_rim = bmesh.new()
    for sx in (-0.42, 0.42):
        ret_r = bmesh.ops.create_cube(bm_rim, size=1.0)
        for v in ret_r["verts"]:
            v.co = Vector((v.co.x * 0.025 + sx, v.co.y * 2.15 - 1.70, v.co.z * 0.03 + 0.015))
    create_mesh_obj("CanopyRim", bm_rim, mat=mats["dark"], parent=canopy_piv)

    # Cockpit Interior Root
    cockpit = bpy.data.objects.new("Cockpit_Root", None)
    bpy.context.collection.objects.link(cockpit)
    cockpit.parent = fuse

    # Eye Camera Anchor framed cleanly so HUD + entire panoramic WAD fit inside screen
    cam_anc = bpy.data.objects.new("Cockpit_Camera_Anchor", None)
    bpy.context.collection.objects.link(cam_anc)
    cam_anc.parent = cockpit
    cam_anc.location = Vector((0.0, 5.86, 1.30))

    # Contoured Ejection Seat (slightly lower headrest so it stays below canopy arch)
    bm_seat = bmesh.new()
    ret_s1 = bmesh.ops.create_cube(bm_seat, size=1.0)
    bmesh.ops.scale(bm_seat, vec=(0.44, 0.44, 0.64), verts=ret_s1["verts"])
    bmesh.ops.translate(bm_seat, vec=(0.0, 5.54, 0.58), verts=ret_s1["verts"])
    ret_s2 = bmesh.ops.create_cube(bm_seat, size=1.0)
    for v in ret_s2["verts"]:
        v.co = Vector((v.co.x * 0.26, v.co.y * 0.14 + 5.46, v.co.z * 0.28 + 1.02))
    create_mesh_obj("EjectionSeat", bm_seat, mat=mats["dark"], parent=cockpit)

    bm_ej = bmesh.new()
    ret_ej = bmesh.ops.create_cube(bm_ej, size=1.0)
    bmesh.ops.scale(bm_ej, vec=(0.11, 0.04, 0.05), verts=ret_ej["verts"])
    bmesh.ops.translate(bm_ej, vec=(0.0, 5.74, 0.46), verts=ret_ej["verts"])
    create_mesh_obj("EjectionHandle", bm_ej, mat=mats["yellow"], parent=cockpit)

    # Seated Fighter Pilot
    pilot = bpy.data.objects.new("Pilot_Body", None)
    bpy.context.collection.objects.link(pilot)
    pilot.parent = cockpit
    pilot.location = Vector((0.0, 5.65, 0.58))

    bm_ps = bmesh.new()
    ret_ps = bmesh.ops.create_cube(bm_ps, size=1.0)
    bmesh.ops.scale(bm_ps, vec=(0.40, 0.22, 0.44), verts=ret_ps["verts"])
    bmesh.ops.translate(bm_ps, vec=(0.0, 0.0, 0.22), verts=ret_ps["verts"])
    create_mesh_obj("PilotTorso", bm_ps, mat=mats["suit"], parent=pilot)

    bm_ph = bmesh.new()
    ret_ph = bmesh.ops.create_uvsphere(bm_ph, u_segments=14, v_segments=10, radius=0.135)
    bmesh.ops.scale(bm_ph, vec=(0.94, 1.08, 1.06), verts=ret_ph["verts"])
    bmesh.ops.translate(bm_ph, vec=(0.0, 0.04, 0.58), verts=ret_ph["verts"])
    create_mesh_obj("PilotHelmet", bm_ph, mat=mats["radome"], parent=pilot)

    # Sculpted Curved Carbon Glare Shield Coaming (clean low arch at z = 0.99 m)
    bm_glare = bmesh.new()
    g_pts = [(-0.42, 6.56, 0.93), (-0.26, 6.72, 0.99), (0.0, 6.76, 1.01), (0.26, 6.72, 0.99), (0.42, 6.56, 0.93)]
    g_f = [bm_glare.verts.new((px, py + 0.14, pz)) for px, py, pz in g_pts]
    g_b = [bm_glare.verts.new((px, py - 0.10, pz - 0.02)) for px, py, pz in g_pts]
    for j in range(4):
        bm_glare.faces.new((g_f[j], g_f[j + 1], g_b[j + 1], g_b[j]))
    bmesh.ops.recalc_face_normals(bm_glare, faces=bm_glare.faces)
    create_mesh_obj("GlareShield", bm_glare, mat=mats["dark"], parent=cockpit)

    # Sleek Dark Panoramic WAD Console Housing & Side Consoles
    bm_pan = bmesh.new()
    ret_p1 = bmesh.ops.create_cube(bm_pan, size=1.0)
    bmesh.ops.scale(bm_pan, vec=(0.82, 0.09, 0.22), verts=ret_p1["verts"])
    bmesh.ops.translate(bm_pan, vec=(0.0, 6.60, 0.89), verts=ret_p1["verts"])
    for sx in (-0.36, 0.36):
        ret_sc = bmesh.ops.create_cube(bm_pan, size=1.0)
        for v in ret_sc["verts"]:
            v.co = Vector((v.co.x * 0.18 + sx, v.co.y * 0.90 + 6.02, v.co.z * 0.20 + 0.42))
    create_mesh_obj("CockpitConsoles", bm_pan, mat=mats["dark"], parent=cockpit)

    # 3 Panoramic WAD MFD Screens (raised smoothly into prime unobstructed view!)
    mfd_defs = [
        ("MFD_Left",   (-0.245, 6.52, 0.92), 0.220, 0.145, 11.0),
        ("MFD_Center", (0.000,  6.54, 0.92), 0.250, 0.145, 0.0),
        ("MFD_Right",  (0.245,  6.52, 0.92), 0.220, 0.145, -11.0),
    ]
    for mname, pos, w, h, yaw_d in mfd_defs:
        bm_q = bmesh.new()
        hw_q, hh_q = w * 0.5, h * 0.5
        v0 = bm_q.verts.new((-hw_q, 0.0, -hh_q))
        v1 = bm_q.verts.new((hw_q,  0.0, -hh_q))
        v2 = bm_q.verts.new((hw_q,  0.0, hh_q))
        v3 = bm_q.verts.new((-hw_q, 0.0, hh_q))
        f = bm_q.faces.new((v0, v1, v2, v3))
        uv_l = bm_q.loops.layers.uv.verify()
        for lp, uv in zip(f.loops, [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]):
            lp[uv_l].uv = uv
        obj_q = create_mesh_obj(mname, bm_q, mat=mats["mfd"], parent=cockpit, location=pos, smooth=False)
        obj_q.rotation_euler = Euler((math.radians(-12.0), 0.0, math.radians(yaw_d)), "XYZ")

    # Wide Frameless Collimated HUD Glass Quad + Matte Carbon Recessed Projector Well
    bm_hud = bmesh.new()
    hw_h, hh_h = 0.20, 0.15
    hv0 = bm_hud.verts.new((-hw_h, 0.0, -hh_h))
    hv1 = bm_hud.verts.new((hw_h,  0.0, -hh_h))
    hv2 = bm_hud.verts.new((hw_h,  0.0, hh_h))
    hv3 = bm_hud.verts.new((-hw_h, 0.0, hh_h))
    hf = bm_hud.faces.new((hv0, hv1, hv2, hv3))
    uv_h = bm_hud.loops.layers.uv.verify()
    for lp, uv in zip(hf.loops, [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]):
        lp[uv_h].uv = uv
    hud_obj = create_mesh_obj("HUD_Glass_Quad", bm_hud, mat=mats["hud"], parent=cockpit, location=(0.0, 6.60, 1.21), smooth=False)
    hud_obj.rotation_euler = Euler((math.radians(30.0), 0.0, 0.0), "XYZ")

    bm_hp = bmesh.new()
    ret_hp = bmesh.ops.create_cube(bm_hp, size=1.0)
    bmesh.ops.scale(bm_hp, vec=(0.22, 0.09, 0.014), verts=ret_hp["verts"])
    bmesh.ops.translate(bm_hp, vec=(0.0, 6.66, 0.995), verts=ret_hp["verts"])
    create_mesh_obj("HUD_ProjectorBase", bm_hp, mat=mats["dark"], parent=cockpit)

    # Articulated Sidestick & Throttle Quadrant
    stick_piv = bpy.data.objects.new("Stick_Pivot", None)
    bpy.context.collection.objects.link(stick_piv)
    stick_piv.parent = cockpit
    stick_piv.location = Vector((0.36, 6.08, 0.50))
    bm_st = bmesh.new()
    ret_st = bmesh.ops.create_cone(bm_st, cap_ends=True, segments=10, radius1=0.022, radius2=0.018, depth=0.18)
    bmesh.ops.translate(bm_st, vec=(0.0, 0.0, 0.09), verts=ret_st["verts"])
    create_mesh_obj("StickGrip", bm_st, mat=mats["dark"], parent=stick_piv)

    thr_piv = bpy.data.objects.new("Throttle_Pivot", None)
    bpy.context.collection.objects.link(thr_piv)
    thr_piv.parent = cockpit
    thr_piv.location = Vector((-0.36, 6.10, 0.50))
    bm_th = bmesh.new()
    ret_th = bmesh.ops.create_cube(bm_th, size=1.0)
    bmesh.ops.scale(bm_th, vec=(0.08, 0.11, 0.06), verts=ret_th["verts"])
    bmesh.ops.translate(bm_th, vec=(0.0, 0.0, 0.03), verts=ret_th["verts"])
    create_mesh_obj("ThrottleLever", bm_th, mat=mats["dark"], parent=thr_piv)


def build_landing_gear(fuse, mats):
    gear_defs = [
        ("Gear_Nose",  (0.0,   6.45, -0.52), 0.28, 0.11, True),
        ("Gear_Left",  (-1.55, -1.35, -0.45), 0.42, 0.16, False),
        ("Gear_Right", (1.55,  -1.35, -0.45), 0.42, 0.16, False),
    ]
    for gname, pos, wheel_r, wheel_w, twin in gear_defs:
        gpiv = bpy.data.objects.new(gname, None)
        bpy.context.collection.objects.link(gpiv)
        gpiv.parent = fuse
        gpiv.location = Vector(pos)

        strut_len = 1.65 - abs(pos[2]) - wheel_r
        bm_s = bmesh.new()
        ret_s = bmesh.ops.create_cone(bm_s, cap_ends=True, segments=12, radius1=0.065, radius2=0.052, depth=strut_len)
        bmesh.ops.translate(bm_s, vec=(0.0, 0.0, -strut_len * 0.5), verts=ret_s["verts"])
        create_mesh_obj(f"{gname}_Strut", bm_s, mat=mats["chrome"], parent=gpiv)

        offsets = [-0.14, 0.14] if twin else [0.0]
        for idx, ox in enumerate(offsets):
            bm_w = bmesh.new()
            ret_w = bmesh.ops.create_cone(bm_w, cap_ends=True, segments=22, radius1=wheel_r, radius2=wheel_r, depth=wheel_w)
            bmesh.ops.rotate(bm_w, cent=(0, 0, 0), matrix=Euler((0.0, math.radians(90), 0.0)).to_matrix(), verts=ret_w["verts"])
            bmesh.ops.translate(bm_w, vec=(ox, 0.0, -strut_len), verts=ret_w["verts"])
            create_mesh_obj(f"{gname}_Tire_{idx}", bm_w, mat=mats["tire"], parent=gpiv)


def render_qa_shots():
    world = bpy.data.worlds.new("QAWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.34, 0.45, 0.58, 1.0)
    bg.inputs["Strength"].default_value = 1.35

    sun_d = bpy.data.lights.new("QASun", type="SUN")
    sun_d.energy = 3.8
    sun_o = bpy.data.objects.new("QASun", sun_d)
    bpy.context.collection.objects.link(sun_o)
    sun_o.rotation_euler = Euler((math.radians(48), math.radians(-22), math.radians(38)), "XYZ")

    fill_d = bpy.data.lights.new("QAFill", type="SUN")
    fill_d.energy = 1.25
    fill_o = bpy.data.objects.new("QAFill", fill_d)
    bpy.context.collection.objects.link(fill_o)
    fill_o.rotation_euler = Euler((math.radians(-35), math.radians(15), math.radians(-140)), "XYZ")

    cam_d = bpy.data.cameras.new("QACam")
    cam_d.clip_start = 0.04
    cam_o = bpy.data.objects.new("QACam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    bpy.context.scene.camera = cam_o

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items else "BLENDER_EEVEE"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "PNG"

    shots = [
        ("blender_kaan_hero.png",         Vector((13.0, 14.5, 4.4)),    Vector((0.0, 0.6, 0.3)),   44.0),
        ("blender_kaan_rear_nozzles.png", Vector((-3.8, -13.0, 1.1)),   Vector((0.0, -8.5, 0.05)), 52.0),
        ("blender_kaan_side.png",         Vector((24.0, 0.2, 1.2)),     Vector((0.0, 0.2, 0.5)),   55.0),
        ("blender_kaan_top.png",          Vector((0.0, -0.2, 23.0)),    Vector((0.0, 0.0, 0.0)),   46.0),
        ("blender_kaan_rear_chase.png",   Vector((0.0, -18.5, 2.7)),    Vector((0.0, -2.0, 0.3)),  42.0),
        ("blender_kaan_cockpit.png",      Vector((0.0, 5.86, 1.30)),    Vector((0.0, 8.6, 0.88)),  22.0),
    ]
    for fname, cpos, target, lens_mm in shots:
        pilot_o = bpy.data.objects.get("Pilot_Body")
        if pilot_o:
            pilot_o.hide_render = ("cockpit" in fname)
        cam_d.lens = lens_mm
        cam_o.location = cpos
        direction = (target - cpos).normalized()
        cam_o.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(QA_DIR / fname)
        bpy.ops.render.render(write_still=True)

    pilot_o = bpy.data.objects.get("Pilot_Body")
    if pilot_o:
        pilot_o.hide_render = False
    bpy.data.objects.remove(cam_o, do_unlink=True)
    bpy.data.objects.remove(sun_o, do_unlink=True)
    bpy.data.objects.remove(fill_o, do_unlink=True)


def main():
    clear_scene()
    mats = make_kaan_materials()

    root = bpy.data.objects.new("KAAN_Root", None)
    bpy.context.collection.objects.link(root)

    fuse = build_fuselage_and_nacelles(root, mats)
    build_wings_and_tails(fuse, mats)
    build_canopy_and_cockpit(fuse, mats)
    build_landing_gear(fuse, mats)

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
    print(f"Exported upgraded KAAN GLB to {OUT_GLB}")


if __name__ == "__main__":
    main()
