class_name TCGAnadolu
extends Node3D

var _night_lights: Array[OmniLight3D] = []
var _deck_body: StaticBody3D = null
var _wake_mat: ShaderMaterial = null
var _radar_dish_rot: Node3D = null


func _ready() -> void:
	_setup_colliders(self)
	_apply_submesh_lod(self)
	_radar_dish_rot = _find_node_by_name(self, "RadarDish_Rot")
	_setup_night_lights()
	_update_lights(GameState.time_of_day_hours)
	GameState.time_of_day_changed.connect(_update_lights)


func _apply_submesh_lod(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var n := mi.name
			if n != "CarrierWake" and n != "FrigateWake" and mi.mesh != null:
				var span: float = mi.mesh.get_aabb().get_longest_axis_size() * maxf(absf(mi.scale.x), maxf(absf(mi.scale.y), absf(mi.scale.z)))
				if span < 4.5:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_end = 2200.0
				elif span < 18.0:
					mi.visibility_range_end = 6500.0
		_apply_submesh_lod(child)


func _process(delta: float) -> void:
	if _radar_dish_rot and is_instance_valid(_radar_dish_rot):
		_radar_dish_rot.rotation.y += delta * 1.4


func _find_node_by_name(node: Node, target_name: String) -> Node3D:
	if node.name == target_name and node is Node3D:
		return node as Node3D
	for child in node.get_children():
		var found: Node3D = _find_node_by_name(child, target_name)
		if found:
			return found
	return null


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


func get_approach_pose(dist_astern_m: float, glideslope_deg: float = 3.5) -> Dictionary:
	var local_p := Vector3(
		-2.5,
		21.05 + dist_astern_m * tan(deg_to_rad(glideslope_deg)),
		35.0 + dist_astern_m
	)
	var world_p: Vector3 = global_transform * local_p
	var fwd: Vector3 = (-global_transform.basis.z).normalized()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() < 0.0001:
		flat_fwd = Vector3(0.0, 0.0, -1.0)
	else:
		flat_fwd = flat_fwd.normalized()
	var yaw_deg: float = rad_to_deg(atan2(-flat_fwd.x, -flat_fwd.z))
	return {
		"pos": world_p,
		"yaw_deg": yaw_deg,
		"fwd": fwd,
	}


func get_ils_deviation(aircraft_pos: Vector3) -> Dictionary:
	var local_p: Vector3 = to_local(aircraft_pos)
	var td_local := Vector3(-2.5, 21.05, 35.0)
	var dz_astern: float = local_p.z - td_local.z
	var dx: float = local_p.x - td_local.x
	var dy: float = local_p.y - td_local.y
	var dist_m: float = local_p.distance_to(td_local)
	var active: bool = dz_astern >= -45.0 and dz_astern <= 9000.0 and dist_m <= 9200.0 and absf(dx) <= maxf(650.0, dz_astern * 0.75)
	var loc_deg: float = rad_to_deg(atan2(dx, maxf(120.0, dz_astern)))
	var gs_deg: float = rad_to_deg(atan2(dy, maxf(120.0, dz_astern))) - 3.5
	return {
		"active": active,
		"loc_err": clampf(loc_deg / 4.0, -1.0, 1.0) if active else 0.0,
		"gs_err": clampf(gs_deg / 1.5, -1.0, 1.0) if active else 0.0,
		"dist_km": dist_m / 1000.0,
		"target_name": "TCG ANADOLU L-400",
	}


func evaluate_landing(world_pos: Vector3, sink_mps: float, rollout_mps: float) -> Dictionary:
	var local_p: Vector3 = to_local(world_pos)
	# Wires in Blender (-75, -60, -45, -30) map to Godot +Z (+75, +60, +45, +30)
	var wire_z: Array[float] = [75.0, 60.0, 45.0, 30.0]
	var wire_idx: int = 1
	var best_dz: float = INF
	for i in range(wire_z.size()):
		var dz: float = absf(local_p.z - wire_z[i])
		if dz < best_dz:
			best_dz = dz
			wire_idx = i + 1

	# Flight lane center is at x = -2.5m (port side of island)
	var centerline_err: float = absf(local_p.x - (-2.5))
	var sink: float = absf(sink_mps)
	var stop_dist_m: float = clampf(115.0 - local_p.z, 0.0, 229.0)

	var score: int = 100
	score -= int(clampf(centerline_err * 3.5, 0.0, 30.0))
	score -= int(clampf(maxf(0.0, sink - 2.2) * 10.0, 0.0, 40.0))
	if wire_idx == 1:
		score -= 6
	elif wire_idx == 2 or wire_idx == 4:
		score -= 3
	score -= int(clampf(maxf(0.0, best_dz - 10.0) * 0.8, 0.0, 14.0))
	score = clampi(score, 15, 100)

	var label: String = "TCG ANADOLU — BAŞARILI İNİŞ (%d. TEL)" % wire_idx
	if score >= 88:
		label = "TCG ANADOLU — MÜKEMMEL İNİŞ! (%d. TEL)" % wire_idx
	elif score < 55:
		label = "TCG ANADOLU — SERT İNİŞ (%d. TEL)" % wire_idx

	return {
		"site": "TCG ANADOLU L-400",
		"wire_idx": wire_idx,
		"score": score,
		"label": label,
		"sink_mps": sink,
		"centerline_err_m": centerline_err,
		"stop_dist_m": stop_dist_m,
		"rollout_mps": rollout_mps,
	}
