class_name CoastalAirbase
extends Node3D

var _radar_node: Node3D = null
var _windsock_node: Node3D = null
var _windsock_base_rot_y: float = 0.0
var _wind_time: float = 0.0
var _night_lights: Array[OmniLight3D] = []


func _ready() -> void:
	_setup_colliders(self)
	_apply_submesh_lod(self)
	_setup_night_lights()
	_update_lights(GameState.time_of_day_hours)
	GameState.time_of_day_changed.connect(_update_lights)


func _apply_submesh_lod(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				var span: float = mi.mesh.get_aabb().get_longest_axis_size() * maxf(absf(mi.scale.x), maxf(absf(mi.scale.y), absf(mi.scale.z)))
				if span < 4.5:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_end = 2200.0
				elif span < 18.0:
					mi.visibility_range_end = 6500.0
		_apply_submesh_lod(child)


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
		if child is Node3D:
			var n3 := child as Node3D
			var n := n3.name
			if n == "ATCRadar":
				_radar_node = n3
			elif n == "Windsock":
				_windsock_node = n3
				_windsock_base_rot_y = n3.rotation.y
			if child is MeshInstance3D:
				var mi := child as MeshInstance3D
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
	if _radar_node and is_instance_valid(_radar_node):
		_radar_node.rotate_y(delta * 1.4)
	if _windsock_node and is_instance_valid(_windsock_node):
		_wind_time += delta
		_windsock_node.rotation.y = _windsock_base_rot_y + sin(_wind_time * 1.6) * 0.08 + sin(_wind_time * 3.7) * 0.03
		_windsock_node.rotation.z = sin(_wind_time * 4.8) * 0.05


func is_point_on_airfield(world_pos: Vector3) -> bool:
	var lp: Vector3 = to_local(world_pos)
	return absf(lp.x) < 190.0 and absf(lp.z) < 1320.0


func get_ils_deviation(aircraft_pos: Vector3) -> Dictionary:
	var local_p: Vector3 = to_local(aircraft_pos)
	var td_local := Vector3(0.0, 0.08, 980.0)
	var dz_astern: float = local_p.z - td_local.z
	var dx: float = local_p.x - td_local.x
	var dy: float = local_p.y - td_local.y
	var dist_m: float = local_p.distance_to(td_local)
	var active: bool = dz_astern >= -400.0 and dz_astern <= 12000.0 and dist_m <= 12500.0 and absf(dx) <= maxf(800.0, absf(dz_astern) * 0.75)
	var loc_deg: float = rad_to_deg(atan2(dx, maxf(180.0, dz_astern)))
	var gs_deg: float = rad_to_deg(atan2(dy, maxf(180.0, dz_astern))) - 3.0
	return {
		"active": active,
		"loc_err": clampf(loc_deg / 4.0, -1.0, 1.0) if active else 0.0,
		"gs_err": clampf(gs_deg / 1.5, -1.0, 1.0) if active else 0.0,
		"dist_km": dist_m / 1000.0,
		"target_name": "SARIYAR HAVA ÜSSÜ",
	}


func evaluate_runway_landing(world_pos: Vector3, sink_mps: float, rollout_mps: float) -> Dictionary:
	var local_p: Vector3 = to_local(world_pos)
	var centerline_err: float = absf(local_p.x)
	var sink: float = absf(sink_mps)
	var stop_dist_m: float = clampf(1250.0 - local_p.z, 0.0, 2500.0)
	var on_pavement: bool = absf(local_p.x) <= 24.0 and absf(local_p.z) <= 1260.0

	var score: int = 100
	score -= int(clampf(centerline_err * 2.4, 0.0, 35.0))
	score -= int(clampf(maxf(0.0, sink - 2.4) * 10.0, 0.0, 40.0))
	if not on_pavement:
		score -= 30
	score = clampi(score, 10, 100)

	var label: String = "SARIYAR HAVA ÜSSÜ — BAŞARILI PİST İNİŞİ"
	if score >= 88:
		label = "SARIYAR HAVA ÜSSÜ — KUSURSUZ PİST İNİŞİ!"
	elif score < 60:
		label = "SARIYAR HAVA ÜSSÜ — SERT İNİŞ (HASAR RİSKİ)"

	return {
		"site": "SARIYAR HAVA ÜSSÜ",
		"wire_idx": 0,
		"score": score,
		"label": label,
		"sink_mps": sink,
		"centerline_err_m": centerline_err,
		"stop_dist_m": stop_dist_m,
		"rollout_mps": rollout_mps,
	}
