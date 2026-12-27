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
	_terrain_material.set_shader_parameter("sun_dir", Vector3(0.4, 0.5, 0.6).normalized())
	_terrain_material.set_shader_parameter("sun_color", Color(1.0, 0.95, 0.86))
	_terrain_material.set_shader_parameter("horizon_color", Color(0.58, 0.78, 0.96))


func _load_tex(res_path: String, fallback_kind: String = "flat") -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res: Variant = ResourceLoader.load(res_path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img:
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return _make_fallback_detail_tex(fallback_kind)


func _make_fallback_detail_tex(kind: String) -> ImageTexture:
	var sz: int = 128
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


func _build_chunks() -> void:
	var step_m := WORLD_SIZE / float(HM_RES - 1)
	var verts_per_side := CHUNK_QUADS + 1

	for cz in range(CHUNKS_PER_SIDE):
		for cx in range(CHUNKS_PER_SIDE):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)

			for lz in range(verts_per_side):
				var gz := cz * CHUNK_QUADS + lz
				var v := float(gz) / float(HM_RES - 1)
				var wz := (v - 0.5) * WORLD_SIZE
				for lx in range(verts_per_side):
					var gx := cx * CHUNK_QUADS + lx
					var u := float(gx) / float(HM_RES - 1)
					var wx := (u - 0.5) * WORLD_SIZE
					var wy := _sample_grid(gx, gz)

					var n := _grid_normal(gx, gz, step_m)
					var tang := Vector3(1.0, (_sample_grid(gx + 1, gz) - _sample_grid(gx - 1, gz)) / (2.0 * step_m), 0.0).normalized()
					st.set_normal(n)
					st.set_tangent(Plane(tang.x, tang.y, tang.z, 1.0))
					st.set_uv(Vector2(u, v))
					st.add_vertex(Vector3(wx, wy, wz))

			for lz in range(CHUNK_QUADS):
				for lx in range(CHUNK_QUADS):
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

			var mesh := st.commit()
			var mi := MeshInstance3D.new()
			mi.name = "TerrainChunk_%d_%d" % [cx, cz]
			mi.mesh = mesh
			mi.material_override = _terrain_material
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mi)
			_chunks.append(mi)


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
