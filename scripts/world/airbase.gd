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
	# Explicit solid BoxShape3D colliders for runway & apron (100% reliable broadphase)
	var rw_body := StaticBody3D.new()
	rw_body.name = "RunwayCollider"
	rw_body.collision_layer = 1
	rw_body.collision_mask = 0
	rw_body.add_to_group("runway")
	var rw_cs := CollisionShape3D.new()
	var rw_box := BoxShape3D.new()
	rw_box.size = Vector3(54.0, 2.0, 2520.0)
	rw_cs.shape = rw_box
	rw_cs.position = Vector3(0.0, -0.92, 0.0)
	rw_body.add_child(rw_cs)

	var ap_cs := CollisionShape3D.new()
	var ap_box := BoxShape3D.new()
	ap_box.size = Vector3(220.0, 2.0, 2440.0)
	ap_cs.shape = ap_box
	ap_cs.position = Vector3(-115.0, -0.96, 0.0)
	rw_body.add_child(ap_cs)
	add_child(rw_body)

	_find_buildings(node)


func _find_buildings(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var n := mi.name
			if n == "ATCRadar":
				_radar_node = mi
			if n.begins_with("Hangar") or n.begins_with("ATC") or n.begins_with("Fuel") or n.begins_with("BaseRadome"):
				mi.create_trimesh_collision()
				for sc in mi.get_children():
					if sc is StaticBody3D:
						(sc as StaticBody3D).collision_layer = 1
						(sc as StaticBody3D).collision_mask = 0
		_find_buildings(child)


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
