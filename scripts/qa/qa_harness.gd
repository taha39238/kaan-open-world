class_name QAHarness
extends Node

const QA_DIR := "res://screenshots/qa/"


func run_full_qa(world: WorldController) -> void:
	print("=== M7 FULL GPU QA & CLUMSY BOT START ===")
	var kaan := world.kaan
	var cam := world.camera
	kaan.bot_override = true

	# 1. Shot 01: Air start chase over Kemer / Tahtali Dagi & Mediterranean
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.bot_throttle = 0.85
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	await _step_frames(35)
	await _save_shot("01_airstart_chase.png")

	# 2. Shot 02: 3D Cockpit View with live HUD Glass & 3 MFD screens
	cam.set_mode(AircraftCamera.Mode.COCKPIT)
	kaan.bot_pitch = 0.04
	await _step_frames(20)
	await _save_shot("02_cockpit_hud_mfd.png")

	# 3. Shot 03: Low-altitude sea skimming water spray / V-wake
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var cr := world.tcg_anadolu.global_position
	kaan.reset_to_pose(cr + Vector3(-2200.0, 14.0, 1800.0), -10.0, 235.0, false, true)
	kaan.bot_throttle = 0.95
	kaan.bot_pitch = 0.015
	kaan.bot_roll = 0.0
	await _step_frames(55)
	await _save_shot("03_water_spray_low.png")

	# 4. Shot 04: Close Afterburner shock diamonds + 16-petal F110 nozzles (rear-quarter view framing full flame)
	kaan.reset_to_pose(cr + Vector3(-2600.0, 1150.0, 2400.0), -25.0, 290.0, false, true)
	cam.set_mode(AircraftCamera.Mode.ORBIT)
	cam._orbit_yaw = 0.20
	cam._orbit_pitch = 0.16
	cam._orbit_dist = 14.8
	kaan.bot_throttle = 1.20
	kaan.engine_rpm = 1.20
	kaan.bot_pitch = 0.03
	kaan.bot_roll = -0.08
	await _step_frames(45)
	await _save_shot("04_afterburner_closeup.png")

	# 5. Shot 05: TCG Anadolu carrier approach (gear & flaps down, carrier right ahead!)
	world.apply_scenario(GameState.Scenario.CARRIER_APPROACH)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.reset_to_pose(cr + Vector3(-2.5, 48.0, 380.0), 0.0, 74.0, true, true)
	kaan.bot_throttle = 0.45
	kaan.bot_pitch = -0.02
	kaan.bot_roll = 0.0
	await _step_frames(22)
	await _save_shot("05_tcg_anadolu_approach.png")

	# 6. Shot 06: Target Drone Lock + Gokdogan Missile Launch & Intercept
	world.apply_scenario(GameState.Scenario.DRONE_INTERCEPT)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var drones := get_tree().get_nodes_in_group("target_drones")
	if not drones.is_empty():
		var d0 := drones[0] as TargetDrone
		var d_fwd := -d0.global_transform.basis.z
		var yaw_d := rad_to_deg(atan2(-d_fwd.x, -d_fwd.z))
		kaan.reset_to_pose(d0.global_position - d_fwd * 620.0 + Vector3(0, 10, 0), yaw_d, 250.0, false, true)
		kaan.locked_target = d0
		kaan.lock_progress = 1.0
		kaan.bot_throttle = 1.05
		await _step_frames(6)
		kaan._try_fire_missile()
		await _step_frames(18)
	await _save_shot("06_combat_missile.png")

	# 7. Shot 07: Night flight, afterburner glow, carrier deck lights, sky ribbon
	world.apply_scenario(GameState.Scenario.NIGHT_FLIGHT)
	cam.set_mode(AircraftCamera.Mode.WING_CINEMATIC)
	kaan.bot_throttle = 1.20
	kaan.bot_roll = 0.35
	kaan.bot_pitch = 0.22
	await _step_frames(65)
	await _save_shot("07_night_afterburner_ribbon.png")

	# 8. Shot 08: Photo Mode UI + Golden Hour cinematic view
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.bot_roll = 0.0
	kaan.bot_pitch = 0.0
	world.photo_mode_ui.toggle_photo_mode()
	GameState.set_time_of_day(17.75)
	await _step_frames(8)
	await _save_shot("08_photo_mode.png")
	world.photo_mode_ui.toggle_photo_mode()

	# 9. Shot 09: Golden-hour Viaduct Fly-Under Low Pass
	world.apply_scenario(GameState.Scenario.VIADUCT_LOW_PASS)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var vd_p: Vector3 = world.scenery.viaduct_pos if world.scenery else Vector3(2750.0, 0.0, 4500.0)
	kaan.reset_to_pose(vd_p + Vector3(0.0, 38.0, 320.0), 0.0, 240.0, false, true)
	kaan.bot_throttle = 1.05
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	await _step_frames(24)
	await _save_shot("09_viaduct_flyunder.png")

	# 10. Shot 10: Kemer Town, Marina Breakwater, Yachts, Lighthouse & Pine Hills
	GameState.set_time_of_day(11.5)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var mr_p: Vector3 = world.scenery.marina_pos if world.scenery else Vector3(3281.0, 0.0, -2375.0)
	kaan.reset_to_pose(mr_p + Vector3(-520.0, 145.0, 560.0), -42.0, 215.0, false, true)
	kaan.bot_throttle = 0.85
	kaan.bot_pitch = -0.02
	kaan.bot_roll = -0.08
	await _step_frames(24)
	await _save_shot("10_kemer_marina_town.png")

	# 11. Shot 11: Tahtali Summit 2,330m Radomes & 3D Cumulus Clouds
	GameState.set_time_of_day(15.2)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var sm_p: Vector3 = world.scenery.summit_pos if world.scenery else Vector3(-8625.0, 2330.6, 4250.0)
	kaan.reset_to_pose(sm_p + Vector3(360.0, 125.0, 460.0), 36.0, 225.0, false, true)
	kaan.bot_throttle = 0.90
	kaan.bot_pitch = 0.02
	kaan.bot_roll = -0.15
	await _step_frames(20)
	await _save_shot("11_tahtali_summit_radar.png")

	# 12. Shot 12: Naval Task Group (TCG Anadolu L-400 + Escort Frigates & Wakes)
	GameState.set_time_of_day(15.8)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.reset_to_pose(cr + Vector3(-820.0, 230.0, 1380.0), -30.0, 220.0, false, true)
	kaan.bot_throttle = 0.85
	kaan.bot_pitch = -0.03
	kaan.bot_roll = 0.12
	await _step_frames(24)
	await _save_shot("12_naval_task_group.png")

	# === PERFORMANCE & CAMERA STUTTER BENCHMARK ===
	var max_switch_ms := 0.0
	for m in range(5):
		var t0 := Time.get_ticks_usec()
		cam.set_mode(m)
		await get_tree().process_frame
		var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		max_switch_ms = maxf(max_switch_ms, dt_ms)

	var t_fps0 := Time.get_ticks_usec()
	await _step_frames(60)
	var fps := 60.0 / (float(Time.get_ticks_usec() - t_fps0) / 1_000_000.0)
	var mem_mb := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	print("QA Metrics -> FPS: %.1f | Max Cam Switch: %.1f ms | Static RAM: %.1f MB" % [fps, max_switch_ms, mem_mb])

	# === ZERO-DRIFT HANDS-OFF MOUSE-AIM STABILITY TEST (3.0 seconds = 180 frames) ===
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	GameState.set_control_mode(GameState.ControlMode.MOUSE_AIM)
	kaan.bot_override = false
	var start_tel := kaan.get_flight_telemetry()
	var start_hdg := float(start_tel["heading_deg"])
	await _step_frames(180)
	var end_tel := kaan.get_flight_telemetry()
	var drift_roll := absf(float(end_tel["roll_deg"]))
	var drift_hdg := absf(wrapf(float(end_tel["heading_deg"]) - start_hdg, -180.0, 180.0))
	var drift_vsi := absf(float(end_tel["vsi_mps"]))
	var zero_drift_ok := drift_roll < 2.0 and drift_hdg < 2.5 and drift_vsi < 4.5
	print("Zero-Drift Hands-Off -> Roll=%.3f deg | HeadingDrift=%.3f deg | VSI=%.3f m/s | PASS=%s" % [
		drift_roll, drift_hdg, drift_vsi, str(zero_drift_ok)
	])
	if not zero_drift_ok:
		push_error("Zero-Drift test failed!")

	# === CLUMSY BOT TEST PILOT ===
	cam.set_mode(AircraftCamera.Mode.CHASE)
	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	kaan.bot_override = true
	# 1. High-G turn + blackout recovery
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
	await _step_frames(90)
	print("Clumsy Bot High-G -> Peak G=%.2f | Peak Blackout=%.2f | Recovered Blackout=%.2f" % [peak_g, peak_bo, kaan.g_blackout])

	# 2. Engine cut & restart
	kaan.engine_on = false
	await _step_frames(45)
	var rpm_off := kaan.engine_rpm
	kaan.engine_on = true
	kaan.bot_throttle = 0.9
	await _step_frames(45)
	print("Clumsy Bot Engine Cut/Restart -> RPM off=%.2f -> RPM on=%.2f" % [rpm_off, kaan.engine_rpm])

	# 3. Clumsy Carrier Deck Touchdown Test (tuned for official 71.6m^2 wing lift)
	kaan.reset_to_pose(cr + Vector3(-2.5, 25.4, 86.0), 0.0, 58.0, true, true)
	kaan.bot_throttle = 0.10
	kaan.bot_pitch = 0.01
	kaan.bot_roll = 0.0
	for _i in range(300):
		await get_tree().physics_frame
		if not GameState.last_landing_grade.is_empty():
			break
	print("Clumsy Bot Carrier Landing Grade -> ", GameState.last_landing_grade)

	print("=== M7 FULL GPU QA FINISHED ===")
	get_tree().quit()


func _step_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().physics_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png(QA_DIR + filename)
		print("Saved QA screenshot: ", filename)
