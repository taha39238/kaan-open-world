class_name GokdoganMissile
extends Node3D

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


func _ready() -> void:
	_setup_smoke()


func _setup_smoke() -> void:
	_smoke = GPUParticles3D.new()
	_smoke.amount = 160
	_smoke.lifetime = 2.2
	_smoke.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 8.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.0
	pm.scale_min = 0.9
	pm.scale_max = 2.8
	pm.color = Color(0.92, 0.92, 0.94, 0.65)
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


func _make_soft_puff_tex() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(c) / (sz * 0.48)
			var a := exp(-d * d * 4.0) * clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func launch(start_pos: Vector3, start_basis: Basis, carrier_vel: Vector3, lock_target: Node3D) -> void:
	global_position = start_pos
	global_transform.basis = start_basis
	target = lock_target
	velocity = carrier_vel + (-start_basis.z) * 45.0
	speed = maxf(240.0, velocity.length())


func _physics_process(delta: float) -> void:
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return
	age += delta
	if age >= lifetime:
		_detonate(false)
		return

	speed = minf(max_speed, speed + accel * delta)
	var fwd := -global_transform.basis.z

	if age > _armed_delay and target and is_instance_valid(target):
		var t_vel := Vector3.ZERO
		if target is TargetDrone:
			t_vel = (target as TargetDrone).velocity
		var to_t := target.global_position - global_position
		var dist := to_t.length()
		if dist < 24.0:
			_detonate(true)
			return
		# Lead pursuit guidance
		var t_go := dist / maxf(200.0, speed)
		var aim_pos := target.global_position + t_vel * minf(t_go, 1.5)
		var desired_dir := (aim_pos - global_position).normalized()
		var dot := clampf(fwd.dot(desired_dir), -1.0, 1.0)
		var ang := acos(dot)
		if ang > 0.002:
			var axis := fwd.cross(desired_dir)
			if axis.length_squared() > 0.00001:
				axis = axis.normalized()
				var step_ang := minf(ang, max_turn_rate * delta)
				fwd = fwd.rotated(axis, step_ang).normalized()
		look_at(global_position + fwd, Vector3.UP)

	velocity = fwd * speed
	global_position += velocity * delta

	# Terrain / sea hit check
	if global_position.y < 0.0:
		_detonate(false)
		return
	if GameState.world_ref and GameState.world_ref.terrain:
		var th: float = GameState.world_ref.terrain.get_height_at(global_position.x, global_position.z)
		if global_position.y <= th:
			_detonate(false)


func _detonate(hit_target: bool) -> void:
	var p := global_position
	if hit_target and target and is_instance_valid(target) and target.has_method("take_damage"):
		target.take_damage(150.0)
	else:
		if GameState.aircraft_ref and GameState.aircraft_ref.vfx_controller:
			GameState.aircraft_ref.vfx_controller.spawn_explosion(p, 1.0)
		if GameState.aircraft_ref:
			AudioManager.play_delayed_explosion(p, GameState.aircraft_ref.global_position, 0.9)
	queue_free()
