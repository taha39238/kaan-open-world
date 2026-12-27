class_name WorldController
extends Node3D

@onready var terrain: TurkeyTerrain = $TurkeyTerrain
@onready var atmosphere: AtmosphereController = $AtmosphereController
@onready var water_spray: WaterSprayEffect = $WaterSprayEffect
@onready var tcg_anadolu: TCGAnadolu = $TCGAnadolu
@onready var airbase: CoastalAirbase = $CoastalAirbase
@onready var kaan: KaanAircraft = $KaanAircraft
@onready var camera: AircraftCamera = $AircraftCamera


func _ready() -> void:
	GameState.world_ref = self
	_place_landmarks()
	if atmosphere and terrain:
		terrain.update_sun_params(atmosphere.get_sun_direction(), atmosphere.get_sun_color())
	GameState.time_of_day_changed.connect(_on_time_changed)
	GameState.scenario_requested.connect(apply_scenario)

	if kaan and camera:
		kaan.camera_ref = camera
		camera.bind_aircraft(kaan, kaan.cockpit_anchor)

	var args := OS.get_cmdline_user_args()
	if "--test-m3" in args:
		call_deferred("_run_m3_physics_test")
		return

	apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)


func _place_landmarks() -> void:
	var meta := terrain.get_meta_info()
	if meta.has("airbase_pos") and airbase:
		var ab: Array = meta["airbase_pos"]
		airbase.global_position = Vector3(float(ab[0]), float(ab[1]), float(ab[2]))
		airbase.rotation_degrees.y = float(meta.get("airbase_yaw_deg", 0.0))
	if meta.has("carrier_pos") and tcg_anadolu:
		var cr: Array = meta["carrier_pos"]
		tcg_anadolu.global_position = Vector3(float(cr[0]), float(cr[1]), float(cr[2]))
		tcg_anadolu.rotation_degrees.y = float(meta.get("carrier_yaw_deg", 0.0))


func _on_time_changed(_hours: float) -> void:
	if atmosphere and terrain:
		terrain.update_sun_params(atmosphere.get_sun_direction(), atmosphere.get_sun_color())


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_paused:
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


func _physics_process(delta: float) -> void:
	if kaan and camera and not GameState.is_photo_mode:
		camera.update_camera(delta, kaan.get_flight_telemetry())


func apply_scenario(scenario: int) -> void:
	if terrain == null or kaan == null:
		return
	var meta := terrain.get_meta_info()
	var ab: Array = meta.get("airbase_pos", [-906.0, 14.0, 6750.0])
	var ab_pos := Vector3(float(ab[0]), float(ab[1]), float(ab[2]))
	var cr: Array = meta.get("carrier_pos", [5894.0, 0.0, 5550.0])
	var cr_pos := Vector3(float(cr[0]), float(cr[1]), float(cr[2]))

	match scenario:
		GameState.Scenario.FREE_FLIGHT_AIR:
			var sp: Array = meta.get("air_start_pos", [-3706.0, 1450.0, 12950.0])
			var yaw := float(meta.get("air_start_yaw_deg", -18.0))
			GameState.set_time_of_day(15.85)
			kaan.reset_to_pose(Vector3(float(sp[0]), float(sp[1]), float(sp[2])), yaw, 215.0, false, true)
			GameState.notify("SERBEST UÇUŞ", "Antalya Kıyısı · KAAN-02 Havada")
		GameState.Scenario.CARRIER_APPROACH:
			GameState.set_time_of_day(16.85)
			var start_p := cr_pos + Vector3(-2.5, 138.0, 1650.0)
			kaan.reset_to_pose(start_p, 0.0, 78.0, true, true)
			GameState.notify("TCG ANADOLU YAKLAŞMASI", "İniş Takımı & Flap Açık · Güverteye Hizalan")
		GameState.Scenario.DRONE_INTERCEPT:
			GameState.set_time_of_day(14.5)
			kaan.reset_to_pose(cr_pos + Vector3(-4200.0, 1850.0, 2600.0), -25.0, 245.0, false, true)
			GameState.notify("HEDEF DRON ÖNLEME", "Tab: Kilitle · Enter: Gökdoğan · Boşluk: 20mm")
		GameState.Scenario.NIGHT_FLIGHT:
			GameState.set_time_of_day(21.75)
			kaan.reset_to_pose(cr_pos + Vector3(-2800.0, 1350.0, 4200.0), -12.0, 220.0, false, true)
			GameState.notify("GECE UÇUŞU", "Gece Uçuş İzi Aktif (L)")
		GameState.Scenario.RUNWAY_TAKEOFF:
			GameState.set_time_of_day(7.2)
			var rw_p := ab_pos + Vector3(0.0, 2.05, 1080.0)
			kaan.reset_to_pose(rw_p, 0.0, 0.0, true, true)
			GameState.notify("PİSTTEN KALKIŞ", "W: Gaz / Art Yakıcı · Kanopiyi Kapat (K)")


func grade_carrier_landing(world_pos: Vector3, sink_mps: float, rollout_mps: float) -> void:
	if tcg_anadolu == null:
		return
	var res := tcg_anadolu.evaluate_landing(world_pos, sink_mps, rollout_mps)
	GameState.last_landing_grade = res
	var col := Color(0.25, 0.95, 0.45) if int(res["score"]) >= 75 else Color(0.95, 0.75, 0.25)
	GameState.notify(
		"%s (%d/100)" % [str(res["label"]), int(res["score"])],
		"Çökme: %.1f m/s · Eksen Sapması: %.1f m" % [float(res["sink_mps"]), float(res["centerline_err_m"])],
		col
	)
	AudioManager.play_radio("gemi_inis", "Güverteye temas onaylandı. Sağ salim getirdin ya, gerisi boş.", "TCG ANADOLU")


func _run_m3_physics_test() -> void:
	print("=== M3 PHYSICS TEST START ===")
	apply_scenario(GameState.Scenario.FREE_FLIGHT_AIR)
	kaan.bot_override = true
	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.0
	kaan.bot_yaw = 0.0
	kaan.bot_throttle = 0.72

	for _i in range(90):
		await get_tree().physics_frame
	var t_cruise := kaan.get_flight_telemetry()
	print("Cruise TAS=%.1f m/s, Mach=%.3f, Alt=%.1f m, G=%.2f" % [t_cruise["tas_mps"], t_cruise["mach"], t_cruise["alt_msl_m"], t_cruise["g_load"]])
	assert(not is_nan(float(t_cruise["tas_mps"])), "NaN TAS")
	assert(float(t_cruise["alt_msl_m"]) > 1300.0, "Aircraft dropped too fast in cruise")

	kaan.bot_throttle = 1.20
	kaan.bot_pitch = 0.45
	for _i in range(90):
		await get_tree().physics_frame
	var t_pitch := kaan.get_flight_telemetry()
	print("PitchUp+AB Pitch=%.1f deg, TAS=%.1f m/s, AB=%s" % [t_pitch["pitch_deg"], t_pitch["tas_mps"], str(t_pitch["ab_active"])])
	assert(float(t_pitch["pitch_deg"]) > 5.0, "Pitch up control sign wrong")
	assert(bool(t_pitch["ab_active"]), "Afterburner did not engage")

	kaan.bot_pitch = 0.0
	kaan.bot_roll = 0.65
	for _i in range(45):
		await get_tree().physics_frame
	var t_roll := kaan.get_flight_telemetry()
	var roll_ok := float(t_roll["roll_deg"]) > 5.0
	print("RollRight Roll=%.1f deg" % [t_roll["roll_deg"]])
	if not roll_ok:
		push_error("RollRight sign wrong!")
		get_tree().quit(1)
		return

	var cr := tcg_anadolu.global_position
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(cr + Vector3(-2.5, 45.0, 20.0), cr + Vector3(-2.5, 5.0, 20.0), 1 | 2)
	var hit := space.intersect_ray(ray)
	print("Carrier Deck Raycast hit=%s pos=%s" % [str(not hit.is_empty()), str(hit.get("position", Vector3.ZERO))])
	if hit.is_empty() or absf(float(hit["position"].y) - 21.02) >= 0.35:
		push_error("Carrier deck collider check failed")
		get_tree().quit(1)
		return

	var ab := airbase.global_position
	var ray_rw := PhysicsRayQueryParameters3D.create(ab + Vector3(0.0, 20.0, 0.0), ab + Vector3(0.0, -5.0, 0.0), 1)
	var hit_rw := space.intersect_ray(ray_rw)
	print("Runway Raycast hit=%s pos=%s" % [str(not hit_rw.is_empty()), str(hit_rw.get("position", Vector3.ZERO))])
	if hit_rw.is_empty():
		push_error("Airbase runway collider missing")
		get_tree().quit(1)
		return

	print("=== M3 PHYSICS TEST PASSED ===")
	get_tree().quit()
