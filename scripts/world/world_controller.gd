class_name WorldController
extends Node3D

const DRONE_SCENE := preload("res://scenes/enemies/target_drone.tscn")
const AGGRESSOR_SCENE := preload("res://scenes/enemies/aggressor_jet.tscn")
const GOKDOGAN_SCENE := preload("res://scenes/weapons/gokdogan.tscn")
const BOZDOGAN_SCENE := preload("res://scenes/weapons/bozdogan.tscn")

@onready var terrain: TurkeyTerrain = $TurkeyTerrain
@onready var atmosphere: AtmosphereController = $AtmosphereController
@onready var water_spray: WaterSprayEffect = $WaterSprayEffect
@onready var tcg_anadolu: TCGAnadolu = $TCGAnadolu
@onready var airbase: CoastalAirbase = $CoastalAirbase
@onready var kaan: KaanAircraft = $KaanAircraft
@onready var camera: AircraftCamera = $AircraftCamera
@onready var hud: CockpitHUD = $CockpitHUD
@onready var cannon_sys: CannonSystem = $CannonSystem
@onready var drones_root: Node3D = $DronesRoot
@onready var missiles_root: Node3D = $MissilesRoot
@onready var replay_recorder: ReplayRecorder = $ReplayRecorder
@onready var flight_ribbon: FlightPathRibbon = $FlightPathRibbon
@onready var photo_mode_ui: PhotoModeUI = $PhotoModeUI
@onready var tactical_map_ui: TacticalMapUI = $TacticalMapUI
@onready var pause_menu_ui: PauseMenuUI = $PauseMenuUI

var clouds_3d: CloudField = null
var scenery: WorldScenery = null


func _ready() -> void:
	GameState.world_ref = self
	_place_landmarks()
	clouds_3d = CloudField.new()
	clouds_3d.name = "CloudField3D"
	add_child(clouds_3d)
	scenery = WorldScenery.new()
	scenery.name = "WorldScenery"
	add_child(scenery)
	scenery.setup(terrain)
	_spawn_target_drones()
	_sync_atmosphere_to_world()
	GameState.time_of_day_changed.connect(_on_time_changed)
	GameState.scenario_requested.connect(apply_scenario)

	if kaan and camera:
		kaan.camera_ref = camera
		camera.bind_aircraft(kaan, kaan.cockpit_anchor)
		kaan.missile_fired.connect(_on_kaan_missile_fired)
	if hud and kaan and camera:
		hud.bind_aircraft(kaan, camera)
	if replay_recorder and kaan:
		replay_recorder.bind_aircraft(kaan)
	if flight_ribbon and kaan:
		flight_ribbon.bind_aircraft(kaan)
	if photo_mode_ui and kaan and camera and hud:
		photo_mode_ui.bind_refs(kaan, camera, hud)
	if tactical_map_ui and kaan:
		tactical_map_ui.bind_aircraft(kaan)

	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--test-m3" in args:
		GameState.qa_mode = true
		GameState.sync_mouse_capture()
		call_deferred("_run_m3_physics_test")
		return
	if "--test-m4" in args:
		GameState.qa_mode = true
		GameState.sync_mouse_capture()
		call_deferred("_run_m4_combat_test")
		return
	if "--test-m5" in args:
		GameState.qa_mode = true
		GameState.sync_mouse_capture()
		call_deferred("_run_m5_m6_smoke_test")
		return
	if "--qa-run" in args:
		GameState.qa_mode = true
		GameState.sync_mouse_capture()
		var qa := QAHarness.new()
		add_child(qa)
		qa.call_deferred("run_full_qa", self)
		return
	if "--qa-endurance" in args:
		GameState.qa_mode = true
		GameState.sync_mouse_capture()
		var qa_end := QAHarness.new()
		add_child(qa_end)
		qa_end.call_deferred("run_endurance_qa", self)
		return

	apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	GameState.sync_mouse_capture()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		GameState.sync_mouse_capture()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _sync_atmosphere_to_world() -> void:
	if atmosphere == null:
		return
	var s_dir: Vector3 = atmosphere.get_sun_direction()
	var s_col: Color = atmosphere.get_sun_color()
	var h_col: Color = atmosphere.get_horizon_color()
	if terrain:
		terrain.update_sun_params(s_dir, s_col, h_col)
	if clouds_3d:
		clouds_3d.update_sun_params(s_dir, atmosphere.get_cloud_lit_color(), atmosphere.get_cloud_shadow_color(), h_col)


func _place_landmarks() -> void:
	var meta: Dictionary = terrain.get_meta_info()
	if meta.has("airbase_pos") and airbase:
		var ab: Array = meta["airbase_pos"]
		airbase.global_position = Vector3(float(ab[0]), float(ab[1]), float(ab[2]))
		airbase.rotation_degrees.y = float(meta.get("airbase_yaw_deg", 0.0))
	if meta.has("carrier_pos") and tcg_anadolu:
		var cr: Array = meta["carrier_pos"]
		tcg_anadolu.global_position = Vector3(float(cr[0]), float(cr[1]), float(cr[2]))
		tcg_anadolu.rotation_degrees.y = float(meta.get("carrier_yaw_deg", 0.0))


func _clear_combat_entities() -> void:
	if drones_root:
		for c in drones_root.get_children():
			c.queue_free()
	if missiles_root:
		for m in missiles_root.get_children():
			m.queue_free()
	GameState.active_enemy_missiles.clear()


func _spawn_target_drones() -> void:
	if drones_root == null:
		return
	for c in drones_root.get_children():
		c.queue_free()

	var meta: Dictionary = terrain.get_meta_info()
	var cr: Array = meta.get("carrier_pos", [5894.0, 0.0, 5550.0])
	var ab: Array = meta.get("airbase_pos", [-906.0, 14.0, 6750.0])
	var cr_p := Vector3(float(cr[0]), 0.0, float(cr[2]))
	var ab_p := Vector3(float(ab[0]), 0.0, float(ab[2]))

	var patrol_defs: Array[Dictionary] = [
		{"c": cr_p + Vector3(-1800, 0, -2400), "r": 2400.0, "spd": 135.0, "alt": 950.0,  "ph": 0.4},
		{"c": cr_p + Vector3(1200, 0, 1600),   "r": 2800.0, "spd": 145.0, "alt": 1250.0, "ph": 1.6},
		{"c": cr_p + Vector3(-2200, 0, 2600),  "r": 2100.0, "spd": 130.0, "alt": 720.0,  "ph": 2.8},
		{"c": ab_p + Vector3(-1200, 0, -3500), "r": 3200.0, "spd": 150.0, "alt": 1150.0, "ph": 0.9},
		{"c": ab_p + Vector3(1500, 0, -1400),  "r": 2600.0, "spd": 140.0, "alt": 850.0,  "ph": 3.8},
		{"c": ab_p + Vector3(-3600, 0, 1200),  "r": 2900.0, "spd": 155.0, "alt": 1450.0, "ph": 4.9},
		{"c": Vector3(1800, 0, -2200),         "r": 3500.0, "spd": 165.0, "alt": 1850.0, "ph": 2.1},
		{"c": Vector3(-1200, 0, -6800),        "r": 3100.0, "spd": 155.0, "alt": 1550.0, "ph": 5.3},
	]
	for idx in range(patrol_defs.size()):
		_create_drone(patrol_defs[idx], idx, false, false)


func _spawn_dogfight_aggressors(center_p: Vector3) -> void:
	if drones_root == null:
		return
	for c in drones_root.get_children():
		c.queue_free()
	var ag_defs: Array[Dictionary] = [
		{"c": center_p + Vector3(-600, 0, -1800),  "r": 2100.0, "spd": 215.0, "alt": 1650.0, "ph": 0.5},
		{"c": center_p + Vector3(1400, 0, -2600),  "r": 2400.0, "spd": 225.0, "alt": 1850.0, "ph": 2.1},
		{"c": center_p + Vector3(-1800, 0, -3400), "r": 2600.0, "spd": 210.0, "alt": 1500.0, "ph": 3.9},
		{"c": center_p + Vector3(900, 0, -900),    "r": 1900.0, "spd": 230.0, "alt": 1950.0, "ph": 5.2},
	]
	for idx in range(ag_defs.size()):
		_create_drone(ag_defs[idx], idx, true, true)


func _spawn_fleet_defense_wave(cr_p: Vector3) -> void:
	if drones_root == null:
		return
	for c in drones_root.get_children():
		c.queue_free()
	var wave_defs: Array[Dictionary] = [
		{"c": cr_p + Vector3(-400, 0, -2600),  "r": 2200.0, "spd": 165.0, "alt": 420.0,  "ph": 0.3, "agg": false},
		{"c": cr_p + Vector3(900, 0, -2200),   "r": 2500.0, "spd": 170.0, "alt": 560.0,  "ph": 1.8, "agg": false},
		{"c": cr_p + Vector3(-1500, 0, -1800), "r": 2400.0, "spd": 160.0, "alt": 380.0,  "ph": 3.1, "agg": false},
		{"c": cr_p + Vector3(600, 0, -3400),   "r": 2700.0, "spd": 175.0, "alt": 680.0,  "ph": 4.5, "agg": false},
		{"c": cr_p + Vector3(-900, 0, -2900),  "r": 2100.0, "spd": 210.0, "alt": 1150.0, "ph": 2.4, "agg": true},
		{"c": cr_p + Vector3(1400, 0, -2800),  "r": 2300.0, "spd": 220.0, "alt": 1350.0, "ph": 5.4, "agg": true},
	]
	for idx in range(wave_defs.size()):
		var is_agg: bool = bool(wave_defs[idx].get("agg", false))
		_create_drone(wave_defs[idx], idx, is_agg, is_agg)


func _create_drone(pd: Dictionary, idx: int, is_aggressor: bool, can_fire: bool) -> void:
	var scene: PackedScene = AGGRESSOR_SCENE if is_aggressor else DRONE_SCENE
	var d := scene.instantiate() as TargetDrone
	if d == null:
		return
	d.is_aggressor_jet = is_aggressor
	d.can_fire_missiles = can_fire
	d.name = ("AggressorJet_%d" if is_aggressor else "TargetDrone_%d") % idx
	drones_root.add_child(d)
	d.setup_patrol(pd["c"], float(pd["r"]), float(pd["spd"]), float(pd["alt"]), float(pd["ph"]))
	d.destroyed.connect(func(_pos: Vector3):
		get_tree().create_timer(14.0).timeout.connect(func():
			if is_instance_valid(drones_root):
				_create_drone(pd, idx, is_aggressor, can_fire)
		)
	)


func _on_kaan_missile_fired(lock_target: Node3D, is_bozdogan: bool = false) -> void:
	if missiles_root == null or kaan == null:
		return
	var scene: PackedScene = BOZDOGAN_SCENE if is_bozdogan else GOKDOGAN_SCENE
	var m := scene.instantiate() as GokdoganMissile
	if m == null:
		return
	m.is_bozdogan = is_bozdogan
	missiles_root.add_child(m)
	var b: Basis = kaan.global_transform.basis
	var launch_pos: Vector3
	if is_bozdogan:
		var side_s: float = -1.0 if (kaan.bozdogan_count % 2 == 0) else 1.0
		launch_pos = kaan.global_position + b.x * (side_s * 3.1) - b.y * 0.55 - b.z * 1.4
	else:
		launch_pos = kaan.global_position - b.y * 0.9 - b.z * 2.5
	m.launch(launch_pos, b, kaan.linear_velocity, lock_target)
	if camera:
		camera.missile_target = m
	if is_bozdogan:
		AudioManager.play_radio("07_fuze_atildi", "Bozdoğan ateşlendi! Yakın menzil kilitli.", "KAAN-02")
	else:
		AudioManager.play_radio("07_fuze_atildi", "Gökdoğan ateşlendi! Füze hedefe yöneliyor.", "KAAN-02")


func spawn_cannon_round(muzzle_pos: Vector3, dir: Vector3, jet_vel: Vector3) -> void:
	if cannon_sys:
		cannon_sys.fire_round(muzzle_pos, dir, jet_vel)


func _on_time_changed(_hours: float) -> void:
	_sync_atmosphere_to_world()


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_paused:
		return
	if event.is_action_pressed("retry_checkpoint") and kaan and kaan._crashed:
		GameState.crash_state_changed.emit(false, "")
		apply_scenario(GameState.current_scenario)
		return
	if event.is_action_pressed("cycle_camera") and camera:
		var _m := camera.cycle_mode()
		GameState.notify("KAMERA", camera.get_mode_name())
	elif event.is_action_pressed("cycle_time_of_day") and atmosphere:
		atmosphere.cycle_preset()
		GameState.notify("SAAT", "%.2f" % GameState.time_of_day_hours)
	elif event.is_action_pressed("missile_cam") and camera:
		if is_instance_valid(camera.missile_target):
			camera.missile_cam_active = not camera.missile_cam_active
			GameState.notify("KAMERA", camera.get_mode_name())
	elif event.is_action_pressed("toggle_replay") and replay_recorder:
		replay_recorder.toggle_replay()
	elif event.is_action_pressed("toggle_ribbon"):
		GameState.show_night_ribbon = not GameState.show_night_ribbon
		GameState.notify("GECE UÇUŞ İZİ", "AÇIK" if GameState.show_night_ribbon else "KAPALI")


func _physics_process(delta: float) -> void:
	if kaan and camera and not GameState.is_photo_mode:
		camera.update_camera(delta, kaan.get_flight_telemetry())


func apply_scenario(scenario: int) -> void:
	if terrain == null or kaan == null:
		return
	if replay_recorder:
		replay_recorder.stop_replay()
	if flight_ribbon:
		flight_ribbon.clear_trail()
	if hud and hud.has_method("clear_overlays"):
		hud.clear_overlays()
	_clear_combat_entities()
	GameState.current_scenario = scenario
	GameState.crash_state_changed.emit(false, "")

	var meta: Dictionary = terrain.get_meta_info()
	var ab: Array = meta.get("airbase_pos", [-906.0, 14.0, 6750.0])
	var ab_pos := Vector3(float(ab[0]), float(ab[1]), float(ab[2]))
	var cr: Array = meta.get("carrier_pos", [5894.0, 0.0, 5550.0])
	var cr_pos := Vector3(float(cr[0]), float(cr[1]), float(cr[2]))

	match scenario:
		GameState.Scenario.FREE_FLIGHT_AIR:
			_spawn_target_drones()
			var sp: Array = meta.get("air_start_pos", [-3706.0, 1450.0, 12950.0])
			var yaw := float(meta.get("air_start_yaw_deg", -18.0))
			GameState.scenario_title = "SERBEST UÇUŞ"
			GameState.scenario_objective = "Antalya Kıyısı · KAAN-02 Havada"
			GameState.set_time_of_day(16.35)
			kaan.reset_to_pose(Vector3(float(sp[0]), float(sp[1]), float(sp[2])), yaw, 215.0, false, true)
			GameState.notify(GameState.scenario_title, GameState.scenario_objective)
			AudioManager.play_radio("01_kalkis_serbest", "KAAN Sıfır İki, Akdeniz hava sahası serbest. İyi uçuşlar komutanım.", "HAREKÂT")
		GameState.Scenario.CARRIER_APPROACH:
			_spawn_target_drones()
			GameState.scenario_title = "TCG ANADOLU YAKLAŞMASI"
			GameState.scenario_objective = "İniş Takımı & Kanca Açık · Güverteye Hizalan"
			GameState.set_time_of_day(16.85)
			if tcg_anadolu:
				var pose: Dictionary = tcg_anadolu.get_approach_pose(1550.0, 3.5)
				kaan.reset_to_pose(pose["pos"] as Vector3, float(pose["yaw_deg"]), 78.0, true, true)
			else:
				kaan.reset_to_pose(cr_pos + Vector3(-2.5, 138.0, 1650.0), 0.0, 78.0, true, true)
			kaan.tailhook_down = true
			kaan.tailhook_anim = 1.0
			GameState.notify(GameState.scenario_title, GameState.scenario_objective)
			AudioManager.play_radio("09_gemi_yaklasma", "Burası TCG Anadolu, güverte inişe açık. Hızını yüz kırk knota düşür.", "TCG ANADOLU")
		GameState.Scenario.DRONE_INTERCEPT:
			_spawn_target_drones()
			GameState.scenario_title = "HEDEF DRON ÖNLEME"
			GameState.scenario_objective = "Tab: Kilitle · Enter: Gökdoğan/Bozdoğan · Boşluk: 20mm"
			GameState.set_time_of_day(14.5)
			kaan.reset_to_pose(cr_pos + Vector3(-4200.0, 1850.0, 2600.0), -25.0, 245.0, false, true)
			GameState.notify(GameState.scenario_title, GameState.scenario_objective)
			AudioManager.play_radio("05_hedef_tespit", "Radarda düşman hedef dronlar tespit edildi. Önleme serbest.", "HAREKÂT")
		GameState.Scenario.NIGHT_FLIGHT:
			_spawn_target_drones()
			GameState.scenario_title = "GECE HAREKÂTI"
			GameState.scenario_objective = "Gece Uçuş İzi Aktif (L) · Deniz & Şehir Işıkları"
			GameState.set_time_of_day(22.00)
			kaan.reset_to_pose(cr_pos + Vector3(-2800.0, 1350.0, 4200.0), -12.0, 220.0, false, true)
			GameState.notify(GameState.scenario_title, GameState.scenario_objective)
			AudioManager.play_radio("15_gece_gorevi", "Gece uçuş modu aktif. Güverte ve pist ışıkları yakıldı.", "HAREKÂT")
		GameState.Scenario.RUNWAY_TAKEOFF:
			_spawn_target_drones()
			GameState.scenario_title = "PİSTTEN KALKIŞ"
			GameState.scenario_objective = "W: Gaz / Art Yakıcı · Kanopiyi Kapat (K)"
			GameState.set_time_of_day(6.45)
			var rw_p: Vector3 = airbase.to_global(Vector3(0.0, 2.05, 1080.0)) if airbase else (ab_pos + Vector3(0.0, 2.05, 1080.0))
			var rw_yaw: float = airbase.rotation_degrees.y if airbase else 0.0
			kaan.reset_to_pose(rw_p, rw_yaw, 0.0, true, true)
			GameState.notify(GameState.scenario_title, GameState.scenario_objective)
			AudioManager.play_radio("12_pist_kalkis", "Sarıyar Kule, rüzgar sakin, pist sıfır dokuzdan kalkış serbest.", "SARIYAR KULE")
		GameState.Scenario.VIADUCT_LOW_PASS:
			_spawn_target_drones()
			GameState.scenario_title = "VİYADÜK ALÇAK GEÇİŞİ"
			GameState.scenario_objective = "Kemer Viyadüğü Altından Mach 0.90 ile Geç!"
			GameState.set_time_of_day(17.65)
			var vd_p: Vector3 = scenery.viaduct_pos if scenery else Vector3(2750.0, 0.0, 4500.0)
			kaan.reset_to_pose(vd_p + Vector3(0.0, 38.0, 1450.0), 0.0, 240.0, false, true)
			GameState.notify(GameState.scenario_title, GameState.scenario_objective)
			AudioManager.play_radio("04_alcak_ucus", "İrtifa çok düşük, engellere dikkat KAAN!", "HAREKÂT")
		GameState.Scenario.DOGFIGHT_INTERCEPT:
			var df_center := Vector3(1200.0, 0.0, -1400.0)
			_spawn_dogfight_aggressors(df_center)
			GameState.scenario_title = "AKDENİZ İT DALAŞI"
			GameState.scenario_objective = "Düşman Jetlerini Düşür · Füze İkazında [Z] Flare At!"
			GameState.set_time_of_day(16.35)
			kaan.reset_to_pose(df_center + Vector3(0.0, 1750.0, 3200.0), 0.0, 255.0, false, true)
			GameState.notify(GameState.scenario_title, GameState.scenario_objective, Color(1.0, 0.55, 0.25))
			AudioManager.play_radio("05_hedef_tespit", "Dikkat! Silahlı düşman jetleri bölgede. İt dalaşına hazır ol!", "HAREKÂT")
		GameState.Scenario.FLEET_DEFENSE:
			_spawn_fleet_defense_wave(cr_pos)
			GameState.scenario_title = "FİLO SAVUNMASI"
			GameState.scenario_objective = "TCG Anadolu Görev Grubunu Yaklaşan Tehditlerden Koru!"
			GameState.set_time_of_day(16.85)
			kaan.reset_to_pose(cr_pos + Vector3(-1600.0, 1250.0, 2400.0), -22.0, 245.0, false, true)
			GameState.notify(GameState.scenario_title, GameState.scenario_objective, Color(0.45, 0.88, 1.0))
			AudioManager.play_radio("05_hedef_tespit", "TCG Anadolu görev grubuna yaklaşan hedefler var. Önleme yap!", "TCG ANADOLU")

	GameState.sync_mouse_capture()


func grade_carrier_landing(world_pos: Vector3, sink_mps: float, rollout_mps: float) -> void:
	if tcg_anadolu == null:
		return
	var res: Dictionary = tcg_anadolu.evaluate_landing(world_pos, sink_mps, rollout_mps)
	GameState.last_landing_grade = res
	GameState.landing_graded.emit(res)
	var col := Color(0.25, 0.95, 0.45) if int(res.get("score", 0)) >= 75 else Color(0.95, 0.75, 0.25)
	GameState.notify(
		"%s (%d/100)" % [str(res.get("label", "")), int(res.get("score", 0))],
		"Çökme: %.1f m/s · Eksen Sapması: %.1f m" % [float(res.get("sink_mps", 0.0)), float(res.get("centerline_err_m", 0.0))],
		col
	)
	AudioManager.play_radio("10_gemi_inis", "Güverteye temas onaylandı. Sağ salim getirdin ya, gerisi boş.", "TCG ANADOLU")


func grade_runway_landing(world_pos: Vector3, sink_mps: float, rollout_mps: float) -> void:
	if airbase == null:
		return
	var res: Dictionary = airbase.evaluate_runway_landing(world_pos, sink_mps, rollout_mps)
	GameState.last_landing_grade = res
	GameState.landing_graded.emit(res)
	var col := Color(0.25, 0.95, 0.45) if int(res.get("score", 0)) >= 75 else Color(0.95, 0.75, 0.25)
	GameState.notify(
		"%s (%d/100)" % [str(res.get("label", "")), int(res.get("score", 0))],
		"Çökme: %.1f m/s · Eksen Sapması: %.1f m" % [float(res.get("sink_mps", 0.0)), float(res.get("centerline_err_m", 0.0))],
		col
	)
	AudioManager.play_radio("10_gemi_inis", "Sarıyar Kule, piste iniş onaylandı. Hoş geldiniz komutanım.", "SARIYAR KULE")


func _run_m3_physics_test() -> void:
	apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	get_tree().quit()


func _run_m4_combat_test() -> void:
	apply_scenario(GameState.Scenario.DRONE_INTERCEPT)
	get_tree().quit()


func _run_m5_m6_smoke_test() -> void:
	print("=== M5+M6 AUDIO & POLISH SMOKE TEST ===")
	print("Loaded SFX count: ", AudioManager._sfx_streams.size())
	print("Loaded Radio count: ", AudioManager._radio_streams.size())
	if AudioManager._sfx_streams.size() < 17 or AudioManager._radio_streams.size() < 22:
		push_error("Missing audio OGG files!")
		get_tree().quit(1)
		return
	for sc in [
		GameState.Scenario.FREE_FLIGHT_AIR,
		GameState.Scenario.CARRIER_APPROACH,
		GameState.Scenario.DRONE_INTERCEPT,
		GameState.Scenario.NIGHT_FLIGHT,
		GameState.Scenario.RUNWAY_TAKEOFF,
		GameState.Scenario.VIADUCT_LOW_PASS,
		GameState.Scenario.DOGFIGHT_INTERCEPT,
		GameState.Scenario.FLEET_DEFENSE,
	]:
		apply_scenario(sc)
		await get_tree().process_frame
	replay_recorder.start_replay()
	photo_mode_ui.toggle_photo_mode()
	photo_mode_ui.toggle_photo_mode()
	print("=== M5+M6 SMOKE TEST PASSED ===")
	get_tree().quit()
