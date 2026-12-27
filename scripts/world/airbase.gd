class_name CoastalAirbase
extends Node3D

var _radar_node: Node3D = null
var _night_lights: Array[OmniLight3D] = []


func _ready() -> void:
	_setup_colliders(self)
	_setup_night_lights()
	_update_lights(GameState.time_of_day_hours)
	GameState.time_of_day_changed.connect(_update_lights)


func _setup_colliders(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var n := mi.name
			if n == "ATCRadar":
				_radar_node = mi
			if n == "MainRunway" or n == "TaxiwayMain" or n == "ApronPad" or n.begins_with("Hangar") or n.begins_with("ATC"):
				mi.create_trimesh_collision()
				for sc in mi.get_children():
					if sc is StaticBody3D:
						var sb := sc as StaticBody3D
						sb.collision_layer = 1
						sb.collision_mask = 0
						if n == "MainRunway" or n == "TaxiwayMain" or n == "ApronPad":
							sb.add_to_group("runway")
		_setup_colliders(child)


func _setup_night_lights() -> void:
	var light_pts: Array[Vector3] = [
		Vector3(-150.0, 26.0, -180.0),
		Vector3(-190.0, 38.0, 95.0),
		Vector3(0.0, 12.0, -1100.0),
		Vector3(0.0, 12.0, 0.0),
		Vector3(0.0, 12.0, 1100.0),
	]
	for p in light_pts:
		var l := OmniLight3D.new()
		l.position = p
		l.omni_range = 140.0
		l.light_energy = 16.0
		l.light_color = Color(1.0, 0.88, 0.68)
		l.shadow_enabled = false
		add_child(l)
		_night_lights.append(l)


func _update_lights(hours: float) -> void:
	var is_dark := hours < 6.75 or hours > 18.0
	for l in _night_lights:
		l.visible = is_dark


func _process(delta: float) -> void:
	if _radar_node:
		_radar_node.rotate_y(delta * 1.4)
