class_name CannonSystem
extends Node3D

var _rounds: Array[Dictionary] = []
var _imm: ImmediateMesh = null
var _mesh_inst: MeshInstance3D = null


func _ready() -> void:
	_imm = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.18)
	mat.emission_energy_multiplier = 3.5

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = _imm
	_mesh_inst.material_override = mat
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_inst.top_level = true
	add_child(_mesh_inst)


func fire_round(muzzle_pos: Vector3, dir: Vector3, jet_vel: Vector3) -> void:
	var spread := Vector3(randf_range(-0.006, 0.006), randf_range(-0.006, 0.006), randf_range(-0.006, 0.006))
	var vel: Vector3 = jet_vel + (dir + spread).normalized() * 960.0
	_rounds.append({
		"pos": muzzle_pos,
		"prev": muzzle_pos,
		"vel": vel,
		"life": 2.4,
	})


func _physics_process(delta: float) -> void:
	if GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return
	var drones: Array[Node3D] = []
	for grp_name: String in ["target_drones", "aggressors"]:
		for n in get_tree().get_nodes_in_group(grp_name):
			if n is Node3D and is_instance_valid(n):
				var dn := n as Node3D
				if not drones.has(dn):
					drones.append(dn)
	var kept: Array[Dictionary] = []
	for r in _rounds:
		var life: float = float(r["life"]) - delta
		if life <= 0.0:
			continue
		var pos: Vector3 = r["pos"]
		var vel: Vector3 = (r["vel"] as Vector3) + Vector3(0.0, -9.81, 0.0) * delta
		var next_pos: Vector3 = pos + vel * delta
		var hit: bool = false

		for d in drones:
			if d is Node3D and is_instance_valid(d):
				if d is TargetDrone and not (d as TargetDrone).alive:
					continue
				var dn := d as Node3D
				var dp: Vector3 = dn.global_position
				var hit_r: float = 15.0 if (d is TargetDrone and (d as TargetDrone).is_aggressor_jet) else 12.0
				var seg: Vector3 = next_pos - pos
				var t: float = clampf((dp - pos).dot(seg) / maxf(0.001, seg.length_squared()), 0.0, 1.0)
				var closest: Vector3 = pos + seg * t
				if closest.distance_to(dp) < hit_r:
					hit = true
					if d.has_method("take_damage"):
						d.take_damage(38.0)
					break
		if hit:
			continue

		if next_pos.y <= 0.0:
			continue
		if GameState.world_ref and GameState.world_ref.terrain:
			if next_pos.y <= GameState.world_ref.terrain.get_height_at(next_pos.x, next_pos.z):
				continue

		r["prev"] = pos
		r["pos"] = next_pos
		r["vel"] = vel
		r["life"] = life
		kept.append(r)
	_rounds = kept
	_rebuild_tracers()


func _rebuild_tracers() -> void:
	_imm.clear_surfaces()
	if _rounds.is_empty():
		return
	_imm.surface_begin(Mesh.PRIMITIVE_LINES)
	for r in _rounds:
		var p: Vector3 = r["pos"]
		var dir: Vector3 = (r["vel"] as Vector3).normalized()
		_imm.surface_add_vertex(p)
		_imm.surface_add_vertex(p - dir * 16.0)
	_imm.surface_end()
