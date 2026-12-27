class_name EnemyMissile
extends Node3D

const MAX_TRAIL_PTS: int = 96

var target: Node3D = null
var velocity: Vector3 = Vector3.ZERO
var speed: float = 260.0
var max_speed: float = 640.0
var accel: float = 260.0
var max_turn_rate: float = 2.15
var lifetime: float = 12.0
var age: float = 0.0
var _armed_delay: float = 0.40
var _spoofed: bool = false
var _spoof_dir: Vector3 = Vector3.ZERO
var _smoke: GPUParticles3D = null
var _motor_light: OmniLight3D = null
var _trail_pts: Array[Vector3] = []
var _trail_imm: ImmediateMesh = null
var _trail_inst: MeshInstance3D = null
var _trail_timer: float = 0.0


func _ready() -> void:
	if not GameState.active_enemy_missiles.has(self):
		GameState.active_enemy_missiles.append(self)
	_setup_visuals()
	_setup_smoke()
	_setup_trail()


func _exit_tree() -> void:
	GameState.active_enemy_missiles.erase(self)


func _setup_visuals() -> void:
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.09
	body_mesh.bottom_radius = 0.11
	body_mesh.height = 3.1
	body_mesh.radial_segments = 10

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.84, 0.85, 0.86)
	body_mat.metallic = 0.35
	body_mat.roughness = 0.38

	var body_inst := MeshInstance3D.new()
	body_inst.mesh = body_mesh
	body_inst.material_override = body_mat
	body_inst.rotation_degrees.x = 90.0
	body_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body_inst)

	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius = 0.02
	flame_mesh.bottom_radius = 0.24
	flame_mesh.height = 1.8
	flame_mesh.radial_segments = 10

	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.65, 0.20)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.50, 0.14)
	flame_mat.emission_energy_multiplier = 6.0

	var flame_inst := MeshInstance3D.new()
	flame_inst.mesh = flame_mesh
	flame_inst.material_override = flame_mat
	flame_inst.rotation_degrees.x = -90.0
	flame_inst.position = Vector3(0.0, 0.0, 2.3)
	flame_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame_inst)

	_motor_light = OmniLight3D.new()
	_motor_light.position = Vector3(0.0, 0.0, 2.1)
	_motor_light.light_color = Color(1.0, 0.58, 0.18)
	_motor_light.light_energy = 7.0
	_motor_light.omni_range = 36.0
	_motor_light.shadow_enabled = false
	add_child(_motor_light)


func _setup_smoke() -> void:
	_smoke = GPUParticles3D.new()
	_smoke.position = Vector3(0.0, 0.0, 2.2)
	_smoke.amount = 140
	_smoke.lifetime = 2.4
	_smoke.emitting = false
	_smoke.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 8.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.0
	pm.scale_min = 1.0
	pm.scale_max = 3.2
	pm.color = Color(0.92, 0.90, 0.88, 0.68)
	_smoke.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.95, 0.92, 0.90, 0.55)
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
	_trail_inst.name = "EnemyMissileContrail"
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
	velocity = carrier_vel + (-start_basis.z) * 55.0
	speed = maxf(230.0, velocity.length())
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

	if not _spoofed and age > _armed_delay and target != null and is_instance_valid(target):
		var kaan: KaanAircraft = target as KaanAircraft
		var now_s: float = float(Time.get_ticks_msec()) * 0.001
		var flare_active: bool = kaan != null and (now_s - kaan.last_flare_time) < 3.2

		var to_t: Vector3 = target.global_position - prev_pos
		var dist: float = to_t.length()
		var los_dir: Vector3 = to_t / maxf(0.01, dist)
		var t_vel: Vector3 = kaan.linear_velocity if kaan != null else Vector3.ZERO
		var t_vel_dir: Vector3 = t_vel.normalized() if t_vel.length_squared() > 10.0 else (-target.global_transform.basis.z)
		var g_load: float = kaan.g_load if kaan != null else 1.0
		var aspect_dot: float = absf(los_dir.dot(t_vel_dir))
		var orthogonal: bool = aspect_dot < 0.78
		var recent_flares: int = kaan.get_recent_flare_count(2.8) if (kaan != null and kaan.has_method("get_recent_flare_count")) else 0
		var flare_spoof: bool = flare_active and (absf(g_load) > 3.2 or aspect_dot < 0.90 or recent_flares >= 2)
		var break_turn_spoof: bool = g_load > 6.5 and orthogonal and dist < 2400.0

		if flare_spoof or break_turn_spoof:
			_spoofed = true
			var side_sign: float = 1.0 if randf() > 0.5 else -1.0
			var decoy_off: Vector3 = global_transform.basis.x * (0.45 * side_sign) - Vector3.UP * 0.38
			_spoof_dir = (fwd + decoy_off).normalized()
			GameState.notify("FÜZE ALDATILDI!", "Karşı tedbir etkili — düşman füzesi ıskaladı!", Color(0.32, 0.95, 0.52))
		else:
			var t_go: float = dist / maxf(200.0, speed)
			var aim_pos: Vector3 = target.global_position + t_vel * minf(t_go, 1.25)
			var desired_dir: Vector3 = (aim_pos - prev_pos).normalized()
			var dot_v: float = clampf(fwd.dot(desired_dir), -1.0, 1.0)
			var ang: float = acos(dot_v)
			if ang > 0.002:
				var axis: Vector3 = fwd.cross(desired_dir)
				if axis.length_squared() > 0.00001:
					var step_ang: float = minf(ang, max_turn_rate * delta)
					fwd = fwd.rotated(axis.normalized(), step_ang).normalized()
	elif _spoofed:
		var dot_s: float = clampf(fwd.dot(_spoof_dir), -1.0, 1.0)
		var ang_s: float = acos(dot_s)
		if ang_s > 0.002:
			var axis_s: Vector3 = fwd.cross(_spoof_dir)
			if axis_s.length_squared() > 0.00001:
				fwd = fwd.rotated(axis_s.normalized(), minf(ang_s, max_turn_rate * 0.7 * delta)).normalized()

	look_at(prev_pos + fwd, Vector3.UP)
	velocity = fwd * speed
	var next_pos: Vector3 = prev_pos + velocity * delta
	global_position = next_pos

	_update_trail(delta)

	# Segment proximity check (prevents tunneling at high closing speeds)
	if not _spoofed and age > _armed_delay and target != null and is_instance_valid(target):
		var seg: Vector3 = next_pos - prev_pos
		var t_seg: float = clampf((target.global_position - prev_pos).dot(seg) / maxf(0.001, seg.length_squared()), 0.0, 1.0)
		var closest_p: Vector3 = prev_pos + seg * t_seg
		if closest_p.distance_to(target.global_position) < 22.0:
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
		var alpha: float = head_fade * tail_fade * 0.80
		var width: float = lerpf(0.11, 0.42, frac)
		var col := Color(0.96, 0.96, 0.98, alpha)

		_trail_imm.surface_set_color(col)
		_trail_imm.surface_add_vertex(p - side * width)
		_trail_imm.surface_set_color(col)
		_trail_imm.surface_add_vertex(p + side * width)
	_trail_imm.surface_end()


func _detonate(hit_target: bool) -> void:
	GameState.active_enemy_missiles.erase(self)
	var p: Vector3 = global_position
	if hit_target and target != null and is_instance_valid(target) and target.has_method("apply_combat_damage"):
		target.apply_combat_damage(35.0)
	if GameState.aircraft_ref and GameState.aircraft_ref.vfx_controller:
		GameState.aircraft_ref.vfx_controller.spawn_explosion(p, 1.25 if hit_target else 0.85)
	if GameState.aircraft_ref:
		AudioManager.play_delayed_explosion(p, GameState.aircraft_ref.global_position, 1.0 if hit_target else 0.7)
	queue_free()
