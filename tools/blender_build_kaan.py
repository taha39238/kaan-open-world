"""Build articulated TUSAŞ KAAN (TF-X) hero model in Blender 4.5 and export to glTF/GLB.

Orientation convention:
  - Nose points +Y in Blender -> exports as -Z forward in Godot (export_yup=True).
  - Wings span along X (+X right, -X left).
  - Up is +Z in Blender -> exports as +Y up in Godot.

Articulated child node names preserved in GLB:
  - Canopy_Pivot (front-hinged at y=+7.35, z=+1.05)
  - Aileron_L, Aileron_R, Flap_L, Flap_R
  - Stabilator_L, Stabilator_R, Rudder_L, Rudder_R, SpeedBrake
  - Gear_Nose, Gear_Left, Gear_Right
  - Nozzle_L, Nozzle_R, Afterburner_Anchor_L, Afterburner_Anchor_R
  - Cockpit_Camera_Anchor, HUD_Glass_Quad, MFD_Left, MFD_Center, MFD_Right, Stick_Pivot, Throttle_Pivot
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

    # 1. Fuselage Stealth RAM Coating (PBR textures)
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

    # 2. Tail Fin with Turkish Flag + 02 KAAN
    m_tail = bpy.data.materials.new("KAAN_Tail_Decal")
    m_tail.use_nodes = True
    nt = m_tail.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex_t = nt.nodes.new("ShaderNodeTexImage")
    tex_t.image = load_image(TEX_DIR / "kaan_tail.png", "sRGB")
    tex_t.extension = "EXTEND"
    nt.links.new(tex_t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = 0.18
    bsdf.inputs["Roughness"].default_value = 0.48
    mats["tail"] = m_tail

    # 3. Radome Darker Stealth Composite
    m_rad = bpy.data.materials.new("KAAN_Radome")
    m_rad.use_nodes = True
    b = m_rad.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.16, 0.18, 0.20, 1.0)
    b.inputs["Roughness"].default_value = 0.32
    b.inputs["Metallic"].default_value = 0.08
    mats["radome"] = m_rad

    # 4. Dark Intake / Cockpit Matte
    m_dark = bpy.data.materials.new("KAAN_Dark_Matte")
    m_dark.use_nodes = True
    b = m_dark.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.045, 0.048, 0.052, 1.0)
    b.inputs["Roughness"].default_value = 0.78
    b.inputs["Metallic"].default_value = 0.15
    mats["dark"] = m_dark

    # 5. Titanium Exhaust Petals
    m_ti = bpy.data.materials.new("KAAN_Titanium_Nozzle")
    m_ti.use_nodes = True
    b = m_ti.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.28, 0.26, 0.24, 1.0)
    b.inputs["Metallic"].default_value = 0.92
    b.inputs["Roughness"].default_value = 0.28
    mats["titanium"] = m_ti

    # 6. Tinted Gold-Amber Stealth Canopy Glass
    m_glass = bpy.data.materials.new("KAAN_Canopy_Glass")
    m_glass.use_nodes = True
    m_glass.blend_method = "BLEND" if hasattr(m_glass, "blend_method") else "HASHED"
    b = m_glass.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.58, 0.46, 0.22, 1.0)
    b.inputs["Metallic"].default_value = 0.14
    b.inputs["Roughness"].default_value = 0.05
    b.inputs["Alpha"].default_value = 0.14
    mats["glass"] = m_glass

    # 7. HUD & MFD Screen Materials (replaced dynamically in Godot via SubViewport textures)
    m_hud = bpy.data.materials.new("KAAN_HUD_Glass")
    m_hud.use_nodes = True
    m_hud.blend_method = "BLEND" if hasattr(m_hud, "blend_method") else "HASHED"
    b = m_hud.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.08, 0.85, 0.35, 1.0)
    b.inputs["Alpha"].default_value = 0.06
    b.inputs["Roughness"].default_value = 0.05
    mats["hud"] = m_hud

    m_mfd = bpy.data.materials.new("KAAN_MFD_Screen")
    m_mfd.use_nodes = True
    b = m_mfd.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.04, 0.24, 0.20, 1.0)
    b.inputs["Roughness"].default_value = 0.15
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = (0.12, 0.82, 0.58, 1.0)
        b.inputs["Emission Strength"].default_value = 2.2
    mats["mfd"] = m_mfd

    # 8. Landing Gear Oleo Chrome & Rubber Tire
    m_chrome = bpy.data.materials.new("KAAN_Gear_Strut")
    m_chrome.use_nodes = True
    b = m_chrome.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.68, 0.70, 0.72, 1.0)
    b.inputs["Metallic"].default_value = 0.94
    b.inputs["Roughness"].default_value = 0.22
    mats["chrome"] = m_chrome

    m_tire = bpy.data.materials.new("KAAN_Tire_Rubber")
    m_tire.use_nodes = True
    b = m_tire.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.06, 0.06, 0.065, 1.0)
    b.inputs["Roughness"].default_value = 0.85
    mats["tire"] = m_tire

    return mats


def create_mesh_obj(name: str, bm: bmesh.types.BMesh, mat=None, parent=None, location=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    # Smooth shading on polygons for sleek stealth aircraft surfaces
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(location)
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj


def assign_planar_uv(bm: bmesh.types.BMesh, x_range=(-7.2, 7.2), y_range=(-10.6, 10.6)):
    uv_layer = bm.loops.layers.uv.verify()
    dx = max(0.001, x_range[1] - x_range[0])
    dy = max(0.001, y_range[1] - y_range[0])
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            u = (co.x - x_range[0]) / dx
            v = (co.y - y_range[0]) / dy
            loop[uv_layer].uv = (u, v)


def build_fuselage_with_cockpit_bay(root_empty, mats):
    """Build chined 5th-gen twin-engine fuselage with recessed cockpit bay & DSI intakes."""
    bm = bmesh.new()

    # Cross-section stations along Y: (y, half_w, z_top, z_chine, z_bot, cockpit_open_half_w, cockpit_floor_z)
    # Nose tip at y=+10.5, tail end at y=-9.85
    stations = [
        (10.50, 0.04, 0.02, 0.00, -0.02, 0.0, 0.0),
        (10.05, 0.24, 0.16, 0.03, -0.14, 0.0, 0.0),
        (9.30,  0.50, 0.34, 0.06, -0.32, 0.0, 0.0),
        (8.30,  0.76, 0.56, 0.10, -0.48, 0.0, 0.0),
        (7.55,  0.90, 0.88, 0.14, -0.56, 0.0, 0.0),
        # Cockpit tub opens between y=7.35 and y=4.75!
        (7.25,  0.95, 0.94, 0.16, -0.60, 0.44, 0.28),
        (6.40,  1.04, 0.96, 0.18, -0.64, 0.50, 0.26),
        (5.55,  1.16, 0.96, 0.18, -0.66, 0.48, 0.28),
        (4.85,  1.28, 0.96, 0.18, -0.66, 0.40, 0.32),
        # Behind cockpit: closed dorsal spine & blended wing-body LEX
        (4.55,  1.42, 0.98, 0.18, -0.68, 0.0, 0.0),
        (3.40,  1.88, 0.92, 0.16, -0.70, 0.0, 0.0),
        (1.80,  2.18, 0.88, 0.14, -0.72, 0.0, 0.0),
        (0.00,  2.10, 0.84, 0.12, -0.70, 0.0, 0.0),
        (-2.20, 1.98, 0.80, 0.10, -0.68, 0.0, 0.0),
        (-4.50, 1.84, 0.72, 0.08, -0.62, 0.0, 0.0),
        (-6.80, 1.66, 0.60, 0.05, -0.54, 0.0, 0.0),
        (-8.60, 1.48, 0.46, 0.02, -0.44, 0.0, 0.0),
        (-9.60, 1.32, 0.34, 0.00, -0.34, 0.0, 0.0),
    ]

    # 12-vertex ring per station (always consistent topology for clean lofting!)
    # If cockpit_open_half_w > 0, upper-middle vertices recess smoothly into cockpit tub!
    rings = []
    for y, hw, zt, zc, zb, c_w, c_fz in stations:
        # 12 points clockwise from top-center looking from front
        if c_w > 0.01:
            # Recessed U-shaped cockpit well in top center
            pts = [
                (0.0,       y, c_fz),           # 0 top-center (cockpit floor center)
                (c_w * 0.8, y, c_fz + 0.04),    # 1 right cockpit floor
                (c_w,       y, zt),             # 2 right cockpit sill
                (hw * 0.72, y, (zt + zc) * 0.56),
                (hw,        y, zc),             # 4 right sharp chine
                (hw * 0.68, y, (zc + zb) * 0.52),
                (hw * 0.35, y, zb),             # 6 right bottom
                (0.0,       y, zb - 0.03),      # 7 bottom center
                (-hw * 0.35, y, zb),
                (-hw * 0.68, y, (zc + zb) * 0.52),
                (-hw,       y, zc),             # 10 left sharp chine
                (-hw * 0.72, y, (zt + zc) * 0.56),
                (-c_w,      y, zt),             # 12 left cockpit sill
                (-c_w * 0.8, y, c_fz + 0.04),   # 13 left cockpit floor
            ]
        else:
            pts = [
                (0.0,       y, zt),
                (hw * 0.28, y, zt * 0.96),
                (hw * 0.55, y, zt * 0.86),
                (hw * 0.78, y, (zt + zc) * 0.56),
                (hw,        y, zc),
                (hw * 0.68, y, (zc + zb) * 0.52),
                (hw * 0.35, y, zb),
                (0.0,       y, zb - 0.03),
                (-hw * 0.35, y, zb),
                (-hw * 0.68, y, (zc + zb) * 0.52),
                (-hw,       y, zc),
                (-hw * 0.78, y, (zt + zc) * 0.56),
                (-hw * 0.55, y, zt * 0.86),
                (-hw * 0.28, y, zt * 0.96),
            ]
        ring = [bm.verts.new(p) for p in pts]
        rings.append(ring)

    n_pts = len(rings[0])
    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for j in range(n_pts):
            jn = (j + 1) % n_pts
            try:
                bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            except ValueError:
                pass

    # Cap nose & rear bulkhead
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    assign_planar_uv(bm)

    fuse = create_mesh_obj("Fuselage", bm, mat=mats["body"], parent=root_empty)
    # Assign darker stealth radome material directly to nose faces (y >= 9.2) for zero seam step
    fuse.data.materials.append(mats["radome"])
    for poly in fuse.data.polygons:
        cy = sum(fuse.data.vertices[vi].co.y for vi in poly.vertices) / len(poly.vertices)
        if cy >= 9.15:
            poly.material_index = 1

    # Twin Caret Stealth Air Intakes (left & right)
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        bm_in = bmesh.new()
        # Outer intake nacelle fairing running y=+4.1 to y=-8.8
        in_pts = [
            [(sx * 0.92, 4.10, 0.16), (sx * 1.48, 3.85, 0.10), (sx * 1.42, 3.80, -0.58), (sx * 0.90, 4.05, -0.58)],
            [(sx * 0.85, 2.50, 0.22), (sx * 1.56, 2.50, 0.14), (sx * 1.50, 2.50, -0.64), (sx * 0.85, 2.50, -0.64)],
            [(sx * 0.80, -2.00, 0.35), (sx * 1.52, -2.00, 0.20), (sx * 1.45, -2.00, -0.62), (sx * 0.80, -2.00, -0.62)],
            [(sx * 0.72, -7.20, 0.42), (sx * 1.42, -7.20, 0.25), (sx * 1.36, -7.20, -0.52), (sx * 0.72, -7.20, -0.52)],
            [(sx * 0.65, -9.45, 0.35), (sx * 1.24, -9.45, 0.22), (sx * 1.18, -9.45, -0.36), (sx * 0.65, -9.45, -0.36)],
        ]
        i_rings = [[bm_in.verts.new(p) for p in sec] for sec in in_pts]
        for k in range(len(i_rings) - 1):
            for j in range(4):
                jn = (j + 1) % 4
                bm_in.faces.new((i_rings[k][j], i_rings[k][jn], i_rings[k + 1][jn], i_rings[k + 1][j]))
        bm_in.faces.new(i_rings[0])
        bm_in.faces.new(list(reversed(i_rings[-1])))
        bmesh.ops.recalc_face_normals(bm_in, faces=bm_in.faces)
        assign_planar_uv(bm_in)
        create_mesh_obj(f"IntakeFairing_{side}", bm_in, mat=mats["body"], parent=fuse)

        # Dark intake lip interior cavity
        bm_cav = bmesh.new()
        bmesh.ops.create_cube(bm_cav, size=1.0)
        bmesh.ops.scale(bm_cav, vec=(0.48, 0.45, 0.56), verts=bm_cav.verts)
        bmesh.ops.translate(bm_cav, vec=(sx * 1.16, 3.85, -0.22), verts=bm_cav.verts)
        create_mesh_obj(f"IntakeCavity_{side}", bm_cav, mat=mats["dark"], parent=fuse)

    # Twin Engine Nacelle Barrels & Exhaust Nozzles (Nozzle_L, Nozzle_R + Afterburner_Anchor_L/R)
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        nz_pivot = bpy.data.objects.new(f"Nozzle_{side}", None)
        bpy.context.collection.objects.link(nz_pivot)
        nz_pivot.parent = fuse
        nz_pivot.location = Vector((sx * 0.72, -9.55, 0.02))

        bm_nz = bmesh.new()
        bmesh.ops.create_cone(bm_nz, cap_ends=False, segments=14, radius1=0.58, radius2=0.43, depth=0.88)
        bmesh.ops.rotate(bm_nz, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix())
        bmesh.ops.translate(bm_nz, vec=(0.0, -0.30, 0.0), verts=bm_nz.verts)
        bmesh.ops.recalc_face_normals(bm_nz, faces=bm_nz.faces)
        create_mesh_obj(f"NozzlePetals_{side}", bm_nz, mat=mats["dark"], parent=nz_pivot)

        # Dark turbine flameholder disk inside nozzle
        bm_tb = bmesh.new()
        bmesh.ops.create_cone(bm_tb, cap_ends=True, segments=16, radius1=0.44, radius2=0.22, depth=0.35)
        bmesh.ops.rotate(bm_tb, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix())
        bmesh.ops.translate(bm_tb, vec=(0.0, -0.15, 0.0), verts=bm_tb.verts)
        create_mesh_obj(f"TurbineCore_{side}", bm_tb, mat=mats["dark"], parent=nz_pivot)

        ab_anchor = bpy.data.objects.new(f"Afterburner_Anchor_{side}", None)
        bpy.context.collection.objects.link(ab_anchor)
        ab_anchor.parent = nz_pivot
        ab_anchor.location = Vector((0.0, -0.78, 0.0))

    # Chin EO-DAS sensor prism + Nose IRST turret
    bm_eo = bmesh.new()
    bmesh.ops.create_cone(bm_eo, cap_ends=True, segments=6, radius1=0.14, radius2=0.05, depth=0.28)
    bmesh.ops.scale(bm_eo, vec=(1.0, 1.8, 0.7), verts=bm_eo.verts)
    bmesh.ops.translate(bm_eo, vec=(0.0, 7.95, -0.58), verts=bm_eo.verts)
    create_mesh_obj("EODAS_Sensor", bm_eo, mat=mats["glass"], parent=fuse)

    bm_ir = bmesh.new()
    bmesh.ops.create_uvsphere(bm_ir, u_segments=10, v_segments=6, radius=0.055)
    bmesh.ops.translate(bm_ir, vec=(0.0, 7.82, 0.70), verts=bm_ir.verts)
    create_mesh_obj("IRST_Sensor", bm_ir, mat=mats["dark"], parent=fuse)

    # Dorsal SpeedBrake behind cockpit
    sb_pivot = bpy.data.objects.new("SpeedBrake", None)
    bpy.context.collection.objects.link(sb_pivot)
    sb_pivot.parent = fuse
    sb_pivot.location = Vector((0.0, 2.2, 0.91))
    bm_sb = bmesh.new()
    bmesh.ops.create_cube(bm_sb, size=1.0)
    bmesh.ops.scale(bm_sb, vec=(0.82, 1.55, 0.05), verts=bm_sb.verts)
    bmesh.ops.translate(bm_sb, vec=(0.0, -0.78, 0.02), verts=bm_sb.verts)
    assign_planar_uv(bm_sb)
    create_mesh_obj("SpeedBrakePanel", bm_sb, mat=mats["body"], parent=sb_pivot)

    return fuse


def build_wing_panel(name: str, pts_2d: list, thickness: float, z_offset: float, parent, mat, is_tail=False):
    """Extrude an aerodynamic diamond airfoil wing/surface from 4 (x, y) corner points."""
    bm = bmesh.new()
    # pts_2d order: [root_le, tip_le, tip_te, root_te]
    half_t = thickness * 0.5
    top_v = []
    bot_v = []
    # Root thicker than tip
    for idx, (px, py) in enumerate(pts_2d):
        t = half_t * (1.0 if idx in (0, 3) else 0.42)
        top_v.append(bm.verts.new((px, py, z_offset + t)))
        bot_v.append(bm.verts.new((px, py, z_offset - t * 0.85)))

    bm.faces.new(top_v)
    bm.faces.new(list(reversed(bot_v)))
    for j in range(4):
        jn = (j + 1) % 4
        bm.faces.new((top_v[j], bot_v[j], bot_v[jn], top_v[jn]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    assign_planar_uv(bm)
    return create_mesh_obj(name, bm, mat=mat, parent=parent)


def build_wings_and_tails(fuse, mats):
    # Main Diamond Wings (fixed root + inner chord, separate Flap & Aileron along trailing edge)
    for side, sx in [("L", -1.0), ("R", 1.0)]:
        # Fixed main wing box (leading edge swept 38 deg, trailing edge swept -12 deg)
        wing_pts = [
            (sx * 1.35, 3.20),
            (sx * 6.95, -2.10),
            (sx * 6.95, -3.55),
            (sx * 1.40, -4.35),
        ]
        build_wing_panel(f"Wing_{side}", wing_pts, 0.28, 0.14, fuse, mats["body"])

        # Flap_L / Flap_R (inner trailing edge pivoted at y=-4.15)
        flap_piv = bpy.data.objects.new(f"Flap_{side}", None)
        bpy.context.collection.objects.link(flap_piv)
        flap_piv.parent = fuse
        flap_piv.location = Vector((sx * 2.65, -4.18, 0.12))
        flap_pts = [
            (sx * -1.15, 0.12),
            (sx * 1.25, 0.28),
            (sx * 1.25, -0.45),
            (sx * -1.15, -0.58),
        ]
        build_wing_panel(f"FlapMesh_{side}", flap_pts, 0.12, 0.0, flap_piv, mats["body"])

        # Aileron_L / Aileron_R (outer trailing edge)
        ail_piv = bpy.data.objects.new(f"Aileron_{side}", None)
        bpy.context.collection.objects.link(ail_piv)
        ail_piv.parent = fuse
        ail_piv.location = Vector((sx * 5.35, -3.65, 0.12))
        ail_pts = [
            (sx * -1.35, 0.15),
            (sx * 1.50, 0.35),
            (sx * 1.50, -0.22),
            (sx * -1.35, -0.42),
        ]
        build_wing_panel(f"AileronMesh_{side}", ail_pts, 0.09, 0.0, ail_piv, mats["body"])

        # All-Moving Horizontal Stabilators (Stabilator_L / R)
        stab_piv = bpy.data.objects.new(f"Stabilator_{side}", None)
        bpy.context.collection.objects.link(stab_piv)
        stab_piv.parent = fuse
        stab_piv.location = Vector((sx * 1.38, -7.85, 0.14))
        stab_pts = [
            (0.0, 1.35),
            (sx * 3.15, -0.55),
            (sx * 3.15, -1.65),
            (0.0, -1.45),
        ]
        build_wing_panel(f"StabilatorMesh_{side}", stab_pts, 0.14, 0.0, stab_piv, mats["body"])

        # Canted Twin Vertical Tails (24 deg outward cant!)
        fin_root = bpy.data.objects.new(f"VerticalTailRoot_{side}", None)
        bpy.context.collection.objects.link(fin_root)
        fin_root.parent = fuse
        fin_root.location = Vector((sx * 1.18, -7.45, 0.42))
        fin_root.rotation_euler = Euler((0.0, math.radians(sx * 24.0), 0.0), "XYZ")

        # Vertical fin extruded in local XZ (Y = chord from +2.05 to -1.75, Z = height 0 to +3.10)
        bm_fin = bmesh.new()
        fin_verts_r = [
            (0.11, 2.05, 0.0), (0.06, -0.25, 3.10), (0.04, -1.85, 3.10), (0.09, -1.10, 0.0)
        ]
        fin_verts_l = [
            (-0.11, 2.05, 0.0), (-0.06, -0.25, 3.10), (-0.04, -1.85, 3.10), (-0.09, -1.10, 0.0)
        ]
        vr = [bm_fin.verts.new(p) for p in fin_verts_r]
        vl = [bm_fin.verts.new(p) for p in fin_verts_l]
        bm_fin.faces.new(vr)
        bm_fin.faces.new(list(reversed(vl)))
        for j in range(4):
            jn = (j + 1) % 4
            bm_fin.faces.new((vr[j], vl[j], vl[jn], vr[jn]))
        bmesh.ops.recalc_face_normals(bm_fin, faces=bm_fin.faces)
        # Map outward faces so Turkish Flag & KAAN 02 read forward-facing on BOTH L and R tails
        uv_layer = bm_fin.loops.layers.uv.verify()
        for f in bm_fin.faces:
            flip_u = (f.normal.x > 0.0)
            for l in f.loops:
                co = l.vert.co
                u = (co.y + 1.85) / 3.90 if flip_u else (2.05 - co.y) / 3.90
                v = clamp_v = max(0.02, min(0.98, co.z / 3.10))
                l[uv_layer].uv = (max(0.02, min(0.98, u)), clamp_v)
        create_mesh_obj(f"VerticalTail_{side}", bm_fin, mat=mats["tail"], parent=fin_root)

        # Articulated Rudder_L / R
        rud_piv = bpy.data.objects.new(f"Rudder_{side}", None)
        bpy.context.collection.objects.link(rud_piv)
        rud_piv.parent = fin_root
        rud_piv.location = Vector((0.0, -1.15, 0.10))
        bm_rud = bmesh.new()
        rr = [(0.07, 0.0, 0.0), (0.04, -0.65, 2.85), (0.02, -1.25, 2.85), (0.05, -0.75, 0.0)]
        rl = [(-0.07, 0.0, 0.0), (-0.04, -0.65, 2.85), (-0.02, -1.25, 2.85), (-0.05, -0.75, 0.0)]
        vrr = [bm_rud.verts.new(p) for p in rr]
        vrl = [bm_rud.verts.new(p) for p in rl]
        bm_rud.faces.new(vrr)
        bm_rud.faces.new(list(reversed(vrl)))
        for j in range(4):
            jn = (j + 1) % 4
            bm_rud.faces.new((vrr[j], vrl[j], vrl[jn], vrr[jn]))
        bmesh.ops.recalc_face_normals(bm_rud, faces=bm_rud.faces)
        assign_planar_uv(bm_rud, (-0.1, 0.1), (-1.5, 0.2))
        create_mesh_obj(f"RudderMesh_{side}", bm_rud, mat=mats["body"], parent=rud_piv)


def build_canopy_and_cockpit(fuse, mats):
    # Front-hinged Canopy_Pivot at y=+7.40, z=+0.95!
    # Rotating positive X around this front pivot swings rear canopy UP!
    canopy_piv = bpy.data.objects.new("Canopy_Pivot", None)
    bpy.context.collection.objects.link(canopy_piv)
    canopy_piv.parent = fuse
    canopy_piv.location = Vector((0.0, 7.40, 0.94))

    bm_can = bmesh.new()
    # Canopy bubble arches from local y=0 (hinge) to y=-2.75 (rear)
    c_secs = [
        (0.00, 0.44, 0.02, 0.18),
        (-0.55, 0.49, 0.02, 0.56),
        (-1.25, 0.50, 0.02, 0.66),
        (-2.05, 0.46, 0.02, 0.54),
        (-2.72, 0.38, 0.02, 0.18),
    ]
    c_rings = []
    for ly, hw, zb, zt in c_secs:
        pts = [
            (-hw, ly, zb),
            (-hw * 0.72, ly, zb + (zt - zb) * 0.72),
            (0.0, ly, zt),
            (hw * 0.72, ly, zb + (zt - zb) * 0.72),
            (hw, ly, zb),
        ]
        c_rings.append([bm_can.verts.new(p) for p in pts])
    for i in range(len(c_rings) - 1):
        for j in range(4):
            bm_can.faces.new((c_rings[i][j], c_rings[i][j + 1], c_rings[i + 1][j + 1], c_rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm_can, faces=bm_can.faces)
    create_mesh_obj("CanopyGlass", bm_can, mat=mats["glass"], parent=canopy_piv)

    # Canopy front/rear metallic arch frame
    bm_fr = bmesh.new()
    for ly, zt in [(-0.04, 0.19), (-2.68, 0.20)]:
        bmesh.ops.create_cube(bm_fr, size=1.0)
    # Build crisp canopy rim strips
    bm_fr.clear()
    for sx in (-0.45, 0.45):
        bmesh.ops.create_cube(bm_fr, size=1.0, matrix=Euler((0, 0, 0)).to_matrix().to_4x4())
        for v in bm_fr.verts[-8:]:
            v.co.x = v.co.x * 0.05 + sx
            v.co.y = v.co.y * 2.65 - 1.35
            v.co.z = v.co.z * 0.06 + 0.02
    create_mesh_obj("CanopyFrame", bm_fr, mat=mats["dark"], parent=canopy_piv)

    # 3D Cockpit Interior under Cockpit_Root
    cockpit = bpy.data.objects.new("Cockpit_Root", None)
    bpy.context.collection.objects.link(cockpit)
    cockpit.parent = fuse
    cockpit.location = Vector((0.0, 0.0, 0.0))

    # Pilot eye camera anchor (HUD + visor + 3 MFDs all cleanly framed)
    cam_anc = bpy.data.objects.new("Cockpit_Camera_Anchor", None)
    bpy.context.collection.objects.link(cam_anc)
    cam_anc.parent = cockpit
    cam_anc.location = Vector((0.0, 5.72, 1.24))

    # Ejection Seat + Headrest
    bm_seat = bmesh.new()
    bmesh.ops.create_cube(bm_seat, size=1.0)
    bmesh.ops.scale(bm_seat, vec=(0.48, 0.48, 0.72), verts=bm_seat.verts)
    bmesh.ops.translate(bm_seat, vec=(0.0, 5.45, 0.68), verts=bm_seat.verts)
    bmesh.ops.create_cube(bm_seat, size=1.0)
    for v in bm_seat.verts[-8:]:
        v.co = Vector((v.co.x * 0.28, v.co.y * 0.20 + 5.38, v.co.z * 0.34 + 1.16))
    create_mesh_obj("EjectionSeat", bm_seat, mat=mats["dark"], parent=cockpit)

    # Slim visor hood above MFDs + dark instrument backing panel behind MFDs
    bm_visor = bmesh.new()
    bmesh.ops.create_cube(bm_visor, size=1.0)
    bmesh.ops.scale(bm_visor, vec=(0.82, 0.26, 0.04), verts=bm_visor.verts)
    bmesh.ops.translate(bm_visor, vec=(0.0, 6.56, 1.04), verts=bm_visor.verts)
    create_mesh_obj("GlareShield", bm_visor, mat=mats["dark"], parent=cockpit)

    bm_panel = bmesh.new()
    bmesh.ops.create_cube(bm_panel, size=1.0)
    bmesh.ops.scale(bm_panel, vec=(0.78, 0.08, 0.24), verts=bm_panel.verts)
    bmesh.ops.translate(bm_panel, vec=(0.0, 6.52, 0.90), verts=bm_panel.verts)
    create_mesh_obj("InstrumentPanel", bm_panel, mat=mats["dark"], parent=cockpit)

    # 3 Panoramic MFD Screens tilted -14 deg toward pilot eye
    mfd_defs = [
        ("MFD_Left",   (-0.24, 6.44, 0.93), 0.21, 0.15, 14.0),
        ("MFD_Center", (0.00,  6.46, 0.93), 0.24, 0.15, 0.0),
        ("MFD_Right",  (0.24,  6.44, 0.93), 0.21, 0.15, -14.0),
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
        uvs = [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]
        for loop, uv in zip(f.loops, uvs):
            loop[uv_l].uv = uv
        obj_q = create_mesh_obj(mname, bm_q, mat=mats["mfd"], parent=cockpit, location=pos)
        obj_q.rotation_euler = Euler((math.radians(-14.0), 0.0, math.radians(yaw_d)), "XYZ")

    # HUD Combiner Glass Quad + Metallic Frame cleanly above visor
    bm_hud = bmesh.new()
    hw_h, hh_h = 0.16, 0.12
    hv0 = bm_hud.verts.new((-hw_h, 0.0, -hh_h))
    hv1 = bm_hud.verts.new((hw_h,  0.0, -hh_h))
    hv2 = bm_hud.verts.new((hw_h,  0.0, hh_h))
    hv3 = bm_hud.verts.new((-hw_h, 0.0, hh_h))
    hf = bm_hud.faces.new((hv0, hv1, hv2, hv3))
    uv_h = bm_hud.loops.layers.uv.verify()
    for loop, uv in zip(hf.loops, [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]):
        loop[uv_h].uv = uv
    hud_obj = create_mesh_obj("HUD_Glass_Quad", bm_hud, mat=mats["hud"], parent=cockpit, location=(0.0, 6.50, 1.20))
    hud_obj.rotation_euler = Euler((math.radians(30.0), 0.0, 0.0), "XYZ")

    # Slim metallic frame posts for HUD combiner
    bm_hf = bmesh.new()
    for sx in (-hw_h, hw_h):
        bmesh.ops.create_cube(bm_hf, size=1.0)
        for v in bm_hf.verts[-8:]:
            v.co = Vector((v.co.x * 0.012 + sx, v.co.y * 0.012, v.co.z * (hh_h * 2.0)))
    hud_frame = create_mesh_obj("HUD_Frame", bm_hf, mat=mats["dark"], parent=hud_obj)

    # Articulated Stick_Pivot & Throttle_Pivot
    stick_piv = bpy.data.objects.new("Stick_Pivot", None)
    bpy.context.collection.objects.link(stick_piv)
    stick_piv.parent = cockpit
    stick_piv.location = Vector((0.36, 6.02, 0.42))  # Sidestick on right console (F-35/KAAN style)
    bm_st = bmesh.new()
    bmesh.ops.create_cone(bm_st, cap_ends=True, segments=10, radius1=0.025, radius2=0.020, depth=0.22)
    bmesh.ops.translate(bm_st, vec=(0.0, 0.0, 0.11), verts=bm_st.verts)
    create_mesh_obj("StickGrip", bm_st, mat=mats["dark"], parent=stick_piv)

    thr_piv = bpy.data.objects.new("Throttle_Pivot", None)
    bpy.context.collection.objects.link(thr_piv)
    thr_piv.parent = cockpit
    thr_piv.location = Vector((-0.36, 6.06, 0.48))
    bm_th = bmesh.new()
    bmesh.ops.create_cube(bm_th, size=1.0)
    bmesh.ops.scale(bm_th, vec=(0.09, 0.13, 0.07), verts=bm_th.verts)
    bmesh.ops.translate(bm_th, vec=(0.0, 0.0, 0.04), verts=bm_th.verts)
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

        # Strut down to wheel center
        strut_len = 1.65 - abs(pos[2]) - wheel_r
        bm_s = bmesh.new()
        bmesh.ops.create_cone(bm_s, cap_ends=True, segments=12, radius1=0.065, radius2=0.055, depth=strut_len)
        bmesh.ops.translate(bm_s, vec=(0.0, 0.0, -strut_len * 0.5), verts=bm_s.verts)
        create_mesh_obj(f"{gname}_Strut", bm_s, mat=mats["chrome"], parent=gpiv)

        # Wheel(s) oriented rolling along Y (axle along X)
        offsets = [-0.14, 0.14] if twin else [0.0]
        for idx, ox in enumerate(offsets):
            bm_w = bmesh.new()
            bmesh.ops.create_cone(bm_w, cap_ends=True, segments=20, radius1=wheel_r, radius2=wheel_r, depth=wheel_w)
            bmesh.ops.rotate(bm_w, cent=(0, 0, 0), matrix=Euler((0.0, math.radians(90), 0.0)).to_matrix())
            bmesh.ops.translate(bm_w, vec=(ox, 0.0, -strut_len), verts=bm_w.verts)
            create_mesh_obj(f"{gname}_Tire_{idx}", bm_w, mat=mats["tire"], parent=gpiv)


def render_qa_shots(root_empty):
    # Add temporary studio lighting & camera for Blender 4.5 EEVEE QA inspection
    world = bpy.data.worlds.new("QAWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.36, 0.44, 0.56, 1.0)
    bg.inputs["Strength"].default_value = 1.2

    sun_d = bpy.data.lights.new("QASun", type="SUN")
    sun_d.energy = 3.5
    sun_o = bpy.data.objects.new("QASun", sun_d)
    bpy.context.collection.objects.link(sun_o)
    sun_o.rotation_euler = Euler((math.radians(48), math.radians(-25), math.radians(35)), "XYZ")

    cam_d = bpy.data.cameras.new("QACam")
    cam_d.lens = 42.0
    cam_o = bpy.data.objects.new("QACam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    bpy.context.scene.camera = cam_o

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items else "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.image_settings.file_format = "PNG"

    shots = [
        ("blender_kaan_hero.png",      Vector((12.5, 13.5, 4.8)),   Vector((0.0, 0.5, 0.2)),  42.0),
        ("blender_kaan_rear_tail.png", Vector((-9.5, -15.5, 4.2)),  Vector((0.0, -3.5, 0.8)), 42.0),
        ("blender_kaan_top.png",       Vector((0.0, -0.5, 22.0)),   Vector((0.0, 0.0, 0.0)),  42.0),
        ("blender_kaan_cockpit.png",   Vector((0.0, 5.72, 1.24)),   Vector((0.0, 8.2, 0.96)), 24.0),
    ]
    for fname, cpos, target, lens_mm in shots:
        cam_d.lens = lens_mm
        cam_o.location = cpos
        direction = (target - cpos).normalized()
        cam_o.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(QA_DIR / fname)
        bpy.ops.render.render(write_still=True)

    # Remove temporary QA lights/camera before GLB export
    bpy.data.objects.remove(cam_o, do_unlink=True)
    bpy.data.objects.remove(sun_o, do_unlink=True)


def main():
    clear_scene()
    mats = make_kaan_materials()

    root = bpy.data.objects.new("KAAN_Root", None)
    bpy.context.collection.objects.link(root)

    fuse = build_fuselage_with_cockpit_bay(root, mats)
    build_wings_and_tails(fuse, mats)
    build_canopy_and_cockpit(fuse, mats)
    build_landing_gear(fuse, mats)

    render_qa_shots(root)

    bpy.ops.export_scene.gltf(
        filepath=str(OUT_GLB),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    print(f"Exported KAAN GLB to {OUT_GLB}")


if __name__ == "__main__":
    main()
