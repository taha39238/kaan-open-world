class_name AtmosphereController
extends Node3D

var world_env: WorldEnvironment = null
var sun_light: DirectionalLight3D = null
var moon_light: DirectionalLight3D = null
var cloud_low: MeshInstance3D = null
var cloud_high: MeshInstance3D = null
var _cloud_low_mat: ShaderMaterial = null
var _cloud_high_mat: ShaderMaterial = null
var _sky_mat: ShaderMaterial = null
var _env: Environment = null
var _wind_uv: Vector2 = Vector2.ZERO

const PRESET_HOURS: Array[float] = [6.25, 12.50, 16.35, 18.25, 22.00]
var _preset_idx: int = 2

var _sun_dir: Vector3 = Vector3(0.4, 0.5, 0.6).normalized()
var _moon_dir: Vector3 = Vector3(0.42, 0.40, -0.81).normalized()
var _sun_color: Color = Color(1.0, 0.94, 0.84)
var _horizon_color: Color = Color(0.48, 0.66, 0.84)
var _cloud_lit_color: Color = Color(1.0, 0.97, 0.92)
var _cloud_shadow_color: Color = Color(0.42, 0.50, 0.64)


func _ready() -> void:
	_setup_lighting()
	_setup_environment()
	_setup_clouds()
	apply_time_of_day(GameState.time_of_day_hours)
	apply_quality(GameState.quality_level)
	GameState.time_of_day_changed.connect(apply_time_of_day)
	GameState.quality_changed.connect(apply_quality)
	call_deferred("_push_world_sun_params")


func _setup_lighting() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 1600.0
	sun_light.directional_shadow_split_1 = 0.06
	sun_light.directional_shadow_blend_splits = true
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 1.3
	add_child(sun_light)

	moon_light = DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.shadow_enabled = false
	moon_light.light_color = Color(0.62, 0.78, 1.0)
	moon_light.light_energy = 0.0
	moon_light.look_at_from_position(Vector3.ZERO, -_moon_dir, Vector3.UP)
	add_child(moon_light)


func _setup_environment() -> void:
	var sky_sh := load("res://shaders/mediterranean_sky.gdshader") as Shader
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = sky_sh
	_sky_mat.set_shader_parameter("sun_dir", _sun_dir)
	_sky_mat.set_shader_parameter("moon_dir", _moon_dir)

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.88
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = GameState.exposure
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.14
	_env.adjustment_saturation = 1.12
	_env.adjustment_brightness = 1.02
	_env.ssao_enabled = false
	_env.glow_enabled = false
	_env.glow_intensity = 0.32
	_env.glow_bloom = 0.06
	_env.glow_hdr_threshold = 1.18
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_density = 0.000011
	_env.fog_aerial_perspective = 0.58
	_env.volumetric_fog_enabled = false

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = _env
	add_child(world_env)


func _load_cloud_noise_tex() -> Texture2D:
	var res_path := "res://assets/textures/cloud_layer_noise.png"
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
	return _make_fallback_cloud_noise()


func _make_fallback_cloud_noise() -> ImageTexture:
	var sz: int = 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var periods: Array[int] = [4, 8, 16, 32]
	var amps: Array[float] = [0.50, 0.25, 0.15, 0.10]
	var hash_cell := func(ix: int, iy: int, per: int, seed_off: int) -> float:
		var wx: int = posmod(ix, per)
		var wy: int = posmod(iy, per)
		var n: int = (wx * 73856093) ^ (wy * 19349663) ^ (seed_off * 83492791)
		n = (n ^ (n >> 13)) * 1274126177
		return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0
	for y in range(sz):
		var v: float = float(y) / float(sz)
		for x in range(sz):
			var u: float = float(x) / float(sz)
			var val: float = 0.0
			for oi in range(periods.size()):
				var per: int = periods[oi]
				var fx: float = u * float(per)
				var fy: float = v * float(per)
				var x0: int = int(floor(fx))
				var y0: int = int(floor(fy))
				var tx: float = fx - float(x0)
				var ty: float = fy - float(y0)
				var sx: float = tx * tx * (3.0 - 2.0 * tx)
				var sy: float = ty * ty * (3.0 - 2.0 * ty)
				var c00: float = hash_cell.call(x0, y0, per, oi + 1)
				var c10: float = hash_cell.call(x0 + 1, y0, per, oi + 1)
				var c01: float = hash_cell.call(x0, y0 + 1, per, oi + 1)
				var c11: float = hash_cell.call(x0 + 1, y0 + 1, per, oi + 1)
				var nx0: float = lerpf(c00, c10, sx)
				var nx1: float = lerpf(c01, c11, sx)
				val += lerpf(nx0, nx1, sy) * amps[oi]
			var c: float = clampf(val, 0.0, 1.0)
			img.set_pixel(x, y, Color(c, c, c, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _setup_clouds() -> void:
	var cshader := load("res://shaders/clouds_layer.gdshader") as Shader
	var cloud_noise_tex: Texture2D = _load_cloud_noise_tex()

	var plane_low := PlaneMesh.new()
	plane_low.size = Vector2(96000.0, 96000.0)
	plane_low.subdivide_width = 16
	plane_low.subdivide_depth = 16

	_cloud_low_mat = ShaderMaterial.new()
	_cloud_low_mat.shader = cshader
	_cloud_low_mat.set_shader_parameter("noise_tex", cloud_noise_tex)
	_cloud_low_mat.set_shader_parameter("coverage", 0.34)
	_cloud_low_mat.set_shader_parameter("density_scale", 0.45)
	_cloud_low_mat.set_shader_parameter("layer_scale", 0.00014)

	cloud_low = MeshInstance3D.new()
	cloud_low.name = "CloudLayerCumulus"
	cloud_low.mesh = plane_low
	cloud_low.material_override = _cloud_low_mat
	cloud_low.position = Vector3(0.0, 4800.0, 0.0)
	cloud_low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cloud_low)

	var plane_high := PlaneMesh.new()
	plane_high.size = Vector2(110000.0, 110000.0)
	plane_high.subdivide_width = 8
	plane_high.subdivide_depth = 8

	_cloud_high_mat = ShaderMaterial.new()
	_cloud_high_mat.shader = cshader
	_cloud_high_mat.set_shader_parameter("noise_tex", cloud_noise_tex)
	_cloud_high_mat.set_shader_parameter("coverage", 0.30)
	_cloud_high_mat.set_shader_parameter("density_scale", 0.30)
	_cloud_high_mat.set_shader_parameter("layer_scale", 0.000070)

	cloud_high = MeshInstance3D.new()
	cloud_high.name = "CloudLayerCirrus"
	cloud_high.mesh = plane_high
	cloud_high.material_override = _cloud_high_mat
	cloud_high.position = Vector3(0.0, 8800.0, 0.0)
	cloud_high.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cloud_high)


func _process(delta: float) -> void:
	_wind_uv += Vector2(0.0032, 0.0014) * delta
	if _cloud_low_mat:
		_cloud_low_mat.set_shader_parameter("wind_offset", _wind_uv)
	if _cloud_high_mat:
		_cloud_high_mat.set_shader_parameter("wind_offset", _wind_uv * 0.45)

	if _env:
		_env.tonemap_exposure = GameState.exposure
		var dawn_mist_boost: float = clampf(1.0 - absf(GameState.time_of_day_hours - 6.25) / 1.25, 0.0, 1.0)
		var cloud_imm: float = clampf(GameState.cloud_immersion, 0.0, 1.0)
		_env.fog_density = (0.000010 + dawn_mist_boost * 0.000008 + cloud_imm * 0.00068)


func cycle_preset() -> void:
	_preset_idx = (_preset_idx + 1) % PRESET_HOURS.size()
	GameState.set_time_of_day(PRESET_HOURS[_preset_idx])


func apply_time_of_day(hours: float) -> void:
	if sun_light == null or _env == null:
		return

	# Calibrated Mediterranean solar arc:
	# 06:25 Dawn Mist (+4.6 deg), 12:50 Crisp Noon (+55.0 deg),
	# 16:35 Sun-Path Afternoon (+25.5 deg), 18:25 Golden Sunset (+4.6 deg), 22:00 Moonlit Night (-32.0 deg)
	var hour_angle: float = ((hours - 12.25) / 24.0) * TAU
	var elev_rad: float = asin(clampf(cos(hour_angle) * 0.74 + 0.08, -0.92, 0.92))
	var azim_rad: float = deg_to_rad(-72.0 + (hours / 24.0) * 260.0)

	_sun_dir = Vector3(
		cos(elev_rad) * sin(azim_rad),
		sin(elev_rad),
		cos(elev_rad) * cos(azim_rad)
	).normalized()

	var elev_deg: float = rad_to_deg(elev_rad)
	var day_t: float = clampf((elev_deg + 4.0) / 26.0, 0.0, 1.0)
	var golden_t: float = clampf(1.0 - absf(elev_deg - 6.5) / 14.0, 0.0, 1.0) * smoothstep(-4.5, 2.0, elev_deg)
	var dawn_mist_t: float = clampf(1.0 - absf(hours - 6.25) / 1.4, 0.0, 1.0)
	var night_t: float = clampf((-elev_deg + 1.5) / 12.0, 0.0, 1.0)

	if _sun_dir.y > -0.02:
		sun_light.look_at_from_position(Vector3.ZERO, -_sun_dir, Vector3.UP)
	else:
		sun_light.look_at_from_position(Vector3.ZERO, Vector3(0.0, -1.0, 0.2), Vector3.UP)

	var sun_col: Color = Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.62, 0.30), golden_t)
	if elev_deg < 0.0:
		sun_col = Color(0.24, 0.38, 0.66)
	_sun_color = sun_col

	# Keep strong warm sunlight across dawn & sunset (no crushed dark dusk lighting)
	var dawn_golden_energy: float = maxf(lerpf(0.0, 3.65, pow(day_t, 0.62)), golden_t * 2.25) * (1.0 - night_t)
	sun_light.light_color = _sun_color
	sun_light.light_energy = dawn_golden_energy
	sun_light.shadow_enabled = elev_deg > 1.5

	moon_light.light_energy = night_t * 0.72
	moon_light.look_at_from_position(Vector3.ZERO, -_moon_dir, Vector3.UP)

	# Rich Mediterranean sky colors across Noon, Afternoon, Dawn/Sunset & Moonlit Night
	var zen_day := Color(0.08, 0.28, 0.78)
	var zen_twi := Color(0.08, 0.16, 0.42)
	var zen_night := Color(0.012, 0.024, 0.062)
	var zenith_col: Color = zen_day.lerp(zen_twi, golden_t * 0.92).lerp(zen_night, night_t)

	var mid_day := Color(0.22, 0.52, 0.90)
	var mid_twi := Color(0.30, 0.36, 0.60)
	var mid_night := Color(0.020, 0.045, 0.110)
	var mid_sky_col: Color = mid_day.lerp(mid_twi, golden_t * 0.88).lerp(mid_night, night_t)

	var hor_day := Color(0.46, 0.66, 0.86)
	var hor_noon := Color(0.48, 0.70, 0.92)
	var hor_twi := Color(0.84, 0.50, 0.32)
	var hor_dawn := Color(0.74, 0.54, 0.46)
	var hor_night := Color(0.035, 0.086, 0.180)
	var base_hor: Color = hor_day.lerp(hor_noon, clampf((elev_deg - 28.0) / 30.0, 0.0, 1.0))
	base_hor = base_hor.lerp(hor_twi, golden_t * 0.88)
	base_hor = base_hor.lerp(hor_dawn, dawn_mist_t * 0.45)
	_horizon_color = base_hor.lerp(hor_night, night_t)

	var sun_glow_col: Color = Color(1.0, 0.94, 0.82).lerp(Color(1.0, 0.62, 0.28), golden_t)

	if _sky_mat:
		_sky_mat.set_shader_parameter("sun_dir", _sun_dir)
		_sky_mat.set_shader_parameter("moon_dir", _moon_dir)
		_sky_mat.set_shader_parameter("zenith_color", Vector3(zenith_col.r, zenith_col.g, zenith_col.b))
		_sky_mat.set_shader_parameter("mid_sky_color", Vector3(mid_sky_col.r, mid_sky_col.g, mid_sky_col.b))
		_sky_mat.set_shader_parameter("horizon_color", Vector3(_horizon_color.r, _horizon_color.g, _horizon_color.b))
		_sky_mat.set_shader_parameter("sun_glow_color", Vector3(sun_glow_col.r, sun_glow_col.g, sun_glow_col.b))
		_sky_mat.set_shader_parameter("twilight_factor", golden_t)
		_sky_mat.set_shader_parameter("night_factor", night_t)
		_sky_mat.set_shader_parameter("mie_strength", lerpf(0.68, 1.15, golden_t))

	_env.ambient_light_sky_contribution = lerpf(0.74, 0.92, day_t)
	_env.fog_light_color = _horizon_color
	_env.fog_light_energy = 1.0
	_env.fog_density = 0.000010 + dawn_mist_t * 0.000008

	_cloud_lit_color = _sun_color.lerp(Color(1.0, 0.98, 0.96), 0.35 * day_t).lerp(Color(0.24, 0.34, 0.54), night_t)
	_cloud_shadow_color = Color(0.36, 0.46, 0.62).lerp(Color(0.62, 0.42, 0.44), golden_t * 0.55).lerp(Color(0.06, 0.10, 0.20), night_t)

	if _cloud_low_mat:
		_cloud_low_mat.set_shader_parameter("sun_dir", _sun_dir)
		_cloud_low_mat.set_shader_parameter("cloud_lit_color", _cloud_lit_color)
		_cloud_low_mat.set_shader_parameter("cloud_shadow_color", _cloud_shadow_color)
	if _cloud_high_mat:
		_cloud_high_mat.set_shader_parameter("sun_dir", _sun_dir)
		_cloud_high_mat.set_shader_parameter("cloud_lit_color", _cloud_lit_color)
		_cloud_high_mat.set_shader_parameter("cloud_shadow_color", _cloud_shadow_color)

	_push_world_sun_params()
	call_deferred("_push_world_sun_params")


func _push_world_sun_params() -> void:
	var root: Node = GameState.world_ref if GameState.world_ref else get_parent()
	if root == null:
		return
	var terrain_node: Variant = root.get("terrain")
	if terrain_node == null:
		terrain_node = root.get_node_or_null("TurkeyTerrain")
	if terrain_node and terrain_node.has_method("update_sun_params"):
		terrain_node.update_sun_params(_sun_dir, _sun_color, _horizon_color)

	var clouds_node: Variant = root.get("clouds_3d")
	if clouds_node == null:
		clouds_node = root.get_node_or_null("CloudField3D")
	if clouds_node and clouds_node.has_method("update_sun_params"):
		clouds_node.update_sun_params(_sun_dir, _cloud_lit_color, _cloud_shadow_color, _horizon_color)

	var scenery_node: Variant = root.get("scenery")
	if scenery_node == null:
		scenery_node = root.get_node_or_null("WorldScenery")
	if scenery_node and scenery_node.has_method("update_horizon_color"):
		scenery_node.update_horizon_color(_horizon_color)


func apply_quality(level: int) -> void:
	if _env == null or sun_light == null:
		return
	match level:
		GameState.QualityLevel.HIGH:
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			get_viewport().scaling_3d_scale = 1.0
			_env.volumetric_fog_enabled = false
			_env.ssao_enabled = false
			_env.glow_enabled = false
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			cloud_low.visible = true
			cloud_high.visible = false
		GameState.QualityLevel.MEDIUM:
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			get_viewport().scaling_3d_scale = 1.0
			_env.volumetric_fog_enabled = false
			_env.ssao_enabled = false
			_env.glow_enabled = false
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			cloud_low.visible = true
			cloud_high.visible = false
		GameState.QualityLevel.LOW:
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			get_viewport().scaling_3d_scale = 0.82
			_env.volumetric_fog_enabled = false
			_env.ssao_enabled = false
			_env.glow_enabled = false
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			cloud_low.visible = true
			cloud_high.visible = false


func get_sun_direction() -> Vector3:
	return _sun_dir


func get_sun_color() -> Color:
	return _sun_color


func get_horizon_color() -> Color:
	return _horizon_color


func get_cloud_lit_color() -> Color:
	return _cloud_lit_color


func get_cloud_shadow_color() -> Color:
	return _cloud_shadow_color
