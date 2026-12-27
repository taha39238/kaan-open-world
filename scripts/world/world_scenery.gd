class_name WorldScenery
extends Node3D

var viaduct_node: Node3D = null
var marina_node: Node3D = null
var summit_node: Node3D = null
var frigates: Array[Node3D] = []

var viaduct_pos: Vector3 = Vector3(2687.5, 0.0, 4500.0)
var marina_pos: Vector3 = Vector3(3281.0, 0.0, -2375.0)
var kemer_pos: Vector3 = Vector3(2875.0, 6.8, -2375.0)
var summit_pos: Vector3 = Vector3(-8625.0, 2330.6, 4250.0)

var _cars_mm: MultiMeshInstance3D = null
var _cars_data: Array[Dictionary] = []
var _night_lights: Array[OmniLight3D] = []
var _beacon_lights: Array[OmniLight3D] = []
var _frigate_base_pos: Array[Vector3] = []
var _swell_time: float = 0.0
var _hotel_mat: StandardMaterial3D = null
var _wake_mat: ShaderMaterial = null


func setup(terrain: TurkeyTerrain) -> void:
	if terrain == null:
		return
	var meta := terrain.get_meta_info()

	var vp: Array = meta.get("viaduct_pos", [2687.5, 0.0, 4500.0])
	viaduct_pos = Vector3(float(vp[0]), float(vp[1]), float(vp[2]))
	var mp: Array = meta.get("marina_pos", [3281.0, 0.0, -2375.0])
	marina_pos = Vector3(float(mp[0]), float(mp[1]), float(mp[2]))
	var kp: Array = meta.get("kemer_town_pos", [2875.0, 6.8, -2375.0])
	kemer_pos = Vector3(float(kp[0]), float(kp[1]), float(kp[2]))
	var sp: Array = meta.get("summit_pos", [-8625.0, 2330.6, 4250.0])
	summit_pos = Vector3(float(sp[0]), float(sp[1]), float(sp[2]))

	var ab_arr: Array = meta.get("airbase_pos", [-906.25, 14.0, 6750.0])
	var ab_pos := Vector3(float(ab_arr[0]), float(ab_arr[1]), float(ab_arr[2]))
	var cr_arr: Array = meta.get("carrier_pos", [5893.75, 0.0, 5550.0])
	var cr_pos := Vector3(float(cr_arr[0]), float(cr_arr[1]), float(cr_arr[2]))

	_spawn_viaduct()
	_spawn_marina()
	_spawn_summit_radar()
	_spawn_escort_frigates(cr_pos)
	_spawn_kemer_town(terrain, ab_pos)
	_spawn_mediterranean_pines(terrain, ab_pos)

	_update_lights(GameState.time_of_day_hours)
	GameState.time_of_day_changed.connect(_update_lights)


func _spawn_glb(res_path: String, node_name: String, pos: Vector3, yaw_deg: float = 0.0) -> Node3D:
	if not ResourceLoader.exists(res_path):
		push_warning("WorldScenery missing GLB: %s" % res_path)
		return null
	var packed := ResourceLoader.load(res_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	inst.name = node_name
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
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

	for px in [-275.0, -200.0, -110.0, 110.0, 200.0, 275.0]:
		var pcs := CollisionShape3D.new()
		var pbox := BoxShape3D.new()
		var is_main := absf(px) < 150.0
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
	car_mat.emission_energy_multiplier = 1.8
	car_mat.vertex_color_use_as_albedo = true

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = car_mesh
	mm.instance_count = 14

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var car_cols := [
		Color(0.92, 0.92, 0.94), Color(0.75, 0.16, 0.14), Color(0.18, 0.34, 0.62),
		Color(0.22, 0.24, 0.26), Color(0.88, 0.68, 0.18), Color(0.90, 0.92, 0.88),
	]
	_cars_data.clear()
	for i in range(14):
		var lane := 1.0 if (i % 2 == 0) else -1.0
		var d := {
			"x": rng.randf_range(-275.0, 275.0),
			"z": lane * rng.randf_range(3.2, 6.2),
			"spd": lane * rng.randf_range(24.0, 34.0),
		}
		_cars_data.append(d)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(d["x"], 74.2, d["z"])))
		mm.set_instance_color(i, car_cols[i % car_cols.size()])

	_cars_mm = MultiMeshInstance3D.new()
	_cars_mm.name = "ViaductTraffic"
	_cars_mm.multimesh = mm
	_cars_mm.material_override = car_mat
	_cars_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viaduct_node.add_child(_cars_mm)

	# Deck streetlamp warm night lights + red pylon aviation beacons
	for lx in [-180.0, 0.0, 180.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(lx, 84.0, 0.0)
		l.omni_range = 135.0
		l.light_energy = 14.0
		l.light_color = Color(1.0, 0.78, 0.38)
		l.shadow_enabled = false
		viaduct_node.add_child(l)
		_night_lights.append(l)

	for px in [-110.0, 110.0]:
		var b := OmniLight3D.new()
		b.position = Vector3(px, 134.0, 0.0)
		b.omni_range = 95.0
		b.light_energy = 10.0
		b.light_color = Color(1.0, 0.16, 0.12)
		b.shadow_enabled = false
		viaduct_node.add_child(b)
		_beacon_lights.append(b)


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
		_wake_mat.shader = load("res://shaders/ship_wake.gdshader")
		_wake_mat.set_shader_parameter("speed_uv", 0.22)
	return _wake_mat


func _apply_wake_shader(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.name == "FrigateWake" or mi.name == "CarrierWake":
				mi.material_override = _get_wake_material()
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_wake_shader(child)


func _spawn_escort_frigates(cr_pos: Vector3) -> void:
	var offsets := [
		["Frigate_Burgazada", Vector3(-920.0, 0.0, -680.0)],
		["Frigate_Istanbul",  Vector3(980.0, 0.0, 620.0)],
	]
	for item in offsets:
		var fname: String = item[0]
		var fpos: Vector3 = cr_pos + item[1]
		var fr := _spawn_glb("res://assets/models/escort_frigate.glb", fname, fpos, 0.0)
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

	# Whitewashed Mediterranean Villa walls (-6..+6 X, 0..7.5 Y, -5..+5 Z) + Terracotta Pitched Roof
	var walls_col := Color(0.92, 0.90, 0.85)
	var roof_col := Color(0.74, 0.31, 0.18)
	var hw := 6.0
	var hd := 4.8
	var h := 7.2
	var ridge := 10.2

	var add_tri := func(a: Vector3, b: Vector3, c: Vector3, col: Color):
		var n := (b - a).cross(c - a).normalized()
		# Godot 4 front-face winding is CW when looking against outward normal n
		st.set_normal(n); st.set_color(col); st.add_vertex(a)
		st.set_normal(n); st.set_color(col); st.add_vertex(c)
		st.set_normal(n); st.set_color(col); st.add_vertex(b)

	var add_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color):
		add_tri.call(a, b, c, col)
		add_tri.call(a, c, d, col)

	var p00 := Vector3(-hw, 0, -hd); var p10 := Vector3(hw, 0, -hd)
	var p11 := Vector3(hw, 0, hd);   var p01 := Vector3(-hw, 0, hd)
	var t00 := Vector3(-hw, h, -hd); var t10 := Vector3(hw, h, -hd)
	var t11 := Vector3(hw, h, hd);   var t01 := Vector3(-hw, h, hd)
	var r0 := Vector3(-hw, ridge, 0); var r1 := Vector3(hw, ridge, 0)

	add_quad.call(p01, p11, t11, t01, walls_col)
	add_quad.call(p10, p00, t00, t10, walls_col)
	add_quad.call(p00, p01, t01, t00, walls_col)
	add_quad.call(p11, p10, t10, t11, walls_col)
	add_tri.call(t00, t01, r0, walls_col)
	add_tri.call(t11, t10, r1, walls_col)
	add_quad.call(t01, t11, r1, r0, roof_col)
	add_quad.call(t10, t00, r0, r1, roof_col)
	return st.commit()


func _build_hotel_mesh(facade_mat: StandardMaterial3D, glass_mat: StandardMaterial3D) -> ArrayMesh:
	var st_walls := SurfaceTool.new()
	st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_tri := func(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color):
		var n := (b - a).cross(c - a).normalized()
		# Godot 4 front-face winding is CW when looking against outward normal n
		st.set_normal(n); st.set_color(col); st.add_vertex(a)
		st.set_normal(n); st.set_color(col); st.add_vertex(c)
		st.set_normal(n); st.set_color(col); st.add_vertex(b)

	var add_box := func(st: SurfaceTool, cx: float, y0: float, cz: float, sx: float, sy: float, sz: float, col: Color):
		var hx := sx * 0.5
		var hz := sz * 0.5
		var x0 := cx - hx; var x1 := cx + hx
		var y1 := y0 + sy
		var z0 := cz - hz; var z1 := cz + hz
		var add_q := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3):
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

	# Bright Antalya resort facade (~70% cream/limestone walls & wide balcony slabs, 30% recessed aqua glass bands)
	add_box.call(st_walls, 0.0, 0.0, 0.0, 24.4, 3.2, 16.4, travertine)
	for band_y in [4.7, 8.3, 11.9, 15.5]:
		add_box.call(st_walls, 0.0, band_y, 0.0, 24.4, 2.0, 16.4, cream)
	for px in [-10.8, 0.0, 10.8]:
		for pz in [-6.8, 6.8]:
			add_box.call(st_walls, px, 0.0, pz, 2.4, 17.5, 2.8, limestone)
	add_box.call(st_walls, 0.0, 17.5, 0.0, 24.8, 0.85, 16.8, terracotta_rim)
	add_box.call(st_walls, 0.0, 18.35, 0.0, 22.8, 0.25, 14.8, roof_deck)
	add_box.call(st_walls, 0.0, 18.6, 0.0, 10.0, 2.0, 7.2, cream)
	add_box.call(st_walls, 0.0, 20.6, 0.0, 10.6, 0.55, 7.8, terracotta_rim)

	# Recessed marine-aqua glass curtain core visible cleanly between cream balcony floors (glows warm at dusk)
	add_box.call(st_glass, 0.0, 3.2, 0.0, 23.4, 14.3, 15.4, glass_tint)

	var mesh := st_walls.commit()
	st_glass.commit(mesh)
	mesh.surface_set_material(0, facade_mat)
	mesh.surface_set_material(1, glass_mat)
	return mesh


func _spawn_kemer_town(terrain: TurkeyTerrain, ab_pos: Vector3) -> void:
	# 1. Whitewashed Terracotta Coastal Villas (~420 instances)
	var villa_mesh := _build_house_mesh()
	var villa_mat := StandardMaterial3D.new()
	villa_mat.vertex_color_use_as_albedo = true
	villa_mat.roughness = 0.85

	# 2. Multi-tier Coastal Resort Hotels with Slate Roof & Dusk Window Glow (~140 instances)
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
	var hotel_mesh := _build_hotel_mesh(hotel_facade_mat, _hotel_mat)

	var rng := RandomNumberGenerator.new()
	rng.seed = 9071

	var villa_xforms: Array[Transform3D] = []
	var hotel_xforms: Array[Transform3D] = []

	for attempt in range(4200):
		if villa_xforms.size() >= 420 and hotel_xforms.size() >= 140:
			break
		# Cluster 78% around Kemer town center, 22% along coastal plain between Airbase & Kemer
		var is_kemer_cluster := rng.randf() < 0.78
		var cx := kemer_pos.x if is_kemer_cluster else ab_pos.x + 1200.0
		var cz := kemer_pos.z if is_kemer_cluster else lerpf(ab_pos.z - 2200.0, kemer_pos.z + 1800.0, rng.randf())
		var rad := rng.randf_range(40.0, 1750.0) if is_kemer_cluster else rng.randf_range(80.0, 1400.0)
		var ang := rng.randf() * TAU
		var wx := cx + cos(ang) * rad
		var wz := cz + sin(ang) * rad

		# Keep clear of Airbase runway plateau & Viaduct bridge corridor
		if absf(wx - ab_pos.x) < 380.0 and absf(wz - ab_pos.z) < 1600.0:
			continue
		if absf(wx - viaduct_pos.x) < 360.0 and absf(wz - viaduct_pos.z) < 110.0:
			continue
		if Vector2(wx - marina_pos.x, wz - marina_pos.z).length() < 260.0:
			continue

		var h := terrain.get_height_at(wx, wz)
		if h < 2.8 or h > 52.0:
			continue
		# Slope check (< 15 deg)
		var hx := terrain.get_height_at(wx + 24.0, wz)
		var hz := terrain.get_height_at(wx, wz + 24.0)
		if maxf(absf(hx - h), absf(hz - h)) > 6.5:
			continue

		var yaw := rng.randf() * TAU
		var sc := rng.randf_range(0.85, 1.35)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, h - 0.7, wz))
		if hotel_xforms.size() < 140 and rng.randf() < 0.25:
			var hs := Vector3(rng.randf_range(0.8, 1.35), rng.randf_range(0.85, 1.45), rng.randf_range(0.8, 1.35))
			hotel_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(hs), Vector3(wx, h - 0.8, wz)))
		elif villa_xforms.size() < 420:
			villa_xforms.append(xf)

	if not villa_xforms.is_empty():
		var mm_v := MultiMesh.new()
		mm_v.transform_format = MultiMesh.TRANSFORM_3D
		mm_v.mesh = villa_mesh
		mm_v.instance_count = villa_xforms.size()
		for i in range(villa_xforms.size()):
			mm_v.set_instance_transform(i, villa_xforms[i])
		var mmi_v := MultiMeshInstance3D.new()
		mmi_v.name = "KemerVillas"
		mmi_v.multimesh = mm_v
		mmi_v.material_override = villa_mat
		mmi_v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi_v)

	if not hotel_xforms.is_empty():
		var mm_h := MultiMesh.new()
		mm_h.transform_format = MultiMesh.TRANSFORM_3D
		mm_h.mesh = hotel_mesh
		mm_h.instance_count = hotel_xforms.size()
		for i in range(hotel_xforms.size()):
			mm_h.set_instance_transform(i, hotel_xforms[i])
		var mmi_h := MultiMeshInstance3D.new()
		mmi_h.name = "KemerHotels"
		mmi_h.multimesh = mm_h
		mmi_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi_h)


func _build_pine_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_c := Color(0.28, 0.18, 0.11)
	var low_c := Color(0.08, 0.21, 0.08)
	var top_c := Color(0.12, 0.28, 0.10)

	var add_cone := func(y0: float, y1: float, r0: float, r1: float, segs: int, col: Color):
		for i in range(segs):
			var a0 := (float(i) / segs) * TAU
			var a1 := (float(i + 1) / segs) * TAU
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

	add_cone.call(0.0, 5.0, 0.75, 0.45, 5, trunk_c)
	add_cone.call(4.2, 12.2, 4.8, 0.3, 6, low_c)
	add_cone.call(9.5, 17.5, 3.2, 0.0, 6, top_c)
	return st.commit()


func _spawn_mediterranean_pines(terrain: TurkeyTerrain, ab_pos: Vector3) -> void:
	var pine_mesh := _build_pine_tree_mesh()
	var pine_mat := StandardMaterial3D.new()
	pine_mat.vertex_color_use_as_albedo = true
	pine_mat.roughness = 0.88

	var rng := RandomNumberGenerator.new()
	rng.seed = 4421
	var tree_xforms: Array[Transform3D] = []

	for _attempt in range(22000):
		if tree_xforms.size() >= 5200:
			break
		var wx: float
		var wz: float
		if tree_xforms.size() < 1400:
			# Dense Mediterranean pines clustering around Kemer coast & foothills
			var krad := rng.randf_range(260.0, 3100.0)
			var kang := rng.randf() * TAU
			wx = kemer_pos.x + cos(kang) * krad
			wz = kemer_pos.z + sin(kang) * krad
		else:
			wx = rng.randf_range(-11500.0, 4800.0)
			wz = rng.randf_range(-13800.0, 13800.0)

		# Clear Airbase plateau, Kemer downtown marina, Summit pad & Viaduct
		if absf(wx - ab_pos.x) < 350.0 and absf(wz - ab_pos.z) < 1540.0:
			continue
		if absf(wx - viaduct_pos.x) < 320.0 and absf(wz - viaduct_pos.z) < 85.0:
			continue
		if Vector2(wx - kemer_pos.x, wz - kemer_pos.z).length() < 420.0:
			continue
		if Vector2(wx - summit_pos.x, wz - summit_pos.z).length() < 120.0:
			continue

		var h := terrain.get_height_at(wx, wz)
		if h < 6.0 or h > 1120.0:
			continue
		var hx := terrain.get_height_at(wx + 25.0, wz)
		var hz := terrain.get_height_at(wx, wz + 25.0)
		if maxf(absf(hx - h), absf(hz - h)) > 15.5:
			continue

		var yaw := rng.randf() * TAU
		var s_xz := rng.randf_range(0.75, 1.45)
		var s_y := rng.randf_range(0.80, 1.55)
		tree_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz)), Vector3(wx, h - 1.2, wz)))

	if tree_xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pine_mesh
	mm.instance_count = tree_xforms.size()
	for i in range(tree_xforms.size()):
		mm.set_instance_transform(i, tree_xforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "MediterraneanPines"
	mmi.multimesh = mm
	mmi.material_override = pine_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _update_lights(hours: float) -> void:
	var is_dusk := hours < 6.8 or hours > 17.6
	for l in _night_lights:
		if is_instance_valid(l):
			l.visible = is_dusk
	for b in _beacon_lights:
		if is_instance_valid(b):
			b.visible = is_dusk
	if _hotel_mat:
		_hotel_mat.emission_energy_multiplier = 0.75 if is_dusk else 0.0


func _process(delta: float) -> void:
	# Animate Viaduct Highway Traffic
	if _cars_mm and _cars_mm.multimesh:
		var mm := _cars_mm.multimesh
		for i in range(_cars_data.size()):
			var d: Dictionary = _cars_data[i]
			var nx := float(d["x"]) + float(d["spd"]) * delta
			if nx > 282.0:
				nx = -282.0
			elif nx < -282.0:
				nx = 282.0
			d["x"] = nx
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(nx, 74.2, float(d["z"]))))

	# Gentle Mediterranean Sea Swell on Escort Frigates
	_swell_time += delta
	for i in range(frigates.size()):
		var f := frigates[i]
		if is_instance_valid(f):
			var ph := _swell_time * 0.9 + float(i) * 1.7
			f.position.y = _frigate_base_pos[i].y + sin(ph) * 0.32
			f.rotation_degrees.z = sin(ph * 0.7) * 0.65
			f.rotation_degrees.x = cos(ph * 0.55) * 0.35
