class_name WaterSprayEffect
extends Node3D

const MAX_WAKE_POINTS: int = 56
const WAKE_LIFETIME: float = 4.5

var _wake_points: Array[Dictionary] = []
var _wake_mesh_inst: MeshInstance3D = null
var _wake_imm: ImmediateMesh = null
var _wake_mat: ShaderMaterial = null
var _spray_particles: GPUParticles3D = null
var _dust_particles: GPUParticles3D = null
var _emit_timer: float = 0.0
var _active_strength: float = 0.0
var _puff_tex: ImageTexture = null

var _prev_pos: Vector3 = Vector3.ZERO
var _has_prev_pos: bool = false


func _ready() -> void:
	_setup_wake_ribbon()
	_setup_spray_particles()
	_setup_land_dust_particles()


func clear_wake() -> void:
	_wake_points.clear()
	if _wake_imm:
		_wake_imm.clear_surfaces()
	_active_strength = 0.0
	if _spray_particles:
		_spray_particles.emitting = false
		_spray_particles.restart()
	if _dust_particles:
		_dust_particles.emitting = false
		_dust_particles.restart()


func _setup_wake_ribbon() -> void:
	_wake_imm = ImmediateMesh.new()
	_wake_mat = ShaderMaterial.new()
	_wake_mat.shader = load("res://shaders/water_spray.gdshader") as Shader
	_wake_mat.set_shader_parameter("age_fade", 1.0)
	_wake_mat.set_shader_parameter("spray_color", Vector3(0.90, 0.96, 1.0))

	_wake_mesh_inst = MeshInstance3D.new()
	_wake_mesh_inst.name = "SeaWakeRibbon"
	_wake_mesh_inst.mesh = _wake_imm
	_wake_mesh_inst.material_override = _wake_mat
	_wake_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wake_mesh_inst)


func _setup_spray_particles() -> void:
	_spray_particles = GPUParticles3D.new()
	_spray_particles.name = "SeaMistParticles"
	_spray_particles.amount = 420
	_spray_particles.lifetime = 1.25
	_spray_particles.explosiveness = 0.0
	_spray_particles.emitting = false
	_spray_particles.local_coords = false

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(11.0, 0.4, 14.0)
	pmat.direction = Vector3(0.0, 0.78, 0.15)
	pmat.spread = 58.0
	pmat.initial_velocity_min = 12.0
	pmat.initial_velocity_max = 30.0
	pmat.radial_accel_min = 14.0
	pmat.radial_accel_max = 28.0
	pmat.gravity = Vector3(0.0, -16.0, 0.0)
	pmat.scale_min = 3.5
	pmat.scale_max = 10.5
	pmat.color = Color(0.94, 0.98, 1.0, 0.72)
	_spray_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.vertex_color_use_as_albedo = true
	smat.albedo_color = Color(0.96, 0.99, 1.0, 0.65)
	smat.albedo_texture = _make_soft_puff_tex()
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = smat
	_spray_particles.draw_pass_1 = quad

	add_child(_spray_particles)


func _setup_land_dust_particles() -> void:
	_dust_particles = GPUParticles3D.new()
	_dust_particles.name = "LandDustParticles"
	_dust_particles.amount = 260
	_dust_particles.lifetime = 1.55
	_dust_particles.explosiveness = 0.0
	_dust_particles.emitting = false
	_dust_particles.local_coords = false

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(9.0, 0.4, 12.0)
	pmat.direction = Vector3(0.0, 0.75, 0.15)
	pmat.spread = 64.0
	pmat.initial_velocity_min = 10.0
	pmat.initial_velocity_max = 26.0
	pmat.radial_accel_min = 10.0
	pmat.radial_accel_max = 20.0
	pmat.gravity = Vector3(0.0, -9.5, 0.0)
	pmat.scale_min = 3.2
	pmat.scale_max = 8.8
	pmat.color = Color(0.76, 0.65, 0.49, 0.54)
	_dust_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(3.0, 3.0)
	var dmat := StandardMaterial3D.new()
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dmat.vertex_color_use_as_albedo = true
	dmat.albedo_color = Color(0.80, 0.69, 0.52, 0.58)
	dmat.albedo_texture = _make_soft_puff_tex()
	dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = dmat
	_dust_particles.draw_pass_1 = quad

	add_child(_dust_particles)


func _make_soft_puff_tex() -> ImageTexture:
	if _puff_tex:
		return _puff_tex
	var sz: int = 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	for y in range(sz):
		for x in range(sz):
			var d: float = Vector2(x, y).distance_to(c) / (sz * 0.48)
			var a: float = exp(-d * d * 4.2) * clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_puff_tex = ImageTexture.create_from_image(img)
	return _puff_tex


func update_spray(delta: float, aircraft_pos: Vector3, forward_dir: Vector3, speed_mps: float, terrain_h: float) -> void:
	# Automatically clear stale wake & mist on sudden scenario jump / reset (> 250m)
	if _has_prev_pos and aircraft_pos.distance_to(_prev_pos) > 250.0:
		clear_wake()
	_prev_pos = aircraft_pos
	_has_prev_pos = true

	var over_water: bool = terrain_h < -0.25
	var agl_sea: float = aircraft_pos.y
	var agl_land: float = aircraft_pos.y - terrain_h

	var sea_strength: float = 0.0
	if over_water and agl_sea > 0.5 and agl_sea < 58.0 and speed_mps > 55.0:
		var hf: float = clampf(1.0 - agl_sea / 58.0, 0.0, 1.0)
		var sf: float = clampf((speed_mps - 55.0) / 140.0, 0.0, 1.0)
		sea_strength = pow(hf, 0.72) * sf

	var on_paved_airfield: bool = false
	if GameState.world_ref:
		if GameState.world_ref.airbase and GameState.world_ref.airbase.is_point_on_airfield(aircraft_pos):
			on_paved_airfield = true
		elif GameState.world_ref.kaan and GameState.world_ref.kaan.on_carrier:
			on_paved_airfield = true

	var dust_strength: float = 0.0
	if (not over_water) and (not on_paved_airfield) and agl_land > 0.6 and agl_land < 36.0 and speed_mps > 48.0:
		var dhf: float = clampf(1.0 - agl_land / 36.0, 0.0, 1.0)
		var dsf: float = clampf((speed_mps - 48.0) / 135.0, 0.0, 1.0)
		dust_strength = pow(dhf, 0.80) * dsf

	var target_strength: float = maxf(sea_strength, dust_strength)
	_active_strength = lerpf(_active_strength, target_strength, clampf(delta * 8.0, 0.0, 1.0))

	var flat_fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3(0.0, 0.0, -1.0)
	var right: Vector3 = flat_fwd.cross(Vector3.UP).normalized()

	if sea_strength > 0.05:
		# Emit twin rooster-tail spray plumes directly below/beside KAAN's fuselage & wings so chase camera frames them
		var aft_pos := Vector3(aircraft_pos.x, 0.65, aircraft_pos.z) - flat_fwd * 4.0
		_spray_particles.global_position = aft_pos
		_spray_particles.global_rotation = Vector3(0.0, atan2(-flat_fwd.x, -flat_fwd.z), 0.0)
		_spray_particles.emitting = true
		_dust_particles.emitting = false
		var pm := _spray_particles.process_material as ParticleProcessMaterial
		if pm:
			pm.initial_velocity_min = 14.0 + sea_strength * 22.0
			pm.initial_velocity_max = 30.0 + sea_strength * 38.0
		if _wake_mat:
			_wake_mat.set_shader_parameter("spray_color", Vector3(0.95, 0.99, 1.0))

		_emit_timer += delta
		if _emit_timer >= 0.018:
			_emit_timer = 0.0
			_wake_points.push_front({
				"pos": Vector3(aircraft_pos.x, 0.55, aircraft_pos.z) + flat_fwd * 2.0,
				"right": right,
				"age": 0.0,
				"base_width": 14.0 + sea_strength * 18.0,
			})
			if _wake_points.size() > MAX_WAKE_POINTS:
				_wake_points.pop_back()
	elif dust_strength > 0.05:
		_spray_particles.emitting = false
		var dust_aft := Vector3(aircraft_pos.x, terrain_h + 0.65, aircraft_pos.z) - flat_fwd * 4.0
		_dust_particles.global_position = dust_aft
		_dust_particles.global_rotation = Vector3(0.0, atan2(-flat_fwd.x, -flat_fwd.z), 0.0)
		_dust_particles.emitting = true
		var dpm := _dust_particles.process_material as ParticleProcessMaterial
		if dpm:
			dpm.initial_velocity_min = 11.0 + dust_strength * 20.0
			dpm.initial_velocity_max = 22.0 + dust_strength * 32.0
		if _wake_mat:
			_wake_mat.set_shader_parameter("spray_color", Vector3(0.76, 0.65, 0.49))

		_emit_timer += delta
		if _emit_timer >= 0.018:
			_emit_timer = 0.0
			_wake_points.push_front({
				"pos": Vector3(aircraft_pos.x, terrain_h + 0.45, aircraft_pos.z) + flat_fwd * 2.0,
				"right": right,
				"age": 0.0,
				"base_width": 10.0 + dust_strength * 14.0,
			})
			if _wake_points.size() > MAX_WAKE_POINTS:
				_wake_points.pop_back()
	else:
		_spray_particles.emitting = false
		_dust_particles.emitting = false

	var kept: Array[Dictionary] = []
	for pt: Dictionary in _wake_points:
		pt["age"] = float(pt["age"]) + delta
		if float(pt["age"]) < WAKE_LIFETIME:
			kept.append(pt)
	_wake_points = kept

	_rebuild_wake_mesh()


func _rebuild_wake_mesh() -> void:
	_wake_imm.clear_surfaces()
	if _wake_points.size() < 2:
		return
	_wake_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = _wake_points.size()
	for i in range(count - 1):
		var a: Dictionary = _wake_points[i]
		var b: Dictionary = _wake_points[i + 1]
		var age_a: float = float(a["age"])
		var age_b: float = float(b["age"])
		var w_a: float = float(a["base_width"]) + age_a * 12.5
		var w_b: float = float(b["base_width"]) + age_b * 12.5
		var p_a: Vector3 = a["pos"] as Vector3
		var p_b: Vector3 = b["pos"] as Vector3
		var r_a: Vector3 = a["right"] as Vector3
		var r_b: Vector3 = b["right"] as Vector3
		var v_a: float = float(i) / float(count - 1)
		var v_b: float = float(i + 1) / float(count - 1)

		var al: Vector3 = p_a - r_a * w_a
		var ar: Vector3 = p_a + r_a * w_a
		var bl: Vector3 = p_b - r_b * w_b
		var br: Vector3 = p_b + r_b * w_b

		_wake_imm.surface_set_uv(Vector2(0.0, v_a))
		_wake_imm.surface_add_vertex(al)
		_wake_imm.surface_set_uv(Vector2(1.0, v_a))
		_wake_imm.surface_add_vertex(ar)
		_wake_imm.surface_set_uv(Vector2(0.0, v_b))
		_wake_imm.surface_add_vertex(bl)

		_wake_imm.surface_set_uv(Vector2(1.0, v_a))
		_wake_imm.surface_add_vertex(ar)
		_wake_imm.surface_set_uv(Vector2(1.0, v_b))
		_wake_imm.surface_add_vertex(br)
		_wake_imm.surface_set_uv(Vector2(0.0, v_b))
		_wake_imm.surface_add_vertex(bl)
	_wake_imm.surface_end()
