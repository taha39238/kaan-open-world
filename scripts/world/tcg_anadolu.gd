class_name TCGAnadolu
extends Node3D

var _night_lights: Array[OmniLight3D] = []
var _deck_body: StaticBody3D = null
var _wake_mat: ShaderMaterial = null


func _ready() -> void:
	_setup_colliders(self)
	_setup_night_lights()
	_update_lights(GameState.time_of_day_hours)
	GameState.time_of_day_changed.connect(_update_lights)


func _get_wake_material() -> ShaderMaterial:
	if _wake_mat == null:
		_wake_mat = ShaderMaterial.new()
		_wake_mat.shader = load("res://shaders/ship_wake.gdshader")
		_wake_mat.set_shader_parameter("speed_uv", 0.24)
	return _wake_mat


func _setup_colliders(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var n := mi.name
			if n == "CarrierWake":
				mi.material_override = _get_wake_material()
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if n == "FlightDeck" or n == "Hull" or n.begins_with("Island"):
				mi.create_trimesh_collision()
				for sc in mi.get_children():
					if sc is StaticBody3D:
						var sb := sc as StaticBody3D
						sb.collision_layer = 3  # Layer 1 (solid) + Layer 2 (carrier)
						sb.collision_mask = 0
						if n == "FlightDeck":
							sb.add_to_group("carrier_deck")
							_deck_body = sb
		_setup_colliders(child)


func _setup_night_lights() -> void:
	# Warm floodlights illuminating the flight deck & island at dusk/night
	var light_positions: Array[Vector3] = [
		Vector3(8.5, 29.0, -18.0),
		Vector3(8.5, 29.0, 18.0),
		Vector3(-12.0, 23.0, 55.0),
		Vector3(-12.0, 23.0, 0.0),
		Vector3(-12.0, 23.0, -68.0),
	]
	for p in light_positions:
		var l := OmniLight3D.new()
		l.position = p
		l.omni_range = 65.0
		l.light_energy = 12.0
		l.light_color = Color(1.0, 0.86, 0.62)
		l.shadow_enabled = false
		add_child(l)
		_night_lights.append(l)


func _update_lights(hours: float) -> void:
	var is_dark := hours < 6.75 or hours > 18.0
	for l in _night_lights:
		l.visible = is_dark


func get_approach_target_world() -> Vector3:
	# Centerline touchdown zone near stern (+Z in Godot because nose/bow is -Z)
	return to_global(Vector3(-2.5, 21.1, 48.0))


func evaluate_landing(world_pos: Vector3, sink_rate_mps: float, rollout_speed_mps: float) -> Dictionary:
	var local_p := to_local(world_pos)
	# Flight lane center is at x = -2.5m (port side of island)
	var centerline_err := absf(local_p.x - (-2.5))
	var sink := absf(sink_rate_mps)
	var score := 100
	score -= int(clampf(centerline_err * 3.5, 0.0, 30.0))
	score -= int(clampf(maxf(0.0, sink - 2.2) * 10.0, 0.0, 40.0))
	score = clampi(score, 15, 100)

	var label := "TCG ANADOLU — BAŞARILI İNİŞ"
	if score >= 88:
		label = "TCG ANADOLU — MÜKEMMEL İNİŞ! (3. TEL)"
	elif score < 55:
		label = "TCG ANADOLU — SERT İNİŞ (HASAR RİSKİ)"
	return {
		"score": score,
		"label": label,
		"sink_mps": sink,
		"centerline_err_m": centerline_err,
		"rollout_mps": rollout_speed_mps,
	}
