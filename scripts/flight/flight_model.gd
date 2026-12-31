class_name KaanAircraft
extends RigidBody3D

signal missile_fired(lock_target: Node3D, is_bozdogan: bool)
signal weapon_changed(weapon_name: String)
signal aircraft_crashed(reason: String)

const MASS_KG: float = 18500.0
const WING_AREA: float = 71.6  # Official TUSAŞ KAAN wing area (m^2)
const MAX_MIL_THRUST_N: float = 172000.0
const MAX_AB_THRUST_N: float = 278000.0

# Engine & Airframe State
var throttle_cmd: float = 0.72  # 0.0..1.2 (>0.99 = Afterburner)
var engine_on: bool = true
var engine_rpm: float = 0.72
var fuel_pct: float = 100.0

var gear_down: bool = false
var gear_anim: float = 0.0  # 0=retracted, 1=extended
var flaps_down: bool = false
var flap_anim: float = 0.0
var tailhook_down: bool = false
var tailhook_anim: float = 0.0
var air_brake_on: bool = false
var wheel_brake_on: bool = false
var canopy_open: bool = false
var canopy_anim: float = 0.0
var autopilot_on: bool = false

# Mouse-Aim Instructor 3D Target Direction (Zero OS cursor drift!)
var aim_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _manual_override_timer: float = 0.0
var _held_bank_rad: float = 0.0
var _cached_telemetry: Dictionary = {}
var _cached_tel_tick: int = -1

# Combat, Countermeasures & Weapons
var selected_weapon: int = 0  # 0 = GOKDOGAN BVR, 1 = BOZDOGAN WVR, 2 = 20mm TOP
var gokdogan_count: int = 6
var bozdogan_count: int = 4
var cannon_ammo: int = 500
var flare_count: int = 60
var last_flare_time: float = -99.0
var flare_drop_times: Array[float] = []
var _flare_cooldown: float = 0.0
var locked_target: Node3D = null
var lock_progress: float = 0.0
var _cannon_cooldown: float = 0.0
var _missile_cooldown: float = 0.0
var _weapon_bay_timer: float = 0.0
var _weapon_bay_anim: float = 0.0

# Structural & Engine Damage
var hull_hp: float = 100.0
var engine_damage: float = 0.0
var _crash_reason: String = ""

# Telemetry cache
var ias_mps: float = 215.0
var tas_mps: float = 215.0
var mach: float = 0.65
var aoa_deg: float = 1.6
var beta_deg: float = 0.0
var g_load: float = 1.0
var alt_msl_m: float = 1450.0
var alt_agl_m: float = 1450.0
var vsi_mps: float = 0.0
var on_ground: bool = false
var on_carrier: bool = false
var _was_on_carrier: bool = false
var _carrier_graded: bool = false
var _carrier_td_vsi: float = 0.0
var _carrier_td_pos: Vector3 = Vector3.ZERO
var _carrier_wire_pos: Vector3 = Vector3.ZERO
var _has_carrier_wire: bool = false
var _was_airborne: bool = false
var _airborne_time: float = 0.0
var _was_on_runway: bool = false
var _runway_graded: bool = false
var _runway_td_vsi: float = 0.0
var _runway_td_pos: Vector3 = Vector3.ZERO
var _crashed: bool = false
var _crash_timer: float = 0.0

# Physiology
var g_tolerance: float = 1.0
var g_blackout: float = 0.0
var g_redout: float = 0.0
var stall_warn: bool = false
var pullup_warn: bool = false

# Smoothed FBW control deflections (-1..+1)
var ctrl_pitch: float = 0.0
var ctrl_roll: float = 0.0
var ctrl_yaw: float = 0.0
var _prev_vel_y: float = 0.0

# Bot override for automated QA
var bot_override: bool = false
var bot_pitch: float = 0.0
var bot_roll: float = 0.0
var bot_yaw: float = 0.0
var bot_throttle: float = 0.72

var _has_pending_reset: bool = false
var _pending_xform: Transform3D = Transform3D.IDENTITY
var _pending_vel: Vector3 = Vector3.ZERO

# Node refs inside kaan.glb
var model_root: Node3D = null
var cockpit_anchor: Node3D = null
var ab_anchor_l: Node3D = null
var ab_anchor_r: Node3D = null
var hud_glass_mesh: MeshInstance3D = null
var mfd_left_mesh: MeshInstance3D = null
var mfd_center_mesh: MeshInstance3D = null
var mfd_right_mesh: MeshInstance3D = null
var _pilot_body: Node3D = null

var _canopy_piv: Node3D = null
var _ail_l: Node3D = null
var _ail_r: Node3D = null
var _flap_l: Node3D = null
var _flap_r: Node3D = null
var _stab_l: Node3D = null
var _stab_r: Node3D = null
var _rud_l: Node3D = null
var _rud_r: Node3D = null
var _speed_brake: Node3D = null
var _gear_nose: Node3D = null
var _gear_left: Node3D = null
var _gear_right: Node3D = null
var _tailhook_piv: Node3D = null
var _weapon_bay_l: Node3D = null
var _weapon_bay_r: Node3D = null
var _gear_doors: Array[Node3D] = []
var _stick_piv: Node3D = null
var _thr_piv: Node3D = null

# Optional VFX / Camera hooks
var vfx_controller: Node = null
var camera_ref: AircraftCamera = null
var _gear_was_down_touch: bool = false


func _ready() -> void:
	mass = MASS_KG
	gravity_scale = 1.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	collision_layer = 4
	collision_mask = 1 | 2

	# Fighter moments of inertia (X=pitch, Y=yaw, Z=roll)
	inertia = Vector3(118000.0, 145000.0, 32000.0)

	_bind_model_nodes()
	GameState.aircraft_ref = self


func _bind_model_nodes() -> void:
	model_root = get_node_or_null("Model")
	if model_root == null:
		return
	cockpit_anchor = _find_node(model_root, "Cockpit_Camera_Anchor")
	ab_anchor_l = _find_node(model_root, "Afterburner_Anchor_L")
	ab_anchor_r = _find_node(model_root, "Afterburner_Anchor_R")
	hud_glass_mesh = _find_node(model_root, "HUD_Glass_Quad") as MeshInstance3D
	mfd_left_mesh = _find_node(model_root, "MFD_Left") as MeshInstance3D
	mfd_center_mesh = _find_node(model_root, "MFD_Center") as MeshInstance3D
	mfd_right_mesh = _find_node(model_root, "MFD_Right") as MeshInstance3D
	_pilot_body = _find_node(model_root, "Pilot_Body")

	_canopy_piv = _find_node(model_root, "Canopy_Pivot")
	_ail_l = _find_node(model_root, "Aileron_L")
	_ail_r = _find_node(model_root, "Aileron_R")
	_flap_l = _find_node(model_root, "Flap_L")
	_flap_r = _find_node(model_root, "Flap_R")
	_stab_l = _find_node(model_root, "Stabilator_L")
	_stab_r = _find_node(model_root, "Stabilator_R")
	_rud_l = _find_node(model_root, "Rudder_L")
	_rud_r = _find_node(model_root, "Rudder_R")
	_speed_brake = _find_node(model_root, "SpeedBrake")
	_gear_nose = _find_node(model_root, "Gear_Nose")
	_gear_left = _find_node(model_root, "Gear_Left")
	_gear_right = _find_node(model_root, "Gear_Right")
	_tailhook_piv = _find_node(model_root, "Tailhook_Pivot")
	_weapon_bay_l = _find_node(model_root, "WeaponBay_L")
	_weapon_bay_r = _find_node(model_root, "WeaponBay_R")
	_gear_doors.clear()
	_collect_nodes_with_prefix(model_root, "GearDoor_", _gear_doors)
	_stick_piv = _find_node(model_root, "Stick_Pivot")
	_thr_piv = _find_node(model_root, "Throttle_Pivot")


func _collect_nodes_with_prefix(root: Node, prefix: String, out: Array[Node3D]) -> void:
	if root is Node3D and root.name.begins_with(prefix):
		out.append(root as Node3D)
	for c in root.get_children():
		_collect_nodes_with_prefix(c, prefix, out)


func _find_node(root: Node, target_name: String) -> Node3D:
	if root.name == target_name and root is Node3D:
		return root as Node3D
	for c in root.get_children():
		var found := _find_node(c, target_name)
		if found:
			return found
	return null


func reset_to_pose(pos: Vector3, yaw_deg: float, speed_mps: float, gear: bool, engine: bool) -> void:
	var was_crashed: bool = _crashed
	_crashed = false
	_crash_timer = 0.0
	_crash_reason = ""
	hull_hp = 100.0
	engine_damage = 0.0
	fuel_pct = 100.0
	gokdogan_count = 6
	bozdogan_count = 4
	cannon_ammo = 500
	flare_count = 60
	last_flare_time = -99.0
	flare_drop_times.clear()
	_flare_cooldown = 0.0
	_weapon_bay_timer = 0.0
	_weapon_bay_anim = 0.0
	_carrier_graded = false
	_was_on_carrier = false
	_has_carrier_wire = false
	_carrier_td_vsi = 0.0
	_carrier_td_pos = Vector3.ZERO
	_carrier_wire_pos = Vector3.ZERO
	_was_airborne = false
	_airborne_time = 0.0
	_was_on_runway = false
	_runway_graded = false
	_runway_td_vsi = 0.0
	_runway_td_pos = Vector3.ZERO
	on_ground = false
	on_carrier = false
	g_blackout = 0.0
	g_redout = 0.0
	g_tolerance = 1.0
	gear_down = gear
	gear_anim = 1.0 if gear else 0.0
	flaps_down = gear
	flap_anim = 1.0 if gear else 0.0
	var is_carrier_app: bool = gear and GameState.current_scenario == GameState.Scenario.CARRIER_APPROACH
	tailhook_down = is_carrier_app
	tailhook_anim = 1.0 if is_carrier_app else 0.0
	air_brake_on = false
	wheel_brake_on = false
	engine_on = engine
	throttle_cmd = 0.72 if speed_mps > 80.0 else (0.0 if not engine else 0.25)
	engine_rpm = throttle_cmd if engine else 0.0
	autopilot_on = false
	_manual_override_timer = 0.0
	_held_bank_rad = 0.0
	_cached_tel_tick = -1
	ctrl_pitch = 0.0
	ctrl_roll = 0.0
	ctrl_yaw = 0.0
	if AudioManager:
		AudioManager.set_cannon_firing(false)

	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	# Zero-drift initial AoA match so air starts hold exact horizontal flight path
	aim_dir = (-b.z).normalized()
	if not gear and speed_mps > 80.0:
		b = b.rotated(b.x, deg_to_rad(1.45))

	var xf := Transform3D(b, pos)
	var flat_fwd := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	var vel := (flat_fwd if (not gear and speed_mps > 80.0) else -b.z) * speed_mps

	global_transform = xf
	linear_velocity = vel
	angular_velocity = Vector3.ZERO
	_prev_vel_y = 0.0
	_has_pending_reset = true
	_pending_xform = xf
	_pending_vel = vel
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, vel)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	if vfx_controller and vfx_controller.has_method("clear_trails"):
		vfx_controller.clear_trails()
	if GameState.world_ref and GameState.world_ref.water_spray and GameState.world_ref.water_spray.has_method("clear_wake"):
		GameState.world_ref.water_spray.clear_wake()
	if camera_ref:
		camera_ref.snap_immediately()
	if was_crashed:
		GameState.crash_state_changed.emit(false, "")


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode or _crashed or GameState.is_map_open:
		return

	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and not GameState.qa_mode:
		if GameState.control_mode != GameState.ControlMode.GAMEPAD:
			GameState.set_control_mode(GameState.ControlMode.GAMEPAD)

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not GameState.is_map_open:
			if GameState.control_mode == GameState.ControlMode.MOUSE_AIM and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not GameState.qa_mode:
				GameState.sync_mouse_capture()
		elif not GameState.is_map_open and (camera_ref == null or camera_ref.mode != AircraftCamera.Mode.ORBIT):
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				throttle_cmd = clampf(throttle_cmd + 0.06, 0.0, 1.20)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				throttle_cmd = clampf(throttle_cmd - 0.06, 0.0, 1.20)

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if GameState.control_mode == GameState.ControlMode.MOUSE_AIM and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not bot_override and not GameState.is_map_open:
			if camera_ref == null or not camera_ref.is_free_looking():
				var sens := GameState.mouse_sensitivity * 0.0022
				var sign_y := 1.0 if GameState.invert_pitch else -1.0
				var cam_b := camera_ref.global_transform.basis if camera_ref else global_transform.basis
				var q_yaw := Quaternion(cam_b.y, -mm.relative.x * sens)
				var q_pitch := Quaternion(cam_b.x, mm.relative.y * sens * sign_y)
				aim_dir = (q_yaw * q_pitch * aim_dir).normalized()
				# Clamp aim cone within 52 deg of current aircraft forward vector
				var ac_fwd := (-global_transform.basis.z).normalized()
				var dot_f := clampf(aim_dir.dot(ac_fwd), -1.0, 1.0)
				var ang := acos(dot_f)
				var max_ang := deg_to_rad(52.0)
				if ang > max_ang:
					var axis := ac_fwd.cross(aim_dir)
					if axis.length_squared() > 1e-6:
						aim_dir = ac_fwd.rotated(axis.normalized(), max_ang).normalized()
		return

	if event.is_action_pressed("toggle_gear"):
		gear_down = not gear_down
		if gear_down:
			tailhook_down = true
		AudioManager.play_sfx("gear_move", "Cockpit", -4.0)
		GameState.notify("İNİŞ TAKIMI", "AÇILIYOR" if gear_down else "TOPLANIYOR")
	elif event.is_action_pressed("toggle_tailhook"):
		tailhook_down = not tailhook_down
		AudioManager.play_sfx("gear_move", "Cockpit", -6.0, 1.35)
		GameState.notify("YAKALAMA KANCASI", "AÇIK" if tailhook_down else "TOPLANDI")
	elif event.is_action_pressed("toggle_flaps"):
		flaps_down = not flaps_down
		GameState.notify("FLAP", "İNİŞ KONUMU" if flaps_down else "DÜZ UÇUŞ")
	elif event.is_action_pressed("toggle_canopy"):
		canopy_open = not canopy_open
		AudioManager.play_sfx("canopy_move", "Cockpit", -2.0)
		GameState.notify("KANOPİ", "AÇILIYOR" if canopy_open else "KAPATILIYOR")
	elif event.is_action_pressed("toggle_engine"):
		engine_on = not engine_on
		GameState.notify("MOTORLAR", "ÇALIŞTIRILDI" if engine_on else "DURDURULDU", Color(0.95, 0.75, 0.2))
		if engine_on:
			AudioManager.play_radio("motor_acildi", "Motorlar devrede, itki normal.", "KAAN-02")
		else:
			AudioManager.play_radio("motor_kesildi", "Motorlar durduruldu, süzülme modu!", "KAAN-02")
	elif event.is_action_pressed("air_brake"):
		air_brake_on = not air_brake_on
	elif event.is_action_pressed("toggle_autopilot"):
		autopilot_on = not autopilot_on
		aim_dir = (-global_transform.basis.z).normalized()
		GameState.notify("OTOPİLOT", "DEVREDE" if autopilot_on else "DEVRE DIŞI")
	elif event.is_action_pressed("toggle_mouse_flight"):
		var m := GameState.cycle_control_mode()
		aim_dir = (-global_transform.basis.z).normalized()
		var mode_names := ["AKILLI FARE (NİŞAN)", "KLAVYE SİMÜLASYON", "GAMEPAD (DİREKT STİCK)"]
		GameState.notify("KONTROL MODU", mode_names[clampi(m, 0, 2)])
	elif event.is_action_pressed("weapon_switch"):
		selected_weapon = (selected_weapon + 1) % 3
		var wname: String = get_selected_weapon_name()
		weapon_changed.emit(wname)
		GameState.notify("SİLAH SEÇİMİ", wname)
	elif event.is_action_pressed("deploy_flare"):
		deploy_flares()
	elif event.is_action_pressed("target_lock"):
		_cycle_target_lock()
	elif event.is_action_pressed("fire_missile"):
		_try_fire_missile()


func _process(delta: float) -> void:
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return

	_cannon_cooldown = maxf(0.0, _cannon_cooldown - delta)
	_missile_cooldown = maxf(0.0, _missile_cooldown - delta)
	_flare_cooldown = maxf(0.0, _flare_cooldown - delta)
	_weapon_bay_timer = maxf(0.0, _weapon_bay_timer - delta)

	# Hide seated pilot geometry only when looking from inside cockpit eye anchor
	if _pilot_body:
		var in_cockpit := (camera_ref != null and camera_ref.is_cockpit_view() and not GameState.is_photo_mode)
		_pilot_body.visible = not in_cockpit

	# Continuous throttle & wheel brake
	if not bot_override and not _crashed:
		var gp: Dictionary = GameState.get_gamepad_flight_axes()
		if bool(gp.get("active", false)) and not GameState.qa_mode and GameState.control_mode != GameState.ControlMode.GAMEPAD:
			GameState.set_control_mode(GameState.ControlMode.GAMEPAD)
		if Input.is_action_pressed("throttle_up"):
			throttle_cmd = clampf(throttle_cmd + delta * 0.65, 0.0, 1.20)
		if Input.is_action_pressed("throttle_down"):
			throttle_cmd = clampf(throttle_cmd - delta * 0.65, 0.0, 1.20)
		var gp_rt: float = float(gp.get("rt", 0.0))
		var gp_lt: float = float(gp.get("lt", 0.0))
		if gp_rt > 0.001:
			var next_thr: float = throttle_cmd + delta * 0.85 * gp_rt
			if throttle_cmd <= 0.99 and next_thr > 0.985 and gp_rt < 0.85:
				next_thr = 0.985
			throttle_cmd = clampf(next_thr, 0.0, 1.20)
		if gp_lt > 0.001:
			throttle_cmd = clampf(throttle_cmd - delta * 0.85 * gp_lt, 0.0, 1.20)
		wheel_brake_on = Input.is_action_pressed("wheel_brake") or (on_ground and gp_lt > 0.55)

	# Continuous cannon trigger (weapon index 2 = 20MM DÖNER TOP)
	var firing_cannon_now: bool = false
	if not _crashed and not GameState.is_map_open:
		if Input.is_action_pressed("fire_cannon") or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and (GameState.control_mode == GameState.ControlMode.MOUSE_AIM or not GameState.qa_mode)):
			if selected_weapon == 2 or Input.is_action_pressed("fire_cannon"):
				firing_cannon_now = true
				_try_fire_cannon()
	if AudioManager:
		AudioManager.set_cannon_firing(firing_cannon_now and cannon_ammo > 0)

	# Spool engines (snappy response into afterburner)
	var effective_throttle: float = bot_throttle if bot_override else throttle_cmd
	var target_rpm := effective_throttle if engine_on else 0.0
	var spool_rate := 1.05 if target_rpm > engine_rpm else 0.95
	engine_rpm = lerpf(engine_rpm, target_rpm, clampf(delta * spool_rate * 2.4, 0.0, 1.0))
	if engine_on:
		var burn := (0.008 + (0.032 if engine_rpm > 0.99 else 0.0)) * delta
		fuel_pct = maxf(0.0, fuel_pct - burn)
		if fuel_pct <= 0.01:
			engine_on = false

	# Animate articulated parts smoothly
	gear_anim = move_toward(gear_anim, 1.0 if gear_down else 0.0, delta * 0.55)
	flap_anim = move_toward(flap_anim, 1.0 if flaps_down else 0.0, delta * 0.85)
	canopy_anim = move_toward(canopy_anim, 1.0 if canopy_open else 0.0, delta * 0.65)
	tailhook_anim = move_toward(tailhook_anim, 1.0 if tailhook_down else 0.0, delta * 1.4)
	var target_bay: float = 1.0 if _weapon_bay_timer > 0.0 else 0.0
	_weapon_bay_anim = move_toward(_weapon_bay_anim, target_bay, delta * (6.0 if target_bay > 0.5 else 3.2))
	_update_articulated_nodes(delta)

	_update_radar_lock(delta)
	_update_g_physiology(delta)

	if AudioManager:
		var is_int := camera_ref.is_cockpit_view() if camera_ref else false
		AudioManager.update_aircraft_audio(
			engine_rpm,
			clampf((engine_rpm - 0.99) / 0.21, 0.0, 1.0),
			ias_mps,
			mach,
			aoa_deg,
			not canopy_open,
			is_int,
			g_load,
			alt_agl_m
		)
	if GameState.world_ref and GameState.world_ref.water_spray and GameState.world_ref.terrain:
		var th: float = GameState.world_ref.terrain.get_height_at(global_position.x, global_position.z)
		GameState.world_ref.water_spray.update_spray(delta, global_position, -global_transform.basis.z, tas_mps, th)

	if _crashed:
		GameState.set_continuous_rumble(0.0, 0.0)
	else:
		var ab_t_r: float = clampf((engine_rpm - 0.99) / 0.21, 0.0, 1.0) if engine_on else 0.0
		var strong_r: float = ab_t_r * 0.30
		var weak_r: float = ab_t_r * 0.14
		if mach > 0.96 and mach < 1.04:
			weak_r += 0.22
		if absf(aoa_deg) > 18.0 or g_load > 6.5:
			strong_r += clampf((absf(aoa_deg) - 18.0) / 14.0, 0.0, 0.35) + clampf((g_load - 6.5) / 5.0, 0.0, 0.28)
		if stall_warn:
			weak_r += 0.18
		if firing_cannon_now and cannon_ammo > 0:
			weak_r = maxf(weak_r, 0.48)
			strong_r = maxf(strong_r, 0.24)
		GameState.set_continuous_rumble(strong_r, weak_r)

	if _crashed:
		_crash_timer += delta
		if GameState.qa_mode and _crash_timer > 2.4:
			GameState.request_scenario(GameState.current_scenario)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _has_pending_reset:
		_has_pending_reset = false
		state.transform = _pending_xform
		state.linear_velocity = _pending_vel
		state.angular_velocity = Vector3.ZERO
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		return
	if _crashed:
		state.linear_velocity *= 0.95
		return

	var dt := state.step
	var xform := state.transform
	var b := xform.basis.orthonormalized()
	var pos := xform.origin
	var vel := state.linear_velocity
	var omega := state.angular_velocity

	# Atmosphere
	alt_msl_m = pos.y
	var terrain_h := 0.0
	if GameState.world_ref and GameState.world_ref.terrain:
		terrain_h = GameState.world_ref.terrain.get_height_at(pos.x, pos.z)
	var floor_h := maxf(0.0, terrain_h)
	alt_agl_m = maxf(0.0, pos.y - floor_h)

	var alt_clamped := clampf(alt_msl_m, 0.0, 22000.0)
	var rho := 1.225 * pow(maxf(0.05, 1.0 - 0.0000225577 * alt_clamped), 4.256)
	var temp_k := maxf(216.65, 288.15 - 0.0065 * clampf(alt_msl_m, 0.0, 11000.0))
	var sound_spd := sqrt(1.4 * 287.05 * temp_k)

	tas_mps = vel.length()
	mach = tas_mps / sound_spd
	ias_mps = tas_mps * sqrt(rho / 1.225)
	vsi_mps = vel.y

	# Local airframe velocity: fwd = -Z, right = +X, up = +Y
	var inv_b := b.inverse()
	var v_loc := inv_b * vel
	var v_fwd := -v_loc.z
	var v_right := v_loc.x
	var v_up := v_loc.y

	var alpha := atan2(-v_up, maxf(2.0, absf(v_fwd)))
	var beta := atan2(v_right, maxf(2.0, absf(v_fwd)))
	aoa_deg = rad_to_deg(alpha)
	beta_deg = rad_to_deg(beta)

	# Dynamic pressure & 1G trim AoA calculation
	var qbar := 0.5 * rho * tas_mps * tas_mps
	var q_safe := maxf(2800.0, qbar)
	var cur_bank := atan2(-b.x.y, b.y.y)  # + = right wing down
	var cl_1g := clampf((MASS_KG * 9.81) / (q_safe * WING_AREA), 0.0, 1.25)
	var bank_cos := maxf(0.45, cos(cur_bank))
	var trim_alpha := clampf((cl_1g / bank_cos) / 4.4 - flap_anim * 0.095, -0.04, deg_to_rad(13.5))

	# Local angular rates
	var omega_loc := inv_b * omega
	var p := -omega_loc.z  # roll rate (+ = roll right)
	var q := omega_loc.x   # pitch rate (+ = pitch up)
	var r := -omega_loc.y  # yaw rate (+ = yaw right)

	# Gather FBW pilot inputs (Bot -> Autopilot -> Keyboard Override -> Mouse-Aim Instructor)
	var pitch_in := 0.0
	var roll_in := 0.0
	var yaw_in := 0.0

	if bot_override:
		pitch_in = clampf(bot_pitch, -1.0, 1.0)
		roll_in = clampf(bot_roll, -1.0, 1.0)
		yaw_in = clampf(bot_yaw, -1.0, 1.0)
		throttle_cmd = clampf(bot_throttle, 0.0, 1.20)
		if absf(bot_roll) > 0.04:
			_held_bank_rad = cur_bank
			aim_dir = (-b.z).normalized()
	elif autopilot_on:
		var ap := _compute_autopilot(b, pos, terrain_h)
		pitch_in = ap.x
		roll_in = ap.y
		yaw_in = ap.z
		_held_bank_rad = cur_bank
		aim_dir = (-b.z).normalized()
	else:
		var key_p := Input.get_axis("pitch_down", "pitch_up")
		if GameState.invert_pitch:
			key_p = -key_p
		var key_r := Input.get_axis("roll_left", "roll_right")
		var key_y := Input.get_axis("yaw_left", "yaw_right")

		var gp: Dictionary = GameState.get_gamepad_flight_axes()
		var gp_p: float = float(gp.get("pitch", 0.0))
		var gp_r: float = float(gp.get("roll", 0.0))
		var in_p: float = gp_p if absf(gp_p) > absf(key_p) else key_p
		var in_r: float = gp_r if absf(gp_r) > absf(key_r) else key_r
		var in_y: float = key_y

		if absf(in_p) > 0.02 or absf(in_r) > 0.02 or absf(in_y) > 0.02:
			if absf(in_r) > 0.02:
				roll_in = in_r
				_held_bank_rad = cur_bank
			elif not on_ground:
				if absf(p) < 0.18:
					roll_in = clampf(wrapf(_held_bank_rad - cur_bank, -PI, PI) * 1.4 - p * 0.45, -0.5, 0.5)
				else:
					roll_in = clampf(-p * 0.45, -0.35, 0.35)
					_held_bank_rad = cur_bank
			else:
				_held_bank_rad = 0.0
			pitch_in = in_p if absf(in_p) > 0.02 else 0.0
			yaw_in = in_y if absf(in_y) > 0.02 else 0.0
			_manual_override_timer = 0.08
			aim_dir = (-b.z).normalized()
		elif GameState.control_mode == GameState.ControlMode.KEYBOARD_DIRECT or GameState.control_mode == GameState.ControlMode.GAMEPAD:
			if _manual_override_timer > 0.0:
				_manual_override_timer = maxf(0.0, _manual_override_timer - dt)
			if not on_ground:
				if absf(p) < 0.18:
					roll_in = clampf(wrapf(_held_bank_rad - cur_bank, -PI, PI) * 1.4 - p * 0.45, -0.5, 0.5)
				else:
					_held_bank_rad = cur_bank
					roll_in = clampf(-p * 0.45, -0.35, 0.35)
			else:
				_held_bank_rad = 0.0
				roll_in = clampf(-cur_bank * 2.0 - p * 0.5, -1.0, 1.0)
			aim_dir = (-b.z).normalized()
		elif GameState.control_mode == GameState.ControlMode.MOUSE_AIM:
			if _manual_override_timer > 0.0:
				_manual_override_timer = maxf(0.0, _manual_override_timer - dt)
				_held_bank_rad = cur_bank
				aim_dir = (-b.z).normalized()

			# Zero-drift War Thunder / Ace Combat style FBW Instructor tracking 3D aim_dir
			var level_w := clampf(b.y.y, 0.0, 1.0)
			var target_nose := aim_dir
			if not on_ground and tas_mps > 55.0:
				target_nose = (aim_dir + Vector3.UP * clampf(trim_alpha * level_w, 0.0, 0.18)).normalized()

			var loc := inv_b * target_nose
			var err_y := atan2(loc.y, maxf(0.15, -loc.z))
			var err_x := atan2(loc.x, maxf(0.15, -loc.z))

			var fwd_xz := Vector2(-b.z.x, -b.z.z)
			var aim_xz := Vector2(aim_dir.x, aim_dir.z)
			var horiz_err := 0.0
			if fwd_xz.length_squared() > 0.01 and aim_xz.length_squared() > 0.01:
				horiz_err = fwd_xz.normalized().angle_to(aim_xz.normalized())

			var desired_bank := cur_bank
			if on_ground:
				_held_bank_rad = 0.0
				desired_bank = 0.0
				yaw_in = clampf(horiz_err * 2.5, -0.8, 0.8)
			else:
				if absf(horiz_err) >= 0.075:
					var mouse_target_bank := clampf(horiz_err * 2.45, -deg_to_rad(78.0), deg_to_rad(78.0))
					_held_bank_rad = lerpf(_held_bank_rad, mouse_target_bank, clampf(dt * 4.2, 0.0, 1.0))
					desired_bank = _held_bank_rad
					yaw_in = clampf(err_x * 1.4, -0.35, 0.35)
				else:
					desired_bank = _held_bank_rad
					yaw_in = clampf(err_x * 1.4, -0.25, 0.25)

				if absf(cur_bank) > deg_to_rad(3.5) and absf(cur_bank) < deg_to_rad(86.0) and tas_mps > 45.0:
					var clamped_b := clampf(cur_bank, -deg_to_rad(76.0), deg_to_rad(76.0))
					var turn_rate_y := -(9.81 * tan(clamped_b)) / maxf(55.0, tas_mps) * 0.88
					aim_dir = aim_dir.rotated(Vector3.UP, turn_rate_y * dt).normalized()

			var bank_err := wrapf(desired_bank - cur_bank, -PI, PI)
			roll_in = clampf(bank_err * 2.1 - p * 0.52, -1.0, 1.0)

			var world_pitch_err := asin(clampf(target_nose.y, -0.99, 0.99)) - asin(clampf(-b.z.y, -0.99, 0.99))
			var blended_pitch_err := lerpf(err_y, world_pitch_err, clampf(1.0 - absf(cur_bank) / deg_to_rad(55.0), 0.0, 1.0) * 0.55)
			pitch_in = clampf(blended_pitch_err * 4.2 - q * 0.62, -0.92, 1.0)

	# Soft AoA & G limiters (skipped under automated bot stress tests if negative/high-G intentional)
	if aoa_deg > 25.0 and pitch_in > 0.0:
		pitch_in *= clampf(1.0 - (aoa_deg - 25.0) / 10.0, 0.12, 1.0)
	if not bot_override and g_load > 9.6 and pitch_in > 0.0:
		pitch_in *= clampf(1.0 - (g_load - 9.6) / 2.2, 0.35, 1.0)

	ctrl_pitch = lerpf(ctrl_pitch, pitch_in, clampf(dt * 9.5, 0.0, 1.0))
	ctrl_roll = lerpf(ctrl_roll, roll_in, clampf(dt * 11.5, 0.0, 1.0))
	ctrl_yaw = lerpf(ctrl_yaw, yaw_in, clampf(dt * 8.5, 0.0, 1.0))

	# Lift curve Cl(alpha)
	var cl_alpha := 4.4 * sin(alpha) * cos(alpha)
	if absf(alpha) > deg_to_rad(25.0):
		var stall_t := clampf((absf(alpha) - deg_to_rad(25.0)) / deg_to_rad(18.0), 0.0, 1.0)
		cl_alpha = lerpf(cl_alpha, 1.15 * sin(2.0 * alpha), stall_t)
	var flap_cl := flap_anim * 0.42
	var ge_boost := 1.0 + (0.20 * pow(clampf(1.0 - alt_agl_m / 14.0, 0.0, 1.0), 2.0))
	var cl := (cl_alpha + flap_cl) * ge_boost

	# Drag curve Cd
	var cd0 := 0.017 + gear_anim * 0.022 + flap_anim * 0.018 + (0.048 if air_brake_on else 0.0)
	var cd_induced := (cl * cl) / (PI * 3.25 * 0.82)
	var cd_wave := 0.030 * exp(-pow((mach - 1.02) / 0.085, 2.0))
	var cd_side := 0.85 * sin(beta) * sin(beta)
	var cd := cd0 + cd_induced + cd_wave + cd_side

	# Wind-frame Lift & Drag forces
	var total_aero_force := Vector3.ZERO
	if tas_mps > 2.0:
		var vel_dir := vel / tas_mps
		var lift_mag := qbar * WING_AREA * cl
		var drag_mag := qbar * WING_AREA * cd
		var wing_right := b.x
		var lift_dir := wing_right.cross(vel_dir).normalized()
		if lift_dir.dot(b.y) < 0.0 and cl >= 0.0:
			lift_dir = -lift_dir
		var side_mag := -qbar * WING_AREA * 0.72 * sin(beta)
		total_aero_force = lift_dir * lift_mag - vel_dir * drag_mag + wing_right * side_mag

	# Engine Thrust (scaled by engine damage)
	var thrust_mag := 0.0
	if engine_on and fuel_pct > 0.0:
		var rho_ratio := pow(clampf(rho / 1.225, 0.08, 1.0), 0.72)
		var ram_factor := 1.0 + clampf((mach - 0.5) * 0.16, 0.0, 0.22)
		if engine_rpm <= 0.99:
			thrust_mag = MAX_MIL_THRUST_N * (engine_rpm / 0.99) * rho_ratio * ram_factor
		else:
			var ab_t := (engine_rpm - 0.99) / 0.21
			thrust_mag = lerpf(MAX_MIL_THRUST_N, MAX_AB_THRUST_N, ab_t) * rho_ratio * ram_factor
	var dmg_thrust_scale: float = clampf(1.0 - engine_damage * 0.58, 0.25, 1.0)
	var thrust_force := -b.z * (thrust_mag * dmg_thrust_scale)
	state.apply_central_force(total_aero_force + thrust_force)

	# Rotational Dynamics & FBW 1G Auto-Trim Torques (local frame)
	var ctrl_q := clampf(qbar / 9500.0, 0.14, 1.35)
	var damp_q := clampf(qbar / 6000.0, 0.10, 2.2)

	var stab_pitch := -185000.0 * damp_q * (alpha - trim_alpha)
	var damp_pitch := -205000.0 * damp_q * q
	var cmd_pitch := 430000.0 * ctrl_q * ctrl_pitch
	if absf(ctrl_pitch) < 0.04 and not on_ground:
		cmd_pitch += -145000.0 * q
	if on_ground and ctrl_pitch > 0.05 and tas_mps >= 46.0:
		var rot_spd_t: float = clampf((tas_mps - 46.0) / 18.0, 0.0, 1.0)
		var pitch_rad_g: float = asin(clampf(-b.z.y, -1.0, 1.0))
		var rot_target_rad: float = deg_to_rad(lerpf(6.0, 11.2, clampf(ctrl_pitch / 0.45, 0.0, 1.0)))
		if pitch_rad_g < rot_target_rad:
			var rot_err: float = clampf((rot_target_rad - pitch_rad_g) / deg_to_rad(8.0), 0.15, 1.0)
			cmd_pitch += 420000.0 * rot_spd_t * rot_err * clampf(ctrl_pitch / 0.42, 0.0, 1.35)
			stab_pitch *= 0.20

	var cmd_roll := 315000.0 * ctrl_q * ctrl_roll
	var damp_roll := -105000.0 * damp_q * p
	if absf(ctrl_roll) < 0.04 and not on_ground:
		damp_roll += -25000.0 * p
	var dihedral := 0.0 if not on_ground else (-42000.0 * damp_q * sin(beta))

	var cmd_yaw := 185000.0 * ctrl_q * ctrl_yaw
	var coord_yaw := clampf(-sin(cur_bank) * 0.12, -0.2, 0.2) * (0.0 if on_ground else 1.0)
	var weathercock := 165000.0 * damp_q * (sin(beta) + coord_yaw * 0.08)
	var damp_yaw := -145000.0 * damp_q * r

	var torque_loc := Vector3(
		cmd_pitch + stab_pitch + damp_pitch,
		-(cmd_yaw + weathercock + damp_yaw),
		-(cmd_roll + dihedral + damp_roll)
	)
	state.apply_torque(b * torque_loc)

	_process_landing_gear(state, b, pos, vel, dt, terrain_h)
	if not on_ground and alt_agl_m > 8.0 and tas_mps > 35.0:
		_airborne_time += dt
		if _airborne_time > 0.6:
			_was_airborne = true

	var accel_y := (vel.y - _prev_vel_y) / maxf(0.001, dt)
	_prev_vel_y = vel.y
	var net_accel := (total_aero_force + thrust_force) / MASS_KG
	g_load = lerpf(g_load, (net_accel.dot(b.y) + 9.81) / 9.81, clampf(dt * 12.0, 0.0, 1.0))
	if on_ground:
		g_load = lerpf(g_load, 1.0 + clampf(accel_y / 9.81, -0.5, 2.0), 0.35)

	stall_warn = (not on_ground) and tas_mps > 25.0 and (absf(aoa_deg) > 22.0 or (ias_mps < 62.0 and alt_agl_m > 12.0))
	pullup_warn = (not on_ground) and alt_agl_m < 145.0 and vsi_mps < -22.0 and tas_mps > 70.0


func _compute_autopilot(b: Basis, pos: Vector3, terrain_h: float) -> Vector3:
	var fwd := -b.z
	var pitch_rad := asin(clampf(fwd.y, -1.0, 1.0))
	var roll_rad := atan2(-b.x.y, b.y.y)

	var ahead_h := terrain_h
	if GameState.world_ref and GameState.world_ref.terrain:
		var look_p := pos + Vector3(fwd.x, 0.0, fwd.z).normalized() * 900.0
		ahead_h = maxf(terrain_h, GameState.world_ref.terrain.get_height_at(look_p.x, look_p.z))
	var safe_floor := maxf(0.0, ahead_h) + 380.0
	var target_alt := maxf(1200.0, safe_floor)
	var target_pitch := clampf((target_alt - pos.y) * 0.0022, -0.25, 0.38)
	var p_cmd := clampf((target_pitch - pitch_rad) * 3.2, -0.8, 0.85)
	var r_cmd := clampf(-roll_rad * 2.2, -0.8, 0.8)
	return Vector3(p_cmd, r_cmd, 0.0)


func _process_landing_gear(state: PhysicsDirectBodyState3D, b: Basis, pos: Vector3, vel: Vector3, dt: float, terrain_h: float) -> void:
	on_ground = false
	on_carrier = false
	var space := state.get_space_state()

	if pos.y < -0.5:
		_trigger_crash("DENİZE ÇARPTIN!")
		return
	if pos.y < terrain_h + 0.55 and not gear_down and tas_mps > 30.0:
		_trigger_crash("ARAZİYE ÇARPTIN!")
		return

	if gear_anim < 0.75:
		var hull_q := PhysicsRayQueryParameters3D.create(pos + b.y * 0.5, pos - b.y * 0.9, 1 | 2)
		hull_q.exclude = [get_rid()]
		var hull_hit := space.intersect_ray(hull_q)
		if not hull_hit.is_empty() and tas_mps > 28.0:
			_trigger_crash("GÖVDE TEMASI!")
		return

	var legs: Array[Dictionary] = [
		{"local": Vector3(0.0, -0.52, -6.45), "rest": 1.28, "k": 210000.0, "c": 36000.0, "is_nose": true},
		{"local": Vector3(-1.55, -0.45, 1.35), "rest": 1.46, "k": 290000.0, "c": 46000.0, "is_nose": false},
		{"local": Vector3(1.55, -0.45, 1.35), "rest": 1.46, "k": 290000.0, "c": 46000.0, "is_nose": false},
	]

	var hit_carrier_now := false
	var hit_runway_now := false
	for leg in legs:
		var lpos: Vector3 = leg["local"]
		var rest_len: float = leg["rest"]
		var w_start := pos + b * lpos
		var w_end := w_start - b.y * rest_len
		var q := PhysicsRayQueryParameters3D.create(w_start, w_end, 1 | 2)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue

		on_ground = true
		var collider = hit.get("collider")
		if collider is Node:
			var cnode := collider as Node
			if cnode.is_in_group("carrier_deck"):
				hit_carrier_now = true
				on_carrier = true
			elif cnode.is_in_group("runway"):
				hit_runway_now = true

		var hit_pos: Vector3 = hit["position"]
		var dist := w_start.distance_to(hit_pos)
		var comp := clampf(rest_len - dist, 0.0, rest_len)
		var pt_vel := vel + state.angular_velocity.cross(w_start - pos)
		var v_up := pt_vel.dot(b.y)
		var spring_f := maxf(0.0, float(leg["k"]) * comp - float(leg["c"]) * v_up)
		state.apply_force(b.y * spring_f, w_start - pos)

		var v_side := pt_vel.dot(b.x)
		var lat_f := -b.x * clampf(v_side * 16000.0, -75000.0, 75000.0)
		var v_fwd := pt_vel.dot(-b.z)
		var brake_coeff := 4800.0 if wheel_brake_on else 18.0
		var roll_f := b.z * clampf(v_fwd * brake_coeff, -110000.0, 110000.0)
		state.apply_force(lat_f + roll_f, w_start - pos)

		if bool(leg["is_nose"]) and absf(v_fwd) > 1.0:
			var steer := ctrl_yaw + ctrl_roll * 0.45
			state.apply_torque(b.y * (-steer * 65000.0 * clampf(absf(v_fwd) / 25.0, 0.2, 1.0)))

	if on_ground and not hit_carrier_now and not hit_runway_now:
		if GameState.world_ref and GameState.world_ref.airbase and GameState.world_ref.airbase.has_method("is_point_on_airfield"):
			if GameState.world_ref.airbase.is_point_on_airfield(pos):
				hit_runway_now = true

	var first_touch: bool = on_ground and not _gear_was_down_touch
	if first_touch:
		_gear_was_down_touch = true
		AudioManager.play_sfx("touchdown_screech", "Exterior", -3.0)
		GameState.rumble_pulse(0.75, 0.45, 0.28)
		if vfx_controller and vfx_controller.has_method("spawn_tire_smoke"):
			vfx_controller.spawn_tire_smoke(pos - b.y * 1.6)
	elif not on_ground:
		_gear_was_down_touch = false

	var fwd_speed: float = vel.dot(-b.z)
	if hit_carrier_now:
		if not _was_on_carrier:
			_was_on_carrier = true
			_carrier_graded = false
			_carrier_td_vsi = vsi_mps
			_carrier_td_pos = pos
			_has_carrier_wire = false
			var sink_abs: float = absf(vsi_mps)
			if sink_abs > 13.0:
				_trigger_crash("GÜVERTEYE ÇOK SERT ÇARPTIN!")
				return
			elif sink_abs >= 8.5:
				_apply_hard_touchdown_damage(sink_abs, pos - b.y * 1.4, "TCG ANADOLU")
				if _crashed:
					return
		if not _has_carrier_wire and tailhook_down and GameState.world_ref and GameState.world_ref.tcg_anadolu:
			var cloc: Vector3 = GameState.world_ref.tcg_anadolu.to_local(pos)
			if cloc.z >= 24.0 and cloc.z <= 81.0:
				_has_carrier_wire = true
				_carrier_wire_pos = pos
				GameState.rumble_pulse(0.90, 0.60, 0.36)
		if _has_carrier_wire and tailhook_down and fwd_speed > 2.5 and throttle_cmd < 0.95:
			var arrest_f := b.z * minf(MASS_KG * 32.0, MASS_KG * fwd_speed * 2.2)
			state.apply_central_force(arrest_f)
		elif fwd_speed <= 3.0 and not _carrier_graded:
			_carrier_graded = true
			var grade_pos: Vector3 = _carrier_wire_pos if _has_carrier_wire else _carrier_td_pos
			if GameState.world_ref and GameState.world_ref.has_method("grade_carrier_landing"):
				GameState.world_ref.grade_carrier_landing(grade_pos, _carrier_td_vsi, fwd_speed)
	else:
		_was_on_carrier = false
		if on_ground:
			if hit_runway_now and _was_airborne and not _was_on_runway:
				_was_on_runway = true
				_runway_graded = false
				_runway_td_vsi = vsi_mps
				_runway_td_pos = pos
				var rw_sink: float = absf(vsi_mps)
				if rw_sink > 13.0:
					_trigger_crash("PİSTE ÇOK SERT ÇARPTIN!")
					return
				elif rw_sink >= 8.5:
					_apply_hard_touchdown_damage(rw_sink, pos - b.y * 1.4, "SARIYAR KULE")
					if _crashed:
						return
			elif first_touch and absf(vsi_mps) > 13.0:
				_trigger_crash("SERT YERE ÇARPMA!")
				return
			if hit_runway_now and _was_airborne and not _runway_graded and fwd_speed <= 12.0:
				_runway_graded = true
				_grade_runway_touchdown(fwd_speed)
		else:
			_carrier_graded = false
			_was_on_runway = false
			_runway_graded = false


func _apply_hard_touchdown_damage(sink_abs: float, contact_pos: Vector3, speaker: String) -> void:
	engine_damage = minf(1.0, engine_damage + 0.48)
	hull_hp = maxf(0.0, hull_hp - 32.0)
	if camera_ref:
		camera_ref.add_trauma(0.65)
	GameState.rumble_pulse(1.0, 0.80, 0.48)
	if vfx_controller:
		if vfx_controller.has_method("spawn_sparks"):
			vfx_controller.spawn_sparks(contact_pos)
		elif vfx_controller.has_method("spawn_explosion"):
			vfx_controller.spawn_explosion(contact_pos, 0.45)
	AudioManager.play_sfx("explosion_near", "Exterior", -4.0, 1.2)
	GameState.notify(
		"SERT TEMAS — MOTOR HASARI!",
		"Çökme: %.1f m/s · Motor: %%%d" % [sink_abs, int(round(engine_damage * 100.0))],
		Color(1.0, 0.48, 0.14)
	)
	AudioManager.play_radio("11_gemi_sert", "Çok sert indin KAAN! İniş takımı ve motor hasar aldı.", speaker)
	if hull_hp <= 0.0:
		_trigger_crash("SERT TEMAS — GÖVDE HASARI!")


func _grade_runway_touchdown(fwd_speed: float) -> void:
	if GameState.world_ref == null:
		return
	if GameState.world_ref.has_method("grade_runway_landing"):
		GameState.world_ref.grade_runway_landing(_runway_td_pos, _runway_td_vsi, fwd_speed)
	elif GameState.world_ref.airbase and GameState.world_ref.airbase.has_method("evaluate_runway_landing"):
		var res: Dictionary = GameState.world_ref.airbase.evaluate_runway_landing(_runway_td_pos, _runway_td_vsi, fwd_speed)
		GameState.last_landing_grade = res
		GameState.landing_graded.emit(res)
		var col := Color(0.25, 0.95, 0.45) if int(res.get("score", 0)) >= 75 else Color(0.95, 0.75, 0.25)
		GameState.notify(
			"%s (%d/100)" % [str(res.get("label", "")), int(res.get("score", 0))],
			"Çökme: %.1f m/s · Eksen Sapması: %.1f m" % [float(res.get("sink_mps", 0.0)), float(res.get("centerline_err_m", 0.0))],
			col
		)


func apply_combat_damage(amount: float) -> void:
	if _crashed:
		return
	hull_hp = maxf(0.0, hull_hp - amount)
	engine_damage = minf(1.0, engine_damage + (amount / 100.0) * 0.65)
	if camera_ref:
		camera_ref.add_trauma(clampf(amount / 45.0, 0.25, 0.85))
	GameState.rumble_pulse(0.95, 0.75, 0.42)
	if vfx_controller:
		if vfx_controller.has_method("spawn_sparks"):
			vfx_controller.spawn_sparks(global_position)
		elif vfx_controller.has_method("spawn_explosion"):
			vfx_controller.spawn_explosion(global_position, 0.55)
	AudioManager.play_sfx("explosion_near", "Exterior", -3.0, 1.15)
	GameState.notify(
		"İSABET ALINDI!",
		"Gövde: %%%d · Motor Hasarı: %%%d" % [int(round(hull_hp)), int(round(engine_damage * 100.0))],
		Color(1.0, 0.35, 0.2)
	)
	if hull_hp <= 0.0:
		_trigger_crash("DÜŞMAN FÜZESİ İSABETİ!")


func deploy_flares() -> void:
	if _crashed or _flare_cooldown > 0.0 or flare_count <= 0:
		return
	flare_count = maxi(0, flare_count - 2)
	_flare_cooldown = 0.35
	var now_s: float = float(Time.get_ticks_msec()) * 0.001
	last_flare_time = now_s
	flare_drop_times.append(now_s)
	while flare_drop_times.size() > 12:
		flare_drop_times.pop_front()
	var b: Basis = global_transform.basis
	var pos_l: Vector3 = global_position - b.x * 1.2 + b.z * 2.5
	var pos_r: Vector3 = global_position + b.x * 1.2 + b.z * 2.5
	if vfx_controller and vfx_controller.has_method("spawn_flare_salvo"):
		vfx_controller.spawn_flare_salvo(pos_l, pos_r, linear_velocity)
	if AudioManager._sfx_streams.has("flare_pop"):
		AudioManager.play_sfx("flare_pop", "Exterior", -2.0)
	elif AudioManager._sfx_streams.has("flare_deploy"):
		AudioManager.play_sfx("flare_deploy", "Exterior", -2.0)
	else:
		AudioManager.play_sfx("gear_move", "Exterior", -7.0, 2.2)
	GameState.rumble_pulse(0.26, 0.48, 0.14)
	GameState.notify("FLARE SALVO", "Kalan: %d" % flare_count, Color(1.0, 0.78, 0.25))


func get_recent_flare_count(window_s: float = 2.8) -> int:
	var now_s: float = float(Time.get_ticks_msec()) * 0.001
	var count: int = 0
	for t: float in flare_drop_times:
		if (now_s - t) <= window_s:
			count += 1
	return count


func _trigger_crash(reason: String) -> void:
	if _crashed:
		return
	_crashed = true
	_crash_timer = 0.0
	_crash_reason = reason
	hull_hp = 0.0
	if camera_ref:
		camera_ref.add_trauma(0.95)
	GameState.rumble_pulse(1.0, 0.90, 0.60)
	if vfx_controller and vfx_controller.has_method("spawn_explosion"):
		vfx_controller.spawn_explosion(global_position, 2.2)
	AudioManager.play_delayed_explosion(global_position, global_position, 1.5)
	GameState.notify("UÇAK DÜŞTÜ", reason, Color(1.0, 0.25, 0.2))
	if not GameState.qa_mode:
		GameState.crash_state_changed.emit(true, reason)
	aircraft_crashed.emit(reason)


func _update_articulated_nodes(delta: float) -> void:
	if _canopy_piv:
		_canopy_piv.rotation_degrees.x = canopy_anim * 38.0
	if _ail_l:
		_ail_l.rotation_degrees.x = ctrl_roll * 22.0
	if _ail_r:
		_ail_r.rotation_degrees.x = -ctrl_roll * 22.0
	if _flap_l:
		_flap_l.rotation_degrees.x = -flap_anim * 28.0
	if _flap_r:
		_flap_r.rotation_degrees.x = -flap_anim * 28.0
	if _stab_l:
		_stab_l.rotation_degrees.x = (ctrl_pitch * 18.0) + (ctrl_roll * 6.0)
	if _stab_r:
		_stab_r.rotation_degrees.x = (ctrl_pitch * 18.0) - (ctrl_roll * 6.0)
	if _rud_l:
		_rud_l.rotation_degrees.y = -ctrl_yaw * 22.0
	if _rud_r:
		_rud_r.rotation_degrees.y = -ctrl_yaw * 22.0
	if _speed_brake:
		_speed_brake.rotation_degrees.x = lerpf(_speed_brake.rotation_degrees.x, 42.0 if air_brake_on else 0.0, clampf(delta * 8.0, 0.0, 1.0))

	var g_rot := (1.0 - gear_anim) * 86.0
	if _gear_nose:
		_gear_nose.visible = gear_anim > 0.04
		_gear_nose.rotation_degrees.x = g_rot
	if _gear_left:
		_gear_left.visible = gear_anim > 0.04
		_gear_left.rotation_degrees.z = g_rot
	if _gear_right:
		_gear_right.visible = gear_anim > 0.04
		_gear_right.rotation_degrees.z = -g_rot

	var door_open: float = clampf(gear_anim * 2.4, 0.0, 1.0)
	for gd in _gear_doors:
		if is_instance_valid(gd):
			var dname: String = gd.name
			if dname.ends_with("_L") or dname.contains("Left"):
				gd.rotation_degrees.z = -door_open * 85.0
			elif dname.ends_with("_R") or dname.contains("Right"):
				gd.rotation_degrees.z = door_open * 85.0
			else:
				gd.rotation_degrees.z = door_open * 85.0

	if _weapon_bay_l:
		_weapon_bay_l.rotation_degrees.z = -_weapon_bay_anim * 85.0
	if _weapon_bay_r:
		_weapon_bay_r.rotation_degrees.z = _weapon_bay_anim * 85.0
	if _tailhook_piv:
		_tailhook_piv.rotation_degrees.x = tailhook_anim * 48.0

	if _stick_piv:
		_stick_piv.rotation_degrees.x = ctrl_pitch * 14.0
		_stick_piv.rotation_degrees.z = -ctrl_roll * 14.0
	if _thr_piv:
		_thr_piv.rotation_degrees.x = -throttle_cmd * 32.0


func _update_g_physiology(_delta: float) -> void:
	g_tolerance = 1.0
	g_blackout = 0.0
	g_redout = 0.0


func _get_all_hostiles() -> Array[Node3D]:
	var hostiles: Array[Node3D] = []
	for grp_name: String in ["target_drones", "aggressors"]:
		for n in get_tree().get_nodes_in_group(grp_name):
			if n is Node3D and is_instance_valid(n):
				var dn := n as Node3D
				if not hostiles.has(dn):
					hostiles.append(dn)
	return hostiles


func _cycle_target_lock() -> void:
	var drones: Array[Node3D] = _get_all_hostiles()
	if drones.is_empty():
		locked_target = null
		lock_progress = 0.0
		return
	var best_idx := -1
	if locked_target and is_instance_valid(locked_target):
		best_idx = drones.find(locked_target)
	var next_idx := (best_idx + 1) % drones.size()
	locked_target = drones[next_idx]
	lock_progress = 0.15
	AudioManager.play_sfx("lock_search", "Warnings", -5.0)


func _update_radar_lock(delta: float) -> void:
	if locked_target == null or not is_instance_valid(locked_target):
		var drones: Array[Node3D] = _get_all_hostiles()
		var fwd := -global_transform.basis.z
		var best_dist := 18000.0
		for dn in drones:
			var to_d := dn.global_position - global_position
			var dist := to_d.length()
			if dist < best_dist and to_d.normalized().dot(fwd) > 0.70:
				best_dist = dist
				locked_target = dn
				lock_progress = 0.0
		return

	var to_t := locked_target.global_position - global_position
	var rng := to_t.length()
	var cone := to_t.normalized().dot(-global_transform.basis.z)
	if cone > 0.60 and rng < 22000.0:
		var prev := lock_progress
		lock_progress = minf(1.0, lock_progress + delta * 0.85)
		if prev < 1.0 and lock_progress >= 1.0:
			AudioManager.play_sfx("lock_acquired", "Warnings", -3.0)
	else:
		lock_progress = maxf(0.0, lock_progress - delta * 0.6)
		if rng > 24000.0:
			locked_target = null


func get_selected_weapon_name() -> String:
	match selected_weapon:
		0:
			return "GÖKDOĞAN BVR"
		1:
			return "BOZDOĞAN WVR"
		_:
			return "20MM DÖNER TOP"


func _try_fire_missile() -> void:
	if _crashed or _missile_cooldown > 0.0:
		return
	var use_bozdogan: bool = (selected_weapon == 1)
	if selected_weapon == 2:
		if gokdogan_count > 0:
			use_bozdogan = false
		elif bozdogan_count > 0:
			use_bozdogan = true
		else:
			return
	if use_bozdogan:
		if bozdogan_count <= 0:
			return
		bozdogan_count -= 1
	else:
		if gokdogan_count <= 0:
			return
		gokdogan_count -= 1

	if locked_target == null or not is_instance_valid(locked_target):
		_cycle_target_lock()
	_missile_cooldown = 0.75
	_weapon_bay_timer = 0.9
	AudioManager.play_sfx("missile_launch", "Exterior", -1.0)
	if camera_ref:
		camera_ref.add_trauma(0.32)
	GameState.rumble_pulse(0.68, 0.42, 0.26)
	missile_fired.emit(locked_target, use_bozdogan)


func _try_fire_cannon() -> void:
	if _crashed or _cannon_cooldown > 0.0 or cannon_ammo <= 0:
		return
	cannon_ammo -= 1
	_cannon_cooldown = 0.055
	if GameState.world_ref and GameState.world_ref.has_method("spawn_cannon_round"):
		var b := global_transform.basis
		var muzzle := global_position - b.z * 7.0 + b.x * 0.9 - b.y * 0.2
		GameState.world_ref.spawn_cannon_round(muzzle, -b.z, linear_velocity)


func _compute_rwr_status() -> Dictionary:
	var threat: bool = false
	var bearing_deg: float = 0.0
	var best_dist: float = INF
	for m in GameState.active_enemy_missiles:
		if m is Node3D and is_instance_valid(m):
			var mn := m as Node3D
			var to_m: Vector3 = mn.global_position - global_position
			var dist_sq: float = to_m.length_squared()
			if dist_sq < best_dist:
				best_dist = dist_sq
				threat = true
				bearing_deg = fposmod(rad_to_deg(atan2(to_m.x, -to_m.z)), 360.0)
	return {"rwr_threat": threat, "rwr_bearing_deg": bearing_deg}


func _compute_ils_status() -> Dictionary:
	var empty_res := {
		"ils_active": false,
		"ils_loc_err": 0.0,
		"ils_gs_err": 0.0,
		"ils_dist_km": 0.0,
		"ils_target_name": "",
	}
	if on_ground or not (gear_down or flaps_down or GameState.current_scenario == GameState.Scenario.CARRIER_APPROACH):
		return empty_res
	if GameState.world_ref == null:
		return empty_res
	var carrier_ils: Dictionary = {}
	var airbase_ils: Dictionary = {}
	if GameState.world_ref.tcg_anadolu and GameState.world_ref.tcg_anadolu.has_method("get_ils_deviation"):
		carrier_ils = GameState.world_ref.tcg_anadolu.get_ils_deviation(global_position)
	if GameState.world_ref.airbase and GameState.world_ref.airbase.has_method("get_ils_deviation"):
		airbase_ils = GameState.world_ref.airbase.get_ils_deviation(global_position)

	var c_act: bool = bool(carrier_ils.get("active", false))
	var a_act: bool = bool(airbase_ils.get("active", false))
	var chosen: Dictionary = {}
	if c_act and a_act:
		if GameState.current_scenario == GameState.Scenario.CARRIER_APPROACH or GameState.current_scenario == GameState.Scenario.FLEET_DEFENSE:
			chosen = carrier_ils
		elif float(carrier_ils.get("dist_km", 99.0)) <= float(airbase_ils.get("dist_km", 99.0)):
			chosen = carrier_ils
		else:
			chosen = airbase_ils
	elif c_act:
		chosen = carrier_ils
	elif a_act:
		chosen = airbase_ils

	if chosen.is_empty():
		return empty_res
	return {
		"ils_active": true,
		"ils_loc_err": float(chosen.get("loc_err", 0.0)),
		"ils_gs_err": float(chosen.get("gs_err", 0.0)),
		"ils_dist_km": float(chosen.get("dist_km", 0.0)),
		"ils_target_name": str(chosen.get("target_name", "")),
	}


func get_flight_telemetry() -> Dictionary:
	var tick_key: int = ((int(Engine.get_process_frames()) * 64 + (int(Engine.get_physics_frames()) & 63)) * 4) + (1 if Engine.is_in_physics_frame() else 0) + (2 if _crashed else 0)
	if tick_key == _cached_tel_tick and not _cached_telemetry.is_empty():
		return _cached_telemetry

	var fwd := -global_transform.basis.z
	var h_xz := Vector2(fwd.x, fwd.z)
	var hdg := fposmod(rad_to_deg(atan2(h_xz.x, -h_xz.y)), 360.0)
	var pitch_d := rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
	var roll_d := rad_to_deg(atan2(-global_transform.basis.x.y, global_transform.basis.y.y))
	var rwr: Dictionary = _compute_rwr_status()
	var ils_allowed: bool = (not on_ground) and (gear_down or flaps_down or GameState.current_scenario == GameState.Scenario.CARRIER_APPROACH)
	var ils: Dictionary = _compute_ils_status() if ils_allowed else {}
	_cached_telemetry = {
		"ias_knots": ias_mps * 1.94384,
		"tas_mps": tas_mps,
		"mach": mach,
		"alt_msl_m": alt_msl_m,
		"alt_agl_m": alt_agl_m,
		"vsi_mps": vsi_mps,
		"heading_deg": hdg,
		"pitch_deg": pitch_d,
		"roll_deg": roll_d,
		"aoa_deg": aoa_deg,
		"g_load": g_load,
		"throttle": throttle_cmd,
		"engine_rpm": engine_rpm,
		"ab_active": engine_on and engine_rpm > 0.99,
		"engine_on": engine_on,
		"fuel_pct": fuel_pct,
		"gear_down": gear_down,
		"flaps_down": flaps_down,
		"tailhook_down": tailhook_down,
		"brake_on": wheel_brake_on or air_brake_on,
		"canopy_open": canopy_open,
		"autopilot_on": autopilot_on,
		"g_blackout": g_blackout,
		"g_redout": g_redout,
		"stall_warn": stall_warn,
		"pullup_warn": pullup_warn,
		"on_ground": on_ground,
		"on_carrier": on_carrier,
		"selected_weapon": selected_weapon,
		"weapon_name": get_selected_weapon_name(),
		"gokdogan_count": gokdogan_count,
		"bozdogan_count": bozdogan_count,
		"cannon_ammo": cannon_ammo,
		"flare_count": flare_count,
		"hull_hp": hull_hp,
		"engine_damage": engine_damage,
		"crashed": _crashed,
		"crash_reason": _crash_reason,
		"rwr_threat": bool(rwr.get("rwr_threat", false)),
		"rwr_bearing_deg": float(rwr.get("rwr_bearing_deg", 0.0)),
		"ils_active": ils_allowed and bool(ils.get("ils_active", false)),
		"ils_loc_err": float(ils.get("ils_loc_err", 0.0)),
		"ils_gs_err": float(ils.get("ils_gs_err", 0.0)),
		"ils_dist_km": float(ils.get("ils_dist_km", 0.0)),
		"ils_target_name": str(ils.get("ils_target_name", "")),
		"locked_target": locked_target,
		"lock_progress": lock_progress,
		"flight_path_vel": linear_velocity,
		"aim_dir": aim_dir,
		"control_mode": GameState.control_mode,
	}
	_cached_tel_tick = tick_key
	return _cached_telemetry


func capture_replay_frame() -> Dictionary:
	return {
		"t": global_transform,
		"rpm": engine_rpm,
		"ab": engine_on and engine_rpm > 0.99,
		"gear": gear_anim,
		"flap": flap_anim,
		"canopy": canopy_anim,
		"tailhook": tailhook_anim,
		"bay": _weapon_bay_anim,
		"pitch": ctrl_pitch,
		"roll": ctrl_roll,
		"yaw": ctrl_yaw,
	}


func apply_replay_frame(f: Dictionary) -> void:
	global_transform = f["t"]
	_cached_tel_tick = -1
	engine_rpm = float(f["rpm"])
	gear_anim = float(f["gear"])
	flap_anim = float(f["flap"])
	canopy_anim = float(f["canopy"])
	tailhook_anim = float(f.get("tailhook", 0.0))
	_weapon_bay_anim = float(f.get("bay", 0.0))
	ctrl_pitch = float(f["pitch"])
	ctrl_roll = float(f["roll"])
	ctrl_yaw = float(f["yaw"])
	_update_articulated_nodes(0.016)
