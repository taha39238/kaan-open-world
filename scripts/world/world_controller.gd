class_name WorldController
extends Node3D

@onready var terrain: TurkeyTerrain = $TurkeyTerrain
@onready var atmosphere: AtmosphereController = $AtmosphereController
@onready var water_spray: WaterSprayEffect = $WaterSprayEffect
@onready var preview_camera: Camera3D = $PreviewCamera


func _ready() -> void:
	GameState.world_ref = self
	if atmosphere and terrain:
		terrain.update_sun_params(atmosphere.get_sun_direction(), atmosphere.get_sun_color())
	GameState.time_of_day_changed.connect(_on_time_changed)
	_position_preview_camera()
	if "--preview-m1" in OS.get_cmdline_user_args():
		call_deferred("_run_m1_preview")


func _run_m1_preview() -> void:
	for _i in range(6):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png("res://screenshots/qa/m1_terrain_preview.png")
	var meta := terrain.get_meta_info()
	var ab: Array = meta["airbase_pos"]
	var cr: Array = meta["carrier_pos"]
	print("M1 Verify Airbase height: ", terrain.get_height_at(float(ab[0]), float(ab[2])))
	print("M1 Verify Carrier sea depth: ", terrain.get_height_at(float(cr[0]), float(cr[2])))
	print("M1 Verify Tahtali peak max near (-9500, 1500): ", terrain.get_height_at(-9500.0, 1500.0))
	get_tree().quit()


func _on_time_changed(_hours: float) -> void:
	if atmosphere and terrain:
		terrain.update_sun_params(atmosphere.get_sun_direction(), atmosphere.get_sun_color())


func _position_preview_camera() -> void:
	if terrain == null or preview_camera == null:
		return
	var meta := terrain.get_meta_info()
	if meta.has("air_start_pos"):
		var arr: Array = meta["air_start_pos"]
		var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		preview_camera.global_position = pos
		var look_arr: Array = meta.get("airbase_pos", [0.0, 14.0, 6750.0])
		var target := Vector3(float(look_arr[0]) + 1800.0, 120.0, float(look_arr[2]) - 1200.0)
		preview_camera.look_at(target, Vector3.UP)
