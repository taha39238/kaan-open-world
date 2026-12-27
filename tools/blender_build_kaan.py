"""Build museum-grade articulated TUSAŞ KAAN (TF-X) hero model in Blender 4.5 -> GLB.

Official TUSAŞ KAAN dimensions:
  - Length: 20.30 m (nose +10.45 m to tail -9.85 m)
  - Wingspan: 13.40 m (x = -6.70 m to +6.70 m)
  - Height: ~4.95 m (gears to vertical tail tips)

Orientation convention:
  - Nose points +Y in Blender -> exports as -Z forward in Godot (export_yup=True).
  - Wings span along X (+X right, -X left).
  - Up is +Z in Blender -> exports as +Y up in Godot.

Preserved articulated child node names in GLB:
  - Cockpit_Camera_Anchor (0.0, 5.79, 1.30)
  - Canopy_Pivot (front-hinged at y=+7.40, z=+0.88)
  - Aileron_L, Aileron_R, Flap_L, Flap_R
  - Stabilator_L, Stabilator_R, Rudder_L, Rudder_R, SpeedBrake
  - Gear_Nose, Gear_Left, Gear_Right
  - Nozzle_L, Nozzle_R, NozzleGlow_L, NozzleGlow_R, Afterburner_Anchor_L, Afterburner_Anchor_R
  - HUD_Glass_Quad, MFD_Left, MFD_Center, MFD_Right
  - Stick_Pivot, Throttle_Pivot, Pilot_Body

New Wave-1 articulated nodes (default 0 deg = closed/stowed in flight; hinge axes documented for Godot):
  - GearDoor_Nose_L  (hinge (-0.22, 6.45, -0.57), Blender +Y / Godot -Z axis: rotate open ~ -84 deg)
  - GearDoor_Nose_R  (hinge (+0.22, 6.45, -0.57), Blender +Y / Godot -Z axis: rotate open ~ +84 deg)
  - GearDoor_Left    (hinge (-1.82, -1.35, -0.49), Blender +Y / Godot -Z axis: rotate open ~ -84 deg)
  - GearDoor_Right   (hinge (+1.82, -1.35, -0.49), Blender +Y / Godot -Z axis: rotate open ~ +84 deg)
  - WeaponBay_L      (hinge (-0.50, 0.00, -0.58), Blender +Y / Godot -Z axis: rotate open ~ -88 deg)
  - WeaponBay_R      (hinge (+0.50, 0.00, -0.58), Blender +Y / Godot -Z axis: rotate open ~ +88 deg)
  - Tailhook_Pivot   (hinge (0.0, -7.68, -0.34), Blender +X / Godot +X axis: rotate deploy ~ -48 deg)
  - WindshieldArch, RearViewMirror_L, RearViewMirror_C, RearViewMirror_R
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


def _make_simple_mat(name, color, rough=0.5, metal=0.1, emit=None, emit_s=0.0, alpha=1.0):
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
    nrm_node.inputs["Strength"].default_value = 0.45
    nt.links.new(tex_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.22
    if "Coat Roughness" in bsdf.inputs:
        bsdf.inputs["Coat Roughness"].default_value = 0.26
    mats["body"] = m_body

    # 2. Tail Fin with Turkish Flag + 02 KAAN (2K texture) — Have-Glass V stealth clearcoat finish matching body
    m_tail = bpy.data.materials.new("KAAN_Tail_Decal")
    m_tail.use_nodes = True
    nt_t = m_tail.node_tree
    bsdf_t = nt_t.nodes["Principled BSDF"]
    tex_t = nt_t.nodes.new("ShaderNodeTexImage")
    tex_t.image = load_image(TEX_DIR / "kaan_tail.png", "sRGB")
    tex_t.extension = "EXTEND"
    nt_t.links.new(tex_t.outputs["Color"], bsdf_t.inputs["Base Color"])
    bsdf_t.inputs["Metallic"].default_value = 0.24
    bsdf_t.inputs["Roughness"].default_value = 0.43
    if "Coat Weight" in bsdf_t.inputs:
        bsdf_t.inputs["Coat Weight"].default_value = 0.22
    if "Coat Roughness" in bsdf_t.inputs:
        bsdf_t.inputs["Coat Roughness"].default_value = 0.26
    mats["tail"] = m_tail

    # 3. Cockpit Interior Textured PBR (Carbon coaming, anodized panels, console labels)
    m_ckpt = bpy.data.materials.new("KAAN_Cockpit_Interior")
    m_ckpt.use_nodes = True
    nt_c = m_ckpt.node_tree
    b_c = nt_c.nodes["Principled BSDF"]
    t_ca = nt_c.nodes.new("ShaderNodeTexImage")
    t_ca.image = load_image(TEX_DIR / "cockpit_interior_albedo.png", "sRGB")
    nt_c.links.new(t_ca.outputs["Color"], b_c.inputs["Base Color"])
    t_cr = nt_c.nodes.new("ShaderNodeTexImage")
    t_cr.image = load_image(TEX_DIR / "cockpit_interior_rough.png", "Non-Color")
    nt_c.links.new(t_cr.outputs["Color"], b_c.inputs["Roughness"])
    b_c.inputs["Metallic"].default_value = 0.25
    mats["cockpit_tex"] = m_ckpt

    # 4. Radome, Matte Carbon, Gunmetal, Chrome, Tire, Bay Interior, Mirrors, HOTAS
    mats["radome"] = _make_simple_mat("KAAN_Radome", (0.17, 0.19, 0.21, 1.0), 0.38, 0.12)
    mats["dark"] = _make_simple_mat("KAAN_Dark_Matte", (0.042, 0.045, 0.052, 1.0), 0.78, 0.18)
    mats["hotas_matte"] = _make_simple_mat("KAAN_HOTAS_Matte", (0.036, 0.038, 0.042, 1.0), 0.84, 0.08)
    mats["strut_dark"] = _make_simple_mat("KAAN_HUD_StrutDark", (0.048, 0.052, 0.058, 1.0), 0.52, 0.65)
    mats["rivet_dark"] = _make_simple_mat("KAAN_Rivet_Gunmetal", (0.045, 0.048, 0.055, 1.0), 0.56, 0.60)
    mats["gunmetal"] = _make_simple_mat("KAAN_Titanium_Dark", (0.14, 0.15, 0.17, 1.0), 0.34, 0.88)
    mats["bay_white"] = _make_simple_mat("KAAN_Bay_Interior", (0.76, 0.78, 0.79, 1.0), 0.48, 0.12)
    mats["gear_knob"] = _make_simple_mat("KAAN_Gear_Knob", (0.50, 0.52, 0.54, 1.0), 0.62, 0.10)
    mats["chrome"] = _make_simple_mat("KAAN_Gear_Strut", (0.72, 0.74, 0.76, 1.0), 0.16, 0.96)
    mats["tire"] = _make_simple_mat("KAAN_Tire_Rubber", (0.055, 0.055, 0.06, 1.0), 0.86, 0.0)
    mats["mirror"] = _make_simple_mat("KAAN_Cockpit_Mirror", (0.11, 0.16, 0.22, 1.0), 0.04, 0.88)

    # 5. Heat-Tempered Titanium F110 Exhaust Petals (1K PBR)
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

    mats["nozzle_glow"] = _make_simple_mat(
        "KAAN_Nozzle_InnerGlow", (0.032, 0.030, 0.032, 1.0), 0.58, 0.72, (0.85, 0.25, 0.04, 1.0), 0.02
    )

    # 6. Stealth Gold-Iridium ITO Tinted Canopy Glass & HUD / MFD / Emissives
    mats["glass"] = _make_simple_mat("KAAN_Canopy_Glass", (0.58, 0.44, 0.16, 1.0), 0.03, 0.30, alpha=0.22)
    b_glass = mats["glass"].node_tree.nodes["Principled BSDF"]
    if "Coat Weight" in b_glass.inputs:
        b_glass.inputs["Coat Weight"].default_value = 1.0
    if "Coat Roughness" in b_glass.inputs:
        b_glass.inputs["Coat Roughness"].default_value = 0.04
    mats["hud"] = _make_simple_mat("KAAN_HUD_Glass", (0.10, 0.82, 0.44, 1.0), 0.04, 0.10, alpha=0.18)
    mats["hud_tint"] = _make_simple_mat("KAAN_HUD_TintGlass", (0.08, 0.62, 0.34, 1.0), 0.04, 0.12, alpha=0.15)
    mats["hud_lens"] = _make_simple_mat(
        "KAAN_HUD_Lens", (0.08, 0.52, 0.44, 1.0), 0.08, 0.10, (0.12, 0.85, 0.65, 1.0), 0.85
    )
    mats["mfd"] = _make_simple_mat(
        "KAAN_MFD_Screen", (0.04, 0.24, 0.22, 1.0), 0.12, 0.0, (0.14, 0.85, 0.62, 1.0), 1.5
    )

    # 7. Pilot, Cockpit LEDs (0.65..0.78 emission for zero AgX neon blow-out), Navigation & Missiles
    mats["suit"] = _make_simple_mat("KAAN_Pilot_Suit", (0.18, 0.21, 0.17, 1.0), 0.84, 0.0)
    mats["harness"] = _make_simple_mat("KAAN_Pilot_Harness", (0.10, 0.10, 0.11, 1.0), 0.72, 0.12)
    mats["visor"] = _make_simple_mat("KAAN_Helmet_Visor", (0.05, 0.06, 0.08, 1.0), 0.06, 0.85)
    mats["helmet"] = _make_simple_mat("KAAN_HMD_Helmet", (0.24, 0.26, 0.28, 1.0), 0.36, 0.18)

    mats["ckpt_led_g"] = _make_simple_mat("KAAN_Ckpt_LED_Green", (0.10, 0.72, 0.32, 1.0), 0.25, 0.0, (0.14, 0.86, 0.42, 1.0), 0.72)
    mats["ckpt_led_r"] = _make_simple_mat("KAAN_Ckpt_LED_Red", (0.76, 0.14, 0.10, 1.0), 0.25, 0.0, (0.88, 0.18, 0.12, 1.0), 0.75)
    mats["ckpt_led_a"] = _make_simple_mat("KAAN_Ckpt_LED_Amber", (0.82, 0.54, 0.10, 1.0), 0.25, 0.0, (0.90, 0.60, 0.12, 1.0), 0.68)

    mats["nav_r"] = _make_simple_mat("KAAN_Nav_Red", (1.0, 0.15, 0.12, 1.0), 0.2, 0.0, (1.0, 0.15, 0.10, 1.0), 2.2)
    mats["nav_g"] = _make_simple_mat("KAAN_Nav_Green", (0.15, 1.0, 0.35, 1.0), 0.2, 0.0, (0.15, 1.0, 0.35, 1.0), 2.2)
    mats["led_a"] = _make_simple_mat("KAAN_Warn_Amber", (1.0, 0.70, 0.10, 1.0), 0.2, 0.0, (1.0, 0.68, 0.12, 1.0), 2.4)
    mats["led_w"] = _make_simple_mat("KAAN_Spot_White", (1.0, 0.96, 0.86, 1.0), 0.1, 0.0, (1.0, 0.95, 0.86, 1.0), 3.6)
    mats["yellow"] = _make_simple_mat("KAAN_Warn_Yellow", (0.95, 0.78, 0.08, 1.0), 0.45, 0.0)
    mats["missile_w"] = _make_simple_mat("KAAN_Missile_White", (0.88, 0.90, 0.92, 1.0), 0.34, 0.14)
    mats["patch_red"] = _make_simple_mat("KAAN_TurAF_Red", (0.78, 0.10, 0.14, 1.0), 0.55, 0.0)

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


def _split_sharp_edges(bm: bmesh.types.BMesh, angle_deg: float = 42.0, explicit_edges=None):
    """Split sharp crease/cap edges so smooth surfaces shade without dark facet bleeding."""
    thresh = math.radians(angle_deg)
    to_split = set(explicit_edges) if explicit_edges else set()
    for e in bm.edges:
        if not e.is_boundary and e.calc_face_angle(0.0) > thresh:
            to_split.add(e)
    if to_split:
        bmesh.ops.split_edges(bm, edges=list(to_split))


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


def assign_box_uv_region(bm: bmesh.types.BMesh, u_range=(0.02, 0.98), v_range=(0.52, 0.98), scale=2.2):
    """Map box/panel faces cleanly into a chosen atlas quadrant of cockpit_interior_albedo.png."""
    uv_layer = bm.loops.layers.uv.verify()
    du = u_range[1] - u_range[0]
    dv = v_range[1] - v_range[0]
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for lp in f.loops:
            co = lp.vert.co
            if az >= ax and az >= ay:
                pu, pv = co.x * scale, co.y * scale
            elif ay >= ax and ay >= az:
                pu, pv = co.x * scale, co.z * scale
            else:
                pu, pv = co.y * scale, co.z * scale
            u = u_range[0] + (pu % 1.0) * du
            v = v_range[0] + (pv % 1.0) * dv
            lp[uv_layer].uv = (u, v)


def _eval_fuselage_ring_points(st: tuple, n_half: int = 28):
    """Return 2*n_half smooth clockwise (x, y, z) points around fuselage cross section."""
    y, hw, zt, zc, zb, nac_blend, c_w, c_fz = st
    pts = []

    for k in range(n_half):
        t = k / float(n_half)
        ang = t * math.pi
        s = math.cos(ang)  # +1 (starboard chine) .. -1 (port chine)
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
                # Keep interior tub cleanly recessed below z=0.36 inside |x|<0.47 so hull never clips into cockpit
                if abs(x) < 0.47:
                    z = min(0.36, c_fz + 0.12 * ((abs(x) / 0.47) ** 2.0))
                else:
                    z = min(zt, 0.36 + (zt - 0.36) * ((abs(x) - 0.47) / max(0.02, c_w - 0.47)))
            else:
                to_c = (abs(x) - c_w) / max(0.05, hw - c_w)
                z = zt * (1.0 - to_c ** 1.15) + zc * (to_c ** 1.15)
        else:
            z = z_smooth
        pts.append((x, y, z))

    for k in range(n_half):
        t = k / float(n_half)
        ang = t * math.pi
        s = -math.cos(ang)  # -1 (port chine) .. +1 (starboard chine)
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
    """Build 20.3m 5th-gen blended chined fuselage with smooth dorsal spine & nacelles + crisp chine edges."""
    bm = bmesh.new()
    n_half = 28

    stations = [
        (10.45, 0.035, 0.02, 0.00, -0.02, 0.0, 0.0, 0.0),
        (10.22, 0.14,  0.11, 0.01, -0.10, 0.0, 0.0, 0.0),
        (9.80,  0.32,  0.23, 0.03, -0.21, 0.0, 0.0, 0.0),
        (9.25,  0.52,  0.37, 0.05, -0.33, 0.0, 0.0, 0.0),
        (8.65,  0.69,  0.52, 0.08, -0.43, 0.0, 0.0, 0.0),
        (8.05,  0.82,  0.68, 0.10, -0.50, 0.0, 0.0, 0.0),
        (7.60,  0.91,  0.84, 0.12, -0.54, 0.0, 0.0, 0.0),
        # Cockpit bay tub (widened cleanly past |x|=0.49 so zero hull faces intrude on MFDs)
        (7.32,  0.96,  0.90, 0.14, -0.58, 0.0, 0.48, 0.24),
        (6.75,  1.04,  0.92, 0.15, -0.61, 0.0, 0.50, 0.22),
        (6.15,  1.12,  0.92, 0.16, -0.63, 0.0, 0.52, 0.22),
        (5.55,  1.23,  0.92, 0.17, -0.64, 0.0, 0.52, 0.22),
        (4.95,  1.39,  0.92, 0.17, -0.66, 0.0, 0.49, 0.24),
        (4.35,  1.64,  0.94, 0.16, -0.67, 0.0, 0.42, 0.36),
        # Dorsal spine & LERX wing root blend
        (3.85,  1.90,  0.96, 0.16, -0.68, 0.0, 0.0, 0.0),
        (3.15,  2.18,  0.93, 0.15, -0.68, 0.03, 0.0, 0.0),
        (2.35,  2.21,  0.90, 0.13, -0.67, 0.10, 0.0, 0.0),
        (1.40,  2.18,  0.86, 0.12, -0.66, 0.22, 0.0, 0.0),
        (0.40,  2.13,  0.84, 0.11, -0.65, 0.36, 0.0, 0.0),
        (-0.60, 2.07,  0.81, 0.10, -0.64, 0.50, 0.0, 0.0),
        (-1.60, 2.02,  0.79, 0.09, -0.63, 0.64, 0.0, 0.0),
        (-2.60, 1.97,  0.77, 0.09, -0.62, 0.77, 0.0, 0.0),
        (-3.60, 1.93,  0.75, 0.08, -0.61, 0.87, 0.0, 0.0),
        (-4.60, 1.88,  0.72, 0.08, -0.60, 0.95, 0.0, 0.0),
        (-5.55, 1.80,  0.70, 0.07, -0.59, 0.99, 0.0, 0.0),
        (-6.45, 1.72,  0.68, 0.07, -0.58, 1.00, 0.0, 0.0),
        (-7.30, 1.61,  0.66, 0.06, -0.57, 1.00, 0.0, 0.0),
        (-8.00, 1.52,  0.64, 0.05, -0.55, 1.00, 0.0, 0.0),
        (-8.62, 1.46,  0.62, 0.04, -0.54, 1.00, 0.0, 0.0),
    ]

    rings = [[bm.verts.new(p) for p in _eval_fuselage_ring_points(st, n_half)] for st in stations]
    n_pts = len(rings[0])
    chine_verts = set()
    for r in rings:
        chine_verts.add(r[0])
        chine_verts.add(r[n_half])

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

    # Split ONLY the crisp lateral stealth chine edges so dorsal spine/nacelles stay silky smooth
    chine_edges = [e for e in bm.edges if e.verts[0] in chine_verts and e.verts[1] in chine_verts]
    if chine_edges:
        bmesh.ops.split_edges(bm, edges=chine_edges)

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
        elif 4.10 <= cy <= 7.45 and abs(cx) < 0.54 and cz > 0.15:
            poly.material_index = 2

    # Safety check: verify zero Fuselage vertices protrude inside cockpit MFD/tub envelope
    for v in fuse.data.vertices:
        vc = v.co
        if 4.8 <= vc.y <= 7.2 and abs(vc.x) <= 0.45 and vc.z > 0.48:
            raise AssertionError(f"Fuselage vertex clips cockpit tub: {tuple(vc)}")

    # Central Aft Tail Sting / Beavertail between twin nozzles (smooth 14-vertex beveled contour + split chines)
    bm_st = bmesh.new()
    sting_secs = [
        (-7.55, 0.34, 0.40, -0.32),
        (-8.00, 0.33, 0.35, -0.28),
        (-8.45, 0.31, 0.28, -0.24),
        (-8.85, 0.27, 0.20, -0.17),
        (-9.20, 0.21, 0.12, -0.09),
        (-9.50, 0.14, 0.07, -0.05),
        (-9.75, 0.06, 0.03, -0.02),
    ]
    n_st = 14
    st_rings = []
    st_chine_verts = set()
    for sy, shw, szt, szb in sting_secs:
        zc_s = (szt + szb) * 0.5
        spts = []
        for k in range(7):
            ang = (k / 7.0) * math.pi
            sx_pt = -math.cos(ang) * shw
            arch = math.sin(ang) ** 0.78
            spts.append((sx_pt, sy, zc_s + (szt - zc_s + 0.02) * arch))
        for k in range(7):
            ang = (k / 7.0) * math.pi
            sx_pt = math.cos(ang) * shw
            arch = math.sin(ang) ** 0.74
            spts.append((sx_pt, sy, zc_s - (zc_s - szb + 0.01) * arch))
        ring_v = [bm_st.verts.new(p) for p in spts]
        st_chine_verts.add(ring_v[0])
        st_chine_verts.add(ring_v[7])
        st_rings.append(ring_v)
    for i in range(len(st_rings) - 1):
        for j in range(n_st):
            jn = (j + 1) % n_st
            bm_st.faces.new((st_rings[i][j], st_rings[i][jn], st_rings[i + 1][jn], st_rings[i + 1][j]))
    bm_st.faces.new(st_rings[0])
    bm_st.faces.new(list(reversed(st_rings[-1])))
    bmesh.ops.recalc_face_normals(bm_st, faces=bm_st.faces)
    assign_planar_uv(bm_st)
    st_explicit = [e for e in bm_st.edges if e.verts[0] in st_chine_verts and e.verts[1] in st_chine_verts]
    _split_sharp_edges(bm_st, angle_deg=42.0, explicit_edges=st_explicit)
    create_mesh_obj("CentralTailSting", bm_st, mat=mats["body"], parent=fuse, smooth=True)

    # Outer Stealth Tailbooms flanking nozzles (smooth 14-vertex beveled contour + split lateral chine)
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        bm_tb = bmesh.new()
        tb_secs = [
            (-5.35, 1.18, 1.62, 0.34, -0.26),
            (-6.05, 1.21, 1.71, 0.36, -0.23),
            (-6.80, 1.24, 1.78, 0.36, -0.20),
            (-7.55, 1.25, 1.78, 0.34, -0.17),
            (-8.30, 1.26, 1.76, 0.30, -0.14),
            (-8.98, 1.27, 1.68, 0.22, -0.09),
            (-9.62, 1.28, 1.56, 0.14, -0.05),
        ]
        t_rings = []
        tb_chine_verts = set()
        for ty, xi, xo, zt, zb in tb_secs:
            z_ch = (zt + zb) * 0.5 + 0.03
            tpts = []
            # 7 smooth arched top points from inboard xi to outer lateral chine xo
            for k in range(7):
                t = k / 6.0
                px = xi + (xo - xi) * (t ** 0.92)
                arch = math.sin(t * math.pi)
                pz = zt * (1.0 - t) + z_ch * t + 0.075 * arch
                tpts.append((sx * px, ty, pz))
            # 7 smooth contoured bottom points from outer chine back to inboard bottom xi
            for k in range(1, 7):
                t = k / 6.0
                px = xo * (1.0 - 0.03 * math.sin(t * math.pi)) * (1.0 - t) + xi * t
                arch = math.sin(t * math.pi)
                pz = z_ch * (1.0 - t) + zb * t - 0.045 * arch
                tpts.append((sx * px, ty, pz))
            tpts.append((sx * xi, ty, (zt + zb) * 0.5))
            ring_v = [bm_tb.verts.new(p) for p in tpts]
            tb_chine_verts.add(ring_v[6])
            t_rings.append(ring_v)
        n_tb = len(t_rings[0])
        for i in range(len(t_rings) - 1):
            for j in range(n_tb):
                jn = (j + 1) % n_tb
                bm_tb.faces.new((t_rings[i][j], t_rings[i][jn], t_rings[i + 1][jn], t_rings[i + 1][j]))
        bm_tb.faces.new(t_rings[0])
        bm_tb.faces.new(list(reversed(t_rings[-1])))
        bmesh.ops.recalc_face_normals(bm_tb, faces=bm_tb.faces)
        assign_planar_uv(bm_tb)
        tb_explicit = [e for e in bm_tb.edges if e.verts[0] in tb_chine_verts and e.verts[1] in tb_chine_verts]
        _split_sharp_edges(bm_tb, angle_deg=42.0, explicit_edges=tb_explicit)
        create_mesh_obj(f"TailBoom_{side}", bm_tb, mat=mats["body"], parent=fuse, smooth=True)

    # Smooth Beveled Swept Trapezoidal DSI Side Intakes + Compression Bump + Deep S-Duct
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        bm_in = bmesh.new()
        raw_secs = [
            (4.55, 0.94, 1.48, 0.16, -0.52, 0.22),
            (3.75, 0.91, 1.54, 0.20, -0.56, 0.12),
            (2.40, 0.87, 1.55, 0.25, -0.58, 0.0),
            (0.20, 0.83, 1.52, 0.34, -0.58, 0.0),
            (-2.40, 0.80, 1.47, 0.40, -0.55, 0.0),
            (-4.60, 0.77, 1.41, 0.44, -0.52, 0.0),
            (-6.50, 0.74, 1.33, 0.43, -0.48, 0.0),
            (-7.80, 0.72, 1.28, 0.42, -0.44, 0.0),
        ]
        i_rings = []
        for iy, xi, xo, zt, zb, sweep_off in raw_secs:
            ym = iy - sweep_off
            zc_i = (zt + zb) * 0.5
            hz_i = (zt - zb) * 0.5
            pts_in = []
            # 11 smooth outer cheek & belly arc vertices around intake cowl + 3 inboard wall vertices
            for k in range(11):
                ang = (k / 10.0) * math.pi  # 0 (top inboard) -> pi/2 (outer cheek) -> pi (bottom inboard)
                s_x = math.sin(ang) ** 0.72
                c_z = math.cos(ang)
                px = xi + (xo - xi + 0.03 * math.sin(ang)) * s_x
                pz = zc_i + hz_i * c_z + 0.035 * math.sin(ang * 2.0) * (1.0 if c_z > 0 else -0.4)
                py = iy - sweep_off * (s_x ** 0.85)
                pts_in.append((sx * px, py, pz))
            for k in range(1, 3):
                t_in = k / 3.0
                pts_in.append((sx * xi, iy, zb + (zt - zb) * t_in))
            i_rings.append([bm_in.verts.new(p) for p in pts_in])
        n_ir = len(i_rings[0])
        for k in range(len(i_rings) - 1):
            for j in range(n_ir):
                jn = (j + 1) % n_ir
                bm_in.faces.new((i_rings[k][j], i_rings[k][jn], i_rings[k + 1][jn], i_rings[k + 1][j]))
        bm_in.faces.new(i_rings[0])
        bm_in.faces.new(list(reversed(i_rings[-1])))
        bmesh.ops.recalc_face_normals(bm_in, faces=bm_in.faces)
        assign_planar_uv(bm_in)
        # Split ONLY sharp intake lip & rear cap edges while keeping curved exterior surfaces silky smooth
        lip_verts = set(i_rings[0]) | set(i_rings[-1])
        lip_edges = [e for e in bm_in.edges if e.verts[0] in lip_verts and e.verts[1] in lip_verts]
        _split_sharp_edges(bm_in, angle_deg=44.0, explicit_edges=lip_edges)
        create_mesh_obj(f"IntakeCowl_{side}", bm_in, mat=mats["body"], parent=fuse, smooth=True)

        bm_dsi = bmesh.new()
        ret_dsi = bmesh.ops.create_uvsphere(bm_dsi, u_segments=16, v_segments=12, radius=1.0)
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

        bm_sh = bmesh.new()
        n_sh = 28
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
        _split_sharp_edges(bm_sh, angle_deg=42.0)
        create_mesh_obj(f"NozzleCollar_{side}", bm_sh, mat=mats["gunmetal"], parent=nz_pivot, smooth=True)

        # Beveled 3D F110 Turkey-Feather Petals with smooth metallic highlight crowns & >45 deg split edges
        bm_petals = bmesh.new()
        uv_p = bm_petals.loops.layers.uv.verify()
        n_petals = 16
        u_cols = [-1.0, -0.76, 0.0, 0.76, 1.0]
        u_uvs = [0.0, 0.14, 0.5, 0.86, 1.0]
        for k in range(n_petals):
            a_center = (k / float(n_petals)) * math.tau
            is_outer = (k % 2 == 0)
            r0 = 0.548 if is_outer else 0.520
            r1 = 0.445 if is_outer else 0.418
            half_ang0 = math.radians(13.2 if is_outer else 11.8)
            half_ang1 = math.radians(10.8 if is_outer else 9.6)
            rows_spec = [
                (0.03,  r0,                         half_ang0,                         1.00),
                (-0.22, r0 * 0.74 + r1 * 0.26,      half_ang0 * 0.75 + half_ang1 * 0.25, 0.72),
                (-0.56, r0 * 0.36 + r1 * 0.64,      half_ang0 * 0.38 + half_ang1 * 0.62, 0.36),
                (-0.91, r1,                         half_ang1,                         0.00),
            ]
            t_wall = 0.020
            n_cols = len(u_cols)
            n_rows = len(rows_spec)
            top_rows, bot_rows = [], []
            for ri_idx, (yv, rv, ha, v_uv) in enumerate(rows_spec):
                tr, br = [], []
                end_taper = 0.62 if ri_idx == n_rows - 1 else 1.0
                for ci_idx, (s_u, u_val) in enumerate(zip(u_cols, u_uvs)):
                    ang = a_center + s_u * ha
                    edge_bevel = -0.006 if abs(s_u) > 0.95 else 0.0
                    crown = 0.011 if abs(s_u) < 0.05 else (0.005 if abs(s_u) < 0.85 else 0.0)
                    r_out = rv + crown + edge_bevel * end_taper
                    r_in = rv - t_wall * end_taper
                    cx_o, cz_o = math.cos(ang) * r_out, math.sin(ang) * r_out
                    cx_i, cz_i = math.cos(ang) * r_in, math.sin(ang) * r_in
                    tr.append((bm_petals.verts.new((cx_o, yv, cz_o)), u_val, v_uv))
                    br.append((bm_petals.verts.new((cx_i, yv, cz_i)), u_val, v_uv))
                top_rows.append(tr)
                bot_rows.append(br)

            for ri in range(n_rows - 1):
                for ci in range(n_cols - 1):
                    f_out = bm_petals.faces.new((
                        top_rows[ri][ci][0], top_rows[ri + 1][ci][0],
                        top_rows[ri + 1][ci + 1][0], top_rows[ri][ci + 1][0],
                    ))
                    uvs_o = [
                        (top_rows[ri][ci][1], top_rows[ri][ci][2]),
                        (top_rows[ri + 1][ci][1], top_rows[ri + 1][ci][2]),
                        (top_rows[ri + 1][ci + 1][1], top_rows[ri + 1][ci + 1][2]),
                        (top_rows[ri][ci + 1][1], top_rows[ri][ci + 1][2]),
                    ]
                    for lp, uv in zip(f_out.loops, uvs_o):
                        lp[uv_p].uv = uv
                    f_in = bm_petals.faces.new((
                        bot_rows[ri][ci][0], bot_rows[ri][ci + 1][0],
                        bot_rows[ri + 1][ci + 1][0], bot_rows[ri + 1][ci][0],
                    ))
                    for lp, uv in zip(f_in.loops, uvs_o):
                        lp[uv_p].uv = uv
                # Closed beveled side walls for each 3D petal
                f_sl = bm_petals.faces.new((top_rows[ri][0][0], bot_rows[ri][0][0], bot_rows[ri + 1][0][0], top_rows[ri + 1][0][0]))
                for lp in f_sl.loops:
                    lp[uv_p].uv = (0.04, top_rows[ri][0][2])
                f_sr = bm_petals.faces.new((top_rows[ri][-1][0], top_rows[ri + 1][-1][0], bot_rows[ri + 1][-1][0], bot_rows[ri][-1][0]))
                for lp in f_sr.loops:
                    lp[uv_p].uv = (0.96, top_rows[ri][-1][2])
            for ci in range(n_cols - 1):
                f_te = bm_petals.faces.new((top_rows[-1][ci][0], bot_rows[-1][ci][0], bot_rows[-1][ci + 1][0], top_rows[-1][ci + 1][0]))
                for lp in f_te.loops:
                    lp[uv_p].uv = (0.5, 0.02)
                f_le = bm_petals.faces.new((top_rows[0][ci][0], top_rows[0][ci + 1][0], bot_rows[0][ci + 1][0], bot_rows[0][ci][0]))
                for lp in f_le.loops:
                    lp[uv_p].uv = (0.5, 0.98)

            # Beveled tapered actuator hinge fairing on outer petals
            if is_outer:
                rib_secs = [(0.05, r0 + 0.026, 0.017), (-0.28, r0 * 0.72 + r1 * 0.28 + 0.016, 0.012)]
                rib_rings = []
                for ry, rr, hw_r in rib_secs:
                    c_a, s_a = math.cos(a_center), math.sin(a_center)
                    tx_a, tz_a = -s_a, c_a
                    r_pts = [
                        (c_a * (rr - 0.014) - tx_a * hw_r, ry, s_a * (rr - 0.014) - tz_a * hw_r),
                        (c_a * rr - tx_a * hw_r * 0.65, ry, s_a * rr - tz_a * hw_r * 0.65),
                        (c_a * (rr + 0.008), ry, s_a * (rr + 0.008)),
                        (c_a * rr + tx_a * hw_r * 0.65, ry, s_a * rr + tz_a * hw_r * 0.65),
                        (c_a * (rr - 0.014) + tx_a * hw_r, ry, s_a * (rr - 0.014) + tz_a * hw_r),
                    ]
                    rib_rings.append([bm_petals.verts.new(p) for p in r_pts])
                for j in range(5):
                    jn = (j + 1) % 5
                    f_rb = bm_petals.faces.new((rib_rings[0][j], rib_rings[1][j], rib_rings[1][jn], rib_rings[0][jn]))
                    for lp in f_rb.loops:
                        lp[uv_p].uv = (0.5, 0.85)
                f_rc0 = bm_petals.faces.new(rib_rings[0])
                f_rc1 = bm_petals.faces.new(list(reversed(rib_rings[1])))
                for f_rc in (f_rc0, f_rc1):
                    for lp in f_rc.loops:
                        lp[uv_p].uv = (0.5, 0.85)

        bmesh.ops.recalc_face_normals(bm_petals, faces=bm_petals.faces)
        _split_sharp_edges(bm_petals, angle_deg=45.0)
        create_mesh_obj(f"OuterPetals_{side}", bm_petals, mat=mats["nozzle_ti"], parent=nz_pivot, smooth=True)

        bm_in_nz = bmesh.new()
        ret_in = bmesh.ops.create_cone(bm_in_nz, cap_ends=False, segments=28, radius1=0.45, radius2=0.40, depth=0.50)
        bmesh.ops.rotate(bm_in_nz, cent=(0, 0, 0), matrix=Euler((math.radians(90), 0, 0)).to_matrix(), verts=ret_in["verts"])
        bmesh.ops.translate(bm_in_nz, vec=(0.0, -0.60, 0.0), verts=ret_in["verts"])
        bmesh.ops.recalc_face_normals(bm_in_nz, faces=bm_in_nz.faces)
        create_mesh_obj(f"NozzleGlow_{side}", bm_in_nz, mat=mats["nozzle_glow"], parent=nz_pivot)

        bm_deep = bmesh.new()
        n_aug = 24
        r_aug = 0.45
        aug_f = [bm_deep.verts.new((math.cos(i * math.tau / n_aug) * r_aug, 1.15, math.sin(i * math.tau / n_aug) * r_aug)) for i in range(n_aug)]
        aug_b = [bm_deep.verts.new((math.cos(i * math.tau / n_aug) * r_aug, -0.02, math.sin(i * math.tau / n_aug) * r_aug)) for i in range(n_aug)]
        for i in range(n_aug):
            inext = (i + 1) % n_aug
            bm_deep.faces.new((aug_f[i], aug_b[i], aug_b[inext], aug_f[inext]))
        bm_deep.faces.new(list(reversed(aug_f)))
        ret_cone = bmesh.ops.create_cone(bm_deep, cap_ends=True, segments=16, radius1=0.17, radius2=0.03, depth=0.52)
        bmesh.ops.rotate(bm_deep, cent=(0, 0, 0), matrix=Euler((math.radians(90), 0, 0)).to_matrix(), verts=ret_cone["verts"])
        bmesh.ops.translate(bm_deep, vec=(0.0, 0.25, 0.0), verts=ret_cone["verts"])
        bmesh.ops.recalc_face_normals(bm_deep, faces=bm_deep.faces)
        create_mesh_obj(f"TurbineAugmentor_{side}", bm_deep, mat=mats["dark"], parent=nz_pivot)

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
    bmesh.ops.recalc_face_normals(bm_sb, faces=bm_sb.faces)
    assign_planar_uv(bm_sb)
    _split_sharp_edges(bm_sb, angle_deg=42.0)
    create_mesh_obj("SpeedBrakePanel", bm_sb, mat=mats["body"], parent=sb_pivot, smooth=True)

    return fuse


def build_airfoil_wing(name: str, ribs: list, parent, mat):
    """Build multi-rib thin cambered diamond supersonic airfoil wing with sharp trailing edges."""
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

    # Split sharp leading/trailing edges and root/tip end-cap perimeter edges for crisp stealth lighting
    sharp_v = set()
    for r in sec_rings:
        sharp_v.add(r[0])
        sharp_v.add(r[len(profile_t) - 1])
    cap_v = set(sec_rings[0]) | set(sec_rings[-1])
    sharp_e = [
        e for e in bm.edges
        if (e.verts[0] in sharp_v and e.verts[1] in sharp_v)
        or (e.verts[0] in cap_v and e.verts[1] in cap_v)
    ]
    _split_sharp_edges(bm, angle_deg=42.0, explicit_edges=sharp_e)

    return create_mesh_obj(name, bm, mat=mat, parent=parent)


def _add_underwing_bozdogan(name: str, pylon_pos, mats, parent):
    """Build sleek stealth LAU-128 underwing pylon + launch rail + Bozdogan WVR IR missile."""
    pyl = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(pyl)
    pyl.parent = parent
    pyl.location = Vector(pylon_pos)

    # Swept diamond stealth pylon fairing hugging wing underside cleanly
    bm_p = bmesh.new()
    p_verts = [
        (-0.032, 0.66, 0.04), (0.032, 0.66, 0.04), (0.032, -0.82, 0.04), (-0.032, -0.82, 0.04),
        (-0.024, 0.48, -0.19), (0.024, 0.48, -0.19), (0.024, -0.76, -0.19), (-0.024, -0.76, -0.19),
    ]
    bv = [bm_p.verts.new(p) for p in p_verts]
    for f_idx in [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]:
        bm_p.faces.new([bv[i] for i in f_idx])
    # Sleek LAU-128 launch rail adapter shoe
    _add_cockpit_box(bm_p, (0.072, 1.56, 0.042), (0.0, -0.18, -0.21))
    bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces)
    create_mesh_obj(f"{name}_Pylon", bm_p, mat=mats["gunmetal"], parent=pyl, smooth=False)

    # Bozdogan missile body under LAU-128 rail (length 2.75m, r=0.075m, z=-0.315)
    mz = -0.315
    bm_m = bmesh.new()
    ret_b = bmesh.ops.create_cone(bm_m, cap_ends=True, segments=16, radius1=0.074, radius2=0.074, depth=2.65)
    bmesh.ops.rotate(bm_m, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret_b["verts"])
    bmesh.ops.translate(bm_m, vec=(0.0, -0.14, mz), verts=ret_b["verts"])
    create_mesh_obj(f"{name}_MissileBody", bm_m, mat=mats["missile_w"], parent=pyl)

    # Titanium seeker collar + dark glass IR dome
    bm_sc = bmesh.new()
    ret_sc = bmesh.ops.create_cone(bm_sc, cap_ends=True, segments=16, radius1=0.075, radius2=0.074, depth=0.14)
    bmesh.ops.rotate(bm_sc, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret_sc["verts"])
    bmesh.ops.translate(bm_sc, vec=(0.0, 1.24, mz), verts=ret_sc["verts"])
    create_mesh_obj(f"{name}_Collar", bm_sc, mat=mats["gunmetal"], parent=pyl)

    bm_s = bmesh.new()
    ret_s = bmesh.ops.create_uvsphere(bm_s, u_segments=14, v_segments=10, radius=0.073)
    bmesh.ops.scale(bm_s, vec=(1.0, 1.35, 1.0), verts=ret_s["verts"])
    bmesh.ops.translate(bm_s, vec=(0.0, 1.30, mz), verts=ret_s["verts"])
    create_mesh_obj(f"{name}_Seeker", bm_s, mat=mats["visor"], parent=pyl)

    bm_yb = bmesh.new()
    ret_yb = bmesh.ops.create_cone(bm_yb, cap_ends=False, segments=16, radius1=0.076, radius2=0.076, depth=0.10)
    bmesh.ops.rotate(bm_yb, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret_yb["verts"])
    bmesh.ops.translate(bm_yb, vec=(0.0, 0.68, mz), verts=ret_yb["verts"])
    create_mesh_obj(f"{name}_Band", bm_yb, mat=mats["yellow"], parent=pyl)

    # Clean cruciform forward canards, mid-strakes & swept rear fins
    bm_f = bmesh.new()
    for ang_d in (45.0, 135.0):
        rot_f = Euler((0.0, math.radians(ang_d), 0.0)).to_matrix()
        for yf, sx_f, sy_f in [(0.92, 0.34, 0.20), (-0.18, 0.21, 1.02), (-1.28, 0.46, 0.30)]:
            ret_f = bmesh.ops.create_cube(bm_f, size=1.0)
            bmesh.ops.scale(bm_f, vec=(sx_f, sy_f, 0.012), verts=ret_f["verts"])
            bmesh.ops.rotate(bm_f, cent=(0, 0, 0), matrix=rot_f, verts=ret_f["verts"])
            bmesh.ops.translate(bm_f, vec=(0.0, yf, mz), verts=ret_f["verts"])
    create_mesh_obj(f"{name}_Fins", bm_f, mat=mats["gunmetal"], parent=pyl, smooth=False)


def build_wings_and_tails(fuse, mats):
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        wing_ribs = [
            (sx * 1.42, 3.25, -4.05, 0.14, 0.24),
            (sx * 3.10, 1.55, -3.70, 0.14, 0.18),
            (sx * 5.25, -0.58, -3.40, 0.12, 0.11),
            (sx * 6.70, -1.98, -3.60, 0.10, 0.055),
        ]
        build_airfoil_wing(f"Wing_{side}", wing_ribs, fuse, mats["body"])

        # Visible Underwing Stealth Pylons carrying Bozdogan WVR IR Missiles
        _add_underwing_bozdogan(f"UnderwingPylon_{side}", (sx * 3.35, -1.15, 0.06), mats, fuse)

        # Sleek small aerodynamic wingtip NavLight lens pod (0.04 x 0.16 x 0.03)
        bm_nav = bmesh.new()
        ret_nav = bmesh.ops.create_uvsphere(bm_nav, u_segments=10, v_segments=8, radius=0.5)
        bmesh.ops.scale(bm_nav, vec=(0.04, 0.16, 0.03), verts=ret_nav["verts"])
        bmesh.ops.translate(bm_nav, vec=(sx * 6.705, -2.12, 0.10), verts=ret_nav["verts"])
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
        _split_sharp_edges(bm_fin, angle_deg=14.0)
        create_mesh_obj(f"VerticalTail_{side}", bm_fin, mat=mats["tail"], parent=fin_root, smooth=True)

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
        _split_sharp_edges(bm_rud, angle_deg=14.0)
        create_mesh_obj(f"RudderMesh_{side}", bm_rud, mat=mats["body"], parent=rud_piv, smooth=True)


def _add_cockpit_box(bm: bmesh.types.BMesh, size, loc, rot_deg=(0, 0, 0)):
    ret = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=ret["verts"])
    if any(abs(a) > 0.01 for a in rot_deg):
        bmesh.ops.rotate(
            bm, cent=(0, 0, 0),
            matrix=Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix(),
            verts=ret["verts"],
        )
    bmesh.ops.translate(bm, vec=loc, verts=ret["verts"])
    return ret["verts"]


def build_canopy_and_cockpit(fuse, mats):
    # Front-hinged smooth teardrop Canopy_Pivot at y=+7.40, z=+0.88
    canopy_piv = bpy.data.objects.new("Canopy_Pivot", None)
    bpy.context.collection.objects.link(canopy_piv)
    canopy_piv.parent = fuse
    canopy_piv.location = Vector((0.0, 7.40, 0.88))

    bm_can = bmesh.new()
    # Profile calibrated flush around WindshieldArch (y=6.32..6.86 -> ly=-1.08..-0.54)
    c_secs = [
        (0.00,  0.30, 0.00, 0.07),
        (-0.34, 0.42, 0.02, 0.36),
        (-0.62, 0.47, 0.02, 0.50),
        (-0.98, 0.49, 0.03, 0.62),
        (-1.48, 0.50, 0.04, 0.72),
        (-2.05, 0.48, 0.04, 0.68),
        (-2.62, 0.42, 0.04, 0.48),
        (-3.08, 0.34, 0.04, 0.24),
        (-3.36, 0.20, 0.04, 0.07),
    ]
    n_arc = 21
    c_rings = []
    for ly, hw, zb, zt in c_secs:
        row = []
        for ai in range(n_arc):
            ang = math.pi * (1.0 - ai / float(n_arc - 1))
            px = -math.cos(ang) * hw
            pz = zb + (zt - zb) * (math.sin(ang) ** 0.80)
            row.append(bm_can.verts.new((px, ly, pz)))
        c_rings.append(row)

    for i in range(len(c_rings) - 1):
        for j in range(n_arc - 1):
            bm_can.faces.new((c_rings[i][j], c_rings[i][j + 1], c_rings[i + 1][j + 1], c_rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm_can, faces=bm_can.faces)
    create_mesh_obj("CanopyGlass", bm_can, mat=mats["glass"], parent=canopy_piv)

    bm_rim = bmesh.new()
    for sx in (-0.43, 0.43):
        _add_cockpit_box(bm_rim, (0.025, 2.25, 0.032), (sx, -1.70, 0.02))
    create_mesh_obj("CanopyRim", bm_rim, mat=mats["dark"], parent=canopy_piv, smooth=False)

    # Cockpit Interior Root
    cockpit = bpy.data.objects.new("Cockpit_Root", None)
    bpy.context.collection.objects.link(cockpit)
    cockpit.parent = fuse

    # Exact Camera Anchor requested: (0.0, 5.79, 1.30)
    cam_anc = bpy.data.objects.new("Cockpit_Camera_Anchor", None)
    bpy.context.collection.objects.link(cam_anc)
    cam_anc.parent = cockpit
    cam_anc.location = Vector((0.0, 5.79, 1.30))

    # Dark matte interior tub sidewalls & cheek coaming skirts sealing any side gap around MFDs
    bm_tub = bmesh.new()
    for sx in (-1.0, 1.0):
        _add_cockpit_box(bm_tub, (0.04, 2.05, 0.62), (sx * 0.47, 5.72, 0.60))
        _add_cockpit_box(bm_tub, (0.075, 0.24, 0.26), (sx * 0.435, 6.53, 0.81), (-12.0, 0.0, 0.0))
    create_mesh_obj("CockpitTubSidewalls", bm_tub, mat=mats["dark"], parent=cockpit, smooth=False)

    # 1. Smooth Forward Curved Matte-Black WindshieldArch Bow (y=6.32..6.86, z=0.90..1.50, flush inside CanopyGlass)
    bm_arch = bmesh.new()
    n_arch_u = 48
    n_prof = 16
    arch_rings = []
    prof_pts = [
        (math.cos(k * math.tau / n_prof) * 0.030, math.sin(k * math.tau / n_prof) * 0.056)
        for k in range(n_prof)
    ]
    for ai in range(n_arch_u + 1):
        t = ai / float(n_arch_u)
        ang = t * math.pi  # 0 (right sill) .. pi (left sill)
        cx = math.cos(ang) * 0.465
        cy = 6.84 - math.sin(ang) * 0.42  # sweeps y=6.84 sill back to crown y=6.42
        cz = 0.90 + (math.sin(ang) ** 0.80) * 0.565  # z=0.90 sill up to z=1.465 center
        nx_r = math.cos(ang)
        nz_r = math.sin(ang)
        ring = []
        for dr, dy_p in prof_pts:
            vx = cx + nx_r * dr
            vy = max(6.32, min(6.86, cy + dy_p))
            vz = max(0.88, min(1.52, cz + nz_r * dr))
            ring.append(bm_arch.verts.new((vx, vy, vz)))
        arch_rings.append(ring)

    for i in range(n_arch_u):
        for j in range(n_prof):
            jn = (j + 1) % n_prof
            bm_arch.faces.new((arch_rings[i][j], arch_rings[i][jn], arch_rings[i + 1][jn], arch_rings[i + 1][j]))
    bm_arch.faces.new(arch_rings[0])
    bm_arch.faces.new(list(reversed(arch_rings[-1])))
    bmesh.ops.recalc_face_normals(bm_arch, faces=bm_arch.faces)
    assign_box_uv_region(bm_arch, u_range=(0.04, 0.96), v_range=(0.54, 0.96), scale=4.0)
    create_mesh_obj("WindshieldArch", bm_arch, mat=mats["cockpit_tex"], parent=cockpit, smooth=True)

    # Flush Dark Gunmetal Canopy Seal Rivets (recessed flush into arch) & Grab Handles mounted along WindshieldArch
    bm_riv = bmesh.new()
    for ri in range(1, 26):
        ang = (ri / 26.0) * math.pi
        rx = math.cos(ang) * 0.448
        ry = 6.84 - math.sin(ang) * 0.42 - 0.053
        rz = 0.90 + (math.sin(ang) ** 0.80) * 0.555
        ret_rv = bmesh.ops.create_cone(bm_riv, cap_ends=True, segments=8, radius1=0.004, radius2=0.0035, depth=0.002)
        bmesh.ops.rotate(bm_riv, cent=(0, 0, 0), matrix=Euler((math.radians(90), 0, 0)).to_matrix(), verts=ret_rv["verts"])
        bmesh.ops.translate(bm_riv, vec=(rx, ry, rz), verts=ret_rv["verts"])
    create_mesh_obj("CanopySealRivets", bm_riv, mat=mats["rivet_dark"], parent=cockpit)

    bm_grab = bmesh.new()
    for sx in (-1.0, 1.0):
        ret_gh = bmesh.ops.create_cone(bm_grab, cap_ends=True, segments=8, radius1=0.011, radius2=0.011, depth=0.14)
        bmesh.ops.rotate(bm_grab, cent=(0, 0, 0), matrix=Euler((math.radians(28), math.radians(sx * -26), 0)).to_matrix(), verts=ret_gh["verts"])
        bmesh.ops.translate(bm_grab, vec=(sx * 0.375, 6.62, 1.12), verts=ret_gh["verts"])
    create_mesh_obj("CockpitGrabHandles", bm_grab, mat=mats["dark"], parent=cockpit)

    # 2. Three Angled RearViewMirror_L / C / R Housings tucked under WindshieldArch
    mirror_specs = [
        ("RearViewMirror_C", (0.00, 6.45, 1.405), (14.0, 0.0, 0.0), (0.115, 0.024, 0.036)),
        ("RearViewMirror_L", (-0.23, 6.535, 1.330), (14.0, -24.0, 22.0), (0.095, 0.022, 0.032)),
        ("RearViewMirror_R", (0.23, 6.535, 1.330), (14.0, 24.0, -22.0), (0.095, 0.022, 0.032)),
    ]
    for mname, mloc, mrot, msz in mirror_specs:
        m_holder = bpy.data.objects.new(mname, None)
        bpy.context.collection.objects.link(m_holder)
        m_holder.parent = cockpit
        m_holder.location = Vector(mloc)
        m_holder.rotation_euler = Euler([math.radians(a) for a in mrot], "XYZ")

        bm_mh = bmesh.new()
        _add_cockpit_box(bm_mh, msz, (0.0, 0.0, 0.0))
        _add_cockpit_box(bm_mh, (0.016, 0.038, 0.016), (0.0, 0.024, 0.020))
        create_mesh_obj(f"{mname}_Housing", bm_mh, mat=mats["strut_dark"], parent=m_holder, smooth=False)

        bm_mg = bmesh.new()
        _add_cockpit_box(bm_mg, (msz[0] * 0.86, 0.006, msz[2] * 0.78), (0.0, -msz[1] * 0.5 - 0.001, 0.0))
        create_mesh_obj(f"{mname}_Glass", bm_mg, mat=mats["mirror"], parent=m_holder, smooth=False)

    # 3. Sculpted Carbon Glare Shield Coaming + HUD Projector Barrel Lens + Slim Dark Combiner Struts
    bm_glare = bmesh.new()
    g_pts = [
        (-0.46, 6.54, 0.92), (-0.30, 6.66, 0.975), (-0.16, 6.72, 0.995),
        (0.0, 6.74, 1.005),
        (0.16, 6.72, 0.995), (0.30, 6.66, 0.975), (0.46, 6.54, 0.92),
    ]
    g_f = [bm_glare.verts.new((px, py + 0.16, pz - 0.015)) for px, py, pz in g_pts]
    g_m = [bm_glare.verts.new((px, py + 0.01, pz)) for px, py, pz in g_pts]
    g_b = [bm_glare.verts.new((px, py - 0.12, pz - 0.028)) for px, py, pz in g_pts]
    for j in range(len(g_pts) - 1):
        bm_glare.faces.new((g_f[j], g_f[j + 1], g_m[j + 1], g_m[j]))
        bm_glare.faces.new((g_m[j], g_m[j + 1], g_b[j + 1], g_b[j]))
    bmesh.ops.recalc_face_normals(bm_glare, faces=bm_glare.faces)
    assign_box_uv_region(bm_glare, u_range=(0.04, 0.96), v_range=(0.54, 0.96), scale=3.5)
    create_mesh_obj("GlareShield", bm_glare, mat=mats["cockpit_tex"], parent=cockpit, smooth=True)

    # HUD Projector Barrel Housing & Collimator Optical Lens on Glare Shield
    bm_proj = bmesh.new()
    ret_pb = bmesh.ops.create_cone(bm_proj, cap_ends=True, segments=18, radius1=0.072, radius2=0.066, depth=0.045)
    bmesh.ops.rotate(bm_proj, cent=(0, 0, 0), matrix=Euler((math.radians(-14), 0, 0)).to_matrix(), verts=ret_pb["verts"])
    bmesh.ops.translate(bm_proj, vec=(0.0, 6.665, 1.005), verts=ret_pb["verts"])
    create_mesh_obj("HUD_ProjectorBarrel", bm_proj, mat=mats["strut_dark"], parent=cockpit)

    bm_lens = bmesh.new()
    ret_ln = bmesh.ops.create_cone(bm_lens, cap_ends=True, segments=18, radius1=0.056, radius2=0.056, depth=0.008)
    bmesh.ops.rotate(bm_lens, cent=(0, 0, 0), matrix=Euler((math.radians(-14), 0, 0)).to_matrix(), verts=ret_ln["verts"])
    bmesh.ops.translate(bm_lens, vec=(0.0, 6.660, 1.028), verts=ret_ln["verts"])
    create_mesh_obj("HUD_ProjectorLens", bm_lens, mat=mats["hud_lens"], parent=cockpit)

    # Dual Slim Dark Metal HUD Combiner Frame Struts flanking HUD_Glass_Quad clear of text area
    bm_hud_fr = bmesh.new()
    for sx in (-0.184, 0.184):
        _add_cockpit_box(bm_hud_fr, (0.010, 0.016, 0.275), (sx, 6.595, 1.185), (30.0, 0.0, 0.0))
        _add_cockpit_box(bm_hud_fr, (0.018, 0.040, 0.018), (sx, 6.66, 1.038))
    _add_cockpit_box(bm_hud_fr, (0.376, 0.016, 0.010), (0.0, 6.655, 1.060), (30.0, 0.0, 0.0))
    create_mesh_obj("HUD_CombinerFrame", bm_hud_fr, mat=mats["strut_dark"], parent=cockpit, smooth=False)

    # Preserved HUD_Glass_Quad inside Combiner Struts + subtle emerald combiner tint glass behind it
    bm_hud = bmesh.new()
    hw_h, hh_h = 0.165, 0.128
    hv0 = bm_hud.verts.new((-hw_h, 0.0, -hh_h))
    hv1 = bm_hud.verts.new((hw_h,  0.0, -hh_h))
    hv2 = bm_hud.verts.new((hw_h,  0.0, hh_h))
    hv3 = bm_hud.verts.new((-hw_h, 0.0, hh_h))
    hf = bm_hud.faces.new((hv0, hv1, hv2, hv3))
    uv_h = bm_hud.loops.layers.uv.verify()
    for lp, uv in zip(hf.loops, [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]):
        lp[uv_h].uv = uv
    hud_obj = create_mesh_obj("HUD_Glass_Quad", bm_hud, mat=mats["hud"], parent=cockpit, location=(0.0, 6.595, 1.195), smooth=False)
    hud_obj.rotation_euler = Euler((math.radians(30.0), 0.0, 0.0), "XYZ")

    bm_ht = bmesh.new()
    tv0 = bm_ht.verts.new((-hw_h, 0.003, -hh_h))
    tv1 = bm_ht.verts.new((hw_h,  0.003, -hh_h))
    tv2 = bm_ht.verts.new((hw_h,  0.003, hh_h))
    tv3 = bm_ht.verts.new((-hw_h, 0.003, hh_h))
    bm_ht.faces.new((tv0, tv1, tv2, tv3))
    hud_tint_o = create_mesh_obj("HUD_CombinerTintGlass", bm_ht, mat=mats["hud_tint"], parent=cockpit, location=(0.0, 6.595, 1.195), smooth=False)
    hud_tint_o.rotation_euler = Euler((math.radians(30.0), 0.0, 0.0), "XYZ")

    # 4. UFC (Up-Front Controller) Keypad Block directly below HUD at (0.0, 6.53, 1.01)
    ufc_loc = Vector((0.0, 6.53, 1.01))
    bm_ufc = bmesh.new()
    _add_cockpit_box(bm_ufc, (0.172, 0.055, 0.072), (0.0, 0.0, 0.0), (-12.0, 0.0, 0.0))
    assign_box_uv_region(bm_ufc, u_range=(0.04, 0.46), v_range=(0.14, 0.46), scale=2.5)
    uv_ufc = bm_ufc.loops.layers.uv.verify()
    for f_ufc in bm_ufc.faces:
        if f_ufc.normal.y < -0.5:
            # Map pilot-facing UFC front panel straight onto COM1 / ILS / TAC / AP faceplate!
            xs = sorted(lp.vert.co.x for lp in f_ufc.loops)
            zs = sorted(lp.vert.co.z for lp in f_ufc.loops)
            x_mid, z_mid = (xs[0] + xs[-1]) * 0.5, (zs[0] + zs[-1]) * 0.5
            for lp in f_ufc.loops:
                u = 0.015 if lp.vert.co.x < x_mid else 0.485
                v = 0.010 if lp.vert.co.z < z_mid else 0.122
                lp[uv_ufc].uv = (u, v)
    create_mesh_obj("UFC_Housing", bm_ufc, mat=mats["cockpit_tex"], parent=cockpit, location=ufc_loc, smooth=False)

    bm_ukeys = bmesh.new()
    # Subtle tactile green backlit UFC key edges (emission 0.72 -> zero AgX neon blow-out!)
    _add_cockpit_box(bm_ukeys, (0.10, 0.004, 0.008), (0.0, -0.029, 0.022), (-12.0, 0.0, 0.0))
    for kc in range(4):
        kx = -0.048 + kc * 0.032
        _add_cockpit_box(bm_ukeys, (0.016, 0.005, 0.006), (kx, -0.026, -0.018), (-12.0, 0.0, 0.0))
    create_mesh_obj("UFC_KeypadAccents", bm_ukeys, mat=mats["ckpt_led_g"], parent=cockpit, location=ufc_loc, smooth=False)

    # Left & Right Annunciator Warning Light Bars flanking UFC (emission 0.68..0.75)
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        bm_an_h = bmesh.new()
        _add_cockpit_box(bm_an_h, (0.125, 0.038, 0.030), (sx * 0.168, 6.535, 1.005), (-12.0, 0.0, math.degrees(sx * -0.14)))
        create_mesh_obj(f"AnnunciatorBar_{side}", bm_an_h, mat=mats["dark"], parent=cockpit, smooth=False)

        bm_an_r = bmesh.new()
        _add_cockpit_box(bm_an_r, (0.024, 0.010, 0.012), (sx * 0.126, 6.517, 1.006), (-12.0, 0.0, math.degrees(sx * -0.14)))
        create_mesh_obj(f"AnnunciatorWarnR_{side}", bm_an_r, mat=mats["ckpt_led_r"], parent=cockpit, smooth=False)

        bm_an_a = bmesh.new()
        for ai in range(2):
            _add_cockpit_box(bm_an_a, (0.022, 0.010, 0.012), (sx * (0.160 + ai * 0.030), 6.512, 1.006), (-12.0, 0.0, math.degrees(sx * -0.14)))
        create_mesh_obj(f"AnnunciatorWarnA_{side}", bm_an_a, mat=mats["ckpt_led_a"], parent=cockpit, smooth=False)

    # 5. Recessed Panoramic WAD MFD Bezel + Physical OSB Perimeter Buttons cleanly BELOW screens
    bm_wad = bmesh.new()
    # Main wide lower console panel
    _add_cockpit_box(bm_wad, (0.80, 0.10, 0.28), (0.0, 6.595, 0.855), (-12.0, 0.0, 0.0))
    # Left/Center/Right recessed bezel dividers
    for bx in (-0.365, -0.126, 0.126, 0.365):
        _add_cockpit_box(bm_wad, (0.022, 0.045, 0.165), (bx, 6.522, 0.885), (-12.0, 0.0, 0.0))
    _add_cockpit_box(bm_wad, (0.76, 0.045, 0.020), (0.0, 6.504, 0.968), (-12.0, 0.0, 0.0))
    _add_cockpit_box(bm_wad, (0.76, 0.045, 0.024), (0.0, 6.538, 0.796), (-12.0, 0.0, 0.0))
    assign_box_uv_region(bm_wad, u_range=(0.04, 0.46), v_range=(0.14, 0.46), scale=2.0)
    create_mesh_obj("WAD_Bezel_Housing", bm_wad, mat=mats["cockpit_tex"], parent=cockpit, smooth=False)

    # Preserved MFD_Left, MFD_Center, MFD_Right + Physical OSB Perimeter Buttons (zero overlap on screens!)
    mfd_defs = [
        ("MFD_Left",   (-0.242, 6.522, 0.882), 0.205, 0.134, 10.0),
        ("MFD_Center", (0.000,  6.538, 0.882), 0.228, 0.134, 0.0),
        ("MFD_Right",  (0.242,  6.522, 0.882), 0.205, 0.134, -10.0),
    ]
    bm_osb = bmesh.new()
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

        # Add physical OSB buttons cleanly BELOW (-hh_q - 0.016) & ABOVE (+hh_q + 0.015) screen quads
        rot_m = Euler((math.radians(-12.0), 0.0, math.radians(yaw_d)), "XYZ").to_matrix()
        for bi in range(6):
            ox = -hw_q * 0.78 + (bi / 5.0) * (hw_q * 1.56)
            for oz in (-hh_q - 0.016, hh_q + 0.015):
                ret_b = bmesh.ops.create_cube(bm_osb, size=1.0)
                bmesh.ops.scale(bm_osb, vec=(0.014, 0.012, 0.009), verts=ret_b["verts"])
                for v in ret_b["verts"]:
                    v.co = Vector(pos) + rot_m @ (v.co + Vector((ox, -0.006, oz)))
    create_mesh_obj("MFD_OSB_Buttons", bm_osb, mat=mats["gunmetal"], parent=cockpit, smooth=False)

    # Landing Gear Handle + 3 Green LEDs on Left Auxiliary Sub-panel (tucked cleanly inside tub wall)
    bm_lgp = bmesh.new()
    _add_cockpit_box(bm_lgp, (0.075, 0.036, 0.092), (-0.398, 6.475, 0.875), (-14.0, 0.0, 14.0))
    create_mesh_obj("GearPanel_Mount", bm_lgp, mat=mats["dark"], parent=cockpit, smooth=False)

    bm_lgh_arm = bmesh.new()
    _add_cockpit_box(bm_lgh_arm, (0.012, 0.048, 0.011), (-0.404, 6.452, 0.860), (-14.0, 0.0, 14.0))
    create_mesh_obj("LandingGearShaft", bm_lgh_arm, mat=mats["gunmetal"], parent=cockpit)

    bm_lgh = bmesh.new()
    ret_wh = bmesh.ops.create_cone(bm_lgh, cap_ends=True, segments=12, radius1=0.014, radius2=0.014, depth=0.013)
    bmesh.ops.rotate(bm_lgh, cent=(0, 0, 0), matrix=Euler((0, math.radians(90), 0)).to_matrix(), verts=ret_wh["verts"])
    bmesh.ops.translate(bm_lgh, vec=(-0.408, 6.428, 0.856), verts=ret_wh["verts"])
    create_mesh_obj("LandingGearHandle", bm_lgh, mat=mats["gear_knob"], parent=cockpit)

    bm_lg_led = bmesh.new()
    for lx, lz in [(-0.392, 0.902), (-0.406, 0.886), (-0.380, 0.886)]:
        _add_cockpit_box(bm_lg_led, (0.010, 0.008, 0.008), (lx, 6.458, lz), (-14.0, 0.0, 14.0))
    create_mesh_obj("LandingGear_3GreenLEDs", bm_lg_led, mat=mats["ckpt_led_g"], parent=cockpit, smooth=False)

    # 6. Detailed Side Consoles with Textured Switch Plates & Physical Toggle Switches
    bm_sc = bmesh.new()
    for sx in (-0.39, 0.39):
        _add_cockpit_box(bm_sc, (0.20, 1.12, 0.28), (sx, 6.02, 0.54))
    assign_box_uv_region(bm_sc, u_range=(0.52, 0.98), v_range=(0.02, 0.48), scale=1.2)
    create_mesh_obj("CockpitConsoles", bm_sc, mat=mats["cockpit_tex"], parent=cockpit, smooth=False)

    bm_sw = bmesh.new()
    for sx in (-0.38, 0.38):
        for sy in [5.68, 5.78, 5.88, 6.18, 6.48]:
            for dx in (-0.04, 0.03):
                ret_t = bmesh.ops.create_cone(bm_sw, cap_ends=True, segments=8, radius1=0.006, radius2=0.004, depth=0.028)
                bmesh.ops.rotate(bm_sw, cent=(0, 0, 0), matrix=Euler((math.radians(18), 0, 0)).to_matrix(), verts=ret_t["verts"])
                bmesh.ops.translate(bm_sw, vec=(sx + dx, sy, 0.695), verts=ret_t["verts"])
    create_mesh_obj("ConsoleSwitches", bm_sw, mat=mats["gunmetal"], parent=cockpit)

    # 7. Contoured Ejection Seat + Yellow Pull Handle
    bm_seat = bmesh.new()
    _add_cockpit_box(bm_seat, (0.44, 0.44, 0.62), (0.0, 5.54, 0.58))
    _add_cockpit_box(bm_seat, (0.26, 0.14, 0.28), (0.0, 5.46, 1.02))
    create_mesh_obj("EjectionSeat", bm_seat, mat=mats["dark"], parent=cockpit)

    bm_ej = bmesh.new()
    _add_cockpit_box(bm_ej, (0.11, 0.04, 0.05), (0.0, 5.74, 0.46))
    create_mesh_obj("EjectionHandle", bm_ej, mat=mats["yellow"], parent=cockpit)

    # 8. Detailed Seated Fighter Pilot (HMD Helmet, Visor, Oxygen Mask/Hose, Harness, Shoulders)
    pilot = bpy.data.objects.new("Pilot_Body", None)
    bpy.context.collection.objects.link(pilot)
    pilot.parent = cockpit
    pilot.location = Vector((0.0, 5.65, 0.58))

    bm_ps = bmesh.new()
    _add_cockpit_box(bm_ps, (0.38, 0.22, 0.44), (0.0, 0.0, 0.22))
    # Upper arms reaching forward toward Stick & Throttle
    for sx in (-1.0, 1.0):
        _add_cockpit_box(bm_ps, (0.11, 0.24, 0.10), (sx * 0.24, 0.12, 0.30), (-24.0, 0.0, sx * 12.0))
        _add_cockpit_box(bm_ps, (0.09, 0.24, 0.09), (sx * 0.28, 0.30, 0.18), (-8.0, 0.0, sx * -16.0))
    create_mesh_obj("PilotTorso", bm_ps, mat=mats["suit"], parent=pilot)

    # Shoulder patches & Torso Harness straps
    bm_har = bmesh.new()
    for sx in (-0.09, 0.09):
        _add_cockpit_box(bm_har, (0.045, 0.24, 0.45), (sx, 0.01, 0.23))
    _add_cockpit_box(bm_har, (0.39, 0.235, 0.06), (0.0, 0.01, 0.14))
    create_mesh_obj("PilotHarness", bm_har, mat=mats["harness"], parent=pilot, smooth=False)

    bm_patch = bmesh.new()
    for sx in (-1.0, 1.0):
        _add_cockpit_box(bm_patch, (0.018, 0.075, 0.055), (sx * 0.295, 0.06, 0.34))
    create_mesh_obj("PilotShoulderPatches", bm_patch, mat=mats["patch_red"], parent=pilot, smooth=False)

    # Sculpted HMD Helmet + Dark Curved Visor + Oxygen Mask & Corrugated Hose
    bm_ph = bmesh.new()
    ret_ph = bmesh.ops.create_uvsphere(bm_ph, u_segments=16, v_segments=12, radius=0.135)
    bmesh.ops.scale(bm_ph, vec=(0.94, 1.10, 1.06), verts=ret_ph["verts"])
    bmesh.ops.translate(bm_ph, vec=(0.0, 0.03, 0.59), verts=ret_ph["verts"])
    # Brow HMD sensor bulge
    _add_cockpit_box(bm_ph, (0.14, 0.08, 0.05), (0.0, 0.13, 0.68), (15.0, 0.0, 0.0))
    create_mesh_obj("PilotHelmet", bm_ph, mat=mats["helmet"], parent=pilot)

    bm_vis = bmesh.new()
    ret_vs = bmesh.ops.create_uvsphere(bm_vis, u_segments=14, v_segments=10, radius=0.128)
    bmesh.ops.scale(bm_vis, vec=(0.96, 1.02, 0.85), verts=ret_vs["verts"])
    bmesh.ops.translate(bm_vis, vec=(0.0, 0.062, 0.60), verts=ret_vs["verts"])
    create_mesh_obj("PilotVisor", bm_vis, mat=mats["visor"], parent=pilot)

    bm_oxy = bmesh.new()
    ret_om = bmesh.ops.create_cone(bm_oxy, cap_ends=True, segments=10, radius1=0.055, radius2=0.035, depth=0.095)
    bmesh.ops.rotate(bm_oxy, cent=(0, 0, 0), matrix=Euler((math.radians(-68), 0, 0)).to_matrix(), verts=ret_om["verts"])
    bmesh.ops.translate(bm_oxy, vec=(0.0, 0.155, 0.505), verts=ret_om["verts"])
    # Ribbed oxygen hose segments curving down to chest regulator
    for hi in range(9):
        t = hi / 8.0
        hy = 0.18 - t * 0.05 + math.sin(t * math.pi) * 0.03
        hz = 0.47 - t * 0.22
        hx = math.sin(t * math.pi) * 0.045
        ret_hs = bmesh.ops.create_uvsphere(bm_oxy, u_segments=8, v_segments=6, radius=0.018)
        bmesh.ops.translate(bm_oxy, vec=(hx, hy, hz), verts=ret_hs["verts"])
    create_mesh_obj("PilotOxygenMaskHose", bm_oxy, mat=mats["dark"], parent=pilot)

    # 9. Articulated Ergonomic HOTAS Sidestick & Dark Matte Contoured Split Dual-Engine Throttle
    stick_piv = bpy.data.objects.new("Stick_Pivot", None)
    bpy.context.collection.objects.link(stick_piv)
    stick_piv.parent = cockpit
    stick_piv.location = Vector((0.385, 6.38, 0.66))
    bm_st = bmesh.new()
    ret_st = bmesh.ops.create_cone(bm_st, cap_ends=True, segments=12, radius1=0.024, radius2=0.020, depth=0.19)
    bmesh.ops.translate(bm_st, vec=(0.0, 0.0, 0.095), verts=ret_st["verts"])
    _add_cockpit_box(bm_st, (0.042, 0.054, 0.045), (0.0, 0.010, 0.205), (-18.0, 0.0, 0.0))
    _add_cockpit_box(bm_st, (0.030, 0.028, 0.026), (0.0, 0.018, 0.238), (-18.0, 0.0, 0.0))
    create_mesh_obj("StickGrip", bm_st, mat=mats["hotas_matte"], parent=stick_piv)

    thr_piv = bpy.data.objects.new("Throttle_Pivot", None)
    bpy.context.collection.objects.link(thr_piv)
    thr_piv.parent = cockpit
    thr_piv.location = Vector((-0.385, 6.38, 0.66))
    bm_th = bmesh.new()
    for tx in (-0.024, 0.024):
        # Contoured angled HOTAS throttle arm + sculpted ergonomic palm/finger grip + pinky ridge
        _add_cockpit_box(bm_th, (0.015, 0.026, 0.115), (tx, -0.015, 0.055), (16.0, 0.0, 0.0))
        _add_cockpit_box(bm_th, (0.038, 0.098, 0.044), (tx, 0.010, 0.125), (-8.0, 0.0, 0.0))
        _add_cockpit_box(bm_th, (0.042, 0.036, 0.032), (tx, 0.042, 0.145), (-18.0, 0.0, 0.0))
    assign_box_uv_region(bm_th, u_range=(0.06, 0.44), v_range=(0.56, 0.94), scale=3.0)
    create_mesh_obj("ThrottleLever", bm_th, mat=mats["hotas_matte"], parent=thr_piv)


def build_landing_gear_and_bays(fuse, mats):
    """Build extended landing gear (z=-1.78m tires cleanly below belly, ±1.76m main track) + doors + weapon bays + thick tailhook."""
    gear_defs = [
        ("Gear_Nose",  (0.0,   6.45, -0.52), 0.30, 0.13, True),
        ("Gear_Left",  (-1.76, -1.35, -0.44), 0.46, 0.22, False),
        ("Gear_Right", (1.76,  -1.35, -0.44), 0.46, 0.22, False),
    ]
    for gname, pos, wheel_r, wheel_w, twin in gear_defs:
        gpiv = bpy.data.objects.new(gname, None)
        bpy.context.collection.objects.link(gpiv)
        gpiv.parent = fuse
        gpiv.location = Vector(pos)

        strut_len = 1.78 - abs(pos[2]) - wheel_r
        upper_len = strut_len * 0.56
        lower_len = strut_len * 0.48

        # Upper painted outer oleo cylinder + diagonal drag brace
        bm_up = bmesh.new()
        ret_u = bmesh.ops.create_cone(bm_up, cap_ends=True, segments=14, radius1=0.072, radius2=0.064, depth=upper_len)
        bmesh.ops.translate(bm_up, vec=(0.0, 0.0, -upper_len * 0.5), verts=ret_u["verts"])
        # Angled drag brace strut
        ret_db = bmesh.ops.create_cone(bm_up, cap_ends=True, segments=8, radius1=0.026, radius2=0.024, depth=strut_len * 0.65)
        bmesh.ops.rotate(bm_up, cent=(0, 0, 0), matrix=Euler((math.radians(-32 if twin else 28), 0, 0)).to_matrix(), verts=ret_db["verts"])
        bmesh.ops.translate(bm_up, vec=(0.0, 0.16 if twin else -0.18, -upper_len * 0.55), verts=ret_db["verts"])
        create_mesh_obj(f"{gname}_OuterOleo", bm_up, mat=mats["bay_white"], parent=gpiv)

        # Chrome inner oleo piston + axle + torque scissor links
        bm_ch = bmesh.new()
        ret_p = bmesh.ops.create_cone(bm_ch, cap_ends=True, segments=14, radius1=0.048, radius2=0.048, depth=lower_len)
        bmesh.ops.translate(bm_ch, vec=(0.0, 0.0, -strut_len + lower_len * 0.5), verts=ret_p["verts"])
        # Torque scissor V-links (upper & lower arms)
        for sz_off, ang_s in [(-upper_len * 0.85, 38.0), (-strut_len * 0.78, -38.0)]:
            ret_sc = bmesh.ops.create_cube(bm_ch, size=1.0)
            bmesh.ops.scale(bm_ch, vec=(0.028, 0.18, 0.022), verts=ret_sc["verts"])
            bmesh.ops.rotate(bm_ch, cent=(0, 0, 0), matrix=Euler((math.radians(ang_s), 0, 0)).to_matrix(), verts=ret_sc["verts"])
            bmesh.ops.translate(bm_ch, vec=(0.0, -0.105, sz_off), verts=ret_sc["verts"])
        # Axle spindle
        ret_ax = bmesh.ops.create_cone(bm_ch, cap_ends=True, segments=12, radius1=0.040, radius2=0.040, depth=0.42 if twin else 0.30)
        bmesh.ops.rotate(bm_ch, cent=(0, 0, 0), matrix=Euler((0, math.radians(90), 0)).to_matrix(), verts=ret_ax["verts"])
        bmesh.ops.translate(bm_ch, vec=(0.0, 0.0, -strut_len), verts=ret_ax["verts"])
        create_mesh_obj(f"{gname}_ChromePiston", bm_ch, mat=mats["chrome"], parent=gpiv)

        # Nose Landing Spotlight Housing + Emissive Lens
        if twin:
            bm_sp = bmesh.new()
            ret_sh = bmesh.ops.create_cone(bm_sp, cap_ends=True, segments=12, radius1=0.055, radius2=0.050, depth=0.065)
            bmesh.ops.rotate(bm_sp, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret_sh["verts"])
            bmesh.ops.translate(bm_sp, vec=(0.0, 0.078, -upper_len * 0.72), verts=ret_sh["verts"])
            create_mesh_obj("NoseLandingLightHousing", bm_sp, mat=mats["gunmetal"], parent=gpiv)

            bm_sl = bmesh.new()
            ret_sl = bmesh.ops.create_cone(bm_sl, cap_ends=True, segments=12, radius1=0.044, radius2=0.044, depth=0.015)
            bmesh.ops.rotate(bm_sl, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=ret_sl["verts"])
            bmesh.ops.translate(bm_sl, vec=(0.0, 0.112, -upper_len * 0.72), verts=ret_sl["verts"])
            create_mesh_obj("NoseLandingSpotlight", bm_sl, mat=mats["led_w"], parent=gpiv)

        # Rubber Tires + Machined Metal Wheel Hubs
        offsets = [-0.155, 0.155] if twin else [0.0]
        for idx, ox in enumerate(offsets):
            bm_w = bmesh.new()
            ret_w = bmesh.ops.create_cone(bm_w, cap_ends=True, segments=24, radius1=wheel_r, radius2=wheel_r, depth=wheel_w)
            bmesh.ops.rotate(bm_w, cent=(0, 0, 0), matrix=Euler((0.0, math.radians(90), 0.0)).to_matrix(), verts=ret_w["verts"])
            bmesh.ops.translate(bm_w, vec=(ox, 0.0, -strut_len), verts=ret_w["verts"])
            create_mesh_obj(f"{gname}_Tire_{idx}", bm_w, mat=mats["tire"], parent=gpiv)

            bm_hb = bmesh.new()
            ret_hb = bmesh.ops.create_cone(bm_hb, cap_ends=True, segments=16, radius1=wheel_r * 0.54, radius2=wheel_r * 0.54, depth=wheel_w + 0.014)
            bmesh.ops.rotate(bm_hb, cent=(0, 0, 0), matrix=Euler((0.0, math.radians(90), 0.0)).to_matrix(), verts=ret_hb["verts"])
            bmesh.ops.translate(bm_hb, vec=(ox, 0.0, -strut_len), verts=ret_hb["verts"])
            create_mesh_obj(f"{gname}_Hub_{idx}", bm_hb, mat=mats["bay_white"], parent=gpiv)

    # Recessed Nose & Main Gear Bay Wells (dark/white interiors above doors)
    bm_wells = bmesh.new()
    _add_cockpit_box(bm_wells, (0.42, 1.08, 0.24), (0.0, 6.45, -0.45))
    for sx in (-1.0, 1.0):
        _add_cockpit_box(bm_wells, (0.58, 1.38, 0.24), (sx * 1.76, -1.35, -0.34))
    create_mesh_obj("GearWheelWells", bm_wells, mat=mats["bay_white"], parent=fuse, smooth=False)

    # Hinged Nose Gear Doors (GearDoor_Nose_L, GearDoor_Nose_R)
    for dname, hx, dx in [("GearDoor_Nose_L", -0.22, 0.108), ("GearDoor_Nose_R", 0.22, -0.108)]:
        dpiv = bpy.data.objects.new(dname, None)
        bpy.context.collection.objects.link(dpiv)
        dpiv.parent = fuse
        dpiv.location = Vector((hx, 6.45, -0.57))
        bm_d = bmesh.new()
        _add_cockpit_box(bm_d, (0.215, 1.06, 0.024), (dx, 0.0, 0.0))
        assign_planar_uv(bm_d)
        create_mesh_obj(f"{dname}_Mesh", bm_d, mat=mats["body"], parent=dpiv, smooth=False)

    # Hinged Main Gear Doors (GearDoor_Left, GearDoor_Right)
    for dname, hx, dx in [("GearDoor_Left", -2.05, 0.29), ("GearDoor_Right", 2.05, -0.29)]:
        dpiv = bpy.data.objects.new(dname, None)
        bpy.context.collection.objects.link(dpiv)
        dpiv.parent = fuse
        dpiv.location = Vector((hx, -1.35, -0.44))
        bm_d = bmesh.new()
        _add_cockpit_box(bm_d, (0.58, 1.38, 0.028), (dx, 0.0, 0.0))
        assign_planar_uv(bm_d)
        create_mesh_obj(f"{dname}_Mesh", bm_d, mat=mats["body"], parent=dpiv, smooth=False)

    # Ventral Internal Weapons Bay Cavity + Articulated WeaponBay_L / WeaponBay_R Doors
    bm_wb_cav = bmesh.new()
    _add_cockpit_box(bm_wb_cav, (0.94, 4.10, 0.28), (0.0, 0.0, -0.44))
    create_mesh_obj("WeaponBay_Cavity", bm_wb_cav, mat=mats["bay_white"], parent=fuse, smooth=False)

    for wname, hx, dx in [("WeaponBay_L", -0.50, 0.245), ("WeaponBay_R", 0.50, -0.245)]:
        wpiv = bpy.data.objects.new(wname, None)
        bpy.context.collection.objects.link(wpiv)
        wpiv.parent = fuse
        wpiv.location = Vector((hx, 0.0, -0.58))
        bm_wb = bmesh.new()
        _add_cockpit_box(bm_wb, (0.49, 4.12, 0.026), (dx, 0.0, 0.0))
        assign_planar_uv(bm_wb)
        create_mesh_obj(f"{wname}_Door", bm_wb, mat=mats["body"], parent=wpiv, smooth=False)

    # Aft Articulated Tailhook_Pivot tucked flush under CentralTailSting (2.5x heavier cross-section)
    th_piv = bpy.data.objects.new("Tailhook_Pivot", None)
    bpy.context.collection.objects.link(th_piv)
    th_piv.parent = fuse
    th_piv.location = Vector((0.0, -7.68, -0.34))
    bm_thk = bmesh.new()
    ret_arm = bmesh.ops.create_cone(bm_thk, cap_ends=True, segments=12, radius1=0.075, radius2=0.056, depth=1.62)
    bmesh.ops.rotate(bm_thk, cent=(0, 0, 0), matrix=Euler((math.radians(90), 0, 0)).to_matrix(), verts=ret_arm["verts"])
    bmesh.ops.translate(bm_thk, vec=(0.0, -0.80, 0.0), verts=ret_arm["verts"])
    # Reinforced hinge collar + twin side gusset ribs + heavy forged arrestor shoe + claw
    _add_cockpit_box(bm_thk, (0.18, 0.20, 0.12), (0.0, -0.06, 0.0))
    _add_cockpit_box(bm_thk, (0.26, 0.28, 0.11), (0.0, -1.60, -0.035))
    _add_cockpit_box(bm_thk, (0.22, 0.14, 0.09), (0.0, -1.68, -0.095), (28.0, 0.0, 0.0))
    bmesh.ops.recalc_face_normals(bm_thk, faces=bm_thk.faces)
    _split_sharp_edges(bm_thk, angle_deg=42.0)
    create_mesh_obj("Tailhook_Bar", bm_thk, mat=mats["gunmetal"], parent=th_piv, smooth=True)


def _set_gear_doors_qa_open(open_doors: bool):
    """Open gear doors downward during ground hero render matching Godot's hinge axes."""
    ang = math.radians(84.0) if open_doors else 0.0
    for dname, sgn in [
        ("GearDoor_Nose_L", 1.0), ("GearDoor_Nose_R", -1.0),
        ("GearDoor_Left", 1.0), ("GearDoor_Right", -1.0),
    ]:
        obj = bpy.data.objects.get(dname)
        if obj:
            obj.rotation_euler = Euler((0.0, sgn * ang, 0.0), "XYZ")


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

    # Subtle cockpit dome fill light so interior carbon/anodized detail reads clearly in cockpit QA shot
    ckpt_l_d = bpy.data.lights.new("CockpitFill", type="POINT")
    ckpt_l_d.energy = 2.8
    ckpt_l_d.shadow_soft_size = 0.25
    ckpt_l_o = bpy.data.objects.new("CockpitFill", ckpt_l_d)
    bpy.context.collection.objects.link(ckpt_l_o)
    ckpt_l_o.location = Vector((0.0, 5.95, 1.44))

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
        ("blender_kaan_hero.png",         Vector((13.0, 14.5, 4.4)),    Vector((0.0, 0.6, 0.3)),   44.0, "HORIZONTAL"),
        ("blender_kaan_rear_nozzles.png", Vector((-3.8, -13.0, 1.1)),   Vector((0.0, -8.5, 0.05)), 52.0, "HORIZONTAL"),
        ("blender_kaan_side.png",         Vector((24.0, 0.2, 1.2)),     Vector((0.0, 0.2, 0.5)),   55.0, "HORIZONTAL"),
        ("blender_kaan_top.png",          Vector((0.0, -0.2, 23.0)),    Vector((0.0, 0.0, 0.0)),   46.0, "HORIZONTAL"),
        ("blender_kaan_rear_chase.png",   Vector((0.0, -18.5, 2.7)),    Vector((0.0, -2.0, 0.3)),  42.0, "HORIZONTAL"),
        # Match Godot AircraftCamera cockpit view (vfov=68 deg, look pitch ~ -6 deg from (0.0, 5.79, 1.30))
        ("blender_kaan_cockpit.png",      Vector((0.0, 5.79, 1.30)),    Vector((0.0, 8.6, 1.00)),  17.8, "VERTICAL"),
    ]

    _set_gear_doors_qa_open(True)
    for fname, cpos, target, lens_mm, fit_mode in shots:
        pilot_o = bpy.data.objects.get("Pilot_Body")
        is_ckpt = ("cockpit" in fname)
        if pilot_o:
            pilot_o.hide_render = is_ckpt
        ckpt_l_o.hide_render = not is_ckpt
        if fit_mode == "VERTICAL":
            cam_d.sensor_fit = "VERTICAL"
            cam_d.sensor_height = 24.0
            cam_d.angle = math.radians(68.0)
        else:
            cam_d.sensor_fit = "HORIZONTAL"
            cam_d.sensor_width = 36.0
            cam_d.lens = lens_mm
        cam_o.location = cpos
        direction = (target - cpos).normalized()
        cam_o.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(QA_DIR / fname)
        bpy.ops.render.render(write_still=True)

    _set_gear_doors_qa_open(False)
    pilot_o = bpy.data.objects.get("Pilot_Body")
    if pilot_o:
        pilot_o.hide_render = False
    bpy.data.objects.remove(cam_o, do_unlink=True)
    bpy.data.objects.remove(sun_o, do_unlink=True)
    bpy.data.objects.remove(fill_o, do_unlink=True)
    bpy.data.objects.remove(ckpt_l_o, do_unlink=True)


def main():
    clear_scene()
    mats = make_kaan_materials()

    root = bpy.data.objects.new("KAAN_Root", None)
    bpy.context.collection.objects.link(root)

    fuse = build_fuselage_and_nacelles(root, mats)
    build_wings_and_tails(fuse, mats)
    build_canopy_and_cockpit(fuse, mats)
    build_landing_gear_and_bays(fuse, mats)

    required_nodes = [
        "Cockpit_Camera_Anchor", "HUD_Glass_Quad", "MFD_Left", "MFD_Center", "MFD_Right",
        "Canopy_Pivot", "Gear_Nose", "Gear_Left", "Gear_Right",
        "GearDoor_Nose_L", "GearDoor_Nose_R", "GearDoor_Left", "GearDoor_Right",
        "WeaponBay_L", "WeaponBay_R", "Tailhook_Pivot",
        "Afterburner_Anchor_L", "Afterburner_Anchor_R", "NozzleGlow_L", "NozzleGlow_R",
        "Aileron_L", "Aileron_R", "Flap_L", "Flap_R", "Stabilator_L", "Stabilator_R",
        "Rudder_L", "Rudder_R", "SpeedBrake", "Stick_Pivot", "Throttle_Pivot", "Pilot_Body",
    ]
    missing = [n for n in required_nodes if bpy.data.objects.get(n) is None]
    if missing:
        raise RuntimeError(f"Missing required articulated KAAN nodes: {missing}")

    total_verts = 0
    total_tris = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            total_verts += len(obj.data.vertices)
            total_tris += sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)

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
    print(f"KAAN mesh totals -> Vertices: {total_verts}, Triangles: {total_tris} (all {len(required_nodes)} nodes verified)")
    print(f"Exported upgraded KAAN GLB to {OUT_GLB}")


if __name__ == "__main__":
    main()
