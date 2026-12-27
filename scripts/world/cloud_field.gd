class_name CloudField
extends Node3D

const CLOUD_CLUSTERS: int = 125
const PUFFS_PER_CLUSTER: int = 5
const TOTAL_PUFFS: int = CLOUD_CLUSTERS * PUFFS_PER_CLUSTER

var _mm_inst: MultiMeshInstance3D = null
var _mat: StandardMaterial3D = null
var _wind_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	_build_clouds()
	_update_tint(GameState.time_of_day_hours)
	GameState.time_of_day_changed.connect(_update_tint)


func _make_cloud_puff_tex() -> ImageTexture:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	for y in range(sz):
		for x in range(sz):
			var p := Vector2(x, y) - center
			var d := p.length() / (sz * 0.46)
			# Soft undulating billow silhouette
			var lobe := 0.10 * sin(p.x * 0.14 + 0.5) * cos(p.y * 0.13 - 0.4) + 0.06 * sin((p.x + p.y) * 0.22)
			var dd := maxf(0.0, d - lobe)
			var a := exp(-dd * dd * 2.8) * clampf(1.0 - smoothstep(0.55, 1.0, dd), 0.0, 1.0)
			# Brighter top, softer lower edge baked lightly into luminance
			var lit_y := clampf(0.88 - (float(y) / float(sz)) * 0.20, 0.65, 1.0)
			img.set_pixel(x, y, Color(lit_y, lit_y, lit_y, clampf(a * 0.90, 0.0, 0.92)))
	return ImageTexture.create_from_image(img)


func _build_clouds() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)

	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat.billboard_keep_scale = true
	_mat.vertex_color_use_as_albedo = true
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.albedo_texture = _make_cloud_puff_tex()
	_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.90)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = qm
	mm.instance_count = TOTAL_PUFFS

	var rng := RandomNumberGenerator.new()
	rng.seed = 48021

	var idx := 0
	for _c in range(CLOUD_CLUSTERS):
		var cx := rng.randf_range(-14500.0, 14500.0)
		var cz := rng.randf_range(-14500.0, 14500.0)
		var cy := rng.randf_range(1750.0, 3450.0)
		var base_span := rng.randf_range(680.0, 1350.0)
		for pi in range(PUFFS_PER_CLUSTER):
			var off_x := rng.randf_range(-base_span * 0.6, base_span * 0.6)
			var off_z := rng.randf_range(-base_span * 0.55, base_span * 0.55)
			var off_y := rng.randf_range(-110.0, 160.0)
			var w := base_span * rng.randf_range(0.85, 1.35)
			var h := w * rng.randf_range(0.45, 0.68)

			var b := Basis().scaled(Vector3(w, h, 1.0))
			var xf := Transform3D(b, Vector3(cx + off_x, cy + off_y, cz + off_z))
			mm.set_instance_transform(idx, xf)

			# Upper puffs brighter sunlit white, lower puffs gentle blue-grey shadow
			var top_t := clampf((off_y + 110.0) / 270.0, 0.0, 1.0)
			var col := Color(0.76, 0.82, 0.92, 0.78).lerp(Color(1.0, 0.99, 0.97, 0.88), top_t)
			mm.set_instance_color(idx, col)
			idx += 1

	_mm_inst = MultiMeshInstance3D.new()
	_mm_inst.name = "CumulusBanks3D"
	_mm_inst.multimesh = mm
	_mm_inst.material_override = _mat
	_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm_inst)


func _update_tint(hours: float) -> void:
	if _mat == null:
		return
	var day_angle := ((hours - 6.0) / 24.0) * TAU
	var elev_deg := rad_to_deg(asin(clampf(sin(day_angle) * 0.88, -0.95, 0.95)))
	var day_t := clampf((elev_deg + 4.0) / 28.0, 0.0, 1.0)
	var golden_t := clampf(1.0 - absf(elev_deg - 7.5) / 15.0, 0.0, 1.0) * smoothstep(-5.0, 2.0, elev_deg)
	var night_t := clampf((-elev_deg + 3.0) / 15.0, 0.0, 1.0)

	var c := Color(1.0, 0.99, 0.97).lerp(Color(1.0, 0.68, 0.42), golden_t * 0.85).lerp(Color(0.16, 0.21, 0.34), night_t)
	_mat.albedo_color = Color(c.r, c.g, c.b, lerpf(0.62, 0.94, day_t))


func _process(delta: float) -> void:
	if _mm_inst == null:
		return
	_wind_pos += Vector2(14.0, 6.0) * delta
	_mm_inst.position = Vector3(fmod(_wind_pos.x, 3000.0) - 1500.0, 0.0, fmod(_wind_pos.y, 3000.0) - 1500.0)
