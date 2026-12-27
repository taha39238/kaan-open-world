class_name KaanVFX
extends Node3D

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

var _trail_l: Array[Vector3] = []
var _trail_r: Array[Vector3] = []
var _trail_imm: ImmediateMesh = null
var _trail_inst: MeshInstance3D = null
var _trail_timer: float = 0.0
var _puff_tex: ImageTexture = null


func _get_puff_tex() -> ImageTexture:
	if _puff_tex:
		return _puff_tex
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(c) / (sz * 0.48)
			var a := exp(-d * d * 4.0) * clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_puff_tex = ImageTexture.create_from_image(img)
	return _puff_tex


func _ready() -> void:
	aircraft = get_parent() as KaanAircraft
	if aircraft:
		aircraft.vfx_controller = self
	_setup_afterburners()
	_setup_nozzle_glow()
	_setup_vapor_cone()
	_setup_wingtip_trails()


func _find_mesh_recursive(root: Node, target_name: String) -> MeshInstance3D:
	if root == null:
		return null
	if root.name == target_name and root is MeshInstance3D:
		return root as MeshInstance3D
	for c in root.get_children():
		var res := _find_mesh_recursive(c, target_name)
		if res:
			return res
	return null


func _setup_nozzle_glow() -> void:
	if aircraft == null or aircraft.model_root == null:
		return
	_nozzle_glow_l = _find_mesh_recursive(aircraft.model_root, "NozzleGlow_L")
	_nozzle_glow_r = _find_mesh_recursive(aircraft.model_root, "NozzleGlow_R")
	for pair in [[0, _nozzle_glow_l], [1, _nozzle_glow_r]]:
		var mi: MeshInstance3D = pair[1]
		if mi:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.14, 0.10, 0.08)
			m.metallic = 0.55
			m.roughness = 0.52
			m.emission_enabled = true
			m.emission = Color(1.0, 0.40, 0.08)
			m.emission_energy_multiplier = 0.6
			mi.material_override = m
			if pair[0] == 0:
				_nozzle_glow_mat_l = m
			else:
				_nozzle_glow_mat_r = m


func _setup_afterburners() -> void:
	var sh := load("res://shaders/afterburner.gdshader") as Shader
	var hsh := load("res://shaders/heat_haze.gdshader") as Shader
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = hsh
	_haze_mat.set_shader_parameter("heat_strength", 0.009)

	# Bind plumes cleanly to GLB nozzle anchors (+Z is aft in Godot)
	var default_pos := [Vector3(-0.76, 0.04, 9.26), Vector3(0.76, 0.04, 9.26)]
	var anchors := [aircraft.ab_anchor_l if aircraft else null, aircraft.ab_anchor_r if aircraft else null]

	for side_idx in range(2):
		var anchor_pos: Vector3 = default_pos[side_idx]
		if anchors[side_idx] and is_instance_valid(anchors[side_idx]) and aircraft:
			anchor_pos = aircraft.to_local((anchors[side_idx] as Node3D).global_position)

		# 1. Inner Crisp Mach Shock-Diamond Plume
		var mat_in := ShaderMaterial.new()
		mat_in.shader = sh
		mat_in.set_shader_parameter("flicker_seed", float(side_idx) * 3.17)
		mat_in.set_shader_parameter("layer_mode", 0.0)
		var mesh_in := _build_plume_mesh(0.39, 0.04, 5.8, 20, 12)
		var mi_in := MeshInstance3D.new()
		mi_in.mesh = mesh_in
		mi_in.material_override = mat_in
		mi_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_in.position = anchor_pos
		add_child(mi_in)

		# 2. Outer Volumetric Soft Flame Envelope
		var mat_out := ShaderMaterial.new()
		mat_out.shader = sh
		mat_out.set_shader_parameter("flicker_seed", float(side_idx) * 3.17 + 1.41)
		mat_out.set_shader_parameter("layer_mode", 1.0)
		var mesh_out := _build_plume_mesh(0.47, 0.14, 6.8, 20, 12)
		var mi_out := MeshInstance3D.new()
		mi_out.mesh = mesh_out
		mi_out.material_override = mat_out
		mi_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_out.position = anchor_pos
		add_child(mi_out)

		# Heat haze billboard plane behind exhaust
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

	_ab_light = OmniLight3D.new()
	_ab_light.name = "AfterburnerLight"
	_ab_light.position = Vector3(0.0, 0.2, 11.4)
	_ab_light.light_color = Color(1.0, 0.58, 0.20)
	_ab_light.omni_range = 42.0
	_ab_light.light_energy = 0.0
	add_child(_ab_light)


func _build_plume_mesh(r_front: float, r_back: float, length: float, segs: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(rings + 1):
		var v := float(ri) / float(rings)
		var z := v * length
		var rad := lerpf(r_front, r_back, v)
		for si in range(segs + 1):
			var u := float(si) / float(segs)
			var ang := u * TAU
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(cos(ang) * rad, sin(ang) * rad, z))
	var stride := segs + 1
	for ri in range(rings):
		for si in range(segs):
			var i0 := ri * stride + si
			var i1 := i0 + 1
			var i2 := i0 + stride
			var i3 := i2 + 1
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


func _setup_wingtip_trails() -> void:
	_trail_imm = ImmediateMesh.new()
	var tmat := StandardMaterial3D.new()
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	tmat.vertex_color_use_as_albedo = true

	_trail_inst = MeshInstance3D.new()
	_trail_inst.name = "WingtipCondensation"
	_trail_inst.mesh = _trail_imm
	_trail_inst.material_override = tmat
	_trail_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_inst.top_level = true
	add_child(_trail_inst)


func _process(delta: float) -> void:
	if aircraft == null:
		return
	var rpm := aircraft.engine_rpm
	var ab_t := clampf((rpm - 0.99) / 0.21, 0.0, 1.0) if aircraft.engine_on else 0.0
	var mil_t := clampf(rpm / 0.99, 0.0, 1.0) if aircraft.engine_on else 0.0

	var show_plume := aircraft.engine_on and rpm > 0.35
	_ab_core_l.visible = show_plume
	_ab_core_r.visible = show_plume
	_ab_outer_l.visible = show_plume and ab_t > 0.05
	_ab_outer_r.visible = show_plume and ab_t > 0.05

	var core_len := lerpf(0.28, 1.15, ab_t)
	var outer_len := lerpf(0.38, 1.24, ab_t)
	_ab_core_l.scale = Vector3(1.0, 1.0, core_len)
	_ab_core_r.scale = Vector3(1.0, 1.0, core_len)
	_ab_outer_l.scale = Vector3(1.0, 1.0, outer_len)
	_ab_outer_r.scale = Vector3(1.0, 1.0, outer_len)

	for m in [_ab_mat_inner_l, _ab_mat_inner_r, _ab_mat_outer_l, _ab_mat_outer_r]:
		if m:
			m.set_shader_parameter("ab_intensity", ab_t)
			m.set_shader_parameter("mil_intensity", mil_t)

	# Drive internal divergent burner liner thermal glow
	var liner_col := Color(0.85, 0.22, 0.04).lerp(Color(1.0, 0.65, 0.24), ab_t)
	var liner_en := (mil_t * 1.1 + ab_t * 4.8) if aircraft.engine_on else 0.0
	for nm in [_nozzle_glow_mat_l, _nozzle_glow_mat_r]:
		if nm:
			nm.emission = liner_col
			nm.emission_energy_multiplier = liner_en

	_ab_light.light_energy = ab_t * 14.0 + mil_t * 1.2
	_haze_l.visible = show_plume
	_haze_r.visible = show_plume
	if _haze_mat:
		_haze_mat.set_shader_parameter("heat_strength", 0.004 + ab_t * 0.011)

	var mach := aircraft.mach
	var cone_a := clampf(1.0 - absf(mach - 0.995) / 0.045, 0.0, 1.0) * 0.26
	_vapor_cone.visible = cone_a > 0.02
	if _vapor_cone.visible:
		_vapor_mat.albedo_color = Color(0.95, 0.97, 1.0, cone_a)
		_vapor_cone.scale = Vector3.ONE * (0.92 + 0.12 * sin(Time.get_ticks_msec() * 0.02))

	# Wingtip condensation trails matching new 6.70m span wingtips
	var emit_trail := (not aircraft.on_ground) and aircraft.tas_mps > 95.0 and (absf(aircraft.g_load) > 3.8 or absf(aircraft.aoa_deg) > 12.0)
	_trail_timer += delta
	if _trail_timer >= 0.025:
		_trail_timer = 0.0
		if emit_trail:
			_trail_l.push_front(aircraft.to_global(Vector3(-6.70, 0.10, 3.62)))
			_trail_r.push_front(aircraft.to_global(Vector3(6.70, 0.10, 3.62)))
			if _trail_l.size() > 38:
				_trail_l.pop_back()
				_trail_r.pop_back()
		elif not _trail_l.is_empty():
			_trail_l.pop_back()
			_trail_r.pop_back()
	_rebuild_trails()


func _rebuild_trails() -> void:
	_trail_imm.clear_surfaces()
	for pts in [_trail_l, _trail_r]:
		if pts.size() < 2:
			continue
		_trail_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var n: int = pts.size()
		for i in range(n):
			var a := (1.0 - float(i) / float(n - 1)) * 0.22
			var w := 0.05 + (float(i) / float(n)) * 0.14
			var p: Vector3 = pts[i]
			_trail_imm.surface_set_color(Color(0.95, 0.97, 1.0, a))
			_trail_imm.surface_add_vertex(p - Vector3(w, 0.0, 0.0))
			_trail_imm.surface_set_color(Color(0.95, 0.97, 1.0, a))
			_trail_imm.surface_add_vertex(p + Vector3(w, 0.0, 0.0))
		_trail_imm.surface_end()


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
	get_tree().create_timer(2.2).timeout.connect(func(): if is_instance_valid(p): p.queue_free())


func spawn_explosion(world_pos: Vector3, scale_factor: float = 1.0) -> void:
	var holder := Node3D.new()
	holder.position = world_pos
	get_tree().current_scene.add_child(holder)

	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.55, 0.15)
	fl.light_energy = 18.0 * scale_factor
	fl.omni_range = 240.0 * scale_factor
	holder.add_child(fl)

	var fire := GPUParticles3D.new()
	fire.amount = 64
	fire.lifetime = 1.6
	fire.one_shot = true
	fire.explosiveness = 0.95
	var fpm := ParticleProcessMaterial.new()
	fpm.direction = Vector3(0.0, 1.0, 0.0)
	fpm.spread = 180.0
	fpm.initial_velocity_min = 18.0 * scale_factor
	fpm.initial_velocity_max = 62.0 * scale_factor
	fpm.gravity = Vector3(0.0, -4.0, 0.0)
	fpm.scale_min = 5.0 * scale_factor
	fpm.scale_max = 16.0 * scale_factor
	fpm.color = Color(1.0, 0.52, 0.12, 0.95)
	fire.process_material = fpm
	var fq := QuadMesh.new()
	fq.size = Vector2(3.5, 3.5)
	var fm := StandardMaterial3D.new()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.albedo_color = Color(1.0, 0.65, 0.2, 0.9)
	fm.albedo_texture = _get_puff_tex()
	fm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fq.material = fm
	fire.draw_pass_1 = fq
	holder.add_child(fire)
	fire.emitting = true

	var smoke := GPUParticles3D.new()
	smoke.amount = 48
	smoke.lifetime = 4.2
	smoke.one_shot = true
	smoke.explosiveness = 0.65
	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0.0, 1.0, 0.0)
	spm.spread = 38.0
	spm.initial_velocity_min = 10.0 * scale_factor
	spm.initial_velocity_max = 28.0 * scale_factor
	spm.gravity = Vector3(0.0, 4.5, 0.0)
	spm.scale_min = 8.0 * scale_factor
	spm.scale_max = 26.0 * scale_factor
	spm.color = Color(0.14, 0.14, 0.15, 0.72)
	smoke.process_material = spm
	var sq := QuadMesh.new()
	sq.size = Vector2(4.5, 4.5)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.albedo_color = Color(0.18, 0.18, 0.20, 0.68)
	sm.albedo_texture = _get_puff_tex()
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sq.material = sm
	smoke.draw_pass_1 = sq
	holder.add_child(smoke)
	smoke.emitting = true

	var tw := holder.create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.65)
	get_tree().create_timer(4.6).timeout.connect(func(): if is_instance_valid(holder): holder.queue_free())
