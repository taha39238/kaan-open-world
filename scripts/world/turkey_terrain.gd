class_name TurkeyTerrain
extends Node3D

const WORLD_SIZE: float = 32000.0
const HM_RES: int = 1025
const CHUNKS_PER_SIDE: int = 8
const CHUNK_QUADS: int = 128

var _heights: PackedFloat32Array = PackedFloat32Array()
var _meta: Dictionary = {}
var _terrain_material: ShaderMaterial = null
var _chunks: Array[MeshInstance3D] = []
var _ocean_mesh: MeshInstance3D = null
var _ocean_material: ShaderMaterial = null


func _ready() -> void:
	_load_data()
	_build_material()
	_build_chunks()
	_build_collision()
	_build_ocean()


func _load_data() -> void:
	var meta_file := FileAccess.open("res://assets/terrain/terrain_meta.json", FileAccess.READ)
	if meta_file:
		var parsed = JSON.parse_string(meta_file.get_as_text())
		if parsed is Dictionary:
			_meta = parsed

	var f := FileAccess.open("res://assets/terrain/heightmap_f32.bin", FileAccess.READ)
	if f:
		var raw: PackedByteArray = f.get_buffer(HM_RES * HM_RES * 4)
		_heights = raw.to_float32_array()
	if _heights.size() != HM_RES * HM_RES:
		push_warning("TurkeyTerrain: heightmap_f32.bin missing or invalid size; using flat fallback.")
		_heights.resize(HM_RES * HM_RES)
		_heights.fill(0.0)


func _build_material() -> void:
	var sh := load("res://shaders/terrain_turkey.gdshader") as Shader
	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = sh
	_terrain_material.set_shader_parameter("world_size", WORLD_SIZE)
	_terrain_material.set_shader_parameter("satellite_tex", _load_tex("res://assets/terrain/satellite_4k.jpg", "satellite"))
	_terrain_material.set_shader_parameter("normal_tex", _load_tex("res://assets/terrain/normal_2k.png", "normal"))
	_terrain_material.set_shader_parameter("splat_tex", _load_tex("res://assets/terrain/splat_2k.png", "splat"))
	_terrain_material.set_shader_parameter("road_urban_tex", _load_tex("res://assets/terrain/road_urban_2k.png", "road"))
	_terrain_material.set_shader_parameter("scrub_detail_tex", _load_tex("res://assets/textures/terrain_scrub_detail.png", "scrub"))
	_terrain_material.set_shader_parameter("rock_detail_tex", _load_tex("res://assets/textures/terrain_rock_detail.png", "rock"))
	_terrain_material.set_shader_parameter("urban_detail_tex", _load_tex("res://assets/textures/terrain_urban_detail.png", "urban"))
	_terrain_material.set_shader_parameter("noise_tex", _load_tex("res://assets/textures/noise_1k.png", "noise"))
	_terrain_material.set_shader_parameter("rock_normal_tex", _load_tex("res://assets/textures/terrain_rock_normal.png", "rock_normal"))
	_terrain_material.set_shader_parameter("scrub_normal_tex", _load_tex("res://assets/textures/terrain_scrub_normal.png", "scrub_normal"))
	_terrain_material.set_shader_parameter("sun_dir", Vector3(0.4, 0.5, 0.6).normalized())
	_terrain_material.set_shader_parameter("sun_color", Color(1.0, 0.95, 0.86))
	_terrain_material.set_shader_parameter("horizon_color", Color(0.58, 0.78, 0.96))


func _load_tex(res_path: String, fallback_kind: String = "flat") -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res: Variant = ResourceLoader.load(res_path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var fa := FileAccess.open(abs_path, FileAccess.READ)
	if fa and fa.get_length() > 64:
		fa.close()
		var img := Image.load_from_file(abs_path)
		if img and not img.is_empty():
			if not img.has_mipmaps():
				img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return _make_fallback_detail_tex(fallback_kind)


func _make_fallback_detail_tex(kind: String) -> ImageTexture:
	var sz: int = 256 if kind == "noise" else 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	for y in range(sz):
		for x in range(sz):
			var u: float = float(x) / float(sz)
			var v: float = float(y) / float(sz)
			var wave: float = 0.5 + 0.25 * sin(u * TAU * 3.0 + v * TAU * 2.0) + 0.25 * cos(v * TAU * 5.0 - u * TAU * 4.0)
			var jitter: float = rng.randf_range(-0.08, 0.08)
			var c: Color = Color(0.5, 0.5, 0.5, 1.0)
			match kind:
				"scrub":
					var g: float = clampf(0.32 + wave * 0.18 + jitter, 0.12, 0.65)
					c = Color(g * 0.66, g, g * 0.45, 1.0)
				"rock":
					var r: float = clampf(0.46 + wave * 0.22 + jitter, 0.18, 0.82)
					c = Color(r * 1.02, r * 0.98, r * 0.91, 1.0)
				"urban":
					var b: float = clampf(0.55 + wave * 0.14 + jitter * 0.7, 0.25, 0.85)
					var grid: float = 0.88 if (x % 32 < 2 or y % 32 < 2) else 1.0
					c = Color(b * grid, b * 0.97 * grid, b * 0.91 * grid, 1.0)
				"noise":
					var f1: float = 0.5 + 0.26 * sin(u * TAU * 2.0 + v * TAU * 3.0) + 0.18 * cos(v * TAU * 7.0 - u * TAU * 5.0)
					var f2: float = 0.5 + 0.22 * sin(u * TAU * 11.0 - v * TAU * 9.0) + 0.18 * cos(v * TAU * 13.0 + u * TAU * 7.0)
					var r_n: float = clampf(f1 + jitter * 0.45, 0.05, 0.95)
					var g_n: float = clampf(f2 + jitter * 0.75, 0.05, 0.95)
					var b_n: float = clampf(0.5 * (r_n + g_n), 0.05, 0.95)
					c = Color(r_n, g_n, b_n, 1.0)
				"rock_normal", "scrub_normal":
					var nx: float = clampf(0.5 + 0.14 * cos(u * TAU * 6.0 + v * TAU * 4.0) + jitter * 0.35, 0.15, 0.85)
					var ny: float = clampf(0.5 + 0.14 * sin(v * TAU * 5.0 - u * TAU * 7.0) + jitter * 0.35, 0.15, 0.85)
					c = Color(nx, ny, 0.96, 1.0)
				"normal":
					c = Color(0.5, 0.5, 1.0, 1.0)
				"road", "splat":
					c = Color(0.0, 0.0, 0.0, 1.0)
				_:
					c = Color(0.38, 0.42, 0.35, 1.0)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _sample_grid(gx: int, gz: int) -> float:
	var cx := clampi(gx, 0, HM_RES - 1)
	var cz := clampi(gz, 0, HM_RES - 1)
	return _heights[cz * HM_RES + cx]


func _grid_normal(gx: int, gz: int, step_m: float) -> Vector3:
	var hl := _sample_grid(gx - 1, gz)
	var hr := _sample_grid(gx + 1, gz)
	var hu := _sample_grid(gx, gz - 1)
	var hd := _sample_grid(gx, gz + 1)
	return Vector3((hl - hr) / (2.0 * step_m), 1.0, (hu - hd) / (2.0 * step_m)).normalized()


func _build_chunk_lod_mesh(cx: int, cz: int, quads: int, stride: int, step_m: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts_per_side := quads + 1
	var gx_arr: Array[int] = []
	var gz_arr: Array[int] = []
	var wx_arr: Array[float] = []
	var wz_arr: Array[float] = []
	var wy_arr: Array[float] = []
	var n_arr: Array[Vector3] = []
	var t_arr: Array[Plane] = []
	var u_arr: Array[float] = []
	var v_arr: Array[float] = []

	for lz in range(verts_per_side):
		var gz := cz * CHUNK_QUADS + lz * stride
		var v := float(gz) / float(HM_RES - 1)
		var wz := (v - 0.5) * WORLD_SIZE
		for lx in range(verts_per_side):
			var gx := cx * CHUNK_QUADS + lx * stride
			var u := float(gx) / float(HM_RES - 1)
			var wx := (u - 0.5) * WORLD_SIZE
			var wy := _sample_grid(gx, gz)
			var n := _grid_normal(gx, gz, step_m)
			var tang := Vector3(1.0, (_sample_grid(gx + 1, gz) - _sample_grid(gx - 1, gz)) / (2.0 * step_m), 0.0).normalized()
			var tp := Plane(tang.x, tang.y, tang.z, 1.0)
			st.set_normal(n)
			st.set_tangent(tp)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(wx, wy, wz))
			gx_arr.append(gx)
			gz_arr.append(gz)
			wx_arr.append(wx)
			wz_arr.append(wz)
			wy_arr.append(wy)
			n_arr.append(n)
			t_arr.append(tp)
			u_arr.append(u)
			v_arr.append(v)

	for lz in range(quads):
		for lx in range(quads):
			var i0 := lz * verts_per_side + lx
			var i1 := i0 + 1
			var i2 := i0 + verts_per_side
			var i3 := i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	# Add -28m vertical perimeter skirts along chunk edges to prevent LOD0<->LOD1 seam gaps
	var skirt_drop := 28.0
	var add_edge_strip := func(indices: Array[int]) -> void:
		for k in range(indices.size() - 1):
			var ia := indices[k]
			var ib := indices[k + 1]
			var va := Vector3(wx_arr[ia], wy_arr[ia], wz_arr[ia])
			var vb := Vector3(wx_arr[ib], wy_arr[ib], wz_arr[ib])
			var ba := Vector3(va.x, va.y - skirt_drop, va.z)
			var bb := Vector3(vb.x, vb.y - skirt_drop, vb.z)
			var uva := Vector2(u_arr[ia], v_arr[ia])
			var uvb := Vector2(u_arr[ib], v_arr[ib])
			# Outward winding (CW viewed from outside: va -> vb -> ba, vb -> bb -> ba)
			st.set_normal(n_arr[ia]); st.set_tangent(t_arr[ia]); st.set_uv(uva); st.add_vertex(va)
			st.set_normal(n_arr[ib]); st.set_tangent(t_arr[ib]); st.set_uv(uvb); st.add_vertex(vb)
			st.set_normal(n_arr[ia]); st.set_tangent(t_arr[ia]); st.set_uv(uva); st.add_vertex(ba)
			st.set_normal(n_arr[ib]); st.set_tangent(t_arr[ib]); st.set_uv(uvb); st.add_vertex(vb)
			st.set_normal(n_arr[ib]); st.set_tangent(t_arr[ib]); st.set_uv(uvb); st.add_vertex(bb)
			st.set_normal(n_arr[ia]); st.set_tangent(t_arr[ia]); st.set_uv(uva); st.add_vertex(ba)

	var edge_n: Array[int] = []
	var edge_s: Array[int] = []
	var edge_w: Array[int] = []
	var edge_e: Array[int] = []
	for k in range(verts_per_side):
		edge_n.append(verts_per_side - 1 - k)
		edge_s.append(quads * verts_per_side + k)
		edge_w.append(k * verts_per_side)
		edge_e.append((verts_per_side - 1 - k) * verts_per_side + quads)
	add_edge_strip.call(edge_n)
	add_edge_strip.call(edge_s)
	add_edge_strip.call(edge_w)
	add_edge_strip.call(edge_e)

	return st.commit()


func _build_chunks() -> void:
	var step_m := WORLD_SIZE / float(HM_RES - 1)
	for cz in range(CHUNKS_PER_SIDE):
		for cx in range(CHUNKS_PER_SIDE):
			# LOD0: Near 64x64 grid (0..4,800m), 8,192 tris + perimeter skirt
			var mi_lod0 := MeshInstance3D.new()
			mi_lod0.name = "TerrainChunk_%d_%d" % [cx, cz]
			mi_lod0.mesh = _build_chunk_lod_mesh(cx, cz, 64, 2, step_m)
			mi_lod0.material_override = _terrain_material
			mi_lod0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi_lod0.visibility_range_begin = 0.0
			mi_lod0.visibility_range_end = 4800.0
			mi_lod0.visibility_range_end_margin = 0.0
			add_child(mi_lod0)
			_chunks.append(mi_lod0)

			# LOD1: Mid 32x32 grid (4,800..11,500m), 2,048 tris + perimeter skirt
			var mi_lod1 := MeshInstance3D.new()
			mi_lod1.name = "TerrainChunk_LOD1_%d_%d" % [cx, cz]
			mi_lod1.mesh = _build_chunk_lod_mesh(cx, cz, 32, 4, step_m)
			mi_lod1.material_override = _terrain_material
			mi_lod1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi_lod1.visibility_range_begin = 4800.0
			mi_lod1.visibility_range_end = 11500.0
			mi_lod1.visibility_range_begin_margin = 0.0
			mi_lod1.visibility_range_end_margin = 0.0
			add_child(mi_lod1)
			_chunks.append(mi_lod1)

			# LOD2: Far 16x16 grid (11,500m..inf), 512 tris + perimeter skirt
			var mi_lod2 := MeshInstance3D.new()
			mi_lod2.name = "TerrainChunk_LOD2_%d_%d" % [cx, cz]
			mi_lod2.mesh = _build_chunk_lod_mesh(cx, cz, 16, 8, step_m)
			mi_lod2.material_override = _terrain_material
			mi_lod2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi_lod2.visibility_range_begin = 11500.0
			mi_lod2.visibility_range_end = 0.0
			mi_lod2.visibility_range_begin_margin = 0.0
			add_child(mi_lod2)
			_chunks.append(mi_lod2)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var hshape := HeightMapShape3D.new()
	hshape.map_width = HM_RES
	hshape.map_depth = HM_RES
	hshape.map_data = _heights
	cs.shape = hshape
	var xz_scale := WORLD_SIZE / float(HM_RES - 1)
	cs.scale = Vector3(xz_scale, 1.0, xz_scale)
	body.add_child(cs)
	add_child(body)


func _build_ocean() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(180000.0, 180000.0)
	plane.subdivide_width = 112
	plane.subdivide_depth = 112

	_ocean_material = ShaderMaterial.new()
	_ocean_material.shader = load("res://shaders/ocean.gdshader") as Shader
	_ocean_material.set_shader_parameter("world_size", WORLD_SIZE)
	_ocean_material.set_shader_parameter("splat_tex", _load_tex("res://assets/terrain/splat_2k.png", "splat"))
	_ocean_material.set_shader_parameter("sun_dir", Vector3(0.4, 0.5, 0.6).normalized())
	_ocean_material.set_shader_parameter("sun_color", Color(1.0, 0.95, 0.86))
	_ocean_material.set_shader_parameter("horizon_color", Color(0.58, 0.78, 0.96))

	_ocean_mesh = MeshInstance3D.new()
	_ocean_mesh.name = "MediterraneanOcean"
	_ocean_mesh.mesh = plane
	_ocean_mesh.material_override = _ocean_material
	_ocean_mesh.position = Vector3(0.0, 0.0, 0.0)
	_ocean_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean_mesh)


func update_sun_params(sun_dir: Vector3, sun_color: Color, horizon_color: Color = Color(0.58, 0.78, 0.96)) -> void:
	var h_vec := Vector3(horizon_color.r, horizon_color.g, horizon_color.b)
	if _terrain_material:
		_terrain_material.set_shader_parameter("sun_dir", sun_dir)
		_terrain_material.set_shader_parameter("sun_color", sun_color)
		_terrain_material.set_shader_parameter("horizon_color", h_vec)
	if _ocean_material:
		_ocean_material.set_shader_parameter("sun_dir", sun_dir)
		_ocean_material.set_shader_parameter("sun_color", sun_color)
		_ocean_material.set_shader_parameter("horizon_color", h_vec)


func get_height_at(world_x: float, world_z: float) -> float:
	if _heights.is_empty():
		return 0.0
	var u := clampf((world_x + WORLD_SIZE * 0.5) / WORLD_SIZE, 0.0, 1.0)
	var v := clampf((world_z + WORLD_SIZE * 0.5) / WORLD_SIZE, 0.0, 1.0)
	var fx := u * float(HM_RES - 1)
	var fz := v * float(HM_RES - 1)
	var x0 := clampi(int(floor(fx)), 0, HM_RES - 2)
	var z0 := clampi(int(floor(fz)), 0, HM_RES - 2)
	var tx := fx - float(x0)
	var tz := fz - float(z0)
	var h00 := _heights[z0 * HM_RES + x0]
	var h10 := _heights[z0 * HM_RES + x0 + 1]
	var h01 := _heights[(z0 + 1) * HM_RES + x0]
	var h11 := _heights[(z0 + 1) * HM_RES + x0 + 1]
	var hx0 := lerpf(h00, h10, tx)
	var hx1 := lerpf(h01, h11, tx)
	return lerpf(hx0, hx1, tz)


func get_meta_info() -> Dictionary:
	return _meta
