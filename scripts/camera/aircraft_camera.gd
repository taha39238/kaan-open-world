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
var _initialized: bool = false

var _trauma: float = 0.0
var _shake_time: float = 0.0
var _orbit_yaw: float = 0.55
var _orbit_pitch: float = 0.22
var _orbit_dist: float = 28.0
var _cockpit_look_yaw: float = 0.0
var _cockpit_look_pitch: float = -0.06
var _free_looking: bool = false


func _ready() -> void:
	far = 85000.0
	near = 0.05
	fov = 65.0
	current = true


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
	_chase_pos = pos + basis.z * 21.0 + basis.y * 4.4
	_chase_look = pos - basis.z * 16.0 + basis.y * 1.2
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
	if missile_cam_active and is_instance_valid(missile_target):
		return "FÜZE KAMERASI"
	return MODE_NAMES[mode]


func is_cockpit_view() -> bool:
	return (not missile_cam_active) and (mode == Mode.COCKPIT)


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
				_orbit_dist = clampf(_orbit_dist * 0.9, 12.0, 95.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				_orbit_dist = clampf(_orbit_dist * 1.1, 12.0, 95.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mode == Mode.ORBIT and (_free_looking or not GameState.mouse_flight_enabled):
			_orbit_yaw -= mm.relative.x * 0.005
			_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * 0.004, -0.75, 1.25)
		elif mode == Mode.COCKPIT and _free_looking:
			_cockpit_look_yaw = clampf(_cockpit_look_yaw - mm.relative.x * 0.0045, -1.9, 1.9)
			_cockpit_look_pitch = clampf(_cockpit_look_pitch - mm.relative.y * 0.0045, -0.55, 1.20)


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

	# Subtle continuous buffet trauma on high AoA or transonic zone
	var buffet := 0.0
	if absf(aoa_deg) > 19.0:
		buffet += clampf((absf(aoa_deg) - 19.0) / 16.0, 0.0, 0.25)
	if mach > 0.96 and mach < 1.04:
		buffet += 0.08
	if ab_active:
		buffet += 0.045
	var total_shake := clampf(_trauma * _trauma + buffet * 0.25, 0.0, 0.85)

	# Missile chase camera override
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

	var ac_pos := target_aircraft.global_position
	var ac_basis := target_aircraft.global_transform.basis
	var fwd := -ac_basis.z
	var up := ac_basis.y
	var right := ac_basis.x

	if mode == Mode.COCKPIT and is_instance_valid(cockpit_anchor):
		near = 0.04
		var eye_pos := cockpit_anchor.global_position
		# Subtle G head compression
		var g_sag := clampf((g_load - 1.0) * 0.008, -0.02, 0.05)
		eye_pos -= up * g_sag
		global_position = eye_pos
		var look_basis := ac_basis.rotated(up, _cockpit_look_yaw)
		look_basis = look_basis.rotated(look_basis.x, _cockpit_look_pitch)
		global_transform.basis = look_basis
		var target_fov := 62.0 + (4.5 if ab_active else 0.0)
		fov = lerpf(fov, target_fov, clampf(delta * 5.0, 0.0, 1.0))
	elif mode == Mode.CHASE:
		near = 0.25
		var speed_mps: float = float(telemetry.get("tas_mps", 160.0))
		var dist := lerpf(16.2, 19.8, clampf((speed_mps - 100.0) / 350.0, 0.0, 1.0))
		var desired_pos := ac_pos - fwd * dist + up * 3.25
		# Prevent chase camera from clipping below terrain or ocean
		if GameState.world_ref and GameState.world_ref.terrain:
			var floor_y := maxf(0.0, GameState.world_ref.terrain.get_height_at(desired_pos.x, desired_pos.z)) + 2.0
			desired_pos.y = maxf(desired_pos.y, floor_y)
		var desired_look := ac_pos + fwd * 18.0 + up * 1.2
		_chase_pos = _chase_pos.lerp(desired_pos, clampf(delta * 10.5, 0.0, 1.0))
		_chase_look = _chase_look.lerp(desired_look, clampf(delta * 14.0, 0.0, 1.0))
		global_position = _chase_pos
		var blended_up := up.lerp(Vector3.UP, 0.55).normalized()
		look_at(_chase_look, blended_up)
		var target_fov := 64.0 + (12.0 if ab_active else 0.0) + clampf((mach - 0.8) * 8.0, 0.0, 8.0)
		fov = lerpf(fov, target_fov, clampf(delta * 4.5, 0.0, 1.0))
	elif mode == Mode.TAIL_CLOSE:
		near = 0.15
		var desired_pos := ac_pos - fwd * 12.2 + up * 2.4
		global_position = desired_pos
		look_at(ac_pos + fwd * 10.0 + up * 0.6, up.lerp(Vector3.UP, 0.25).normalized())
		fov = lerpf(fov, 72.0 if ab_active else 64.0, clampf(delta * 6.0, 0.0, 1.0))
	elif mode == Mode.WING_CINEMATIC:
		near = 0.15
		global_position = ac_pos + right * 10.5 - fwd * 7.8 + up * 2.8
		look_at(ac_pos + fwd * 2.0 + up * 0.5, up.lerp(Vector3.UP, 0.35).normalized())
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
		fov = lerpf(fov, 58.0, clampf(delta * 6.0, 0.0, 1.0))

	# Apply physical trauma shake in camera-local space
	if total_shake > 0.001:
		var amp := total_shake * (0.012 if mode == Mode.COCKPIT else 0.045)
		var sx := sin(_shake_time * 1.3) * amp
		var sy := cos(_shake_time * 1.7) * amp
		rotate_object_local(Vector3.RIGHT, sx)
		rotate_object_local(Vector3.UP, sy)
