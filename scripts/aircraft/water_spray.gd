class_name WaterSprayEffect
extends Node3D

const MAX_WAKE_POINTS: int = 56
const WAKE_LIFETIME: float = 4.5

var _wake_points: Array[Dictionary] = []
var _wake_mesh_inst: MeshInstance3D = null
var _wake_imm: ImmediateMesh = null
var _wake_mat: ShaderMaterial = null
var _spray_particles: GPUParticles3D = null
var _emit_timer: float = 0.0
var _active_strength: float = 0.0


func _ready() -> void:
	_setup_wake_ribbon()
	_setup_spray_particles()


func _setup_wake_ribbon() -> void:
	_wake_imm = ImmediateMesh.new()
	_wake_mat = ShaderMaterial.new()
	_wake_mat.shader = load("res://shaders/water_spray.gdshader") as Shader
	_wake_mat.set_shader_parameter("age_fade", 1.0)

	_wake_mesh_inst = MeshInstance3D.new()
	_wake_mesh_inst.name = "SeaWakeRibbon"
	_wake_mesh_inst.mesh = _wake_imm
	_wake_mesh_inst.material_override = _wake_mat
	_wake_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wake_mesh_inst)


func _setup_spray_particles() -> void:
	_spray_particles = GPUParticles3D.new()
	_spray_particles.name = "SeaMistParticles"
	_spray_particles.amount = 280
	_spray_particles.lifetime = 1.35
	_spray_particles.explosiveness = 0.0
	_spray_particles.emitting = false
	_spray_particles.local_coords = false

	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 58.0
	pmat.initial_velocity_min = 12.0
	pmat.initial_velocity_max = 36.0
	pmat.gravity = Vector3(0.0, -18.0, 0.0)
	pmat.scale_min = 2.8
	pmat.scale_max = 7.5
	pmat.color = Color(0.88, 0.95, 0.99, 0.55)
	_spray_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(3.2, 3.2)
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_color = Color(0.92, 0.97, 1.0, 0.45)
	smat.albedo_texture = _make_soft_puff_tex()
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = smat
	_spray_particles.draw_pass_1 = quad

	add_child(_spray_particles)


func _make_soft_puff_tex() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(c) / (sz * 0.48)
			var a := exp(-d * d * 4.2) * clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func update_spray(delta: float, aircraft_pos: Vector3, forward_dir: Vector3, speed_mps: float, terrain_h: float) -> void:
	var over_water := terrain_h < -0.25
	var agl_sea := aircraft_pos.y
	var target_strength := 0.0
	if over_water and agl_sea > 0.5 and agl_sea < 58.0 and speed_mps > 55.0:
		var height_factor := clampf(1.0 - agl_sea / 58.0, 0.0, 1.0)
		var speed_factor := clampf((speed_mps - 55.0) / 140.0, 0.0, 1.0)
		target_strength = pow(height_factor, 0.75) * speed_factor

	_active_strength = lerpf(_active_strength, target_strength, clampf(delta * 8.0, 0.0, 1.0))

	if target_strength > 0.05:
		var flat_fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
		if flat_fwd.length_squared() < 0.01:
			flat_fwd = Vector3(0.0, 0.0, -1.0)
		var right := flat_fwd.cross(Vector3.UP).normalized()

		_spray_particles.global_position = Vector3(aircraft_pos.x, 0.4, aircraft_pos.z) - flat_fwd * 4.0
		_spray_particles.emitting = true
		var pm := _spray_particles.process_material as ParticleProcessMaterial
		if pm:
			pm.initial_velocity_min = 10.0 + target_strength * 22.0
			pm.initial_velocity_max = 22.0 + target_strength * 38.0

		_emit_timer += delta
		if _emit_timer >= 0.045:
			_emit_timer = 0.0
			_wake_points.push_front({
				"pos": Vector3(aircraft_pos.x, 0.25, aircraft_pos.z),
				"right": right,
				"age": 0.0,
				"base_width": 8.0 + target_strength * 14.0,
			})
			if _wake_points.size() > MAX_WAKE_POINTS:
				_wake_points.pop_back()
	else:
		_spray_particles.emitting = false

	# Age and prune wake points
	var kept: Array[Dictionary] = []
	for pt in _wake_points:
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
	var count := _wake_points.size()
	for i in range(count - 1):
		var a := _wake_points[i]
		var b := _wake_points[i + 1]
		var age_a := float(a["age"])
		var age_b := float(b["age"])
		var w_a: float = float(a["base_width"]) + age_a * 11.5
		var w_b: float = float(b["base_width"]) + age_b * 11.5
		var p_a: Vector3 = a["pos"]
		var p_b: Vector3 = b["pos"]
		var r_a: Vector3 = a["right"]
		var r_b: Vector3 = b["right"]
		var v_a := float(i) / float(count - 1)
		var v_b := float(i + 1) / float(count - 1)

		var al := p_a - r_a * w_a
		var ar := p_a + r_a * w_a
		var bl := p_b - r_b * w_b
		var br := p_b + r_b * w_b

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
