class_name KaanVFX
extends Node3D

const MAX_TRAIL_PTS: int = 110

var aircraft: KaanAircraft = null

var _ab_mat_inner_l: ShaderMaterial = null
var _ab_mat_inner_r: ShaderMaterial = null
var _ab_mat_outer_l: ShaderMaterial = null
var _ab_mat_outer_r: ShaderMaterial = null
var _ab_core_l: MeshInstance3D = null
var _ab_core_r: MeshInstance3D = null
var _ab_outer_l: MeshInstance3D = null
var _ab_outer_r: MeshInstance3D = null
var _nozzle_glow_l: MeshInstance3D = null
var _nozzle_glow_r: MeshInstance3D = null
var _nozzle_glow_mat_l: StandardMaterial3D = null
var _nozzle_glow_mat_r: StandardMaterial3D = null

var _ab_light: OmniLight3D = null
var _haze_l: MeshInstance3D = null
var _haze_r: MeshInstance3D = null
var _haze_mat: ShaderMaterial = null
var _vapor_cone: MeshInstance3D = null
var _vapor_mat: StandardMaterial3D = null

var _lex_vapor_l: MeshInstance3D = null
var _lex_vapor_r: MeshInstance3D = null
var _lex_mat_l: ShaderMaterial = null
var _lex_mat_r: ShaderMaterial = null
var _lex_strength: float = 0.0

var _dmg_smoke: GPUParticles3D = null
var _dmg_fire: GPUParticles3D = null
var _dmg_light: OmniLight3D = null

var _active_flares: Array[Dictionary] = []
var _flare_star_tex: ImageTexture = null

var _trail_l: Array[Vector3] = []
var _trail_r: Array[Vector3] = []
var _trail_imm: ImmediateMesh = null
var _trail_inst: MeshInstance3D = null
var _trail_timer: float = 0.0
var _puff_tex: ImageTexture = null
var _vortex_mat: ShaderMaterial = null

var _prev_aircraft_pos: Vector3 = Vector3.ZERO
var _has_prev_pos: bool = false


func _get_puff_tex() -> ImageTexture:
	if _puff_tex:
		return _puff_tex
	var sz: int = 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	for y in range(sz):
		for x in range(sz):
			var d: float = Vector2(x, y).distance_to(c) / (sz * 0.48)
			var a: float = exp(-d * d * 4.0) * clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_puff_tex = ImageTexture.create_from_image(img)
	return _puff_tex


func _get_flare_star_tex() -> ImageTexture:
	if _flare_star_tex:
		return _flare_star_tex
	var sz: int = 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c: float = sz * 0.5 - 0.5
	for y in range(sz):
		for x in range(sz):
			var dx: float = (float(x) - c) / (sz * 0.48)
			var dy: float = (float(y) - c) / (sz * 0.48)
			var r: float = sqrt(dx * dx + dy * dy)
			var core: float = exp(-r * r * 28.0)
			var spike_x: float = exp(-absf(dy) * 14.0) * exp(-absf(dx) * 3.2) * 0.65
			var spike_y: float = exp(-absf(dx) * 14.0) * exp(-absf(dy) * 3.2) * 0.65
			var a: float = clampf(core + spike_x + spike_y, 0.0, 1.0) * (1.0 - smoothstep(0.75, 1.0, r))
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_flare_star_tex = ImageTexture.create_from_image(img)
	return _flare_star_tex


func _ready() -> void:
	aircraft = get_parent() as KaanAircraft
	if aircraft:
		aircraft.vfx_controller = self
	_setup_afterburners()
	_setup_nozzle_glow()
	_setup_vapor_cone()
	_setup_lex_vapor_sheets()
	_setup_wingtip_trails()
	_setup_damage_emitters()


func clear_trails() -> void:
	_trail_l.clear()
	_trail_r.clear()
	if _trail_imm:
		_trail_imm.clear_surfaces()
	_lex_strength = 0.0
	if _lex_vapor_l:
		_lex_vapor_l.visible = false
	if _lex_vapor_r:
		_lex_vapor_r.visible = false
	if _vapor_cone:
		_vapor_cone.visible = false
	for f: Dictionary in _active_flares:
		var holder: Node3D = f.get("node") as Node3D
		if holder and is_instance_valid(holder):
			holder.queue_free()
	_active_flares.clear()


func _find_mesh_recursive(root: Node, target_name: String) -> MeshInstance3D:
	if root == null:
		return null
	if root.name == target_name and root is MeshInstance3D:
		return root as MeshInstance3D
	for c in root.get_children():
		var res: MeshInstance3D = _find_mesh_recursive(c, target_name)
		if res:
			return res
	return null


func _setup_nozzle_glow() -> void:
	if aircraft == null or aircraft.model_root == null:
		return
	_nozzle_glow_l = _find_mesh_recursive(aircraft.model_root, "NozzleGlow_L")
	_nozzle_glow_r = _find_mesh_recursive(aircraft.model_root, "NozzleGlow_R")
	var pairs: Array[Array] = [[0, _nozzle_glow_l], [1, _nozzle_glow_r]]
	for pair: Array in pairs:
		var side_i: int = int(pair[0])
		var mi: MeshInstance3D = pair[1] as MeshInstance3D
		if mi:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.14, 0.10, 0.08)
			m.metallic = 0.55
			m.roughness = 0.52
			m.emission_enabled = true
			m.emission = Color(1.0, 0.40, 0.08)
			m.emission_energy_multiplier = 0.6
			mi.material_override = m
			if side_i == 0:
				_nozzle_glow_mat_l = m
			else:
				_nozzle_glow_mat_r = m


func _setup_afterburners() -> void:
	var sh := load("res://shaders/afterburner.gdshader") as Shader
	var hsh := load("res://shaders/heat_haze.gdshader") as Shader
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = hsh
	_haze_mat.set_shader_parameter("heat_strength", 0.009)

	var default_pos: Array[Vector3] = [Vector3(-0.76, 0.04, 9.26), Vector3(0.76, 0.04, 9.26)]
	var anchors: Array[Node3D] = [
		aircraft.ab_anchor_l if aircraft else null,
		aircraft.ab_anchor_r if aircraft else null,
	]

	for side_idx in range(2):
		var anchor_pos: Vector3 = default_pos[side_idx]
		if anchors[side_idx] and is_instance_valid(anchors[side_idx]) and aircraft:
			anchor_pos = aircraft.to_local(anchors[side_idx].global_position)

		var mat_in := ShaderMaterial.new()
		mat_in.shader = sh
		mat_in.set_shader_parameter("flicker_seed", float(side_idx) * 3.17)
		mat_in.set_shader_parameter("layer_mode", 0.0)
		var mesh_in: ArrayMesh = _build_plume_mesh(0.39, 0.04, 5.8, 20, 12)
		var mi_in := MeshInstance3D.new()
		mi_in.mesh = mesh_in
		mi_in.material_override = mat_in
		mi_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_in.position = anchor_pos
		add_child(mi_in)

		var mat_out := ShaderMaterial.new()
		mat_out.shader = sh
		mat_out.set_shader_parameter("flicker_seed", float(side_idx) * 3.17 + 1.41)
		mat_out.set_shader_parameter("layer_mode", 1.0)
		var mesh_out: ArrayMesh = _build_plume_mesh(0.47, 0.14, 6.8, 20, 12)
		var mi_out := MeshInstance3D.new()
		mi_out.mesh = mesh_out
		mi_out.material_override = mat_out
		mi_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_out.position = anchor_pos
		add_child(mi_out)

		var hq := QuadMesh.new()
		hq.size = Vector2(2.6, 5.8)
		var hmi := MeshInstance3D.new()
		hmi.mesh = hq
		hmi.material_override = _haze_mat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hmi.position = anchor_pos + Vector3(0.0, 0.0, 3.8)
		hmi.rotation_degrees.x = -90.0
		add_child(hmi)

		if side_idx == 0:
			_ab_mat_inner_l = mat_in
			_ab_mat_outer_l = mat_out
			_ab_core_l = mi_in
			_ab_outer_l = mi_out
			_haze_l = hmi
		else:
			_ab_mat_inner_r = mat_in
			_ab_mat_outer_r = mat_out
			_ab_core_r = mi_in
			_ab_outer_r = mi_out
			_haze_r = hmi

	# Compact aft exhaust light (12.5m range, <=7.0 energy) so nozzles glow warmly without bleaching wings/tails orange
	_ab_light = OmniLight3D.new()
	_ab_light.name = "AfterburnerLight"
	_ab_light.position = Vector3(0.0, 0.05, 11.8)
	_ab_light.light_color = Color(1.0, 0.62, 0.25)
	_ab_light.omni_range = 12.5
	_ab_light.omni_attenuation = 1.6
	_ab_light.light_energy = 0.0
	add_child(_ab_light)


func _build_plume_mesh(r_front: float, r_back: float, length: float, segs: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(rings + 1):
		var v: float = float(ri) / float(rings)
		var z: float = v * length
		var rad: float = lerpf(r_front, r_back, v)
		for si in range(segs + 1):
			var u: float = float(si) / float(segs)
			var ang: float = u * TAU
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(cos(ang) * rad, sin(ang) * rad, z))
	var stride: int = segs + 1
	for ri in range(rings):
		for si in range(segs):
			var i0: int = ri * stride + si
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i3)
	st.generate_normals()
	return st.commit()


func _setup_vapor_cone() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.8
	cone.bottom_radius = 5.6
	cone.height = 4.6
	cone.radial_segments = 24
	cone.cap_top = false
	cone.cap_bottom = false

	_vapor_mat = StandardMaterial3D.new()
	_vapor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vapor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vapor_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_vapor_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_vapor_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.0)

	_vapor_cone = MeshInstance3D.new()
	_vapor_cone.mesh = cone
	_vapor_cone.material_override = _vapor_mat
	_vapor_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vapor_cone.rotation_degrees.x = 90.0
	_vapor_cone.position = Vector3(0.0, 0.2, 1.8)
	_vapor_cone.visible = false
	add_child(_vapor_cone)


func _build_lex_sheet_mesh(side_sign: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: int = 10
	var cols: int = 6
	for r in range(rows + 1):
		var v: float = float(r) / float(rows)
		var z: float = lerpf(-5.1, 3.65, v)
		var x_inner: float = side_sign * lerpf(1.02, 1.38, v)
		var x_outer: float = side_sign * lerpf(1.65, 4.45, v)
		var camber_arch: float = sin(v * PI) * 0.28
		for c in range(cols + 1):
			var u: float = float(c) / float(cols)
			var x: float = lerpf(x_inner, x_outer, u)
			var arch_u: float = sin(u * PI) * 0.16
			var y: float = 0.36 + camber_arch + arch_u
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(x, y, z))
	var stride: int = cols + 1
	for r in range(rows):
		for c in range(cols):
			var i0: int = r * stride + c
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)
	st.generate_normals()
	return st.commit()


func _setup_lex_vapor_sheets() -> void:
	var sh := load("res://shaders/lex_vapor.gdshader") as Shader
	for side_idx in range(2):
		var side_sign: float = -1.0 if side_idx == 0 else 1.0
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("vapor_intensity", 0.0)
		mat.set_shader_parameter("scroll_speed", 5.2)
		mat.set_shader_parameter("side_sign", side_sign)

		var mi := MeshInstance3D.new()
		mi.name = "LexVapor_%s" % ("L" if side_idx == 0 else "R")
		mi.mesh = _build_lex_sheet_mesh(side_sign)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)

		if side_idx == 0:
			_lex_vapor_l = mi
			_lex_mat_l = mat
		else:
			_lex_vapor_r = mi
			_lex_mat_r = mat


func _setup_wingtip_trails() -> void:
	_trail_imm = ImmediateMesh.new()
	var vsh := load("res://shaders/wingtip_vortex.gdshader") as Shader
	_vortex_mat = ShaderMaterial.new()
	_vortex_mat.shader = vsh

	_trail_inst = MeshInstance3D.new()
	_trail_inst.name = "WingtipCondensation"
	_trail_inst.mesh = _trail_imm
	_trail_inst.material_override = _vortex_mat
	_trail_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_inst.top_level = true
	add_child(_trail_inst)


func _setup_damage_emitters() -> void:
	_dmg_smoke = GPUParticles3D.new()
	_dmg_smoke.name = "EngineDamageSmoke"
	_dmg_smoke.position = Vector3(0.0, 0.1, 8.8)
	_dmg_smoke.amount = 140
	_dmg_smoke.lifetime = 3.2
	_dmg_smoke.emitting = false
	_dmg_smoke.local_coords = false

	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0.0, 0.12, 1.0)
	spm.spread = 16.0
	spm.initial_velocity_min = 6.0
	spm.initial_velocity_max = 18.0
	spm.gravity = Vector3(0.0, 3.8, 0.0)
	spm.scale_min = 2.4
	spm.scale_max = 8.5
	spm.color = Color(0.07, 0.07, 0.08, 0.78)
	_dmg_smoke.process_material = spm

	var sq := QuadMesh.new()
	sq.size = Vector2(1.8, 1.8)
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_color = Color(0.09, 0.09, 0.10, 0.78)
	smat.albedo_texture = _get_puff_tex()
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sq.material = smat
	_dmg_smoke.draw_pass_1 = sq
	add_child(_dmg_smoke)

	_dmg_fire = GPUParticles3D.new()
	_dmg_fire.name = "EngineDamageFire"
	_dmg_fire.position = Vector3(0.0, 0.1, 8.6)
	_dmg_fire.amount = 80
	_dmg_fire.lifetime = 0.65
	_dmg_fire.emitting = false
	_dmg_fire.local_coords = false

	var fpm := ParticleProcessMaterial.new()
	fpm.direction = Vector3(0.0, 0.08, 1.0)
	fpm.spread = 22.0
	fpm.initial_velocity_min = 8.0
	fpm.initial_velocity_max = 22.0
	fpm.gravity = Vector3(0.0, 2.5, 0.0)
	fpm.scale_min = 1.6
	fpm.scale_max = 4.2
	fpm.color = Color(1.0, 0.45, 0.08, 0.92)
	_dmg_fire.process_material = fpm

	var fq := QuadMesh.new()
	fq.size = Vector2(1.4, 1.4)
	var fmat := StandardMaterial3D.new()
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fmat.albedo_color = Color(1.0, 0.56, 0.15, 0.90)
	fmat.albedo_texture = _get_puff_tex()
	fmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fq.material = fmat
	_dmg_fire.draw_pass_1 = fq
	add_child(_dmg_fire)

	_dmg_light = OmniLight3D.new()
	_dmg_light.name = "EngineDamageFireLight"
	_dmg_light.position = Vector3(0.0, 0.3, 9.6)
	_dmg_light.light_color = Color(1.0, 0.42, 0.08)
	_dmg_light.omni_range = 20.0
	_dmg_light.light_energy = 0.0
	add_child(_dmg_light)


func _process(delta: float) -> void:
	_update_flares(delta)
	if aircraft == null:
		return

	# Auto-clear stale trails & vapor on sudden scenario jump / reset (> 250m)
	var cur_pos: Vector3 = aircraft.global_position
	if _has_prev_pos and cur_pos.distance_to(_prev_aircraft_pos) > 250.0:
		clear_trails()
	_prev_aircraft_pos = cur_pos
	_has_prev_pos = true

	var rpm: float = aircraft.engine_rpm
	var ab_t: float = clampf((rpm - 0.99) / 0.21, 0.0, 1.0) if aircraft.engine_on else 0.0
	var mil_t: float = clampf(rpm / 0.99, 0.0, 1.0) if aircraft.engine_on else 0.0

	var show_plume: bool = aircraft.engine_on and rpm > 0.35
	_ab_core_l.visible = show_plume
	_ab_core_r.visible = show_plume
	_ab_outer_l.visible = show_plume and ab_t > 0.05
	_ab_outer_r.visible = show_plume and ab_t > 0.05

	var core_len: float = lerpf(0.22, 1.05, ab_t)
	var outer_len: float = lerpf(0.32, 1.18, ab_t)
	_ab_core_l.scale = Vector3(1.0, 1.0, core_len)
	_ab_core_r.scale = Vector3(1.0, 1.0, core_len)
	_ab_outer_l.scale = Vector3(1.0, 1.0, outer_len)
	_ab_outer_r.scale = Vector3(1.0, 1.0, outer_len)

	var ab_mats: Array[ShaderMaterial] = [_ab_mat_inner_l, _ab_mat_inner_r, _ab_mat_outer_l, _ab_mat_outer_r]
	for m in ab_mats:
		if m:
			m.set_shader_parameter("ab_intensity", ab_t)
			m.set_shader_parameter("mil_intensity", mil_t)

	var liner_col: Color = Color(0.85, 0.22, 0.04).lerp(Color(1.0, 0.65, 0.24), ab_t)
	var liner_en: float = (mil_t * 0.9 + ab_t * 3.8) if aircraft.engine_on else 0.0
	var nozzle_mats: Array[StandardMaterial3D] = [_nozzle_glow_mat_l, _nozzle_glow_mat_r]
	for nm in nozzle_mats:
		if nm:
			nm.emission = liner_col
			nm.emission_energy_multiplier = liner_en

	# Capped at <= 6.0 so wings and vertical tails remain metallic slate grey; heat haze gated < 45m
	_ab_light.light_energy = clampf(ab_t * 5.2 + mil_t * 0.6, 0.0, 6.0)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_dist: float = cam.global_position.distance_to(aircraft.global_position) if cam else 9999.0
	var show_haze: bool = show_plume and ab_t > 0.08 and cam_dist < 45.0
	_haze_l.visible = show_haze
	_haze_r.visible = show_haze
	if show_haze and _haze_mat:
		_haze_mat.set_shader_parameter("heat_strength", 0.004 + ab_t * 0.010)

	var mach: float = aircraft.mach
	var cone_a: float = clampf(1.0 - absf(mach - 0.995) / 0.045, 0.0, 1.0) * 0.28
	_vapor_cone.visible = cone_a > 0.02
	if _vapor_cone.visible:
		_vapor_mat.albedo_color = Color(0.95, 0.97, 1.0, cone_a)
		_vapor_cone.scale = Vector3.ONE * (0.92 + 0.12 * sin(Time.get_ticks_msec() * 0.02))

	# Over-Wing & LEX High-G Condensation Vapor Sheets
	var lex_target: float = 0.0
	if (not aircraft.on_ground) and aircraft.tas_mps > 85.0:
		var g_fac: float = clampf((aircraft.g_load - 4.0) / 3.2, 0.0, 1.0)
		var aoa_fac: float = clampf((absf(aircraft.aoa_deg) - 12.5) / 8.0, 0.0, 1.0)
		lex_target = clampf(maxf(g_fac, aoa_fac), 0.0, 1.0)
	_lex_strength = lerpf(_lex_strength, lex_target, clampf(delta * 6.5, 0.0, 1.0))
	var show_lex: bool = _lex_strength > 0.015
	_lex_vapor_l.visible = show_lex
	_lex_vapor_r.visible = show_lex
	if show_lex:
		var spd: float = clampf(aircraft.tas_mps / 42.0, 3.0, 8.0)
		_lex_mat_l.set_shader_parameter("vapor_intensity", _lex_strength)
		_lex_mat_r.set_shader_parameter("vapor_intensity", _lex_strength)
		_lex_mat_l.set_shader_parameter("scroll_speed", spd)
		_lex_mat_r.set_shader_parameter("scroll_speed", spd)

	# 110-pt Camera-Facing Wingtip Vortex Ribbons (3.5G+ turns)
	if not GameState.is_photo_mode:
		var emit_trail: bool = (not aircraft.on_ground) and aircraft.tas_mps > 85.0 and (absf(aircraft.g_load) > 3.5 or absf(aircraft.aoa_deg) > 11.5)
		_trail_timer += delta
		if _trail_timer >= 0.014:
			_trail_timer = 0.0
			if emit_trail:
				_trail_l.push_front(aircraft.to_global(Vector3(-6.70, 0.10, 3.62)))
				_trail_r.push_front(aircraft.to_global(Vector3(6.70, 0.10, 3.62)))
				if _trail_l.size() > MAX_TRAIL_PTS:
					_trail_l.pop_back()
					_trail_r.pop_back()
			elif not _trail_l.is_empty():
				_trail_l.pop_back()
				_trail_r.pop_back()
	_rebuild_trails()

	var dmg_var: Variant = aircraft.get("engine_damage")
	var engine_dmg: float = clampf(float(dmg_var), 0.0, 1.0) if dmg_var != null else 0.0
	if _dmg_smoke:
		_dmg_smoke.emitting = engine_dmg >= 0.25
		if _dmg_smoke.emitting:
			var dmg_t: float = clampf((engine_dmg - 0.25) / 0.75, 0.0, 1.0)
			_dmg_smoke.amount_ratio = lerpf(0.35, 1.0, dmg_t)
	if _dmg_fire:
		var on_fire: bool = engine_dmg > 0.65
		_dmg_fire.emitting = on_fire
		if _dmg_light:
			if on_fire:
				var flick: float = 0.72 + 0.38 * sin(Time.get_ticks_msec() * 0.043)
				_dmg_light.light_energy = lerpf(2.5, 8.5, clampf((engine_dmg - 0.65) / 0.35, 0.0, 1.0)) * flick
			else:
				_dmg_light.light_energy = 0.0


func _rebuild_trails() -> void:
	_trail_imm.clear_surfaces()
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_pos: Vector3 = cam.global_position if cam else Vector3.ZERO
	var trails: Array[Array] = [_trail_l, _trail_r]
	for pts: Array in trails:
		if pts.size() < 2:
			continue
		_trail_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var n: int = pts.size()
		for i in range(n):
			var p: Vector3 = pts[i] as Vector3
			var p_prev: Vector3 = pts[maxi(0, i - 1)] as Vector3
			var p_next: Vector3 = pts[mini(n - 1, i + 1)] as Vector3
			var tangent: Vector3 = p_next - p_prev
			if tangent.length_squared() < 0.0001:
				tangent = Vector3.FORWARD
			else:
				tangent = tangent.normalized()
			var to_cam: Vector3 = (cam_pos - p).normalized()
			var side: Vector3 = tangent.cross(to_cam)
			if side.length_squared() < 0.0001:
				side = Vector3.RIGHT
			else:
				side = side.normalized()

			var frac: float = float(i) / float(n - 1)
			var head_fade: float = clampf(frac * 14.0, 0.0, 1.0)
			var tail_fade: float = pow(1.0 - frac, 1.25)
			var a: float = head_fade * tail_fade * 0.78
			var w: float = lerpf(0.12, 0.50, frac)
			var col := Color(0.95, 0.98, 1.0, a)

			_trail_imm.surface_set_uv(Vector2(0.0, frac))
			_trail_imm.surface_set_color(col)
			_trail_imm.surface_add_vertex(p - side * w)
			_trail_imm.surface_set_uv(Vector2(1.0, frac))
			_trail_imm.surface_set_color(col)
			_trail_imm.surface_add_vertex(p + side * w)
		_trail_imm.surface_end()


func spawn_flare_salvo(origin_l: Vector3, origin_r: Vector3, vel: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var right_vec: Vector3 = aircraft.global_transform.basis.x if aircraft else Vector3.RIGHT
	var down_vec: Vector3 = -aircraft.global_transform.basis.y if aircraft else Vector3.DOWN
	var fwd_vec: Vector3 = -aircraft.global_transform.basis.z if aircraft else Vector3.FORWARD

	# Launch 6 staggered blazing HDR magnesium sub-munitions (3 pairs) with corkscrew white smoke ribbons
	var origins: Array[Vector3] = [origin_l, origin_r]
	var signs: Array[float] = [-1.0, 1.0]
	for pair_idx in range(3):
		var spread_f: float = 1.0 + float(pair_idx) * 0.28
		var back_off: Vector3 = -fwd_vec * (float(pair_idx) * 4.5)
		for side_idx in range(2):
			var holder := Node3D.new()
			holder.name = "CountermeasureFlare_%d_%d" % [pair_idx, side_idx]
			holder.position = origins[side_idx] + back_off
			scene_root.add_child(holder)

			# Small crisp white-hot HDR magnesium core star (1.3m)
			var star := MeshInstance3D.new()
			var qh := QuadMesh.new()
			qh.size = Vector2(1.3, 1.3)
			star.mesh = qh
			var hmat := StandardMaterial3D.new()
			hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			hmat.albedo_color = Color(4.5, 3.6, 2.0, 1.0)
			hmat.albedo_texture = _get_flare_star_tex()
			hmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			star.material_override = hmat
			star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(star)

			# Tiny incandescent spark burst
			var sparks := GPUParticles3D.new()
			sparks.amount = 22
			sparks.lifetime = 0.45
			sparks.local_coords = false
			var kpm := ParticleProcessMaterial.new()
			kpm.direction = Vector3(0.0, 0.0, 1.0)
			kpm.spread = 45.0
			kpm.initial_velocity_min = 6.0
			kpm.initial_velocity_max = 16.0
			kpm.gravity = Vector3(0.0, -9.8, 0.0)
			kpm.scale_min = 0.22
			kpm.scale_max = 0.55
			kpm.color = Color(1.0, 0.85, 0.45, 0.95)
			sparks.process_material = kpm
			var kq := QuadMesh.new()
			kq.size = Vector2(0.45, 0.45)
			var kmat := StandardMaterial3D.new()
			kmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			kmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			kmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			kmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			kmat.albedo_color = Color(2.5, 1.8, 0.8, 0.95)
			kmat.albedo_texture = _get_puff_tex()
			kmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			kq.material = kmat
			sparks.draw_pass_1 = kq
			holder.add_child(sparks)

			# Thick curling white corkscrew smoke ribbon (ImmediateMesh in world space)
			var smoke_imm := ImmediateMesh.new()
			var smoke_inst := MeshInstance3D.new()
			smoke_inst.name = "FlareSmokeCorkscrew"
			smoke_inst.mesh = smoke_imm
			smoke_inst.material_override = _vortex_mat
			smoke_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			smoke_inst.top_level = true
			holder.add_child(smoke_inst)

			var fl: OmniLight3D = null
			if pair_idx == 0:
				fl = OmniLight3D.new()
				fl.light_color = Color(1.0, 0.82, 0.42)
				fl.light_energy = 8.5
				fl.omni_range = 65.0
				fl.shadow_enabled = false
				holder.add_child(fl)

			var eject_vel: Vector3 = vel * 0.88 + right_vec * (signs[side_idx] * 26.0 * spread_f) + down_vec * (13.0 + float(pair_idx) * 4.5)
			var pts: Array[Vector3] = [holder.global_position]
			_active_flares.append({
				"node": holder,
				"light": fl,
				"halo": hmat,
				"sparks": sparks,
				"smoke_imm": smoke_imm,
				"pts": pts,
				"vel": eject_vel,
				"age": 0.0,
				"life": 3.2,
				"phase": float(pair_idx * 2 + side_idx) * 1.4,
				"sign": signs[side_idx],
			})


func _update_flares(delta: float) -> void:
	if _active_flares.is_empty():
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_pos: Vector3 = cam.global_position if cam else Vector3.ZERO
	var kept: Array[Dictionary] = []
	for f: Dictionary in _active_flares:
		var holder: Node3D = f["node"] as Node3D
		if not is_instance_valid(holder):
			continue
		var age: float = float(f["age"]) + delta
		var life: float = float(f["life"])
		f["age"] = age
		if age >= life:
			holder.queue_free()
			continue
		var v: Vector3 = f["vel"] as Vector3
		var ph: float = float(f["phase"])
		var sgn: float = float(f["sign"])
		# Aerodynamic drag + helical corkscrew tumble
		var helix := Vector3(cos(age * 16.0 + ph) * 9.0 * sgn, sin(age * 14.0 + ph) * 6.5, 0.0)
		v = v * exp(-delta * 1.28) + Vector3(0.0, -9.8, 0.0) * delta
		f["vel"] = v
		holder.global_position += (v + helix) * delta

		var pts: Array = f["pts"] as Array
		if pts.is_empty() or (holder.global_position - (pts[0] as Vector3)).length() > 0.55:
			pts.push_front(holder.global_position)
			if pts.size() > 56:
				pts.pop_back()

		var smoke_imm: ImmediateMesh = f["smoke_imm"] as ImmediateMesh
		if smoke_imm:
			smoke_imm.clear_surfaces()
			if pts.size() >= 2:
				smoke_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
				var n: int = pts.size()
				for i in range(n):
					var p: Vector3 = pts[i] as Vector3
					var p_prev: Vector3 = pts[maxi(0, i - 1)] as Vector3
					var p_next: Vector3 = pts[mini(n - 1, i + 1)] as Vector3
					var tangent: Vector3 = (p_next - p_prev).normalized()
					if tangent.length_squared() < 0.001:
						tangent = Vector3.UP
					var side: Vector3 = tangent.cross((cam_pos - p).normalized()).normalized()
					if side.length_squared() < 0.001:
						side = Vector3.RIGHT
					var frac: float = float(i) / float(n - 1)
					var w: float = lerpf(0.55, 2.65, frac)
					var a: float = clampf((1.0 - frac * 0.85) * 0.88 * clampf(1.0 - age / life, 0.0, 1.0), 0.0, 0.88)
					var col := Color(0.94, 0.94, 0.92, a)
					smoke_imm.surface_set_uv(Vector2(0.0, frac))
					smoke_imm.surface_set_color(col)
					smoke_imm.surface_add_vertex(p - side * w)
					smoke_imm.surface_set_uv(Vector2(1.0, frac))
					smoke_imm.surface_set_color(col)
					smoke_imm.surface_add_vertex(p + side * w)
				smoke_imm.surface_end()

		var burn_t: float = clampf(1.0 - maxf(0.0, age - (life - 0.7)) / 0.7, 0.0, 1.0)
		var flick: float = 0.85 + 0.25 * sin(age * 48.0 + ph)
		var fl: OmniLight3D = f["light"] as OmniLight3D
		if fl and is_instance_valid(fl):
			fl.light_energy = 8.5 * burn_t * flick
		var hmat: StandardMaterial3D = f["halo"] as StandardMaterial3D
		if hmat:
			hmat.albedo_color = Color(4.5 * burn_t * flick, 3.6 * burn_t * flick, 2.0 * burn_t * flick, burn_t)
		var spk: GPUParticles3D = f["sparks"] as GPUParticles3D
		if spk and is_instance_valid(spk) and age > life - 0.8:
			spk.emitting = false
		kept.append(f)
	_active_flares = kept


func spawn_tire_smoke(world_pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.position = world_pos
	p.amount = 28
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 0.85
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.5, 1.0)
	pm.spread = 35.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 12.0
	pm.scale_min = 1.2
	pm.scale_max = 3.5
	pm.color = Color(0.85, 0.85, 0.88, 0.48)
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.88, 0.88, 0.9, 0.42)
	m.albedo_texture = _get_puff_tex()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	p.draw_pass_1 = q
	get_tree().current_scene.add_child(p)
	p.emitting = true
	get_tree().create_timer(2.2).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


func spawn_explosion(world_pos: Vector3, scale_factor: float = 1.0) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var holder := Node3D.new()
	holder.position = world_pos
	scene_root.add_child(holder)

	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.62, 0.20)
	fl.light_energy = 28.0 * scale_factor
	fl.omni_range = 340.0 * scale_factor
	holder.add_child(fl)

	var flash_sph := MeshInstance3D.new()
	var fs_mesh := SphereMesh.new()
	fs_mesh.radius = 2.5 * scale_factor
	fs_mesh.height = 5.0 * scale_factor
	flash_sph.mesh = fs_mesh
	var fs_mat := StandardMaterial3D.new()
	fs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fs_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fs_mat.albedo_color = Color(1.0, 0.92, 0.72, 0.95)
	fs_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	flash_sph.material_override = fs_mat
	flash_sph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(flash_sph)

	var ring := MeshInstance3D.new()
	var r_mesh := TorusMesh.new()
	r_mesh.inner_radius = 1.8
	r_mesh.outer_radius = 2.6
	r_mesh.rings = 32
	r_mesh.ring_segments = 12
	ring.mesh = r_mesh
	var r_mat := StandardMaterial3D.new()
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	r_mat.albedo_color = Color(1.0, 0.78, 0.48, 0.72)
	r_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring.material_override = r_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.scale = Vector3.ONE * scale_factor
	holder.add_child(ring)

	var fire := GPUParticles3D.new()
	fire.amount = 86
	fire.lifetime = 1.75
	fire.one_shot = true
	fire.explosiveness = 0.94
	var fpm := ParticleProcessMaterial.new()
	fpm.direction = Vector3(0.0, 1.0, 0.0)
	fpm.spread = 180.0
	fpm.initial_velocity_min = 20.0 * scale_factor
	fpm.initial_velocity_max = 68.0 * scale_factor
	fpm.gravity = Vector3(0.0, 4.5, 0.0)
	fpm.scale_min = 5.5 * scale_factor
	fpm.scale_max = 18.0 * scale_factor
	fpm.color = Color(1.0, 0.52, 0.12, 0.95)
	fire.process_material = fpm
	var fq := QuadMesh.new()
	fq.size = Vector2(3.8, 3.8)
	var fm := StandardMaterial3D.new()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.albedo_color = Color(1.0, 0.65, 0.22, 0.92)
	fm.albedo_texture = _get_puff_tex()
	fm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fq.material = fm
	fire.draw_pass_1 = fq
	holder.add_child(fire)
	fire.emitting = true

	var sparks := GPUParticles3D.new()
	sparks.amount = 64
	sparks.lifetime = 1.4
	sparks.one_shot = true
	sparks.explosiveness = 0.98
	var kpm := ParticleProcessMaterial.new()
	kpm.direction = Vector3(0.0, 0.65, 0.0)
	kpm.spread = 180.0
	kpm.initial_velocity_min = 45.0 * scale_factor
	kpm.initial_velocity_max = 120.0 * scale_factor
	kpm.gravity = Vector3(0.0, -18.0, 0.0)
	kpm.scale_min = 0.5 * scale_factor
	kpm.scale_max = 1.4 * scale_factor
	kpm.color = Color(1.0, 0.85, 0.35, 1.0)
	sparks.process_material = kpm
	var kq := QuadMesh.new()
	kq.size = Vector2(1.2, 1.2)
	var km := StandardMaterial3D.new()
	km.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	km.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	km.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	km.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	km.albedo_color = Color(1.0, 0.88, 0.42, 0.95)
	km.albedo_texture = _get_puff_tex()
	km.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	kq.material = km
	sparks.draw_pass_1 = kq
	holder.add_child(sparks)
	sparks.emitting = true

	var smoke := GPUParticles3D.new()
	smoke.amount = 72
	smoke.lifetime = 6.2
	smoke.one_shot = true
	smoke.explosiveness = 0.58
	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0.0, 1.0, 0.0)
	spm.spread = 32.0
	spm.initial_velocity_min = 12.0 * scale_factor
	spm.initial_velocity_max = 36.0 * scale_factor
	spm.gravity = Vector3(0.0, 6.2, 0.0)
	spm.scale_min = 10.0 * scale_factor
	spm.scale_max = 32.0 * scale_factor
	spm.color = Color(0.11, 0.11, 0.12, 0.80)
	smoke.process_material = spm
	var sq := QuadMesh.new()
	sq.size = Vector2(5.2, 5.2)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.albedo_color = Color(0.14, 0.14, 0.16, 0.76)
	sm.albedo_texture = _get_puff_tex()
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sq.material = sm
	smoke.draw_pass_1 = sq
	holder.add_child(smoke)
	smoke.emitting = true

	var tw: Tween = holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fl, "light_energy", 0.0, 0.75)
	tw.tween_property(flash_sph, "scale", Vector3.ONE * 16.0, 0.30)
	tw.tween_property(fs_mat, "albedo_color:a", 0.0, 0.30)
	tw.tween_property(ring, "scale", Vector3(36.0 * scale_factor, 2.5 * scale_factor, 36.0 * scale_factor), 0.58)
	tw.tween_property(r_mat, "albedo_color:a", 0.0, 0.58)

	get_tree().create_timer(6.8).timeout.connect(func() -> void:
		if is_instance_valid(holder):
			holder.queue_free()
	)
