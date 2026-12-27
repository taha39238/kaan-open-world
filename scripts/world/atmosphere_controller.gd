class_name AtmosphereController
extends Node3D

var world_env: WorldEnvironment = null
var sun_light: DirectionalLight3D = null
var moon_light: DirectionalLight3D = null
var cloud_low: MeshInstance3D = null
var cloud_high: MeshInstance3D = null
var _cloud_low_mat: ShaderMaterial = null
var _cloud_high_mat: ShaderMaterial = null
var _sky_mat: PhysicalSkyMaterial = null
var _env: Environment = null
var _wind_uv: Vector2 = Vector2.ZERO

const PRESET_HOURS: Array[float] = [6.25, 11.5, 17.45, 21.75]
var _preset_idx: int = 2


func _ready() -> void:
	_setup_lighting()
	_setup_environment()
	_setup_clouds()
	apply_time_of_day(GameState.time_of_day_hours)
	apply_quality(GameState.quality_level)
	GameState.time_of_day_changed.connect(apply_time_of_day)
	GameState.quality_changed.connect(apply_quality)


func _setup_lighting() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 5200.0
	sun_light.directional_shadow_blend_splits = true
	sun_light.shadow_bias = 0.04
	sun_light.shadow_normal_bias = 1.6
	add_child(sun_light)

	moon_light = DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.shadow_enabled = false
	moon_light.light_color = Color(0.55, 0.72, 1.0)
	moon_light.light_energy = 0.0
	moon_light.rotation_degrees = Vector3(-42.0, 145.0, 0.0)
	add_child(moon_light)


func _setup_environment() -> void:
	_sky_mat = PhysicalSkyMaterial.new()
	_sky_mat.rayleigh_coefficient = 2.8
	_sky_mat.rayleigh_color = Color(0.24, 0.52, 0.96)
	_sky_mat.mie_coefficient = 0.0038
	_sky_mat.mie_eccentricity = 0.82
	_sky_mat.mie_color = Color(0.88, 0.94, 1.0)
	_sky_mat.turbidity = 1.6
	_sky_mat.sun_disk_scale = 1.6
	_sky_mat.ground_color = Color(0.08, 0.16, 0.28)
	_sky_mat.energy_multiplier = 1.38

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.88
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = GameState.exposure
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.07
	_env.adjustment_saturation = 1.15
	_env.adjustment_brightness = 1.02
	_env.ssao_enabled = true
	_env.ssao_radius = 2.2
	_env.ssao_intensity = 1.30
	_env.glow_enabled = true
	_env.glow_intensity = 0.34
	_env.glow_bloom = 0.06
	_env.glow_hdr_threshold = 1.25
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_density = 0.000010
	_env.fog_aerial_perspective = 0.65
	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_density = 0.000032
	_env.volumetric_fog_anisotropy = 0.68
	_env.volumetric_fog_length = 4800.0

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = _env
	add_child(world_env)


func _setup_clouds() -> void:
	var cshader := load("res://shaders/clouds_layer.gdshader") as Shader

	var plane_low := PlaneMesh.new()
	plane_low.size = Vector2(90000.0, 90000.0)
	plane_low.subdivide_width = 16
	plane_low.subdivide_depth = 16

	_cloud_low_mat = ShaderMaterial.new()
	_cloud_low_mat.shader = cshader
	_cloud_low_mat.set_shader_parameter("coverage", 0.38)
	_cloud_low_mat.set_shader_parameter("density_scale", 0.64)
	_cloud_low_mat.set_shader_parameter("layer_scale", 0.00016)

	cloud_low = MeshInstance3D.new()
	cloud_low.name = "CloudLayerCumulus"
	cloud_low.mesh = plane_low
	cloud_low.material_override = _cloud_low_mat
	cloud_low.position = Vector3(0.0, 4100.0, 0.0)
	cloud_low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cloud_low)

	var plane_high := PlaneMesh.new()
	plane_high.size = Vector2(105000.0, 105000.0)
	plane_high.subdivide_width = 8
	plane_high.subdivide_depth = 8

	_cloud_high_mat = ShaderMaterial.new()
	_cloud_high_mat.shader = cshader
	_cloud_high_mat.set_shader_parameter("coverage", 0.32)
	_cloud_high_mat.set_shader_parameter("density_scale", 0.38)
	_cloud_high_mat.set_shader_parameter("layer_scale", 0.000080)

	cloud_high = MeshInstance3D.new()
	cloud_high.name = "CloudLayerCirrus"
	cloud_high.mesh = plane_high
	cloud_high.material_override = _cloud_high_mat
	cloud_high.position = Vector3(0.0, 8200.0, 0.0)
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
		_env.volumetric_fog_density = GameState.fog_density * 0.72


func cycle_preset() -> void:
	_preset_idx = (_preset_idx + 1) % PRESET_HOURS.size()
	GameState.set_time_of_day(PRESET_HOURS[_preset_idx])


func apply_time_of_day(hours: float) -> void:
	if sun_light == null or _env == null:
		return
	var day_angle := ((hours - 6.0) / 24.0) * TAU
	var elev_rad := asin(clampf(sin(day_angle) * 0.88, -0.95, 0.95))
	var azim_rad := deg_to_rad(-72.0 + (hours / 24.0) * 210.0)

	var sun_dir := Vector3(
		cos(elev_rad) * sin(azim_rad),
		sin(elev_rad),
		cos(elev_rad) * cos(azim_rad)
	).normalized()

	var elev_deg := rad_to_deg(elev_rad)
	var day_t := clampf((elev_deg + 4.0) / 28.0, 0.0, 1.0)
	var golden_t := clampf(1.0 - absf(elev_deg - 7.5) / 15.0, 0.0, 1.0) * smoothstep(-5.0, 2.0, elev_deg)

	if sun_dir.y > -0.02:
		sun_light.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP)
	else:
		sun_light.look_at_from_position(Vector3.ZERO, Vector3(0.0, -1.0, 0.2), Vector3.UP)

	var sun_col := Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.58, 0.28), golden_t)
	if elev_deg < 0.0:
		sun_col = Color(0.24, 0.36, 0.62)
	sun_light.light_color = sun_col
	sun_light.light_energy = lerpf(0.0, 3.7, pow(day_t, 0.72))
	sun_light.shadow_enabled = elev_deg > 1.5

	var night_t := clampf((-elev_deg + 3.0) / 15.0, 0.0, 1.0)
	moon_light.light_energy = night_t * 0.52
	_sky_mat.energy_multiplier = lerpf(0.20, 1.38, day_t)
	_sky_mat.mie_coefficient = lerpf(0.0034, 0.0082, golden_t)
	_env.ambient_light_sky_contribution = lerpf(0.48, 0.88, day_t)
	_env.fog_light_color = sun_col.lerp(Color(0.58, 0.78, 0.98), 0.74)
	_env.fog_light_energy = lerpf(0.16, 0.92, day_t)

	var cloud_lit := sun_col.lerp(Color(0.14, 0.19, 0.30), night_t)
	var cloud_sh := Color(0.40, 0.50, 0.64).lerp(Color(0.92, 0.48, 0.30), golden_t * 0.45).lerp(Color(0.06, 0.08, 0.15), night_t)
	if _cloud_low_mat:
		_cloud_low_mat.set_shader_parameter("sun_dir", sun_dir)
		_cloud_low_mat.set_shader_parameter("cloud_lit_color", cloud_lit)
		_cloud_low_mat.set_shader_parameter("cloud_shadow_color", cloud_sh)
	if _cloud_high_mat:
		_cloud_high_mat.set_shader_parameter("sun_dir", sun_dir)
		_cloud_high_mat.set_shader_parameter("cloud_lit_color", cloud_lit)
		_cloud_high_mat.set_shader_parameter("cloud_shadow_color", cloud_sh)


func apply_quality(level: int) -> void:
	if _env == null or sun_light == null:
		return
	match level:
		GameState.QualityLevel.HIGH:
			get_viewport().msaa_3d = Viewport.MSAA_4X
			_env.volumetric_fog_enabled = true
			_env.ssao_enabled = true
			_env.glow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			cloud_low.visible = true
			cloud_high.visible = true
		GameState.QualityLevel.MEDIUM:
			get_viewport().msaa_3d = Viewport.MSAA_2X
			_env.volumetric_fog_enabled = false
			_env.ssao_enabled = false
			_env.glow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			cloud_low.visible = true
			cloud_high.visible = false
		GameState.QualityLevel.LOW:
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			_env.volumetric_fog_enabled = false
			_env.ssao_enabled = false
			_env.glow_enabled = false
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			cloud_low.visible = true
			cloud_high.visible = false


func get_sun_direction() -> Vector3:
	if sun_light:
		return -sun_light.global_transform.basis.z
	return Vector3(0.4, 0.5, 0.6).normalized()


func get_sun_color() -> Color:
	if sun_light:
		return sun_light.light_color
	return Color.WHITE
