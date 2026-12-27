class_name WorldScenery
extends Node3D

var viaduct_node: Node3D = null
var marina_node: Node3D = null
var summit_node: Node3D = null
var mosque_node: Node3D = null
var frigates: Array[Node3D] = []

var viaduct_pos: Vector3 = Vector3(2937.5, 0.0, 1875.0)
var marina_pos: Vector3 = Vector3(3312.5, 0.0, -2375.0)
var kemer_pos: Vector3 = Vector3(2875.0, 6.79, -2375.0)
var summit_pos: Vector3 = Vector3(-8625.0, 2330.59, 4250.0)

var _terrain_ref: TurkeyTerrain = null
var _d400_pts: PackedVector3Array = PackedVector3Array()
var _d400_cum_lens: PackedFloat32Array = PackedFloat32Array()
var _d400_total_len: float = 0.0

var _cars_mm: MultiMeshInstance3D = null
var _cars_data: Array[Dictionary] = []
var _d400_cars_mm: MultiMeshInstance3D = null
var _d400_cars_data: Array[Dictionary] = []

var _night_lights: Array[OmniLight3D] = []
var _beacon_lights: Array[OmniLight3D] = []
var _frigate_base_pos: Array[Vector3] = []
var _swell_time: float = 0.0
var _hotel_mat: StandardMaterial3D = null
var _wake_mat: ShaderMaterial = null
var _d400_road_mat: ShaderMaterial = null
var _ab_pos_cache: Vector3 = Vector3(-906.25, 14.0, 6750.0)


func setup(terrain: TurkeyTerrain) -> void:
	if terrain == null:
		return
	_terrain_ref = terrain
	var meta: Dictionary = terrain.get_meta_info()

	var vp: Array = meta.get("viaduct_pos", [2937.5, 0.0, 1875.0])
	viaduct_pos = Vector3(float(vp[0]), float(vp[1]), float(vp[2]))
	var mp: Array = meta.get("marina_pos", [3312.5, 0.0, -2375.0])
	marina_pos = Vector3(float(mp[0]), float(mp[1]), float(mp[2]))
	var kp: Array = meta.get("kemer_town_pos", [2875.0, 6.79, -2375.0])
	kemer_pos = Vector3(float(kp[0]), float(kp[1]), float(kp[2]))
	var sp: Array = meta.get("summit_pos", [-8625.0, 2330.59, 4250.0])
	summit_pos = Vector3(float(sp[0]), float(sp[1]), float(sp[2]))

	var ab_arr: Array = meta.get("airbase_pos", [-906.25, 14.0, 6750.0])
	var ab_pos := Vector3(float(ab_arr[0]), float(ab_arr[1]), float(ab_arr[2]))
	_ab_pos_cache = ab_pos
	var cr_arr: Array = meta.get("carrier_pos", [5893.75, 0.0, 5550.0])
	var cr_pos := Vector3(float(cr_arr[0]), float(cr_arr[1]), float(cr_arr[2]))

	_parse_d400_polyline(meta)

	_spawn_viaduct()
	_spawn_marina()
	_spawn_summit_radar()
	_spawn_escort_frigates(cr_pos)
	_build_d400_highway_mesh(terrain, ab_pos)
	_spawn_kemer_town(terrain, ab_pos)
	_spawn_mediterranean_trees(terrain, ab_pos)
	_spawn_d400_traffic(terrain)

	_update_lights(GameState.time_of_day_hours)
	GameState.time_of_day_changed.connect(_update_lights)


func _parse_d400_polyline(meta: Dictionary) -> void:
	_d400_pts.clear()
	_d400_cum_lens.clear()
	_d400_total_len = 0.0
	var raw: Variant = meta.get("d400_road_pts", [])
	if not (raw is Array):
		return
	var arr: Array = raw as Array
	for item in arr:
		if item is Array and (item as Array).size() >= 3:
			var pt_arr: Array = item as Array
			var p := Vector3(float(pt_arr[0]), float(pt_arr[1]), float(pt_arr[2]))
			if _d400_pts.size() > 0:
				var prev: Vector3 = _d400_pts[_d400_pts.size() - 1]
				_d400_total_len += Vector2(p.x - prev.x, p.z - prev.z).length()
			_d400_pts.append(p)
			_d400_cum_lens.append(_d400_total_len)


func _dist_sq_to_d400_xz(wx: float, wz: float) -> float:
	if _d400_pts.size() < 2:
		return 1e12
	var best_sq: float = 1e12
	var p := Vector2(wx, wz)
	for i in range(_d400_pts.size() - 1):
		var a := Vector2(_d400_pts[i].x, _d400_pts[i].z)
		var b := Vector2(_d400_pts[i + 1].x, _d400_pts[i + 1].z)
		var ab := b - a
		var len_sq: float = ab.length_squared()
		var t: float = clampf((p - a).dot(ab) / maxf(len_sq, 0.001), 0.0, 1.0)
		var d_sq: float = p.distance_squared_to(a + ab * t)
		if d_sq < best_sq:
			best_sq = d_sq
	return best_sq


func _sample_d400_pose(dist_along: float) -> Dictionary:
	if _d400_pts.size() < 2 or _d400_total_len <= 1.0:
		return {"pos": Vector3.ZERO, "dir": Vector3(0.0, 0.0, -1.0)}
	var d: float = fposmod(dist_along, _d400_total_len)
	var b_idx: int = _d400_cum_lens.bsearch(d)
	var idx: int = clampi(maxi(0, b_idx - 1), 0, _d400_pts.size() - 2)
	var s0: float = _d400_cum_lens[idx]
	var s1: float = _d400_cum_lens[idx + 1]
	var t: float = clampf((d - s0) / maxf(s1 - s0, 0.001), 0.0, 1.0)
	var p0: Vector3 = _d400_pts[idx]
	var p1: Vector3 = _d400_pts[idx + 1]
	var pos: Vector3 = p0.lerp(p1, t)
	var dir_xz := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
	if dir_xz.length_squared() < 0.01:
		dir_xz = Vector3(0.0, 0.0, -1.0)
	return {"pos": pos, "dir": dir_xz}


func _load_glb_scene(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var packed: PackedScene = ResourceLoader.load(res_path) as PackedScene
		if packed:
			return packed.instantiate() as Node3D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(abs_path, state) == OK:
			var generated: Node = doc.generate_scene(state)
			if generated is Node3D:
				return generated as Node3D
	return null


func _find_node_ci(root: Node, target_name: String) -> Node:
	if root == null:
		return null
	if root.name.to_lower() == target_name.to_lower():
		return root
	for c in root.get_children():
		var found: Node = _find_node_ci(c, target_name)
		if found:
			return found
	return null


func _extract_mesh_from_kit(kit_root: Node3D, node_name: String) -> Mesh:
	if kit_root == null:
		return null
	var n: Node = _find_node_ci(kit_root, node_name)
	if n == null:
		return null
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			return (c as MeshInstance3D).mesh
	return null


func _extract_node_from_kit(kit_root: Node3D, node_name: String) -> Node3D:
	if kit_root == null:
		return null
	var n: Node = _find_node_ci(kit_root, node_name)
	if n is Node3D:
		var dup: Node3D = (n as Node3D).duplicate() as Node3D
		dup.position = Vector3.ZERO
		return dup
	return null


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


func _spawn_glb(res_path: String, node_name: String, pos: Vector3, yaw_deg: float = 0.0) -> Node3D:
	if not ResourceLoader.exists(res_path):
		push_warning("WorldScenery missing GLB: %s" % res_path)
		return null
	var packed: PackedScene = ResourceLoader.load(res_path) as PackedScene
	if packed == null:
		return null
	var inst: Node3D = packed.instantiate() as Node3D
	inst.name = node_name
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	_apply_submesh_lod(inst)
	add_child(inst)
	return inst


func _spawn_viaduct() -> void:
	viaduct_node = _spawn_glb("res://assets/models/viaduct.glb", "ViaductBridge", viaduct_pos)
	if viaduct_node == null:
		return

	# Explicit SAFE colliders: ONLY upper roadway deck & outer pylons/piers -> central 204m x 68m portal 100% OPEN!
	var body := StaticBody3D.new()
	body.name = "ViaductCollider"
	body.collision_layer = 1
	body.collision_mask = 0

	var deck_cs := CollisionShape3D.new()
	var deck_box := BoxShape3D.new()
	deck_box.size = Vector3(580.0, 3.6, 22.0)
	deck_cs.shape = deck_box
	deck_cs.position = Vector3(0.0, 72.2, 0.0)
	body.add_child(deck_cs)

	for px: float in [-275.0, -200.0, -110.0, 110.0, 200.0, 275.0]:
		var pcs := CollisionShape3D.new()
		var pbox := BoxShape3D.new()
		var is_main: bool = absf(px) < 150.0
		pbox.size = Vector3(12.0 if is_main else 6.0, 140.0 if is_main else 92.0, 24.0 if is_main else 16.0)
		pcs.shape = pbox
		pcs.position = Vector3(px, 60.0 if is_main else 24.0, 0.0)
		body.add_child(pcs)
	viaduct_node.add_child(body)

	# Moving Highway Traffic across the Viaduct Deck (14 glowing vehicles, 1 MultiMesh draw call!)
	var car_mesh := BoxMesh.new()
	car_mesh.size = Vector3(4.6, 1.5, 2.1)
	var car_mat := StandardMaterial3D.new()
	car_mat.albedo_color = Color(0.85, 0.88, 0.92)
	car_mat.emission_enabled = true
	car_mat.emission = Color(1.0, 0.86, 0.56)
	car_mat.emission_energy_multiplier = 1.6
	car_mat.vertex_color_use_as_albedo = true

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = car_mesh
	mm.instance_count = 14

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var car_cols: Array[Color] = [
		Color(0.92, 0.92, 0.94), Color(0.75, 0.16, 0.14), Color(0.18, 0.34, 0.62),
		Color(0.22, 0.24, 0.26), Color(0.88, 0.68, 0.18), Color(0.90, 0.92, 0.88),
	]
	_cars_data.clear()
	for i in range(14):
		var lane: float = 1.0 if (i % 2 == 0) else -1.0
		var d: Dictionary = {
			"x": rng.randf_range(-275.0, 275.0),
			"z": lane * rng.randf_range(3.2, 6.2),
			"spd": lane * rng.randf_range(24.0, 34.0),
		}
		_cars_data.append(d)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(float(d["x"]), 74.2, float(d["z"]))))
		mm.set_instance_color(i, car_cols[i % car_cols.size()])

	_cars_mm = MultiMeshInstance3D.new()
	_cars_mm.name = "ViaductTraffic"
	_cars_mm.multimesh = mm
	_cars_mm.material_override = car_mat
	_cars_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viaduct_node.add_child(_cars_mm)

	for lx: float in [-180.0, 0.0, 180.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(lx, 84.0, 0.0)
		l.omni_range = 135.0
		l.light_energy = 14.0
		l.light_color = Color(1.0, 0.78, 0.38)
		l.shadow_enabled = false
		viaduct_node.add_child(l)
		_night_lights.append(l)

	for px: float in [-110.0, 110.0]:
		var b := OmniLight3D.new()
		b.position = Vector3(px, 134.0, 0.0)
		b.omni_range = 95.0
		b.light_energy = 10.0
		b.light_color = Color(1.0, 0.16, 0.12)
		b.shadow_enabled = false
		viaduct_node.add_child(b)
		_beacon_lights.append(b)


func _spawn_d400_traffic(terrain: TurkeyTerrain) -> void:
	if _d400_pts.size() < 2 or _d400_total_len < 200.0:
		return
	var car_count: int = 42
	var car_mesh := BoxMesh.new()
	car_mesh.size = Vector3(2.2, 1.55, 4.8)
	var car_mat := StandardMaterial3D.new()
	car_mat.albedo_color = Color(0.92, 0.92, 0.94)
	car_mat.roughness = 0.45
	car_mat.emission_enabled = true
	car_mat.emission = Color(1.0, 0.85, 0.58)
	car_mat.emission_energy_multiplier = 0.45
	car_mat.vertex_color_use_as_albedo = true

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = car_mesh
	mm.instance_count = car_count

	var rng := RandomNumberGenerator.new()
	rng.seed = 7731
	var cols: Array[Color] = [
		Color(0.94, 0.94, 0.95), Color(0.76, 0.16, 0.14), Color(0.18, 0.34, 0.62),
		Color(0.25, 0.27, 0.30), Color(0.86, 0.68, 0.20), Color(0.72, 0.75, 0.78),
	]
	_d400_cars_data.clear()
	for i in range(car_count):
		var dir_sign: float = 1.0 if (i % 2 == 0) else -1.0
		var dist_s: float = (float(i) / float(car_count)) * _d400_total_len + rng.randf_range(-40.0, 40.0)
		var spd: float = dir_sign * rng.randf_range(22.0, 32.0)
		var d: Dictionary = {
			"s": dist_s,
			"spd": spd,
			"lane": dir_sign * 4.4,
		}
		_d400_cars_data.append(d)
		var xf := _compute_d400_car_xform(terrain, dist_s, float(d["lane"]), dir_sign)
		mm.set_instance_transform(i, xf)
		mm.set_instance_color(i, cols[i % cols.size()])

	_d400_cars_mm = MultiMeshInstance3D.new()
	_d400_cars_mm.name = "D400HighwayTraffic"
	_d400_cars_mm.multimesh = mm
	_d400_cars_mm.material_override = car_mat
	_d400_cars_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_d400_cars_mm.custom_aabb = AABB(Vector3(-16000.0, -50.0, -16000.0), Vector3(32000.0, 600.0, 32000.0))
	add_child(_d400_cars_mm)


func _compute_d400_car_xform(terrain: TurkeyTerrain, dist_s: float, lane_off: float, dir_sign: float) -> Transform3D:
	var pose: Dictionary = _sample_d400_pose(dist_s)
	var base_p: Vector3 = pose["pos"] as Vector3
	var fwd_dir: Vector3 = (pose["dir"] as Vector3) * dir_sign
	var right_dir: Vector3 = fwd_dir.cross(Vector3.UP).normalized()
	var wx: float = base_p.x + right_dir.x * lane_off
	var wz: float = base_p.z + right_dir.z * lane_off
	var deck_y: float = _d400_deck_height(terrain, base_p.x, base_p.z, right_dir)
	var pose_a: Dictionary = _sample_d400_pose(dist_s + dir_sign * 4.5)
	var bp_a: Vector3 = pose_a["pos"] as Vector3
	var deck_y_ahead: float = _d400_deck_height(terrain, bp_a.x, bp_a.z, right_dir)
	var tangent_3d := Vector3(fwd_dir.x * 4.5, deck_y_ahead - deck_y, fwd_dir.z * 4.5).normalized()
	var x_axis := tangent_3d.cross(Vector3.UP).normalized()
	var y_axis := x_axis.cross(tangent_3d).normalized()
	var basis := Basis(x_axis, y_axis, -tangent_3d)
	return Transform3D(basis, Vector3(wx, deck_y + 0.78, wz))


func _d400_deck_height(terrain: TurkeyTerrain, cx: float, cz: float, right_dir: Vector3) -> float:
	var hc: float = terrain.get_height_at(cx, cz)
	var hl: float = terrain.get_height_at(cx - right_dir.x * 8.5, cz - right_dir.z * 8.5)
	var hr: float = terrain.get_height_at(cx + right_dir.x * 8.5, cz + right_dir.z * 8.5)
	return maxf(hc, maxf(hl, hr)) + 0.38


func _build_d400_highway_mesh(terrain: TurkeyTerrain, ab_pos: Vector3) -> void:
	if _d400_pts.size() < 3:
		return
	# Subdivide spline cleanly (~30m segments) for smooth continuous 3D D400 highway ribbon
	var sub_pts: Array[Vector3] = []
	for i in range(_d400_pts.size() - 1):
		var a: Vector3 = _d400_pts[i]
		var b: Vector3 = _d400_pts[i + 1]
		var dist_ab: float = Vector2(b.x - a.x, b.z - a.z).length()
		var steps: int = maxi(1, int(ceil(dist_ab / 30.0)))
		for s in range(steps):
			var t: float = float(s) / float(steps)
			sub_pts.append(a.lerp(b, t))
	sub_pts.append(_d400_pts[_d400_pts.size() - 1])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_road: float = 9.0
	var half_curb: float = 11.2
	var skirt_drop: float = -2.6

	var prev_ring: Array[Vector3] = []
	var prev_arc: float = 0.0
	var arc: float = 0.0

	for i in range(sub_pts.size()):
		var p: Vector3 = sub_pts[i]
		var p_prev: Vector3 = sub_pts[maxi(0, i - 1)]
		var p_next: Vector3 = sub_pts[mini(sub_pts.size() - 1, i + 1)]
		if i > 0:
			arc += Vector2(p.x - p_prev.x, p.z - p_prev.z).length()

		var valid: bool = terrain.get_height_at(p.x, p.z) > 0.75
		if absf(p.x - ab_pos.x) < 245.0 and absf(p.z - ab_pos.z) < 1410.0:
			valid = false

		if not valid:
			prev_ring.clear()
			continue

		var fwd := Vector3(p_next.x - p_prev.x, 0.0, p_next.z - p_prev.z).normalized()
		if fwd.length_squared() < 0.01:
			fwd = Vector3(0.0, 0.0, -1.0)
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()
		var deck_y: float = _d400_deck_height(terrain, p.x, p.z, right)

		var p_sl := Vector3(p.x - right.x * half_curb, deck_y + skirt_drop, p.z - right.z * half_curb)
		var p_cl := Vector3(p.x - right.x * half_road, deck_y, p.z - right.z * half_road)
		var p_cr := Vector3(p.x + right.x * half_road, deck_y, p.z + right.z * half_road)
		var p_sr := Vector3(p.x + right.x * half_curb, deck_y + skirt_drop, p.z + right.z * half_curb)
		var ring: Array[Vector3] = [p_sl, p_cl, p_cr, p_sr]

		if prev_ring.size() == 4:
			var u_coords: Array[float] = [0.0, 0.11, 0.89, 1.0]
			for s_idx in range(3):
				var a0: Vector3 = prev_ring[s_idx]
				var a1: Vector3 = prev_ring[s_idx + 1]
				var b0: Vector3 = ring[s_idx]
				var b1: Vector3 = ring[s_idx + 1]
				var u0: float = u_coords[s_idx]
				var u1: float = u_coords[s_idx + 1]
				var n: Vector3 = (a1 - a0).cross(b0 - a0).normalized()
				if n.y < 0.0:
					n = -n
				st.set_normal(n); st.set_uv(Vector2(u0, prev_arc)); st.add_vertex(a0)
				st.set_normal(n); st.set_uv(Vector2(u1, prev_arc)); st.add_vertex(a1)
				st.set_normal(n); st.set_uv(Vector2(u0, arc));      st.add_vertex(b0)

				st.set_normal(n); st.set_uv(Vector2(u1, prev_arc)); st.add_vertex(a1)
				st.set_normal(n); st.set_uv(Vector2(u1, arc));      st.add_vertex(b1)
				st.set_normal(n); st.set_uv(Vector2(u0, arc));      st.add_vertex(b0)

		prev_ring = ring
		prev_arc = arc

	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count() == 0:
		return
	var rsh := load("res://shaders/d400_highway.gdshader") as Shader
	_d400_road_mat = ShaderMaterial.new()
	_d400_road_mat.shader = rsh
	_d400_road_mat.set_shader_parameter("horizon_color", Vector3(0.48, 0.66, 0.84))

	var mi := MeshInstance3D.new()
	mi.name = "D400HighwayMesh"
	mi.mesh = mesh
	mi.material_override = _d400_road_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _spawn_marina() -> void:
	marina_node = _spawn_glb("res://assets/models/marina.glb", "KemerMarina", marina_pos)
	if marina_node == null:
		return
	var l := OmniLight3D.new()
	l.position = Vector3(185.0, 21.0, -92.0)
	l.omni_range = 160.0
	l.light_energy = 18.0
	l.light_color = Color(1.0, 0.88, 0.48)
	l.shadow_enabled = false
	marina_node.add_child(l)
	_night_lights.append(l)


func _spawn_summit_radar() -> void:
	summit_node = _spawn_glb("res://assets/models/summit_radar.glb", "TahtaliRadar", summit_pos)
	if summit_node == null:
		return
	var b := OmniLight3D.new()
	b.position = Vector3(22.0, 41.0, 14.0)
	b.omni_range = 140.0
	b.light_energy = 14.0
	b.light_color = Color(1.0, 0.16, 0.12)
	b.shadow_enabled = false
	summit_node.add_child(b)
	_beacon_lights.append(b)


func _get_wake_material() -> ShaderMaterial:
	if _wake_mat == null:
		_wake_mat = ShaderMaterial.new()
		_wake_mat.shader = load("res://shaders/ship_wake.gdshader") as Shader
		_wake_mat.set_shader_parameter("speed_uv", 0.22)
	return _wake_mat


func _apply_wake_shader(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child as MeshInstance3D
			if mi.name == "FrigateWake" or mi.name == "CarrierWake":
				mi.material_override = _get_wake_material()
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_wake_shader(child)


func _spawn_escort_frigates(cr_pos: Vector3) -> void:
	var offsets: Array[Array] = [
		["Frigate_Burgazada", Vector3(-920.0, 0.0, -680.0)],
		["Frigate_Istanbul",  Vector3(980.0, 0.0, 620.0)],
	]
	for item: Array in offsets:
		var fname: String = str(item[0])
		var fpos: Vector3 = cr_pos + (item[1] as Vector3)
		var fr: Node3D = _spawn_glb("res://assets/models/escort_frigate.glb", fname, fpos, 0.0)
		if fr:
			_apply_wake_shader(fr)
			frigates.append(fr)
			_frigate_base_pos.append(fpos)
			var hull_sb := StaticBody3D.new()
			hull_sb.collision_layer = 1
			hull_sb.collision_mask = 0
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(15.0, 18.0, 114.0)
			cs.shape = bx
			cs.position = Vector3(0.0, 8.0, 0.0)
			hull_sb.add_child(cs)
			fr.add_child(hull_sb)


func _build_house_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var walls_col := Color(0.92, 0.90, 0.85)
	var roof_col := Color(0.74, 0.31, 0.18)
	var plinth_col := Color(0.68, 0.65, 0.60)
	var hw: float = 6.0
	var hd: float = 4.8
	var h: float = 7.2
	var ridge: float = 10.2

	var add_tri := func(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (b - a).cross(c - a).normalized()
		st.set_normal(n); st.set_color(col); st.add_vertex(a)
		st.set_normal(n); st.set_color(col); st.add_vertex(c)
		st.set_normal(n); st.set_color(col); st.add_vertex(b)

	var add_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
		add_tri.call(a, b, c, col)
		add_tri.call(a, c, d, col)

	var b00 := Vector3(-hw, -1.5, -hd); var b10 := Vector3(hw, -1.5, -hd)
	var b11 := Vector3(hw, -1.5, hd);   var b01 := Vector3(-hw, -1.5, hd)
	var p00 := Vector3(-hw, 0.0, -hd);  var p10 := Vector3(hw, 0.0, -hd)
	var p11 := Vector3(hw, 0.0, hd);    var p01 := Vector3(-hw, 0.0, hd)
	var t00 := Vector3(-hw, h, -hd);    var t10 := Vector3(hw, h, -hd)
	var t11 := Vector3(hw, h, hd);      var t01 := Vector3(-hw, h, hd)
	var r0 := Vector3(-hw, ridge, 0.0); var r1 := Vector3(hw, ridge, 0.0)

	add_quad.call(b01, b11, p11, p01, plinth_col)
	add_quad.call(b10, b00, p00, p10, plinth_col)
	add_quad.call(b00, b01, p01, p00, plinth_col)
	add_quad.call(b11, b10, p10, p11, plinth_col)

	add_quad.call(p01, p11, t11, t01, walls_col)
	add_quad.call(p10, p00, t00, t10, walls_col)
	add_quad.call(p00, p01, t01, t00, walls_col)
	add_quad.call(p11, p10, t10, t11, walls_col)
	add_tri.call(t00, t01, r0, walls_col)
	add_tri.call(t11, t10, r1, walls_col)
	add_quad.call(t01, t11, r1, r0, roof_col)
	add_quad.call(t10, t00, r0, r1, roof_col)
	return st.commit()


func _build_apartment_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var walls_col := Color(0.90, 0.87, 0.80)
	var trim_col := Color(0.79, 0.75, 0.68)
	var roof_col := Color(0.72, 0.34, 0.21)
	var add_tri := func(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (b - a).cross(c - a).normalized()
		st.set_normal(n); st.set_color(col); st.add_vertex(a)
		st.set_normal(n); st.set_color(col); st.add_vertex(c)
		st.set_normal(n); st.set_color(col); st.add_vertex(b)

	var add_box := func(cx: float, y0: float, cz: float, sx: float, sy: float, sz: float, col: Color) -> void:
		var hx: float = sx * 0.5
		var hz: float = sz * 0.5
		var x0: float = cx - hx; var x1: float = cx + hx
		var y1: float = y0 + sy
		var z0: float = cz - hz; var z1: float = cz + hz
		var add_q := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
			add_tri.call(a, b, c, col)
			add_tri.call(a, c, d, col)
		add_q.call(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1))
		add_q.call(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0))
		add_q.call(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0))
		add_q.call(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1))
		add_q.call(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0))

	add_box.call(0.0, -1.5, 0.0, 14.5, 14.5, 11.2, walls_col)
	for by: float in [3.2, 6.4, 9.6]:
		add_box.call(0.0, by, 0.0, 15.1, 0.45, 11.8, trim_col)
	add_box.call(0.0, 13.0, 0.0, 15.4, 0.9, 12.1, roof_col)
	return st.commit()


func _build_hotel_mesh(facade_mat: StandardMaterial3D, glass_mat: StandardMaterial3D) -> ArrayMesh:
	var st_walls := SurfaceTool.new()
	st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_tri := func(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (b - a).cross(c - a).normalized()
		st.set_normal(n); st.set_color(col); st.add_vertex(a)
		st.set_normal(n); st.set_color(col); st.add_vertex(c)
		st.set_normal(n); st.set_color(col); st.add_vertex(b)

	var add_box := func(st: SurfaceTool, cx: float, y0: float, cz: float, sx: float, sy: float, sz: float, col: Color) -> void:
		var hx: float = sx * 0.5
		var hz: float = sz * 0.5
		var x0: float = cx - hx; var x1: float = cx + hx
		var y1: float = y0 + sy
		var z0: float = cz - hz; var z1: float = cz + hz
		var add_q := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
			add_tri.call(st, a, b, c, col)
			add_tri.call(st, a, c, d, col)
		add_q.call(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1))
		add_q.call(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0))
		add_q.call(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0))
		add_q.call(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1))
		add_q.call(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0))

	var travertine := Color(0.86, 0.81, 0.73)
	var cream := Color(0.93, 0.91, 0.87)
	var limestone := Color(0.89, 0.86, 0.80)
	var terracotta_rim := Color(0.70, 0.34, 0.21)
	var roof_deck := Color(0.79, 0.76, 0.70)
	var glass_tint := Color(1.0, 1.0, 1.0)

	add_box.call(st_walls, 0.0, -1.6, 0.0, 24.4, 4.8, 16.4, travertine)
	for band_y: float in [4.7, 8.3, 11.9, 15.5]:
		add_box.call(st_walls, 0.0, band_y, 0.0, 24.4, 2.0, 16.4, cream)
	for px: float in [-10.8, 0.0, 10.8]:
		for pz: float in [-6.8, 6.8]:
			add_box.call(st_walls, px, 0.0, pz, 2.4, 17.5, 2.8, limestone)
	add_box.call(st_walls, 0.0, 17.5, 0.0, 24.8, 0.85, 16.8, terracotta_rim)
	add_box.call(st_walls, 0.0, 18.35, 0.0, 22.8, 0.25, 14.8, roof_deck)
	add_box.call(st_walls, 0.0, 18.6, 0.0, 10.0, 2.0, 7.2, cream)
	add_box.call(st_walls, 0.0, 20.6, 0.0, 10.6, 0.55, 7.8, terracotta_rim)

	add_box.call(st_glass, 0.0, 3.2, 0.0, 23.4, 14.3, 15.4, glass_tint)

	var mesh := st_walls.commit()
	st_glass.commit(mesh)
	mesh.surface_set_material(0, facade_mat)
	mesh.surface_set_material(1, glass_mat)
	return mesh


func _build_mosque_landmark() -> Node3D:
	var root := Node3D.new()
	root.name = "Mosque_Landmark"

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.92, 0.89, 0.83)
	stone_mat.roughness = 0.78
	var dome_mat := StandardMaterial3D.new()
	dome_mat.albedo_color = Color(0.32, 0.44, 0.54)
	dome_mat.roughness = 0.38
	dome_mat.metallic = 0.25

	var base := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(26.0, 13.0, 26.0)
	base.mesh = b_box
	base.material_override = stone_mat
	base.position = Vector3(0.0, 5.5, 0.0)
	root.add_child(base)

	var dome := MeshInstance3D.new()
	var d_sph := SphereMesh.new()
	d_sph.radius = 10.5
	d_sph.height = 14.0
	dome.mesh = d_sph
	dome.material_override = dome_mat
	dome.position = Vector3(0.0, 13.0, 0.0)
	root.add_child(dome)

	for sx: float in [-13.5, 13.5]:
		var shaft := MeshInstance3D.new()
		var s_cyl := CylinderMesh.new()
		s_cyl.top_radius = 1.15
		s_cyl.bottom_radius = 1.55
		s_cyl.height = 36.0
		shaft.mesh = s_cyl
		shaft.material_override = stone_mat
		shaft.position = Vector3(sx, 17.5, -11.5)
		root.add_child(shaft)

		var spire := MeshInstance3D.new()
		var sp_cyl := CylinderMesh.new()
		sp_cyl.top_radius = 0.05
		sp_cyl.bottom_radius = 1.25
		sp_cyl.height = 7.5
		spire.mesh = sp_cyl
		spire.material_override = dome_mat
		spire.position = Vector3(sx, 39.0, -11.5)
		root.add_child(spire)

	return root


func _ground_y_min(terrain: TurkeyTerrain, wx: float, wz: float, half_span: float) -> float:
	var h0: float = terrain.get_height_at(wx, wz)
	var h1: float = terrain.get_height_at(wx - half_span, wz - half_span)
	var h2: float = terrain.get_height_at(wx + half_span, wz - half_span)
	var h3: float = terrain.get_height_at(wx - half_span, wz + half_span)
	var h4: float = terrain.get_height_at(wx + half_span, wz + half_span)
	return minf(h0, minf(minf(h1, h2), minf(h3, h4)))


func _mesh_ground_offset(m: Mesh) -> float:
	if m == null:
		return 0.0
	var aabb: AABB = m.get_aabb()
	return -aabb.position.y


func _enable_vertex_color_tint(m: Mesh) -> Mesh:
	if m == null:
		return null
	var dup: Mesh = m.duplicate() as Mesh
	for s_i in range(dup.get_surface_count()):
		var smat: Material = dup.surface_get_material(s_i)
		if smat is StandardMaterial3D:
			var std: StandardMaterial3D = (smat as StandardMaterial3D).duplicate() as StandardMaterial3D
			if std.roughness > 0.45:
				std.vertex_color_use_as_albedo = true
			dup.surface_set_material(s_i, std)
	return dup


func _spawn_kemer_town(terrain: TurkeyTerrain, ab_pos: Vector3) -> void:
	var kit_root: Node3D = _load_glb_scene("res://assets/models/kemer_buildings_kit.glb")

	var villa_mesh: Mesh = _extract_mesh_from_kit(kit_root, "Villa_Mesh")
	var villa_from_glb: bool = villa_mesh != null
	if villa_from_glb:
		villa_mesh = _enable_vertex_color_tint(villa_mesh)
	else:
		villa_mesh = _build_house_mesh()

	var apt_mesh: Mesh = _extract_mesh_from_kit(kit_root, "Apartment_Mesh")
	var apt_from_glb: bool = apt_mesh != null
	if apt_from_glb:
		apt_mesh = _enable_vertex_color_tint(apt_mesh)
	else:
		apt_mesh = _build_apartment_mesh()

	var hotel_mesh: Mesh = _extract_mesh_from_kit(kit_root, "Hotel_Mesh")
	var hotel_from_glb: bool = hotel_mesh != null
	if not hotel_from_glb:
		var hotel_facade_mat := StandardMaterial3D.new()
		hotel_facade_mat.vertex_color_use_as_albedo = true
		hotel_facade_mat.roughness = 0.82
		_hotel_mat = StandardMaterial3D.new()
		_hotel_mat.albedo_color = Color(0.24, 0.38, 0.49)
		_hotel_mat.roughness = 0.25
		_hotel_mat.metallic = 0.32
		_hotel_mat.emission_enabled = true
		_hotel_mat.emission = Color(1.0, 0.76, 0.35)
		_hotel_mat.emission_energy_multiplier = 0.0
		hotel_mesh = _build_hotel_mesh(hotel_facade_mat, _hotel_mat)

	var mosque_inst: Node3D = _extract_node_from_kit(kit_root, "Mosque_Landmark")
	if mosque_inst == null:
		mosque_inst = _build_mosque_landmark()

	if kit_root:
		kit_root.queue_free()

	# Place Kemer Town Mosque landmark cleanly on prominent coastal promenade near kemer_pos & Marina
	var mosque_pos := Vector3(kemer_pos.x + 115.0, 0.0, kemer_pos.z - 85.0)
	var m_h_min: float = _ground_y_min(terrain, mosque_pos.x, mosque_pos.z, 14.0)
	mosque_pos.y = maxf(2.4, m_h_min) - 0.65
	mosque_inst.position = mosque_pos
	add_child(mosque_inst)
	mosque_node = mosque_inst

	var villa_base_y: float = _mesh_ground_offset(villa_mesh)
	var apt_base_y: float = _mesh_ground_offset(apt_mesh)
	var hotel_base_y: float = _mesh_ground_offset(hotel_mesh)

	var rng := RandomNumberGenerator.new()
	rng.seed = 9071

	var villa_xforms: Array[Transform3D] = []
	var apt_xforms: Array[Transform3D] = []
	var hotel_xforms: Array[Transform3D] = []

	# Structured 18-deg aligned coastal avenue blocks (46m x 38m cells, 14m avenues every 3 blocks)
	var grid_ang: float = deg_to_rad(18.0)
	var ca: float = cos(grid_ang)
	var sa: float = sin(grid_ang)
	var cell_x: float = 46.0
	var cell_z: float = 38.0
	var ave_gap: float = 14.0

	var candidate_lots: Array[Vector2] = []
	for ix in range(-28, 29):
		for iz in range(-32, 33):
			var lx: float = float(ix) * cell_x + floor(float(ix) / 3.0) * ave_gap
			var lz: float = float(iz) * cell_z + floor(float(iz) / 3.0) * ave_gap
			var cx: float = kemer_pos.x + lx * ca - lz * sa
			var cz: float = kemer_pos.z + lx * sa + lz * ca
			if Vector2(cx - kemer_pos.x, cz - kemer_pos.z).length() <= 2050.0:
				candidate_lots.append(Vector2(cx, cz))

	# Deterministic Fisher-Yates shuffle so districts fill evenly across Kemer avenues
	for i in range(candidate_lots.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2 = candidate_lots[i]
		candidate_lots[i] = candidate_lots[j]
		candidate_lots[j] = tmp

	for lot: Vector2 in candidate_lots:
		if villa_xforms.size() >= 550 and apt_xforms.size() >= 180 and hotel_xforms.size() >= 75:
			break
		var jx: float = rng.randf_range(-4.0, 4.0)
		var jz: float = rng.randf_range(-3.2, 3.2)
		var wx: float = lot.x + jx * ca - jz * sa
		var wz: float = lot.y + jx * sa + jz * ca

		if absf(wx - ab_pos.x) < 400.0 and absf(wz - ab_pos.z) < 1620.0:
			continue
		if absf(wx - viaduct_pos.x) < 360.0 and absf(wz - viaduct_pos.z) < 110.0:
			continue
		if Vector2(wx - marina_pos.x, wz - marina_pos.z).length() < 260.0:
			continue
		if Vector2(wx - mosque_pos.x, wz - mosque_pos.z).length() < 65.0:
			continue
		if _dist_sq_to_d400_xz(wx, wz) < 784.0:  # 28m clearance from D400 highway centerline
			continue

		var h: float = terrain.get_height_at(wx, wz)
		if h < 2.6 or h > 54.0:
			continue
		var hx: float = terrain.get_height_at(wx + 20.0, wz)
		var hz: float = terrain.get_height_at(wx, wz + 20.0)
		if maxf(absf(hx - h), absf(hz - h)) > 5.8:
			continue

		var dist_k: float = Vector2(wx - kemer_pos.x, wz - kemer_pos.z).length()
		var yaw: float = -grid_ang + float(rng.randi_range(0, 3)) * (PI * 0.5) + rng.randf_range(-0.05, 0.05)
		var roll_pick: float = rng.randf()
		var hotel_prob: float = 0.22 if (h < 18.0 and dist_k < 1350.0) else 0.06
		var apt_prob: float = 0.48 if dist_k < 1250.0 else 0.22

		if hotel_xforms.size() < 75 and roll_pick < hotel_prob:
			var h_sc := Vector3(rng.randf_range(0.84, 1.24), rng.randf_range(0.88, 1.38), rng.randf_range(0.84, 1.24))
			var h_min: float = _ground_y_min(terrain, wx, wz, 13.0)
			if h_min < 2.0 or (h - h_min) > 5.2:
				continue
			hotel_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(h_sc), Vector3(wx, h_min - 1.1 + hotel_base_y * h_sc.y, wz) - kemer_pos))
		elif apt_xforms.size() < 180 and roll_pick < (hotel_prob + apt_prob):
			var a_sc := Vector3(rng.randf_range(0.85, 1.20), rng.randf_range(0.86, 1.32), rng.randf_range(0.85, 1.20))
			var a_min: float = _ground_y_min(terrain, wx, wz, 8.5)
			if a_min < 2.0 or (h - a_min) > 4.6:
				continue
			apt_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(a_sc), Vector3(wx, a_min - 1.1 + apt_base_y * a_sc.y, wz) - kemer_pos))
		elif villa_xforms.size() < 550:
			var v_sc: float = rng.randf_range(0.86, 1.26)
			var v_min: float = _ground_y_min(terrain, wx, wz, 6.5)
			if v_min < 2.0 or (h - v_min) > 4.2:
				continue
			villa_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * v_sc), Vector3(wx, v_min - 1.1 + villa_base_y * v_sc, wz) - kemer_pos))

	var fallback_mat := StandardMaterial3D.new()
	fallback_mat.vertex_color_use_as_albedo = true
	fallback_mat.roughness = 0.85

	var stucco_tints: Array[Color] = [
		Color(1.00, 0.99, 0.96),
		Color(0.95, 0.91, 0.84),
		Color(0.98, 0.93, 0.87),
		Color(0.91, 0.88, 0.82),
		Color(0.99, 0.95, 0.89),
	]

	if not villa_xforms.is_empty():
		var mm_v := MultiMesh.new()
		mm_v.transform_format = MultiMesh.TRANSFORM_3D
		mm_v.use_colors = true
		mm_v.mesh = villa_mesh
		mm_v.instance_count = villa_xforms.size()
		for i in range(villa_xforms.size()):
			mm_v.set_instance_transform(i, villa_xforms[i])
			mm_v.set_instance_color(i, stucco_tints[i % stucco_tints.size()])
		var mmi_v := MultiMeshInstance3D.new()
		mmi_v.name = "KemerVillas"
		mmi_v.position = kemer_pos
		mmi_v.multimesh = mm_v
		if not villa_from_glb:
			mmi_v.material_override = fallback_mat
		mmi_v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi_v.visibility_range_end = 9500.0
		mmi_v.visibility_range_end_margin = 900.0
		mmi_v.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi_v)

	if not apt_xforms.is_empty():
		var mm_a := MultiMesh.new()
		mm_a.transform_format = MultiMesh.TRANSFORM_3D
		mm_a.use_colors = true
		mm_a.mesh = apt_mesh
		mm_a.instance_count = apt_xforms.size()
		for i in range(apt_xforms.size()):
			mm_a.set_instance_transform(i, apt_xforms[i])
			mm_a.set_instance_color(i, stucco_tints[(i + 2) % stucco_tints.size()])
		var mmi_a := MultiMeshInstance3D.new()
		mmi_a.name = "KemerApartments"
		mmi_a.position = kemer_pos
		mmi_a.multimesh = mm_a
		if not apt_from_glb:
			mmi_a.material_override = fallback_mat
		mmi_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi_a.visibility_range_end = 10500.0
		mmi_a.visibility_range_end_margin = 900.0
		mmi_a.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi_a)

	if not hotel_xforms.is_empty():
		var mm_h := MultiMesh.new()
		mm_h.transform_format = MultiMesh.TRANSFORM_3D
		mm_h.mesh = hotel_mesh
		mm_h.instance_count = hotel_xforms.size()
		for i in range(hotel_xforms.size()):
			mm_h.set_instance_transform(i, hotel_xforms[i])
		var mmi_h := MultiMeshInstance3D.new()
		mmi_h.name = "KemerHotels"
		mmi_h.position = kemer_pos
		mmi_h.multimesh = mm_h
		mmi_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi_h.visibility_range_end = 13000.0
		mmi_h.visibility_range_end_margin = 900.0
		mmi_h.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi_h)


func _build_pine_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_c := Color(0.28, 0.18, 0.11)
	var low_c := Color(0.08, 0.21, 0.08)
	var top_c := Color(0.12, 0.28, 0.10)

	var add_cone := func(y0: float, y1: float, r0: float, r1: float, segs: int, col: Color) -> void:
		for i in range(segs):
			var a0: float = (float(i) / float(segs)) * TAU
			var a1: float = (float(i + 1) / float(segs)) * TAU
			var b0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var b1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var t0 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var t1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var n := (b1 - b0).cross(t0 - b0).normalized()
			st.set_normal(n); st.set_color(col); st.add_vertex(b0)
			st.set_normal(n); st.set_color(col); st.add_vertex(t0)
			st.set_normal(n); st.set_color(col); st.add_vertex(b1)
			if r1 > 0.01:
				st.set_normal(n); st.set_color(col); st.add_vertex(b1)
				st.set_normal(n); st.set_color(col); st.add_vertex(t0)
				st.set_normal(n); st.set_color(col); st.add_vertex(t1)

	add_cone.call(-1.0, 5.0, 0.80, 0.45, 5, trunk_c)
	add_cone.call(4.2, 12.2, 4.8, 0.3, 6, low_c)
	add_cone.call(9.5, 17.5, 3.2, 0.0, 6, top_c)
	return st.commit()


func _build_cypress_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_c := Color(0.26, 0.17, 0.10)
	var body_c := Color(0.07, 0.18, 0.07)
	var tip_c := Color(0.10, 0.24, 0.09)

	var add_cone := func(y0: float, y1: float, r0: float, r1: float, segs: int, col: Color) -> void:
		for i in range(segs):
			var a0: float = (float(i) / float(segs)) * TAU
			var a1: float = (float(i + 1) / float(segs)) * TAU
			var b0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var b1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var t0 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var t1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var n := (b1 - b0).cross(t0 - b0).normalized()
			st.set_normal(n); st.set_color(col); st.add_vertex(b0)
			st.set_normal(n); st.set_color(col); st.add_vertex(t0)
			st.set_normal(n); st.set_color(col); st.add_vertex(b1)
			if r1 > 0.01:
				st.set_normal(n); st.set_color(col); st.add_vertex(b1)
				st.set_normal(n); st.set_color(col); st.add_vertex(t0)
				st.set_normal(n); st.set_color(col); st.add_vertex(t1)

	add_cone.call(-1.0, 2.4, 0.55, 0.35, 5, trunk_c)
	add_cone.call(2.0, 12.5, 2.0, 1.45, 6, body_c)
	add_cone.call(12.2, 20.5, 1.45, 0.0, 6, tip_c)
	return st.commit()


func _spawn_mediterranean_trees(terrain: TurkeyTerrain, ab_pos: Vector3) -> void:
	var trees_kit: Node3D = _load_glb_scene("res://assets/models/mediterranean_trees_kit.glb")

	var pine_mesh: Mesh = _extract_mesh_from_kit(trees_kit, "Pine_Tree_Mesh")
	var pine_from_glb: bool = pine_mesh != null
	if not pine_from_glb:
		pine_mesh = _build_pine_tree_mesh()

	var cypress_mesh: Mesh = _extract_mesh_from_kit(trees_kit, "Cypress_Tree_Mesh")
	var cypress_from_glb: bool = cypress_mesh != null
	if not cypress_from_glb:
		cypress_mesh = _build_cypress_tree_mesh()

	if trees_kit:
		trees_kit.queue_free()

	var pine_base_y: float = _mesh_ground_offset(pine_mesh)
	var cypress_base_y: float = _mesh_ground_offset(cypress_mesh)

	var fallback_mat := StandardMaterial3D.new()
	fallback_mat.vertex_color_use_as_albedo = true
	fallback_mat.roughness = 0.88

	var rng := RandomNumberGenerator.new()
	rng.seed = 4421

	# 2,400 total trees clustered heavily around Kemer coastal parks/hills + Viaduct + Sariyar approach
	var tree_zones: Array[Dictionary] = [
		{"suffix": "",         "center": Vector2(kemer_pos.x - 180.0, kemer_pos.z), "rad_min": 90.0, "rad_max": 2400.0, "pines_max": 760, "cypress_max": 360},
		{"suffix": "_Viaduct", "center": Vector2(viaduct_pos.x - 500.0, viaduct_pos.z), "rad_min": 180.0, "rad_max": 3200.0, "pines_max": 520, "cypress_max": 180},
		{"suffix": "_Sariyar", "center": Vector2(ab_pos.x - 450.0, ab_pos.z - 600.0), "rad_min": 380.0, "rad_max": 3600.0, "pines_max": 440, "cypress_max": 140},
	]

	var add_tree_mmi := func(node_name: String, tree_mesh: Mesh, from_glb: bool, xforms: Array[Transform3D]) -> void:
		if xforms.is_empty():
			return
		var centroid := Vector3.ZERO
		for xf: Transform3D in xforms:
			centroid += xf.origin
		centroid /= float(xforms.size())

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tree_mesh
		mm.instance_count = xforms.size()
		for i in range(xforms.size()):
			var rel_xf: Transform3D = xforms[i]
			rel_xf.origin -= centroid
			mm.set_instance_transform(i, rel_xf)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = node_name
		mmi.position = centroid
		mmi.multimesh = mm
		if not from_glb:
			mmi.material_override = fallback_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 4200.0
		mmi.visibility_range_end_margin = 550.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi)

	for zone: Dictionary in tree_zones:
		var z_center: Vector2 = zone["center"] as Vector2
		var r_min: float = float(zone["rad_min"])
		var r_max: float = float(zone["rad_max"])
		var p_cap: int = int(zone["pines_max"])
		var c_cap: int = int(zone["cypress_max"])
		var suffix: String = str(zone["suffix"])

		var pine_xforms: Array[Transform3D] = []
		var cypress_xforms: Array[Transform3D] = []

		for _attempt in range(7500):
			if pine_xforms.size() >= p_cap and cypress_xforms.size() >= c_cap:
				break
			var kang: float = rng.randf() * TAU
			var krad: float = lerpf(r_min, r_max, sqrt(rng.randf()))
			var wx: float = z_center.x + cos(kang) * krad
			var wz: float = z_center.y + sin(kang) * krad

			if absf(wx - ab_pos.x) < 360.0 and absf(wz - ab_pos.z) < 1550.0:
				continue
			if absf(wx - viaduct_pos.x) < 320.0 and absf(wz - viaduct_pos.z) < 85.0:
				continue
			if Vector2(wx - marina_pos.x, wz - marina_pos.z).length() < 220.0:
				continue
			if Vector2(wx - summit_pos.x, wz - summit_pos.z).length() < 120.0:
				continue
			if _dist_sq_to_d400_xz(wx, wz) < 484.0:  # 22m clearance from D400 highway
				continue

			var h: float = terrain.get_height_at(wx, wz)
			if h < 2.8 or h > 1140.0:
				continue
			var hx: float = terrain.get_height_at(wx + 22.0, wz)
			var hz: float = terrain.get_height_at(wx, wz + 22.0)
			if maxf(absf(hx - h), absf(hz - h)) > 15.5:
				continue

			var yaw: float = rng.randf() * TAU
			var s_xz: float = rng.randf_range(0.76, 1.44)
			var s_y: float = rng.randf_range(0.82, 1.54)
			var h_min: float = _ground_y_min(terrain, wx, wz, 2.5)
			if h_min < 2.0:
				continue

			var prefer_cypress: bool = (h < 180.0 and rng.randf() < 0.36) or (cypress_xforms.size() < c_cap and rng.randf() < 0.27)
			if prefer_cypress and cypress_xforms.size() < c_cap:
				cypress_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz)), Vector3(wx, h_min - 0.85 + cypress_base_y * s_y, wz)))
			elif pine_xforms.size() < p_cap:
				pine_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz)), Vector3(wx, h_min - 0.85 + pine_base_y * s_y, wz)))

		add_tree_mmi.call("MediterraneanPines" + suffix, pine_mesh, pine_from_glb, pine_xforms)
		add_tree_mmi.call("MediterraneanCypresses" + suffix, cypress_mesh, cypress_from_glb, cypress_xforms)


func update_horizon_color(hc: Color) -> void:
	if _d400_road_mat:
		_d400_road_mat.set_shader_parameter("horizon_color", Vector3(hc.r, hc.g, hc.b))


func _update_lights(hours: float) -> void:
	var is_dusk: bool = hours < 6.8 or hours > 17.6
	for l in _night_lights:
		if is_instance_valid(l):
			l.visible = is_dusk
	for b in _beacon_lights:
		if is_instance_valid(b):
			b.visible = is_dusk
	if _hotel_mat:
		_hotel_mat.emission_energy_multiplier = 0.75 if is_dusk else 0.0
	if _d400_cars_mm and _d400_cars_mm.material_override is StandardMaterial3D:
		var cm: StandardMaterial3D = _d400_cars_mm.material_override as StandardMaterial3D
		cm.emission_energy_multiplier = 1.65 if is_dusk else 0.35
	if _d400_road_mat:
		var atmo_node: Node = get_parent().get_node_or_null("AtmosphereController") if get_parent() else null
		if atmo_node and atmo_node.has_method("get_horizon_color"):
			var hc: Color = atmo_node.get_horizon_color()
			_d400_road_mat.set_shader_parameter("horizon_color", Vector3(hc.r, hc.g, hc.b))


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_pos: Vector3 = cam.global_position if cam else Vector3.ZERO
	var anim_viaduct: bool = (cam == null) or cam_pos.distance_to(viaduct_pos) <= 4500.0
	var anim_d400: bool = (cam == null) or cam_pos.distance_to(kemer_pos) <= 6500.0

	# Animate Viaduct Highway Traffic
	if anim_viaduct and _cars_mm and _cars_mm.multimesh:
		var mm: MultiMesh = _cars_mm.multimesh
		for i in range(_cars_data.size()):
			var d: Dictionary = _cars_data[i]
			var nx: float = float(d["x"]) + float(d["spd"]) * delta
			if nx > 282.0:
				nx = -282.0
			elif nx < -282.0:
				nx = 282.0
			d["x"] = nx
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(nx, 74.2, float(d["z"]))))

	# Animate D400 Coastal Highway Traffic
	if anim_d400 and _d400_cars_mm and _d400_cars_mm.multimesh and _terrain_ref and _d400_total_len > 1.0:
		var dmm: MultiMesh = _d400_cars_mm.multimesh
		for i in range(_d400_cars_data.size()):
			var d: Dictionary = _d400_cars_data[i]
			var spd: float = float(d["spd"])
			var ns: float = fposmod(float(d["s"]) + spd * delta, _d400_total_len)
			d["s"] = ns
			var dir_sign: float = 1.0 if spd >= 0.0 else -1.0
			dmm.set_instance_transform(i, _compute_d400_car_xform(_terrain_ref, ns, float(d["lane"]), dir_sign))

	# Gentle Mediterranean Sea Swell on Escort Frigates
	_swell_time += delta
	for i in range(frigates.size()):
		var f: Node3D = frigates[i]
		if is_instance_valid(f):
			var ph: float = _swell_time * 0.9 + float(i) * 1.7
			f.position.y = _frigate_base_pos[i].y + sin(ph) * 0.32
			f.rotation_degrees.z = sin(ph * 0.7) * 0.65
			f.rotation_degrees.x = cos(ph * 0.55) * 0.35
