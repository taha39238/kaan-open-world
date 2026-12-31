class_name AircraftCamera
extends Camera3D

enum Mode {
	COCKPIT,
	CHASE,
	TAIL_CLOSE,
	WING_CINEMATIC,
	ORBIT,
}

const MODE_NAMES: Array[String] = [
	"KOKPİT",
	"TAKİP",
	"ART YAKICI",
	"KANAT SİNEMATİK",
	"SERBEST YÖRÜNGE",
]

var mode: int = Mode.CHASE
var target_aircraft: Node3D = null
var cockpit_anchor: Node3D = null
var missile_target: Node3D = null
var missile_cam_active: bool = false

var _chase_pos: Vector3 = Vector3.ZERO
var _chase_look: Vector3 = Vector3.ZERO
var _cam_up: Vector3 = Vector3.UP
var _initialized: bool = false

var _trauma: float = 0.0
var _shake_time: float = 0.0
var _orbit_yaw: float = 0.55
var _orbit_pitch: float = 0.22
var _orbit_dist: float = 24.0
var _cockpit_look_yaw: float = 0.0
var _cockpit_look_pitch: float = -0.05
var _free_looking: bool = false
var _gp_free_looking: bool = false
var _gp_look_return_timer: float = 0.0
var _gp_cockpit_used: bool = false
var _free_yaw: float = 0.0
var _free_pitch: float = 0.12
var _crash_active: bool = false
var _crash_orbit_angle: float = 0.45


func _ready() -> void:
	far = 85000.0
	near = 0.05
	fov = 63.0
	current = true


func is_free_looking() -> bool:
	return _free_looking or _gp_free_looking


func bind_aircraft(aircraft: Node3D, anchor: Node3D) -> void:
	target_aircraft = aircraft
	cockpit_anchor = anchor
	_initialized = false
	snap_immediately()


func snap_immediately() -> void:
	if target_aircraft == null:
		return
	var basis := target_aircraft.global_transform.basis
	var pos := target_aircraft.global_position
	_cam_up = basis.y.normalized()
	_free_yaw = 0.0
	_free_pitch = 0.10
	_gp_free_looking = false
	_gp_look_return_timer = 0.0
	_gp_cockpit_used = false
	_crash_active = false
	missile_cam_active = false
	_chase_pos = pos + basis.z * 16.5 + basis.y * 2.95
	_chase_look = pos - basis.z * 18.0 + basis.y * 0.9
	_initialized = true
	_update_transform(0.016, {})


func cycle_mode() -> int:
	missile_cam_active = false
	mode = (mode + 1) % MODE_NAMES.size()
	if mode == Mode.COCKPIT:
		_cockpit_look_yaw = 0.0
		_cockpit_look_pitch = -0.05
	return mode


func set_mode(new_mode: int) -> void:
	missile_cam_active = false
	mode = clampi(new_mode, 0, MODE_NAMES.size() - 1)


func get_mode_name() -> String:
	if _crash_active:
		return "ENKAZ KAMERASI"
	if missile_cam_active and is_instance_valid(missile_target):
		return "FÜZE KAMERASI"
	return MODE_NAMES[mode]


func is_cockpit_view() -> bool:
	return (not _crash_active) and (not missile_cam_active) and (mode == Mode.COCKPIT)


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_photo_mode or GameState.is_paused:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_free_looking = mb.pressed
		elif mode == Mode.ORBIT:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				_orbit_dist = clampf(_orbit_dist * 0.9, 10.0, 95.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				_orbit_dist = clampf(_orbit_dist * 1.1, 10.0, 95.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mode == Mode.ORBIT and (_free_looking or GameState.control_mode != GameState.ControlMode.MOUSE_AIM):
			_orbit_yaw -= mm.relative.x * 0.005
			_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * 0.004, -0.75, 1.25)
		elif mode == Mode.COCKPIT and _free_looking:
			_cockpit_look_yaw = clampf(_cockpit_look_yaw - mm.relative.x * 0.0045, -1.9, 1.9)
			_cockpit_look_pitch = clampf(_cockpit_look_pitch - mm.relative.y * 0.0045, -0.55, 1.20)
		elif mode == Mode.CHASE and _free_looking:
			_free_yaw -= mm.relative.x * 0.005
			_free_pitch = clampf(_free_pitch + mm.relative.y * 0.004, -0.45, 1.15)


func update_camera(delta: float, telemetry: Dictionary) -> void:
	if GameState.is_photo_mode:
		return
	if target_aircraft == null or not is_instance_valid(target_aircraft):
		return
	if not _initialized:
		snap_immediately()
	_update_transform(delta, telemetry)


func _update_transform(delta: float, telemetry: Dictionary) -> void:
	_shake_time += delta * 28.0
	_trauma = maxf(0.0, _trauma - delta * 1.45)

	var ab_active: bool = bool(telemetry.get("ab_active", false))
	var mach: float = float(telemetry.get("mach", 0.5))
	var aoa_deg: float = float(telemetry.get("aoa_deg", 0.0))
	var g_load: float = float(telemetry.get("g_load", 1.0))
	var crashed: bool = bool(telemetry.get("crashed", false))

	var buffet: float = 0.0
	if absf(aoa_deg) > 19.0:
		buffet += clampf((absf(aoa_deg) - 19.0) / 16.0, 0.0, 0.25)
	if mach > 0.96 and mach < 1.04:
		buffet += 0.08
	if ab_active:
		buffet += 0.045
	var total_shake: float = clampf(_trauma * _trauma + buffet * 0.25, 0.0, 0.85)

	var gp_look: Vector2 = GameState.get_gamepad_look_axis()
	if gp_look.length() > 0.01:
		_gp_free_looking = true
		_gp_look_return_timer = 0.65
		if mode == Mode.ORBIT:
			_orbit_yaw -= gp_look.x * 2.2 * delta
			_orbit_pitch = clampf(_orbit_pitch + gp_look.y * 1.6 * delta, -0.75, 1.25)
		elif mode == Mode.COCKPIT:
			_gp_cockpit_used = true
			_cockpit_look_yaw = clampf(_cockpit_look_yaw - gp_look.x * 2.4 * delta, -1.9, 1.9)
			_cockpit_look_pitch = clampf(_cockpit_look_pitch - gp_look.y * 1.8 * delta, -0.55, 1.20)
		elif mode == Mode.CHASE:
			_free_yaw -= gp_look.x * 2.4 * delta
			_free_pitch = clampf(_free_pitch + gp_look.y * 1.6 * delta, -0.45, 1.15)
	elif _gp_look_return_timer > 0.0:
		_gp_look_return_timer = maxf(0.0, _gp_look_return_timer - delta)
		if _gp_look_return_timer <= 0.0:
			_gp_free_looking = false

	var ac_pos: Vector3 = target_aircraft.global_position

	if crashed:
		missile_cam_active = false
		if not _crash_active:
			_crash_active = true
			var delta_v: Vector3 = global_position - ac_pos
			_crash_orbit_angle = atan2(delta_v.x, delta_v.z) if delta_v.length_squared() > 1.0 else 0.45
		_crash_orbit_angle += delta * 0.26

		var ground_h: float = 0.0
		if GameState.world_ref and GameState.world_ref.terrain:
			ground_h = maxf(0.0, GameState.world_ref.terrain.get_height_at(ac_pos.x, ac_pos.z))
		var focus := Vector3(ac_pos.x, maxf(ac_pos.y, ground_h) + 10.0, ac_pos.z)
		var desired_crash_pos := focus + Vector3(sin(_crash_orbit_angle) * 46.0, 18.0, cos(_crash_orbit_angle) * 46.0)
		if GameState.world_ref and GameState.world_ref.terrain:
			var cam_floor: float = maxf(0.0, GameState.world_ref.terrain.get_height_at(desired_crash_pos.x, desired_crash_pos.z)) + 6.0
			desired_crash_pos.y = maxf(desired_crash_pos.y, cam_floor)
		desired_crash_pos.y = maxf(desired_crash_pos.y, 6.0)

		near = 0.25
		global_position = global_position.lerp(desired_crash_pos, clampf(delta * 2.8, 0.0, 1.0))
		look_at(focus, Vector3.UP)
		fov = lerpf(fov, 54.0, clampf(delta * 3.0, 0.0, 1.0))
		if total_shake > 0.001:
			var c_amp: float = total_shake * 0.032
			rotate_object_local(Vector3.RIGHT, sin(_shake_time * 1.3) * c_amp)
			rotate_object_local(Vector3.UP, cos(_shake_time * 1.7) * c_amp)
		return
	else:
		_crash_active = false

	if missile_cam_active and is_instance_valid(missile_target):
		var m_basis := missile_target.global_transform.basis
		var m_pos := missile_target.global_position
		var cam_p := m_pos + m_basis.z * 6.8 + m_basis.y * 1.6
		global_position = global_position.lerp(cam_p, clampf(delta * 14.0, 0.0, 1.0))
		look_at(m_pos - m_basis.z * 12.0, m_basis.y)
		fov = lerpf(fov, 62.0, delta * 6.0)
		return
	else:
		missile_cam_active = false

	var ac_basis := target_aircraft.global_transform.basis
	var fwd := -ac_basis.z
	var up := ac_basis.y
	var right := ac_basis.x

	if mode == Mode.COCKPIT and is_instance_valid(cockpit_anchor):
		near = 0.04
		if _gp_cockpit_used and not _free_looking and not _gp_free_looking:
			_cockpit_look_yaw = lerpf(_cockpit_look_yaw, 0.0, clampf(delta * 6.5, 0.0, 1.0))
			_cockpit_look_pitch = lerpf(_cockpit_look_pitch, -0.05, clampf(delta * 6.5, 0.0, 1.0))
			if absf(_cockpit_look_yaw) < 0.005 and absf(_cockpit_look_pitch + 0.05) < 0.005:
				_gp_cockpit_used = false
		var eye_pos := cockpit_anchor.global_position
		var g_sag := clampf((g_load - 1.0) * 0.008, -0.02, 0.05)
		eye_pos -= up * g_sag
		global_position = eye_pos
		var look_basis := ac_basis.rotated(up, _cockpit_look_yaw)
		look_basis = look_basis.rotated(look_basis.x, _cockpit_look_pitch - 0.055)
		global_transform.basis = look_basis
		var target_fov := 68.0 + (4.5 if ab_active else 0.0)
		fov = lerpf(fov, target_fov, clampf(delta * 5.0, 0.0, 1.0))
	elif mode == Mode.CHASE:
		near = 0.25
		var speed_mps: float = float(telemetry.get("tas_mps", 160.0))
		var dist := lerpf(14.8, 18.2, clampf((speed_mps - 100.0) / 350.0, 0.0, 1.0))
		var g_offset := clampf((g_load - 1.0) * 0.22, -0.45, 1.55)

		if not is_free_looking():
			_free_yaw = lerpf(_free_yaw, 0.0, clampf(delta * 8.0, 0.0, 1.0))
			_free_pitch = lerpf(_free_pitch, 0.10, clampf(delta * 8.0, 0.0, 1.0))

		# Singularity-free smooth horizon/aircraft up tracking (never flips upside down in loops!)
		var horiz_factor := clampf(1.0 - absf(fwd.y), 0.0, 1.0)
		var target_up := up.lerp(Vector3.UP, 0.32 * horiz_factor).normalized()
		if _cam_up.dot(target_up) < -0.5:
			target_up = up
		_cam_up = _cam_up.lerp(target_up, clampf(delta * 4.8, 0.0, 1.0)).normalized()

		var desired_pos := ac_pos
		var desired_look := ac_pos + fwd * 18.0 + up * 0.9
		if is_free_looking() or absf(_free_yaw) > 0.015:
			var free_b := ac_basis.rotated(up, _free_yaw)
			free_b = free_b.rotated(free_b.x, -_free_pitch)
			desired_pos = ac_pos + free_b.z * dist + free_b.y * (1.8 + g_offset * 0.4)
			desired_look = ac_pos + up * 0.5
		else:
			desired_pos = ac_pos - fwd * dist + up * (2.65 + g_offset)

		if GameState.world_ref and GameState.world_ref.terrain:
			var floor_y := maxf(0.0, GameState.world_ref.terrain.get_height_at(desired_pos.x, desired_pos.z)) + 2.0
			desired_pos.y = maxf(desired_pos.y, floor_y)

		_chase_pos = _chase_pos.lerp(desired_pos, clampf(delta * 11.5, 0.0, 1.0))
		_chase_look = _chase_look.lerp(desired_look, clampf(delta * 15.0, 0.0, 1.0))
		global_position = _chase_pos

		var look_dir := (_chase_look - global_position).normalized()
		var ortho_up := (_cam_up - look_dir * _cam_up.dot(look_dir)).normalized()
		if ortho_up.length_squared() < 0.01:
			ortho_up = up
		look_at(_chase_look, ortho_up)

		var target_fov := 63.0 + (12.0 if ab_active else 0.0) + clampf((mach - 0.8) * 8.0, 0.0, 8.0)
		fov = lerpf(fov, target_fov, clampf(delta * 4.5, 0.0, 1.0))
	elif mode == Mode.TAIL_CLOSE:
		near = 0.15
		var desired_pos := ac_pos - fwd * 16.8 + up * 2.10
		global_position = desired_pos
		look_at(ac_pos - fwd * 2.8 + up * 0.25, up.lerp(Vector3.UP, 0.25).normalized())
		fov = lerpf(fov, 66.0 if ab_active else 58.0, clampf(delta * 6.0, 0.0, 1.0))
	elif mode == Mode.WING_CINEMATIC:
		near = 0.15
		global_position = ac_pos + right * 9.8 - fwd * 7.2 + up * 2.5
		look_at(ac_pos + fwd * 1.5 + up * 0.4, up.lerp(Vector3.UP, 0.35).normalized())
		fov = lerpf(fov, 54.0, clampf(delta * 6.0, 0.0, 1.0))
	elif mode == Mode.ORBIT:
		near = 0.25
		var offset := Vector3(
			cos(_orbit_pitch) * sin(_orbit_yaw),
			sin(_orbit_pitch),
			cos(_orbit_pitch) * cos(_orbit_yaw)
		) * _orbit_dist
		var orb_pos := ac_pos + offset
		if GameState.world_ref and GameState.world_ref.terrain:
			var fy := maxf(0.0, GameState.world_ref.terrain.get_height_at(orb_pos.x, orb_pos.z)) + 1.5
			orb_pos.y = maxf(orb_pos.y, fy)
		global_position = orb_pos
		look_at(ac_pos, Vector3.UP)
		fov = lerpf(fov, 56.0, clampf(delta * 6.0, 0.0, 1.0))

	if total_shake > 0.001:
		var amp := total_shake * (0.010 if mode == Mode.COCKPIT else 0.042)
		var sx := sin(_shake_time * 1.3) * amp
		var sy := cos(_shake_time * 1.7) * amp
		rotate_object_local(Vector3.RIGHT, sx)
		rotate_object_local(Vector3.UP, sy)
