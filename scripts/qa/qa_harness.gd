class_name QAHarness
extends Node

const QA_DIR := "res://screenshots/qa/"


func run_full_qa(world: WorldController) -> void:
	print("=== V3 FULL 16-SHOT GPU QA & AUTONOMOUS TEST PILOT START ===")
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
	cam._orbit_yaw = 0.24
	cam._orbit_pitch = 0.16
	cam._orbit_dist = 15.2
	kaan.bot_throttle = 1.20
	kaan.engine_rpm = 1.20
	kaan.bot_pitch = 0.03
	kaan.bot_roll = -0.08
	await _step_frames(42)
	await _save_shot("04_afterburner_closeup.png")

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

	world.apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	var t_fps0 := Time.get_ticks_usec()
	await _step_frames(90)
	var fps := 90.0 / (float(Time.get_ticks_usec() - t_fps0) / 1_000_000.0)
	var mem_mb := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	print("QA Metrics -> FPS: %.1f | Max Cam Switch: %.1f ms | Static RAM: %.1f MB" % [fps, max_switch_ms, mem_mb])
	if fps < 45.0:
		failures.append("FPS %.1f < 45.0" % fps)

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

	# === CLUMSY BOT HIGH-G + G-LOC RECOVERY + ENGINE RESTART ===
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
	await _step_frames(95)
	var gloc_ok: bool = peak_g >= 8.0 and kaan.g_blackout < 0.25
	print("Clumsy Bot High-G -> Peak G=%.2f | Peak Blackout=%.2f | Recovered Blackout=%.2f | PASS=%s" % [
		peak_g, peak_bo, kaan.g_blackout, str(gloc_ok)
	])
	if not gloc_ok:
		failures.append("High-G/recovery check failed (Peak G=%.2f, RecBO=%.2f)" % [peak_g, kaan.g_blackout])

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
		print("=== V3 QA FINISHED WITH %d FAILURE(S) ===" % failures.size())
		get_tree().quit(1)
		return

	print("=== V3 FULL 16-SHOT GPU QA PASSED ALL CHECKS ===")
	get_tree().quit(0)


func run_endurance_qa(world: WorldController) -> void:
	print("=== V3 AUTONOMOUS ENDURANCE PLAYTEST START ===")
	var kaan := world.kaan
	var cam := world.camera
	kaan.bot_override = true

	var min_fps: float = 999.0
	var fps_samples: Array[float] = []
	var max_cloud_imm: float = 0.0
	var crashed_unexpected: bool = false
	var start_kills: int = GameState.score_kills

	var check_frame := func(t_prev_us: int, count: int) -> int:
		var dt_s: float = float(Time.get_ticks_usec() - t_prev_us) / 1_000_000.0
		if dt_s > 0.05:
			var f: float = float(count) / dt_s
			fps_samples.append(f)
		return Time.get_ticks_usec()

	# Stage 1: Dawn Sarıyar Runway Full-AB Takeoff -> Climb above 65m
	world.apply_scenario(GameState.Scenario.RUNWAY_TAKEOFF)
	cam.set_mode(AircraftCamera.Mode.CHASE)
	kaan.canopy_open = false
	kaan.bot_throttle = 1.20
	kaan.engine_rpm = 1.20
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	var t_tick: int = Time.get_ticks_usec()
	for i in range(600):
		await get_tree().physics_frame
		if kaan.tas_mps >= 74.0:
			kaan.bot_pitch = 0.52
		if kaan.alt_agl_m > 16.0 and kaan.gear_down:
			kaan.gear_down = false
			kaan.flaps_down = false
		if kaan._crashed:
			crashed_unexpected = true
		if (i + 1) % 120 == 0:
			t_tick = check_frame.call(t_tick, 120)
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
	t_tick = Time.get_ticks_usec()
	for i in range(240):
		await get_tree().physics_frame
		max_cloud_imm = maxf(max_cloud_imm, GameState.cloud_immersion)
		if kaan._crashed:
			crashed_unexpected = true
		if (i + 1) % 120 == 0:
			t_tick = check_frame.call(t_tick, 120)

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
	t_tick = Time.get_ticks_usec()
	for i in range(240):
		await get_tree().physics_frame
		if kaan._crashed:
			crashed_unexpected = true
		if (i + 1) % 120 == 0:
			t_tick = check_frame.call(t_tick, 120)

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

	var kills: int = GameState.score_kills - start_kills
	var carrier_score: int = int(GameState.last_landing_grade.get("score", 0))
	var report := {
		"min_fps": snappedf(min_fps, 0.1),
		"avg_fps": snappedf(avg_fps, 0.1),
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
	var all_ok: bool = (not crashed_unexpected) and zero_drift_pass and takeoff_agl >= 65.0 and kills >= 2 and spoofed_ok and carrier_score >= 80 and min_fps >= 42.0
	if not all_ok:
		push_error("Endurance playtest assertions failed!")
		get_tree().quit(1)
		return
	print("=== V3 AUTONOMOUS ENDURANCE PLAYTEST PASSED ===")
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
