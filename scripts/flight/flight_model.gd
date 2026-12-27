class_name KaanAircraft
extends RigidBody3D

signal missile_fired(target: Node3D)
signal weapon_changed(weapon_name: String)
signal aircraft_crashed(reason: String)

const MASS_KG: float = 18500.0
const WING_AREA: float = 62.0
const MAX_MIL_THRUST_N: float = 165000.0
const MAX_AB_THRUST_N: float = 268000.0

# State
var throttle_cmd: float = 0.72  # 0.0..1.2 (>0.99 = Afterburner)
var engine_on: bool = true
var engine_rpm: float = 0.72
var fuel_pct: float = 100.0

var gear_down: bool = false
var gear_anim: float = 0.0  # 0=retracted, 1=extended
var flaps_down: bool = false
var flap_anim: float = 0.0
var air_brake_on: bool = false
var wheel_brake_on: bool = false
var canopy_open: bool = false
var canopy_anim: float = 0.0
var autopilot_on: bool = false

# Combat & Weapons
var selected_weapon: int = 0  # 0 = GOKDOGAN, 1 = 20mm TOP
var gokdogan_count: int = 6
var cannon_ammo: int = 500
var locked_target: Node3D = null
var lock_progress: float = 0.0
var _cannon_cooldown: float = 0.0
var _missile_cooldown: float = 0.0

# Telemetry cache
var ias_mps: float = 210.0
var tas_mps: float = 210.0
var mach: float = 0.65
var aoa_deg: float = 2.0
var beta_deg: float = 0.0
var g_load: float = 1.0
var alt_msl_m: float = 1450.0
var alt_agl_m: float = 1450.0
var vsi_mps: float = 0.0
var on_ground: bool = false
var on_carrier: bool = false
var _was_on_carrier: bool = false
var _carrier_graded: bool = false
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
var _stick_piv: Node3D = null
var _thr_piv: Node3D = null

# Optional VFX / Weapon / World hooks
var vfx_controller: Node = null
var camera_ref: AircraftCamera = null
var _gear_was_down_touch: bool = false


func _ready() -> void:
	mass = MASS_KG
	gravity_scale = 1.0
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	collision_layer = 4
	collision_mask = 1 | 2

	# Realistic fighter moments of inertia (Ix=roll, Iy=yaw, Iz=pitch -> Godot X=pitch, Y=yaw, Z=roll)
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
	_stick_piv = _find_node(model_root, "Stick_Pivot")
	_thr_piv = _find_node(model_root, "Throttle_Pivot")


func _find_node(root: Node, target_name: String) -> Node3D:
	if root.name == target_name and root is Node3D:
		return root as Node3D
	for c in root.get_children():
		var found := _find_node(c, target_name)
		if found:
			return found
	return null


func reset_to_pose(pos: Vector3, yaw_deg: float, speed_mps: float, gear: bool, engine: bool) -> void:
	_crashed = false
	_crash_timer = 0.0
	_carrier_graded = false
	_was_on_carrier = false
	on_ground = false
	on_carrier = false
	g_blackout = 0.0
	g_redout = 0.0
	g_tolerance = 1.0
	gear_down = gear
	gear_anim = 1.0 if gear else 0.0
	flaps_down = gear
	flap_anim = 1.0 if gear else 0.0
	air_brake_on = false
	wheel_brake_on = false
	engine_on = engine
	throttle_cmd = 0.72 if speed_mps > 80.0 else (0.0 if not engine else 0.25)
	engine_rpm = throttle_cmd if engine else 0.0
	autopilot_on = false

	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var xf := Transform3D(b, pos)
	var vel := -b.z * speed_mps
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
	if camera_ref:
		camera_ref.snap_immediately()


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return
	if event.is_action_pressed("toggle_gear"):
		gear_down = not gear_down
		AudioManager.play_sfx("gear_move", "Cockpit", -4.0)
		GameState.notify("İNİŞ TAKIMI", "AÇILIYOR" if gear_down else "TOPLANIYOR")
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
		GameState.notify("OTOPİLOT", "DEVREDE" if autopilot_on else "DEVRE DIŞI")
	elif event.is_action_pressed("toggle_mouse_flight"):
		GameState.mouse_flight_enabled = not GameState.mouse_flight_enabled
		GameState.notify("FARE KONTROLÜ", "AÇIK" if GameState.mouse_flight_enabled else "KAPALI")
	elif event.is_action_pressed("weapon_switch"):
		selected_weapon = (selected_weapon + 1) % 2
		var wname := "GÖKDOĞAN BVR" if selected_weapon == 0 else "20MM DÖNER TOP"
		weapon_changed.emit(wname)
		GameState.notify("SİLAH SEÇİMİ", wname)
	elif event.is_action_pressed("target_lock"):
		_cycle_target_lock()
	elif event.is_action_pressed("fire_missile"):
		_try_fire_missile()


func _process(delta: float) -> void:
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return

	_cannon_cooldown = maxf(0.0, _cannon_cooldown - delta)
	_missile_cooldown = maxf(0.0, _missile_cooldown - delta)

	# Continuous throttle & wheel brake
	if not bot_override:
		if Input.is_action_pressed("throttle_up"):
			throttle_cmd = clampf(throttle_cmd + delta * 0.62, 0.0, 1.20)
		if Input.is_action_pressed("throttle_down"):
			throttle_cmd = clampf(throttle_cmd - delta * 0.62, 0.0, 1.20)
		wheel_brake_on = Input.is_action_pressed("wheel_brake")

	# Continuous cannon trigger
	if Input.is_action_pressed("fire_cannon") or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not GameState.is_map_open):
		if selected_weapon == 1 or Input.is_action_pressed("fire_cannon"):
			_try_fire_cannon()

	# Spool engines
	var target_rpm := throttle_cmd if engine_on else 0.0
	var spool_rate := 0.55 if target_rpm > engine_rpm else 0.75
	engine_rpm = lerpf(engine_rpm, target_rpm, clampf(delta * spool_rate * 2.2, 0.0, 1.0))
	if engine_on:
		var burn := (0.008 + (0.032 if engine_rpm > 0.99 else 0.0)) * delta
		fuel_pct = maxf(0.0, fuel_pct - burn)
		if fuel_pct <= 0.01:
			engine_on = false

	# Animate articulated parts smoothly
	gear_anim = move_toward(gear_anim, 1.0 if gear_down else 0.0, delta * 0.55)
	flap_anim = move_toward(flap_anim, 1.0 if flaps_down else 0.0, delta * 0.85)
	canopy_anim = move_toward(canopy_anim, 1.0 if canopy_open else 0.0, delta * 0.65)
	_update_articulated_nodes(delta)

	# Update radar lock progression
	_update_radar_lock(delta)

	# Update physiological G-load blackout / redout
	_update_g_physiology(delta)

	# Update audio & water spray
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
		_crash_timer += delta
		if _crash_timer > 2.4:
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

	# Gather FBW pilot inputs
	var pitch_in := 0.0
	var roll_in := 0.0
	var yaw_in := 0.0
	if bot_override:
		pitch_in = clampf(bot_pitch, -1.0, 1.0)
		roll_in = clampf(bot_roll, -1.0, 1.0)
		yaw_in = clampf(bot_yaw, -1.0, 1.0)
		throttle_cmd = clampf(bot_throttle, 0.0, 1.20)
	elif autopilot_on:
		var ap := _compute_autopilot(b, pos, terrain_h)
		pitch_in = ap.x
		roll_in = ap.y
		yaw_in = ap.z
	else:
		var key_p := Input.get_axis("pitch_down", "pitch_up")
		var key_r := Input.get_axis("roll_left", "roll_right")
		yaw_in = Input.get_axis("yaw_left", "yaw_right")
		if GameState.mouse_flight_enabled and not GameState.is_map_open:
			var vp_size := get_viewport().get_visible_rect().size
			var mpos := get_viewport().get_mouse_position()
			var rel := (mpos - vp_size * 0.5) / (minf(vp_size.x, vp_size.y) * 0.42)
			if rel.length() > 0.04:
				var m_roll := clampf(rel.x, -1.0, 1.0)
				var m_pitch := clampf(-rel.y, -1.0, 1.0)
				roll_in = clampf(m_roll + key_r, -1.0, 1.0)
				pitch_in = clampf(m_pitch + key_p, -1.0, 1.0)
			else:
				roll_in = key_r
				pitch_in = key_p
		else:
			roll_in = key_r
			pitch_in = key_p

	# AoA limiter & smooth FBW surface response
	if aoa_deg > 25.0 and pitch_in > 0.0:
		pitch_in *= clampf(1.0 - (aoa_deg - 25.0) / 10.0, 0.1, 1.0)

	ctrl_pitch = lerpf(ctrl_pitch, pitch_in, clampf(dt * 9.0, 0.0, 1.0))
	ctrl_roll = lerpf(ctrl_roll, roll_in, clampf(dt * 11.0, 0.0, 1.0))
	ctrl_yaw = lerpf(ctrl_yaw, yaw_in, clampf(dt * 8.0, 0.0, 1.0))

	# Dynamic pressure
	var qbar := 0.5 * rho * tas_mps * tas_mps

	# Lift curve Cl(alpha): linear + 5th-gen vortex lift up to 26 deg, smooth stall beyond
	var cl_alpha := 4.4 * sin(alpha) * cos(alpha)
	if absf(alpha) > deg_to_rad(25.0):
		var stall_t := clampf((absf(alpha) - deg_to_rad(25.0)) / deg_to_rad(18.0), 0.0, 1.0)
		cl_alpha = lerpf(cl_alpha, 1.15 * sin(2.0 * alpha), stall_t)
	var flap_cl := flap_anim * 0.42
	# Ground effect boost below 14m AGL
	var ge_boost := 1.0 + (0.20 * pow(clampf(1.0 - alt_agl_m / 14.0, 0.0, 1.0), 2.0))
	var cl := (cl_alpha + flap_cl) * ge_boost

	# Drag curve Cd: parasitic + gear + flap + airbrake + induced + transonic wave drag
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
		# Lift perpendicular to vel_dir in aircraft symmetry plane (projected up)
		var wing_right := b.x
		var lift_dir := wing_right.cross(vel_dir).normalized()
		if lift_dir.dot(b.y) < 0.0 and cl >= 0.0:
			lift_dir = -lift_dir
		# Sideforce from fuselage & vertical tails
		var side_mag := -qbar * WING_AREA * 0.72 * sin(beta)
		total_aero_force = lift_dir * lift_mag - vel_dir * drag_mag + wing_right * side_mag

	# Gravity + Engine Thrust
	var thrust_mag := 0.0
	if engine_on and fuel_pct > 0.0:
		var rho_ratio := pow(clampf(rho / 1.225, 0.08, 1.0), 0.72)
		var ram_factor := 1.0 + clampf((mach - 0.5) * 0.16, 0.0, 0.22)
		if engine_rpm <= 0.99:
			thrust_mag = MAX_MIL_THRUST_N * (engine_rpm / 0.99) * rho_ratio * ram_factor
		else:
			var ab_t := (engine_rpm - 0.99) / 0.21
			thrust_mag = lerpf(MAX_MIL_THRUST_N, MAX_AB_THRUST_N, ab_t) * rho_ratio * ram_factor

	var thrust_force := -b.z * thrust_mag
	state.apply_central_force(total_aero_force + thrust_force)

	# Rotational Dynamics & FBW Control Torques (local frame)
	var omega_loc := inv_b * omega
	var p := -omega_loc.z  # roll rate (+ = roll right)
	var q := omega_loc.x   # pitch rate (+ = pitch up)
	var r := -omega_loc.y  # yaw rate (+ = yaw right)

	var ctrl_q := clampf(qbar / 9500.0, 0.14, 1.35)
	var damp_q := clampf(qbar / 6000.0, 0.10, 2.2)

	# Pitch torque (+X local): pilot demand + AoA weathercock stability + pitch damping + FBW level trim
	var stab_pitch := -165000.0 * damp_q * (alpha - deg_to_rad(1.1))
	var damp_pitch := -195000.0 * damp_q * q
	var cmd_pitch := 420000.0 * ctrl_q * ctrl_pitch
	# Gentle FBW pitch-rate hold when stick neutral
	if absf(ctrl_pitch) < 0.05 and not on_ground:
		cmd_pitch += -125000.0 * q

	# Roll torque (-Z local): pilot roll rate demand + dihedral stability + strong roll damping
	var cmd_roll := 285000.0 * ctrl_q * ctrl_roll
	var damp_roll := -98000.0 * damp_q * p
	var dihedral := -42000.0 * damp_q * sin(beta)

	# Yaw torque (-Y local): rudder + weathercock directional stability + yaw damper
	var cmd_yaw := 180000.0 * ctrl_q * ctrl_yaw
	var weathercock := 155000.0 * damp_q * sin(beta)
	var damp_yaw := -135000.0 * damp_q * r

	var torque_loc := Vector3(
		cmd_pitch + stab_pitch + damp_pitch,
		-(cmd_yaw + weathercock + damp_yaw),
		-(cmd_roll + dihedral + damp_roll)
	)
	state.apply_torque(b * torque_loc)

	# Landing Gear Raycasts & TCG Anadolu Carrier Deck Arresting Hook
	_process_landing_gear(state, b, pos, vel, dt, terrain_h)

	# Stall & Pull-up alerts + G-load calculation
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
	var roll_rad := atan2(b.x.y, b.y.y)

	# Look ahead 900m for terrain avoidance!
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

	# Crash check if fuselage hits water or terrain directly while gear up / extreme impact
	if pos.y < -0.5:
		_trigger_crash("DENİZE ÇARPTIN!")
		return
	if pos.y < terrain_h + 0.55 and not gear_down and tas_mps > 30.0:
		_trigger_crash("ARAZİYE ÇARPTIN!")
		return

	if gear_anim < 0.75:
		# Still check body hull raycast against carrier/ground to prevent falling through deck
		var hull_q := PhysicsRayQueryParameters3D.create(pos + b.y * 0.5, pos - b.y * 0.9, 1 | 2)
		hull_q.exclude = [get_rid()]
		var hull_hit := space.intersect_ray(hull_q)
		if not hull_hit.is_empty() and tas_mps > 28.0:
			_trigger_crash("GÖVDE TEMASI!")
		return

	# 3 Gear legs in local coordinates (Godot: Nose -Z, Main +Z)
	var legs: Array[Dictionary] = [
		{"local": Vector3(0.0, -0.52, -6.45), "rest": 1.32, "k": 210000.0, "c": 36000.0, "is_nose": true},
		{"local": Vector3(-1.55, -0.45, 1.35), "rest": 1.38, "k": 290000.0, "c": 46000.0, "is_nose": false},
		{"local": Vector3(1.55, -0.45, 1.35), "rest": 1.38, "k": 290000.0, "c": 46000.0, "is_nose": false},
	]

	var hit_carrier_now := false
	var contacts := 0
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

		contacts += 1
		on_ground = true
		var collider = hit.get("collider")
		if collider is Node and (collider as Node).is_in_group("carrier_deck"):
			hit_carrier_now = true
			on_carrier = true

		var hit_pos: Vector3 = hit["position"]
		var dist := w_start.distance_to(hit_pos)
		var comp := clampf(rest_len - dist, 0.0, rest_len)
		var pt_vel := vel + state.angular_velocity.cross(w_start - pos)
		var v_up := pt_vel.dot(b.y)
		var spring_f := maxf(0.0, float(leg["k"]) * comp - float(leg["c"]) * v_up)
		state.apply_force(b.y * spring_f, w_start - pos)

		# Lateral tire grip + rolling / braking friction
		var v_side := pt_vel.dot(b.x)
		var lat_f := -b.x * clampf(v_side * 16000.0, -75000.0, 75000.0)
		var v_fwd := pt_vel.dot(-b.z)
		var brake_coeff := 4800.0 if wheel_brake_on else 320.0
		var roll_f := b.z * clampf(v_fwd * brake_coeff, -110000.0, 110000.0)
		state.apply_force(lat_f + roll_f, w_start - pos)

		# Nose wheel steering on deck/runway
		if bool(leg["is_nose"]) and absf(v_fwd) > 1.0:
			var steer := ctrl_yaw + ctrl_roll * 0.45
			state.apply_torque(b.y * (-steer * 65000.0 * clampf(absf(v_fwd) / 25.0, 0.2, 1.0)))

	if on_ground and not _gear_was_down_touch:
		_gear_was_down_touch = true
		AudioManager.play_sfx("touchdown_screech", "Exterior", -3.0)
		if vfx_controller and vfx_controller.has_method("spawn_tire_smoke"):
			vfx_controller.spawn_tire_smoke(pos - b.y * 1.6)
	elif not on_ground:
		_gear_was_down_touch = false

	# Carrier Arresting Wire Hook!
	if hit_carrier_now:
		var fwd_speed := vel.dot(-b.z)
		if not _was_on_carrier:
			_was_on_carrier = true
			_carrier_graded = false
			if absf(vsi_mps) > 11.5:
				_trigger_crash("GÜVERTEYE ÇOK SERT ÇARPTIN!")
				return
		# Strong arresting cable braking once wheels are on carrier deck & throttle < AB
		if fwd_speed > 2.5 and throttle_cmd < 0.95:
			var arrest_f := b.z * minf(MASS_KG * 32.0, MASS_KG * fwd_speed * 2.2)
			state.apply_central_force(arrest_f)
		elif fwd_speed <= 3.0 and not _carrier_graded:
			_carrier_graded = true
			if GameState.world_ref and GameState.world_ref.has_method("grade_carrier_landing"):
				GameState.world_ref.grade_carrier_landing(pos, vsi_mps, fwd_speed)
	else:
		_was_on_carrier = false
		if not on_ground:
			_carrier_graded = false


func _trigger_crash(reason: String) -> void:
	if _crashed:
		return
	_crashed = true
	_crash_timer = 0.0
	if camera_ref:
		camera_ref.add_trauma(0.95)
	if vfx_controller and vfx_controller.has_method("spawn_explosion"):
		vfx_controller.spawn_explosion(global_position, 2.2)
	AudioManager.play_delayed_explosion(global_position, global_position, 1.5)
	GameState.notify("UÇAK DÜŞTÜ", reason, Color(1.0, 0.25, 0.2))
	aircraft_crashed.emit(reason)


func _update_articulated_nodes(delta: float) -> void:
	# Front-hinged Canopy_Pivot: positive X rotation lifts rear upward cleanly!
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
		_gear_left.rotation_degrees.z = -g_rot
	if _gear_right:
		_gear_right.visible = gear_anim > 0.04
		_gear_right.rotation_degrees.z = g_rot

	if _stick_piv:
		_stick_piv.rotation_degrees.x = ctrl_pitch * 14.0
		_stick_piv.rotation_degrees.z = -ctrl_roll * 14.0
	if _thr_piv:
		_thr_piv.rotation_degrees.x = -throttle_cmd * 32.0


func _update_g_physiology(delta: float) -> void:
	if g_load > 6.2:
		g_tolerance = maxf(0.0, g_tolerance - delta * (g_load - 6.0) * 0.16)
	else:
		g_tolerance = minf(1.0, g_tolerance + delta * 0.35)

	var target_bo := clampf(1.0 - g_tolerance * 1.35, 0.0, 0.96) if g_load > 6.8 else 0.0
	if g_load > 9.5:
		target_bo = maxf(target_bo, 0.72)
	g_blackout = lerpf(g_blackout, target_bo, clampf(delta * 3.5, 0.0, 1.0))

	var target_ro := clampf((-g_load - 2.6) / 3.0, 0.0, 0.75) if g_load < -2.6 else 0.0
	g_redout = lerpf(g_redout, target_ro, clampf(delta * 4.5, 0.0, 1.0))


func _cycle_target_lock() -> void:
	var drones := get_tree().get_nodes_in_group("target_drones")
	if drones.is_empty():
		locked_target = null
		lock_progress = 0.0
		return
	var best_idx := -1
	if locked_target and is_instance_valid(locked_target):
		best_idx = drones.find(locked_target)
	var next_idx := (best_idx + 1) % drones.size()
	locked_target = drones[next_idx] as Node3D
	lock_progress = 0.15
	AudioManager.play_sfx("lock_search", "Warnings", -5.0)


func _update_radar_lock(delta: float) -> void:
	if locked_target == null or not is_instance_valid(locked_target):
		# Auto-acquire nearest drone in front cone if none selected
		var drones := get_tree().get_nodes_in_group("target_drones")
		var fwd := -global_transform.basis.z
		var best_dist := 18000.0
		for d in drones:
			if d is Node3D and is_instance_valid(d):
				var dn := d as Node3D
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


func _try_fire_missile() -> void:
	if _missile_cooldown > 0.0 or gokdogan_count <= 0:
		return
	if locked_target == null or not is_instance_valid(locked_target):
		_cycle_target_lock()
	gokdogan_count -= 1
	_missile_cooldown = 0.75
	AudioManager.play_sfx("missile_launch", "Exterior", -1.0)
	if camera_ref:
		camera_ref.add_trauma(0.32)
	missile_fired.emit(locked_target)


func _try_fire_cannon() -> void:
	if _cannon_cooldown > 0.0 or cannon_ammo <= 0:
		return
	cannon_ammo -= 1
	_cannon_cooldown = 0.055
	AudioManager.play_sfx("cannon_loop", "Exterior", -6.0, randf_range(0.95, 1.05))
	if GameState.world_ref and GameState.world_ref.has_method("spawn_cannon_round"):
		var b := global_transform.basis
		var muzzle := global_position - b.z * 7.0 + b.x * 0.9 - b.y * 0.2
		GameState.world_ref.spawn_cannon_round(muzzle, -b.z, linear_velocity)


func get_flight_telemetry() -> Dictionary:
	var fwd := -global_transform.basis.z
	var h_xz := Vector2(fwd.x, fwd.z)
	var hdg := fposmod(rad_to_deg(atan2(h_xz.x, -h_xz.y)), 360.0)
	var pitch_d := rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
	var roll_d := rad_to_deg(atan2(-global_transform.basis.x.y, global_transform.basis.y.y))
	return {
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
		"gokdogan_count": gokdogan_count,
		"cannon_ammo": cannon_ammo,
		"locked_target": locked_target,
		"lock_progress": lock_progress,
		"flight_path_vel": linear_velocity,
	}


func capture_replay_frame() -> Dictionary:
	return {
		"t": global_transform,
		"rpm": engine_rpm,
		"ab": engine_on and engine_rpm > 0.99,
		"gear": gear_anim,
		"flap": flap_anim,
		"canopy": canopy_anim,
		"pitch": ctrl_pitch,
		"roll": ctrl_roll,
		"yaw": ctrl_yaw,
	}


func apply_replay_frame(f: Dictionary) -> void:
	global_transform = f["t"]
	engine_rpm = float(f["rpm"])
	gear_anim = float(f["gear"])
	flap_anim = float(f["flap"])
	canopy_anim = float(f["canopy"])
	ctrl_pitch = float(f["pitch"])
	ctrl_roll = float(f["roll"])
	ctrl_yaw = float(f["yaw"])
	_update_articulated_nodes(0.016)
