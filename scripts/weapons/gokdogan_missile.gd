class_name GokdoganMissile
extends Node3D

const MAX_TRAIL_PTS: int = 96

@export var is_bozdogan: bool = false

var target: Node3D = null
var velocity: Vector3 = Vector3.ZERO
var speed: float = 280.0
var max_speed: float = 820.0
var accel: float = 420.0
var max_turn_rate: float = 2.6
var lifetime: float = 16.0
var age: float = 0.0
var _armed_delay: float = 0.35
var _smoke: GPUParticles3D = null
var _motor_light: OmniLight3D = null
var _trail_pts: Array[Vector3] = []
var _trail_imm: ImmediateMesh = null
var _trail_inst: MeshInstance3D = null
var _trail_timer: float = 0.0


func _ready() -> void:
	if is_bozdogan:
		max_turn_rate = 5.2
		max_speed = 880.0
		accel = 560.0
		lifetime = 11.0
		_armed_delay = 0.16
	_setup_motor_light()
	_setup_smoke()
	_setup_trail()


func _setup_motor_light() -> void:
	_motor_light = OmniLight3D.new()
	_motor_light.position = Vector3(0.0, 0.0, 1.8)
	_motor_light.light_color = Color(1.0, 0.72, 0.28) if is_bozdogan else Color(1.0, 0.58, 0.22)
	_motor_light.light_energy = 9.0 if is_bozdogan else 4.2
	_motor_light.omni_range = 44.0 if is_bozdogan else 26.0
	_motor_light.shadow_enabled = false
	add_child(_motor_light)

	if is_bozdogan:
		var flame_mesh := CylinderMesh.new()
		flame_mesh.top_radius = 0.02
		flame_mesh.bottom_radius = 0.22
		flame_mesh.height = 1.6
		flame_mesh.radial_segments = 10
		var flame_mat := StandardMaterial3D.new()
		flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame_mat.albedo_color = Color(1.0, 0.78, 0.32)
		flame_mat.emission_enabled = true
		flame_mat.emission = Color(1.0, 0.65, 0.20)
		flame_mat.emission_energy_multiplier = 7.5
		var flame_inst := MeshInstance3D.new()
		flame_inst.mesh = flame_mesh
		flame_inst.material_override = flame_mat
		flame_inst.rotation_degrees.x = -90.0
		flame_inst.position = Vector3(0.0, 0.0, 2.2)
		flame_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flame_inst)


func _setup_smoke() -> void:
	_smoke = GPUParticles3D.new()
	_smoke.position = Vector3(0.0, 0.0, 2.2)
	_smoke.amount = 160
	_smoke.lifetime = 2.2
	_smoke.emitting = false
	_smoke.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 8.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.0
	pm.scale_min = 0.9
	pm.scale_max = 2.8
	pm.color = Color(0.95, 0.94, 0.92, 0.72) if is_bozdogan else Color(0.92, 0.92, 0.94, 0.65)
	_smoke.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.94, 0.94, 0.96, 0.55)
	m.albedo_texture = _make_soft_puff_tex()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	_smoke.draw_pass_1 = q
	add_child(_smoke)


func _setup_trail() -> void:
	_trail_imm = ImmediateMesh.new()
	var tmat := StandardMaterial3D.new()
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	tmat.vertex_color_use_as_albedo = true

	_trail_inst = MeshInstance3D.new()
	_trail_inst.name = "MissileContrail"
	_trail_inst.mesh = _trail_imm
	_trail_inst.material_override = tmat
	_trail_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_inst.top_level = true
	add_child(_trail_inst)
	_trail_inst.global_transform = Transform3D.IDENTITY


func _make_soft_puff_tex() -> ImageTexture:
	var sz: int = 64
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	for y in range(sz):
		for x in range(sz):
			var d: float = Vector2(x, y).distance_to(c) / (sz * 0.48)
			var a: float = exp(-d * d * 4.0) * clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func launch(start_pos: Vector3, start_basis: Basis, carrier_vel: Vector3, lock_target: Node3D) -> void:
	global_position = start_pos
	global_transform.basis = start_basis
	target = lock_target
	velocity = carrier_vel + (-start_basis.z) * (65.0 if is_bozdogan else 45.0)
	speed = maxf(250.0 if is_bozdogan else 240.0, velocity.length())
	_trail_pts.clear()
	_trail_pts.append(start_pos + start_basis.z * 2.0)
	_trail_timer = 0.0


func _physics_process(delta: float) -> void:
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return
	age += delta
	if age >= lifetime:
		_detonate(false)
		return
	if _smoke and is_instance_valid(_smoke):
		_smoke.emitting = age >= 0.40

	speed = minf(max_speed, speed + accel * delta)
	var fwd: Vector3 = (-global_transform.basis.z).normalized()
	var prev_pos: Vector3 = global_position

	if age > _armed_delay and target != null and is_instance_valid(target):
		var t_vel: Vector3 = Vector3.ZERO
		if target is TargetDrone:
			t_vel = (target as TargetDrone).velocity
		var to_t: Vector3 = target.global_position - prev_pos
		var dist: float = to_t.length()
		if dist < 26.0:
			_detonate(true)
			return
		# Lead pursuit guidance
		var t_go: float = dist / maxf(200.0, speed)
		var aim_pos: Vector3 = target.global_position + t_vel * minf(t_go, 1.5)
		var desired_dir: Vector3 = (aim_pos - prev_pos).normalized()
		var dot_v: float = clampf(fwd.dot(desired_dir), -1.0, 1.0)
		var ang: float = acos(dot_v)
		if ang > 0.002:
			var axis: Vector3 = fwd.cross(desired_dir)
			if axis.length_squared() > 0.00001:
				var step_ang: float = minf(ang, max_turn_rate * delta)
				fwd = fwd.rotated(axis.normalized(), step_ang).normalized()
		look_at(prev_pos + fwd, Vector3.UP)

	velocity = fwd * speed
	var next_pos: Vector3 = prev_pos + velocity * delta
	global_position = next_pos

	_update_trail(delta)

	# Swept segment proximity check so high-closing-speed WVR shots never tunnel
	if age > _armed_delay and target != null and is_instance_valid(target):
		var seg: Vector3 = next_pos - prev_pos
		var t_seg: float = clampf((target.global_position - prev_pos).dot(seg) / maxf(0.001, seg.length_squared()), 0.0, 1.0)
		var closest_p: Vector3 = prev_pos + seg * t_seg
		if closest_p.distance_to(target.global_position) < 26.0:
			_detonate(true)
			return

	# Terrain / sea hit check
	if next_pos.y < 0.0:
		_detonate(false)
		return
	if GameState.world_ref and GameState.world_ref.terrain:
		var th: float = GameState.world_ref.terrain.get_height_at(next_pos.x, next_pos.z)
		if next_pos.y <= th:
			_detonate(false)


func _update_trail(delta: float) -> void:
	if _trail_imm == null or _trail_inst == null:
		return
	var nozzle_pos: Vector3 = global_position + global_transform.basis.z * 2.0
	_trail_timer += delta
	var need_pt: bool = _trail_pts.is_empty() or _trail_timer >= 0.014 or nozzle_pos.distance_to(_trail_pts[0]) >= 2.2
	if need_pt:
		_trail_timer = 0.0
		_trail_pts.push_front(nozzle_pos)
		if _trail_pts.size() > MAX_TRAIL_PTS:
			_trail_pts.pop_back()

	_trail_inst.global_transform = Transform3D.IDENTITY
	_trail_imm.clear_surfaces()
	var n: int = _trail_pts.size()
	if n < 2:
		return

	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	var cam_pos: Vector3 = cam.global_position if cam else Vector3.ZERO

	_trail_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(n):
		var p: Vector3 = _trail_pts[i]
		var p_prev: Vector3 = _trail_pts[maxi(0, i - 1)]
		var p_next: Vector3 = _trail_pts[mini(n - 1, i + 1)]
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
		var head_fade: float = clampf(frac * 14.0, 0.25, 1.0)
		var tail_fade: float = pow(1.0 - frac, 1.25)
		var alpha: float = head_fade * tail_fade * 0.82
		var width: float = lerpf(0.11, 0.42, frac)
		var col := Color(0.97, 0.98, 1.0, alpha)

		_trail_imm.surface_set_color(col)
		_trail_imm.surface_add_vertex(p - side * width)
		_trail_imm.surface_set_color(col)
		_trail_imm.surface_add_vertex(p + side * width)
	_trail_imm.surface_end()


func _detonate(hit_target: bool) -> void:
	var p: Vector3 = global_position
	if hit_target and target != null and is_instance_valid(target) and target.has_method("take_damage"):
		target.take_damage(150.0)
	else:
		if GameState.aircraft_ref and GameState.aircraft_ref.vfx_controller:
			GameState.aircraft_ref.vfx_controller.spawn_explosion(p, 1.0)
		if GameState.aircraft_ref:
			AudioManager.play_delayed_explosion(p, GameState.aircraft_ref.global_position, 0.9)
	queue_free()
