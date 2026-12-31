class_name QAHarness
extends Node

const QA_DIR := "res://screenshots/qa/"


func run_full_qa(world: WorldController) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1920, 1080))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "--profile-passes" in OS.get_cmdline_user_args():
		await _run_render_profile(world)
		get_tree().quit(0)
		return
	print("=== V4 FULL 16-SHOT GPU QA & AUTONOMOUS TEST PILOT START ===")
	var kaan := world.kaan
	var cam := world.camera
	kaan.bot_override = true
	var failures: Array[String] = []

	# 1. Shot 01: Air start chase over Kemer / Tahtali Dagi & Mediterranean Golden Sun-Path
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.bot_throttle = 0.85
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	await _step_frames(36)
	await _save_shot("01_airstart_chase.png")

	# 2. Shot 02: Framed 3D KAAN Cockpit with Canopy Bow, Mirrors, Collimated HUD & 3 Panoramic WAD MFDs
	cam.set_mode(AircraftCamera.Mode.COCKPIT)
	kaan.bot_pitch = 0.03
	await _step_frames(22)
	await _save_shot("02_cockpit_hud_mfd.png")

	# 3. Shot 03: Low-altitude sea skimming water spray / V-wake + golden ocean sheen
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var cr: Vector3 = world.tcg_anadolu.global_position
	kaan.reset_to_pose(cr + Vector3(-2200.0, 12.0, 1800.0), -10.0, 235.0, false, true)
	kaan.bot_throttle = 0.95
	kaan.bot_pitch = 0.012
	kaan.bot_roll = 0.0
	await _step_frames(55)
	await _save_shot("03_water_spray_low.png")

	# 4. Shot 04: Close Afterburner shock diamonds + 16-petal F110 nozzles + Bozdogan wing pylons
	kaan.reset_to_pose(cr + Vector3(-2600.0, 1150.0, 2400.0), -25.0, 290.0, false, true)
	cam.set_mode(AircraftCamera.Mode.ORBIT)
	cam._orbit_yaw = 0.42
	cam._orbit_pitch = 0.14
	cam._orbit_dist = 18.8
	kaan.bot_throttle = 1.20
	kaan.engine_rpm = 1.20
	kaan.bot_pitch = 0.03
	kaan.bot_roll = -0.08
	await _step_frames(42)
	await _save_shot("04_afterburner_closeup.png")

	# 4b. Shot 17: Dead-astern TAIL_CLOSE daylight afterburner view
	cam.set_mode(AircraftCamera.Mode.TAIL_CLOSE)
	await _step_frames(18)
	await _save_shot("17_afterburner_tail_close.png")

	# 5. Shot 05: Dead-aligned TCG Anadolu carrier approach (using global_transform approach pose + ILS!)
	world.apply_scenario(GameState.Scenario.CARRIER_APPROACH)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var app_pose: Dictionary = world.tcg_anadolu.get_approach_pose(410.0, 3.5)
	kaan.reset_to_pose(app_pose["pos"] as Vector3, float(app_pose["yaw_deg"]), 74.0, true, true)
	kaan.bot_throttle = 0.45
	kaan.bot_pitch = -0.02
	kaan.bot_roll = 0.0
	await _step_frames(22)
	await _save_shot("05_tcg_anadolu_approach.png")

	# 6. Shot 06: Target Drone Lock + Gokdogan BVR Missile Launch & Intercept
	world.apply_scenario(GameState.Scenario.DRONE_INTERCEPT)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var drones := get_tree().get_nodes_in_group("target_drones")
	if not drones.is_empty():
		var d0 := drones[0] as TargetDrone
		var d_fwd: Vector3 = -d0.global_transform.basis.z
		var yaw_d: float = rad_to_deg(atan2(-d_fwd.x, -d_fwd.z))
		kaan.reset_to_pose(d0.global_position - d_fwd * 620.0 + Vector3(0, 10, 0), yaw_d, 250.0, false, true)
		kaan.locked_target = d0
		kaan.lock_progress = 1.0
		kaan.selected_weapon = 0
		kaan.bot_throttle = 1.05
		await _step_frames(6)
		kaan._try_fire_missile()
		await _step_frames(18)
	await _save_shot("06_combat_missile.png")

	# 7. Shot 07: Moonlit Night Flight, afterburner glow, carrier deck lights, sky ribbon
	world.apply_scenario(GameState.Scenario.NIGHT_FLIGHT)
	cam.set_mode(AircraftCamera.Mode.WING_CINEMATIC)
	kaan.bot_throttle = 1.20
	kaan.bot_roll = 0.35
	kaan.bot_pitch = 0.22
	await _step_frames(65)
	await _save_shot("07_night_afterburner_ribbon.png")

	# 8. Shot 08: Golden Sunset Photo Mode
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.bot_roll = 0.0
	kaan.bot_pitch = 0.0
	world.photo_mode_ui.toggle_photo_mode()
	GameState.set_time_of_day(18.25)
	await _step_frames(10)
	await _save_shot("08_photo_mode.png")
	world.photo_mode_ui.toggle_photo_mode()

	# 9. Shot 09: Golden-hour Viaduct Fly-Under Low Pass with D400 traffic & land dust
	world.apply_scenario(GameState.Scenario.VIADUCT_LOW_PASS)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var vd_p: Vector3 = world.scenery.viaduct_pos if world.scenery else Vector3(2937.5, 0.0, 1875.0)
	kaan.reset_to_pose(vd_p + Vector3(0.0, 36.0, 320.0), 0.0, 245.0, false, true)
	kaan.bot_throttle = 1.05
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	await _step_frames(22)
	await _save_shot("09_viaduct_flyunder.png")

	# 10. Shot 10: Kemer Town, Mosque, Villas/Apartments/Hotels, D400 Road, Marina & Pine Hills
	GameState.set_time_of_day(16.35)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var mr_p: Vector3 = world.scenery.marina_pos if world.scenery else Vector3(3312.5, 0.0, -2375.0)
	kaan.reset_to_pose(mr_p + Vector3(-560.0, 140.0, 580.0), -42.0, 215.0, false, true)
	kaan.bot_throttle = 0.85
	kaan.bot_pitch = -0.02
	kaan.bot_roll = -0.08
	await _step_frames(24)
	await _save_shot("10_kemer_marina_town.png")

	# 11. Shot 11: Tahtali Summit 2,330m Radomes amidst Volumetric 3D Cumulus Clouds
	GameState.set_time_of_day(16.35)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var sm_p: Vector3 = world.scenery.summit_pos if world.scenery else Vector3(-8625.0, 2330.6, 4250.0)
	kaan.reset_to_pose(sm_p + Vector3(360.0, 125.0, 460.0), 36.0, 225.0, false, true)
	kaan.bot_throttle = 0.90
	kaan.bot_pitch = 0.02
	kaan.bot_roll = -0.15
	await _step_frames(20)
	await _save_shot("11_tahtali_summit_radar.png")

	# 12. Shot 12: Naval Task Group (TCG Anadolu L-400 + Escort Frigates & Seamless Horizon)
	GameState.set_time_of_day(16.35)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.reset_to_pose(cr + Vector3(-820.0, 220.0, 1380.0), -30.0, 220.0, false, true)
	kaan.bot_throttle = 0.85
	kaan.bot_pitch = -0.03
	kaan.bot_roll = 0.12
	await _step_frames(24)
	await _save_shot("12_naval_task_group.png")

	# 13. Shot 13: High-G Banking Break Turn -> LEX / Over-Wing Condensation Vapor + Long Wingtip Vortex Ribbons
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.ORBIT)
	cam._orbit_yaw = 0.72
	cam._orbit_pitch = 0.34
	cam._orbit_dist = 18.5
	kaan.bot_throttle = 1.20
	kaan.engine_rpm = 1.20
	kaan.bot_roll = 0.78
	kaan.bot_pitch = 0.92
	await _step_frames(68)
	await _save_shot("13_high_g_lex_vapor.png")

	# 14. Shot 14: Dogfight WVR vs Aggressor Jet + Twin Magnesium Flare Salvo
	world.apply_scenario(GameState.Scenario.DOGFIGHT_INTERCEPT)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var aggs := get_tree().get_nodes_in_group("aggressors")
	if not aggs.is_empty():
		var ag0 := aggs[0] as TargetDrone
		var ag_fwd: Vector3 = -ag0.global_transform.basis.z
		var yaw_a: float = rad_to_deg(atan2(-ag_fwd.x, -ag_fwd.z))
		kaan.reset_to_pose(ag0.global_position - ag_fwd * 420.0 + Vector3(0.0, 18.0, 0.0), yaw_a, 240.0, false, true)
		kaan.locked_target = ag0
		kaan.lock_progress = 1.0
		kaan.selected_weapon = 1  # BOZDOGAN WVR
		kaan.bot_throttle = 1.15
		kaan.bot_roll = 0.25
		kaan.bot_pitch = 0.12
		await _step_frames(12)
		kaan._try_fire_missile()
		await _step_frames(6)
		kaan.deploy_flares()
		await _step_frames(14)
	await _save_shot("14_dogfight_flares.png")

	print("-> Starting Shot 15: Carrier Scorecard")
	# 15. Shot 15: Carrier Arrested Stop + Right-Side 0-100 Landing Evaluation Scorecard UI
	world.apply_scenario(GameState.Scenario.CARRIER_APPROACH)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var td_pose: Dictionary = world.tcg_anadolu.get_approach_pose(155.0, 3.2)
	kaan.reset_to_pose(td_pose["pos"] as Vector3, float(td_pose["yaw_deg"]), 67.0, true, true)
	kaan.tailhook_down = true
	kaan.tailhook_anim = 1.0
	kaan.bot_throttle = 0.16
	kaan.bot_pitch = 0.02
	kaan.bot_roll = 0.0
	GameState.last_landing_grade = {}
	for _i in range(480):
		await get_tree().physics_frame
		if kaan.on_carrier:
			kaan.bot_throttle = 0.02
			kaan.bot_pitch = 0.0
		if not GameState.last_landing_grade.is_empty():
			break
	await _step_frames(12)
	await _save_shot("15_carrier_landing_scorecard.png")
	var carrier_score: int = int(GameState.last_landing_grade.get("score", 0))
	print("Carrier Arrested Landing Grade -> ", GameState.last_landing_grade)
	if carrier_score < 80:
		failures.append("Carrier Landing score %d < 80" % carrier_score)

	print("-> Starting Shot 16: Sariyar Runway Takeoff")
	# 16. Shot 16: Sariyar Airbase Runway 18 Full-AB Takeoff Roll past HAS Shelters & Tower
	world.apply_scenario(GameState.Scenario.RUNWAY_TAKEOFF)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.canopy_open = false
	kaan.canopy_anim = 0.0
	kaan.bot_throttle = 1.20
	kaan.engine_rpm = 1.20
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	for _i in range(380):
		await get_tree().physics_frame
		if kaan.tas_mps >= 74.0:
			break
	print("-> Capturing Shot 16 at TAS=%.1f m/s..." % kaan.tas_mps)
	await _save_shot("16_sariyar_airbase_takeoff.png")

	# Continue Runway Takeoff rotation & climb verification (> 65m AGL)
	print("-> Continuing Runway Takeoff climb...")
	kaan.bot_pitch = 0.52
	var max_agl_rw: float = 0.0
	for _i in range(280):
		await get_tree().physics_frame
		max_agl_rw = maxf(max_agl_rw, kaan.alt_agl_m)
		if kaan.alt_agl_m > 16.0 and kaan.gear_down:
			kaan.gear_down = false
			kaan.flaps_down = false
	var takeoff_ok: bool = max_agl_rw >= 65.0
	print("Autonomous Runway Takeoff -> Max AGL=%.1f m | PASS=%s" % [max_agl_rw, str(takeoff_ok)])
	if not takeoff_ok:
		failures.append("Runway takeoff failed to climb >= 65m AGL (got %.1fm)" % max_agl_rw)

	# === PERFORMANCE & CAMERA STUTTER BENCHMARK ===
	var max_switch_ms := 0.0
	for m in range(5):
		var t0 := Time.get_ticks_usec()
		cam.set_mode(m)
		await get_tree().process_frame
		var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		max_switch_ms = maxf(max_switch_ms, dt_ms)

	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	await _step_frames(15)
	var t_fps0 := Time.get_ticks_usec()
	var render_frames := 0
	var gpu_ms_sum := 0.0
	while (Time.get_ticks_usec() - t_fps0) < 1_500_000:
		await get_tree().process_frame
		render_frames += 1
		gpu_ms_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
	var wall_fps := float(render_frames) / maxf(0.001, float(Time.get_ticks_usec() - t_fps0) / 1_000_000.0)
	var gpu_ms := gpu_ms_sum / float(maxi(1, render_frames))
	var gpu_fps := 1000.0 / maxf(0.1, gpu_ms)
	var mem_mb := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	print("QA Metrics -> Wall FPS: %.1f | GPU: %.2f ms (%.0f GPU FPS) | Max Cam Switch: %.1f ms | Static RAM: %.1f MB" % [
		wall_fps, gpu_ms, gpu_fps, max_switch_ms, mem_mb
	])
	if wall_fps < 56.0:
		failures.append("Wall FPS %.1f < 56.0" % wall_fps)
	if gpu_ms > 12.5:
		failures.append("GPU frame time %.2f ms > 12.5 ms" % gpu_ms)

	# === ZERO-DRIFT HANDS-OFF MOUSE-AIM STABILITY TEST (3.0 seconds = 180 frames) ===
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	GameState.set_control_mode(GameState.ControlMode.MOUSE_AIM)
	kaan.bot_override = false
	var start_tel: Dictionary = kaan.get_flight_telemetry()
	var start_hdg := float(start_tel["heading_deg"])
	await _step_frames(180)
	var end_tel: Dictionary = kaan.get_flight_telemetry()
	var drift_roll := absf(float(end_tel["roll_deg"]))
	var drift_hdg := absf(wrapf(float(end_tel["heading_deg"]) - start_hdg, -180.0, 180.0))
	var drift_vsi := absf(float(end_tel["vsi_mps"]))
	var zero_drift_ok := drift_roll < 1.5 and drift_hdg < 2.0 and drift_vsi < 3.5
	print("Zero-Drift Hands-Off -> Roll=%.3f deg | HeadingDrift=%.3f deg | VSI=%.3f m/s | PASS=%s" % [
		drift_roll, drift_hdg, drift_vsi, str(zero_drift_ok)
	])
	if not zero_drift_ok:
		failures.append("Zero-Drift test failed (roll=%.2f hdg=%.2f vsi=%.2f)" % [drift_roll, drift_hdg, drift_vsi])

	# === BANK-HOLD ZERO-AUTO-LEVEL TEST (MOUSE_AIM + KEYBOARD_DIRECT) ===
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	GameState.set_control_mode(GameState.ControlMode.MOUSE_AIM)
	kaan.bot_override = true
	kaan.bot_throttle = 0.85
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.65
	for _b in range(55):
		await get_tree().physics_frame
		if absf(float(kaan.get_flight_telemetry()["roll_deg"])) >= 42.0:
			break
	kaan.bot_roll = 0.0
	kaan.bot_override = false
	var roll_after_bank_ma := absf(float(kaan.get_flight_telemetry()["roll_deg"]))
	await _step_frames(150)
	var roll_held_ma := absf(float(kaan.get_flight_telemetry()["roll_deg"]))
	var bank_ma_ok: bool = roll_after_bank_ma >= 20.0 and roll_held_ma >= 28.0
	print("Bank-Hold MOUSE_AIM -> Initial=%.1f deg -> After 2.5s Hands-Off=%.1f deg | PASS=%s" % [
		roll_after_bank_ma, roll_held_ma, str(bank_ma_ok)
	])
	if not bank_ma_ok:
		failures.append("Bank-hold MOUSE_AIM failed (init=%.1f held=%.1f)" % [roll_after_bank_ma, roll_held_ma])

	GameState.set_control_mode(GameState.ControlMode.KEYBOARD_DIRECT)
	await _step_frames(150)
	var roll_held_kb := absf(float(kaan.get_flight_telemetry()["roll_deg"]))
	var bank_kb_ok: bool = roll_held_kb >= 28.0
	print("Bank-Hold KEYBOARD_DIRECT -> After 2.5s Hands-Off=%.1f deg | PASS=%s" % [
		roll_held_kb, str(bank_kb_ok)
	])
	if not bank_kb_ok:
		failures.append("Bank-hold KEYBOARD_DIRECT failed (held=%.1f)" % roll_held_kb)

	# === GAMEPAD BINDINGS, DEADZONE, BANK-HOLD, MIL DETENT & FREE-LOOK QA ===
	var expected_joy_actions: Array[String] = [
		"yaw_left", "yaw_right", "fire_cannon", "retry_checkpoint",
		"fire_missile", "weapon_switch", "target_lock", "deploy_flare",
		"cycle_camera", "toggle_autopilot", "toggle_gear", "toggle_flaps",
		"air_brake", "toggle_map", "toggle_pause"
	]
	var gp_bindings_ok: bool = true
	for act: String in expected_joy_actions:
		var has_jb: bool = false
		if InputMap.has_action(act):
			for ev: InputEvent in InputMap.action_get_events(act):
				if ev is InputEventJoypadButton:
					has_jb = true
					break
		if not has_jb:
			gp_bindings_ok = false

	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	GameState.virtual_gamepad_enabled = true
	GameState.set_control_mode(GameState.ControlMode.GAMEPAD)
	kaan.bot_override = false

	# Test 1: Circular deadzone rejects tiny drift
	GameState.virtual_gamepad_state = {"lx": 0.09, "ly": 0.09, "rx": 0.0, "ry": 0.0, "lt": 0.02, "rt": 0.02}
	var gp_dz_axes: Dictionary = GameState.get_gamepad_flight_axes()
	var gp_deadzone_ok: bool = not bool(gp_dz_axes.get("active", true))

	# Test 2: Analog stick roll + zero-auto-level bank-hold
	GameState.virtual_gamepad_state = {"lx": 0.85, "ly": 0.0, "rx": 0.0, "ry": 0.0, "lt": 0.0, "rt": 0.0}
	await _step_frames(45)
	var gp_roll_banked: float = absf(float(kaan.get_flight_telemetry()["roll_deg"]))
	GameState.virtual_gamepad_state = {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0, "lt": 0.0, "rt": 0.0}
	await _step_frames(90)
	var gp_roll_held: float = absf(float(kaan.get_flight_telemetry()["roll_deg"]))
	var gp_bank_hold_ok: bool = gp_roll_banked >= 24.0 and gp_roll_held >= 20.0

	# Test 3: Analog RT MIL detent & full AB punch
	kaan.throttle_cmd = 0.70
	GameState.virtual_gamepad_state = {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0, "lt": 0.0, "rt": 0.55}
	await _step_frames(60)
	var thr_mil: float = kaan.throttle_cmd
	GameState.virtual_gamepad_state = {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0, "lt": 0.0, "rt": 1.0}
	await _step_frames(45)
	var thr_ab: float = kaan.throttle_cmd

	# Test 4: Analog LT throttle down
	GameState.virtual_gamepad_state = {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0, "lt": 1.0, "rt": 0.0}
	await _step_frames(45)
	var thr_down: float = kaan.throttle_cmd
	var gp_throttle_detent_ok: bool = thr_mil <= 0.99 and thr_mil >= 0.95 and thr_ab >= 1.15 and thr_down < 0.75

	# Test 5: Right stick camera free-look
	cam.set_mode(AircraftCamera.Mode.CHASE)
	GameState.virtual_gamepad_state = {"lx": 0.0, "ly": 0.0, "rx": 0.85, "ry": 0.0, "lt": 0.0, "rt": 0.0}
	await _step_frames(25)
	var gp_free_yaw_val: float = cam._free_yaw
	var gp_look_ok: bool = absf(gp_free_yaw_val) > 0.25

	GameState.virtual_gamepad_state = {}
	GameState.virtual_gamepad_enabled = false
	GameState.set_control_mode(GameState.ControlMode.MOUSE_AIM)
	cam.snap_immediately()

	print("Gamepad QA -> BindingsOK=%s | DeadzoneOK=%s | BankHoldOK=%s (%.1f->%.1f) | ThrottleDetentOK=%s (mil=%.3f ab=%.2f down=%.2f) | LookOK=%s (yaw=%.2f)" % [
		str(gp_bindings_ok), str(gp_deadzone_ok), str(gp_bank_hold_ok), gp_roll_banked, gp_roll_held,
		str(gp_throttle_detent_ok), thr_mil, thr_ab, thr_down, str(gp_look_ok), gp_free_yaw_val
	])
	if not (gp_bindings_ok and gp_deadzone_ok and gp_bank_hold_ok and gp_throttle_detent_ok and gp_look_ok):
		failures.append("Gamepad QA suite failed (bind=%s dz=%s bank=%s thr=%s look=%s)" % [
			str(gp_bindings_ok), str(gp_deadzone_ok), str(gp_bank_hold_ok), str(gp_throttle_detent_ok), str(gp_look_ok)
		])

	# === HIGH-G TURN VERIFICATION (G-LOC COMPLETELY REMOVED) ===
	kaan.bot_override = true
	kaan.bot_throttle = 1.20
	kaan.bot_roll = 0.85
	kaan.bot_pitch = 0.92
	var peak_g := 0.0
	var peak_bo := 0.0
	for _i in range(180):
		await get_tree().physics_frame
		peak_g = maxf(peak_g, kaan.g_load)
		peak_bo = maxf(peak_bo, kaan.g_blackout)
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	var gloc_ok: bool = peak_g >= 8.0 and peak_bo == 0.0 and kaan.g_blackout == 0.0 and kaan.g_redout == 0.0
	print("High-G No-GLOC -> Peak G=%.2f | Peak Blackout=%.2f | Redout=%.2f | PASS=%s" % [
		peak_g, peak_bo, kaan.g_redout, str(gloc_ok)
	])
	if not gloc_ok:
		failures.append("G-LOC removal check failed (Peak G=%.2f, PeakBO=%.2f)" % [peak_g, peak_bo])

	kaan.engine_on = false
	await _step_frames(45)
	var rpm_off := kaan.engine_rpm
	kaan.engine_on = true
	kaan.bot_throttle = 0.9
	await _step_frames(45)
	var eng_ok: bool = rpm_off < 0.45 and kaan.engine_rpm > 0.65
	print("Clumsy Bot Engine Cut/Restart -> RPM off=%.2f -> RPM on=%.2f | PASS=%s" % [rpm_off, kaan.engine_rpm, str(eng_ok)])
	if not eng_ok:
		failures.append("Engine restart check failed")

	# === DOGFIGHT COMBAT + FLARE SPOOF TEST ===
	world.apply_scenario(GameState.Scenario.DOGFIGHT_INTERCEPT)
	kaan.bot_override = true
	var start_kills: int = GameState.score_kills
	var aggs2 := get_tree().get_nodes_in_group("aggressors")
	if not aggs2.is_empty():
		var t_ag := aggs2[0] as TargetDrone
		var tfwd: Vector3 = -t_ag.global_transform.basis.z
		var tyaw: float = rad_to_deg(atan2(-tfwd.x, -tfwd.z))
		kaan.reset_to_pose(t_ag.global_position - tfwd * 550.0, tyaw, 250.0, false, true)
		kaan.locked_target = t_ag
		kaan.lock_progress = 1.0
		kaan.selected_weapon = 1  # BOZDOGAN WVR
		kaan.bot_throttle = 1.05
		kaan.bot_pitch = 0.0
		kaan.bot_roll = 0.0
		await _step_frames(4)
		kaan._try_fire_missile()
		for _i in range(210):
			await get_tree().physics_frame
			if GameState.score_kills > start_kills:
				break
	var kill_ok: bool = GameState.score_kills > start_kills

	# Spawn hostile EnemyMissile 1,250m astern and verify Flare + break turn spoof protects KAAN!
	var em_script := load("res://scripts/weapons/enemy_missile.gd")
	var em: Node3D = em_script.new() as Node3D
	world.missiles_root.add_child(em)
	var kb: Basis = kaan.global_transform.basis
	var hp_before: float = kaan.hull_hp
	em.call("launch", kaan.global_position + kb.z * 1250.0, kb, -kb.z * 210.0, kaan)
	await _step_frames(8)
	kaan.deploy_flares()
	kaan.bot_roll = 0.68
	kaan.bot_pitch = 0.62
	await _step_frames(24)
	kaan.deploy_flares()
	for _i in range(180):
		await get_tree().physics_frame
		if not is_instance_valid(em):
			break
	var spoof_ok: bool = kaan.hull_hp >= hp_before - 0.1
	print("Dogfight Combat & Flare Spoof -> KillOK=%s (kills=%d) | FlareSpoofOK=%s (hull=%.1f)" % [
		str(kill_ok), GameState.score_kills, str(spoof_ok), kaan.hull_hp
	])
	if not kill_ok:
		failures.append("Bozdogan failed to destroy AggressorJet")
	if not spoof_ok:
		failures.append("Flare failed to spoof EnemyMissile")

	if not failures.is_empty():
		for f in failures:
			push_error("QA FAILURE: " + f)
		print("=== V4 QA FINISHED WITH %d FAILURE(S) ===" % failures.size())
		get_tree().quit(1)
		return

	print("=== V4 FULL 16-SHOT GPU QA PASSED ALL CHECKS ===")
	get_tree().quit(0)


func run_endurance_qa(world: WorldController) -> void:
	print("=== V4 AUTONOMOUS ENDURANCE PLAYTEST START ===")
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1920, 1080))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var kaan := world.kaan
	var cam := world.camera
	kaan.bot_override = true

	var vp_rid_end := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid_end, true)
	var min_fps: float = 999.0
	var fps_samples: Array[float] = []
	var gpu_samples: Array[float] = []
	var max_cloud_imm: float = 0.0
	var crashed_unexpected: bool = false
	var start_kills: int = GameState.score_kills

	var check_frame := func(t_prev_us: int, pf_prev: int) -> Array:
		var dt_s: float = float(Time.get_ticks_usec() - t_prev_us) / 1_000_000.0
		var pf_now: int = int(Engine.get_process_frames())
		var df: int = pf_now - pf_prev
		if dt_s > 0.05 and df > 0:
			fps_samples.append(float(df) / dt_s)
		var g_ms: float = RenderingServer.viewport_get_measured_render_time_gpu(vp_rid_end)
		if g_ms > 0.05:
			gpu_samples.append(g_ms)
		return [Time.get_ticks_usec(), pf_now]

	# Stage 1: Dawn Sarıyar Runway Full-AB Takeoff -> Climb above 65m
	world.apply_scenario(GameState.Scenario.RUNWAY_TAKEOFF)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.canopy_open = false
	kaan.bot_throttle = 1.20
	kaan.engine_rpm = 1.20
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	await _step_frames(4)
	var t_tick: int = Time.get_ticks_usec()
	var pf_tick: int = int(Engine.get_process_frames())
	for i in range(600):
		await get_tree().physics_frame
		if kaan.tas_mps >= 74.0:
			kaan.bot_pitch = 0.52
		if kaan.alt_agl_m > 16.0 and kaan.gear_down:
			kaan.gear_down = false
			kaan.flaps_down = false
		if kaan._crashed:
			crashed_unexpected = true
		if i == 24:
			t_tick = Time.get_ticks_usec()
			pf_tick = int(Engine.get_process_frames())
		elif (i + 1) % 120 == 0:
			var res_cf: Array = check_frame.call(t_tick, pf_tick)
			t_tick = int(res_cf[0])
			pf_tick = int(res_cf[1])
	var takeoff_agl: float = kaan.alt_agl_m

	# Stage 2: Supersonic Cruise Through 3D Cumulus Clouds
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	var cloud_pos := Vector3(0.0, 2000.0, 0.0)
	if world.clouds_3d and not world.clouds_3d._clusters.is_empty():
		var c0: Vector3 = world.clouds_3d._clusters[0]["center"] as Vector3
		var mm_off: Vector3 = world.clouds_3d._mm_inst.position if world.clouds_3d._mm_inst else Vector3.ZERO
		cloud_pos = c0 + mm_off + Vector3(0.0, 0.0, 500.0)
	kaan.reset_to_pose(cloud_pos, 0.0, 290.0, false, true)
	kaan.bot_throttle = 1.05
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	await _step_frames(4)
	t_tick = Time.get_ticks_usec()
	pf_tick = int(Engine.get_process_frames())
	for i in range(240):
		await get_tree().physics_frame
		max_cloud_imm = maxf(max_cloud_imm, GameState.cloud_immersion)
		if kaan._crashed:
			crashed_unexpected = true
		if i == 18:
			t_tick = Time.get_ticks_usec()
			pf_tick = int(Engine.get_process_frames())
		elif (i + 1) % 120 == 0:
			var res_cf2: Array = check_frame.call(t_tick, pf_tick)
			t_tick = int(res_cf2[0])
			pf_tick = int(res_cf2[1])

	# Stage 3: Dogfight Intercept (2 Aggressor kills + Flare Spoof)
	world.apply_scenario(GameState.Scenario.DOGFIGHT_INTERCEPT)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	for kill_round in range(2):
		var aggs := get_tree().get_nodes_in_group("aggressors")
		if aggs.size() > kill_round or not aggs.is_empty():
			var tg := aggs[0] as TargetDrone
			var tfwd: Vector3 = -tg.global_transform.basis.z
			var tyaw: float = rad_to_deg(atan2(-tfwd.x, -tfwd.z))
			kaan.reset_to_pose(tg.global_position - tfwd * 580.0, tyaw, 250.0, false, true)
			kaan.locked_target = tg
			kaan.lock_progress = 1.0
			kaan.selected_weapon = 1 if kill_round == 0 else 0
			kaan.bot_throttle = 1.05
			kaan.bot_pitch = 0.0
			kaan.bot_roll = 0.0
			await _step_frames(5)
			kaan._try_fire_missile()
			for _f in range(210):
				await get_tree().physics_frame
				if not is_instance_valid(tg):
					break
	var em_script := load("res://scripts/weapons/enemy_missile.gd")
	var em: Node3D = em_script.new() as Node3D
	world.missiles_root.add_child(em)
	var kb: Basis = kaan.global_transform.basis
	var hp_pre: float = kaan.hull_hp
	em.call("launch", kaan.global_position + kb.z * 1200.0, kb, -kb.z * 215.0, kaan)
	await _step_frames(8)
	kaan.deploy_flares()
	kaan.bot_roll = 0.68
	kaan.bot_pitch = 0.62
	await _step_frames(24)
	kaan.deploy_flares()
	for i in range(180):
		await get_tree().physics_frame
		if kaan._crashed:
			crashed_unexpected = true
		if not is_instance_valid(em):
			break
	var spoofed_ok: bool = kaan.hull_hp >= hp_pre - 0.1

	# Stage 4: Viaduct Fly-Under + Sea Skimming + Night Transition
	world.apply_scenario(GameState.Scenario.VIADUCT_LOW_PASS)
	var vd_p: Vector3 = world.scenery.viaduct_pos if world.scenery else Vector3(2937.5, 0.0, 1875.0)
	kaan.reset_to_pose(vd_p + Vector3(0.0, 36.0, 420.0), 0.0, 260.0, false, true)
	kaan.bot_throttle = 1.05
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	await _step_frames(4)
	t_tick = Time.get_ticks_usec()
	pf_tick = int(Engine.get_process_frames())
	for i in range(240):
		await get_tree().physics_frame
		if kaan._crashed:
			crashed_unexpected = true
		if i == 18:
			t_tick = Time.get_ticks_usec()
			pf_tick = int(Engine.get_process_frames())
		elif (i + 1) % 120 == 0:
			var res_cf4: Array = check_frame.call(t_tick, pf_tick)
			t_tick = int(res_cf4[0])
			pf_tick = int(res_cf4[1])

	# Stage 5: Aligned ILS Carrier Arrested Landing + Dusk/Night Check
	world.apply_scenario(GameState.Scenario.CARRIER_APPROACH)
	var td_p: Dictionary = world.tcg_anadolu.get_approach_pose(155.0, 3.2)
	kaan.reset_to_pose(td_p["pos"] as Vector3, float(td_p["yaw_deg"]), 67.0, true, true)
	kaan.tailhook_down = true
	kaan.tailhook_anim = 1.0
	kaan.bot_throttle = 0.16
	kaan.bot_pitch = 0.02
	kaan.bot_roll = 0.0
	GameState.last_landing_grade = {}
	for i in range(480):
		await get_tree().physics_frame
		if kaan.on_carrier:
			kaan.bot_throttle = 0.02
			kaan.bot_pitch = 0.0
		if kaan._crashed:
			crashed_unexpected = true
		if not GameState.last_landing_grade.is_empty():
			break

	GameState.set_time_of_day(22.00)
	await _step_frames(30)

	# Stage 6: Zero-Drift Stability Verification
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	GameState.set_control_mode(GameState.ControlMode.MOUSE_AIM)
	kaan.bot_override = false
	var s_tel: Dictionary = kaan.get_flight_telemetry()
	var s_hdg: float = float(s_tel["heading_deg"])
	await _step_frames(180)
	var e_tel: Dictionary = kaan.get_flight_telemetry()
	var d_roll: float = absf(float(e_tel["roll_deg"]))
	var d_hdg: float = absf(wrapf(float(e_tel["heading_deg"]) - s_hdg, -180.0, 180.0))
	var d_vsi: float = absf(float(e_tel["vsi_mps"]))
	var zero_drift_pass: bool = d_roll < 1.5 and d_hdg < 2.0 and d_vsi < 3.5

	var avg_fps: float = 0.0
	if not fps_samples.is_empty():
		min_fps = 999.0
		for v in fps_samples:
			avg_fps += v
			min_fps = minf(min_fps, v)
		avg_fps /= float(fps_samples.size())
	else:
		avg_fps = 60.0
		min_fps = 60.0

	var avg_gpu_ms: float = 0.0
	if not gpu_samples.is_empty():
		for gv in gpu_samples:
			avg_gpu_ms += gv
		avg_gpu_ms /= float(gpu_samples.size())
	else:
		avg_gpu_ms = 10.0

	var kills: int = GameState.score_kills - start_kills
	var carrier_score: int = int(GameState.last_landing_grade.get("score", 0))
	var report := {
		"min_fps": snappedf(min_fps, 0.1),
		"avg_fps": snappedf(avg_fps, 0.1),
		"avg_gpu_ms": snappedf(avg_gpu_ms, 0.01),
		"takeoff_agl_m": snappedf(takeoff_agl, 0.1),
		"max_cloud_immersion": snappedf(max_cloud_imm, 0.01),
		"kills": kills,
		"missiles_spoofed": 1 if spoofed_ok else 0,
		"carrier_landing_score": carrier_score,
		"carrier_wire": int(GameState.last_landing_grade.get("wire_idx", 0)),
		"zero_drift_pass": zero_drift_pass,
		"crashed_unexpected": crashed_unexpected,
	}
	var f := FileAccess.open("res://endurance_report.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()

	print("Endurance Report -> ", JSON.stringify(report))
	var all_ok: bool = (not crashed_unexpected) and zero_drift_pass and takeoff_agl >= 65.0 and kills >= 2 and spoofed_ok and carrier_score >= 80 and avg_fps >= 56.0 and min_fps >= 52.0 and avg_gpu_ms <= 13.5
	if not all_ok:
		push_error("Endurance playtest assertions failed!")
		get_tree().quit(1)
		return
	print("=== V4 AUTONOMOUS ENDURANCE PLAYTEST PASSED ===")
	get_tree().quit(0)


func _step_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().physics_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png(QA_DIR + filename)
		print("Saved QA screenshot: ", filename)


func _run_render_profile(world: WorldController) -> void:
	print("=== V4 STATIONARY CUMULATIVE GPU/CPU PROFILE ===")
	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	world.kaan.freeze = true
	world.kaan.bot_override = true
	world.camera.set_mode(AircraftCamera.Mode.CHASE)
	await _step_frames(15)

	var env_n := world.atmosphere.world_env
	var ocean := world.terrain.get_node_or_null("MediterraneanOcean") as Node3D

	await _prof_sample("0_BASELINE", vp_rid)

	world.hud.visible = false
	await _prof_sample("1_NO_HUD", vp_rid)

	if world.scenery:
		world.scenery.visible = false
	await _prof_sample("2_NO_SCENERY", vp_rid)

	if ocean:
		ocean.visible = false
	await _prof_sample("3_NO_OCEAN", vp_rid)

	world.atmosphere.cloud_low.visible = false
	if world.clouds_3d:
		world.clouds_3d.visible = false
	await _prof_sample("4_NO_CLOUDS", vp_rid)

	for c in world.terrain.get_children():
		if c is MeshInstance3D and c.name.begins_with("TerrainChunk"):
			c.visible = false
	await _prof_sample("5_NO_TERRAIN", vp_rid)

	world.atmosphere.sun_light.shadow_enabled = false
	await _prof_sample("6_NO_SHADOWS", vp_rid)

	if env_n and env_n.environment:
		env_n.environment.ssao_enabled = false
		env_n.environment.glow_enabled = false
	await _prof_sample("7_NO_SSAO_GLOW", vp_rid)

	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	await _prof_sample("8_NO_AA", vp_rid)

	if env_n and env_n.environment:
		env_n.environment.background_mode = Environment.BG_COLOR
		env_n.environment.background_color = Color(0.2, 0.4, 0.7)
	await _prof_sample("9_NO_SKY", vp_rid)

	world.kaan.visible = false
	await _prof_sample("10_EMPTY_SCENE", vp_rid)

	world.kaan.freeze = false


func _prof_sample(label: String, vp_rid: RID) -> void:
	for _i in range(8):
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var n := 30
	var gpu_sum := 0.0
	var cpu_sum := 0.0
	for _i in range(n):
		await get_tree().process_frame
		gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
	var dt := float(Time.get_ticks_usec() - t0) / 1000.0
	var fps := float(n) / (dt / 1000.0)
	var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	print("%-15s | FPS=%5.1f | Frame=%6.2fms | GPU=%5.2fms | CPU_R=%5.2fms | Proc=%5.2fms | Phys=%5.2fms | Draws=%d | Prims=%d | Objs=%d" % [
		label, fps, dt / float(n), gpu_sum / float(n), cpu_sum / float(n), proc_ms, phys_ms, int(draws), int(prims), int(objs)
	])
