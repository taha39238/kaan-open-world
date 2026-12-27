class_name CloudField
extends Node3D

const CLOUD_CLUSTERS: int = 48
const PUFFS_PER_CLUSTER: int = 19
const TOTAL_PUFFS: int = CLOUD_CLUSTERS * PUFFS_PER_CLUSTER

var _mm_inst: MultiMeshInstance3D = null
var _mat: ShaderMaterial = null
var _wind_pos: Vector2 = Vector2.ZERO
var _clusters: Array[Dictionary] = []


func _ready() -> void:
	_build_clouds()
	_sync_from_atmosphere()


func _sync_from_atmosphere() -> void:
	var atmo: AtmosphereController = _find_atmosphere()
	if atmo:
		update_sun_params(
			atmo.get_sun_direction(),
			atmo.get_cloud_lit_color(),
			atmo.get_cloud_shadow_color(),
			atmo.get_horizon_color()
		)


func _find_atmosphere() -> AtmosphereController:
	var parent: Node = get_parent()
	if parent:
		var node: Node = parent.get_node_or_null("AtmosphereController")
		if node is AtmosphereController:
			return node as AtmosphereController
	return null


func _build_clouds() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)

	var sh := load("res://shaders/volumetric_cloud_puff.gdshader") as Shader
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("sun_dir", Vector3(0.4, 0.5, 0.6).normalized())
	_mat.set_shader_parameter("cloud_lit_color", Color(1.0, 0.97, 0.92))
	_mat.set_shader_parameter("cloud_shadow_color", Color(0.36, 0.46, 0.62))
	_mat.set_shader_parameter("horizon_color", Color(0.48, 0.66, 0.84))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = qm
	mm.instance_count = TOTAL_PUFFS

	var rng := RandomNumberGenerator.new()
	rng.seed = 48021

	_clusters.clear()
	var idx: int = 0
	for _c in range(CLOUD_CLUSTERS):
		var cx: float = rng.randf_range(-17500.0, 17500.0)
		var cz: float = rng.randf_range(-17500.0, 17500.0)
		# Massive flat-bottomed convective cumulus cloud banks across 1,450m .. 3,350m
		var cy: float = rng.randf_range(1450.0, 2750.0)
		var bank_span: float = rng.randf_range(1850.0, 3400.0)
		var bank_ang: float = rng.randf() * TAU
		var bank_dir := Vector2(cos(bank_ang), sin(bank_ang))
		var bank_perp := Vector2(-bank_dir.y, bank_dir.x)

		_clusters.append({
			"center": Vector3(cx, cy + 160.0, cz),
			"radius_xz": bank_span * 0.62,
			"half_h": 420.0,
		})

		for pi in range(PUFFS_PER_CLUSTER):
			# 10 overlapping base puffs forming a flat sheared condensation deck
			# 6 mid convective tower puffs, 3 sunlit cauliflower crown domes
			var tier_t: float
			var along: float
			var across: float
			var off_y: float
			var w: float
			var h: float
			if pi < 10:
				tier_t = rng.randf_range(0.08, 0.28)
				along = rng.randf_range(-bank_span * 0.48, bank_span * 0.48)
				across = rng.randf_range(-bank_span * 0.30, bank_span * 0.30)
				off_y = rng.randf_range(-35.0, 75.0)
				w = bank_span * rng.randf_range(0.46, 0.68)
				h = w * rng.randf_range(0.36, 0.48)
			elif pi < 16:
				tier_t = rng.randf_range(0.52, 0.72)
				along = rng.randf_range(-bank_span * 0.30, bank_span * 0.30)
				across = rng.randf_range(-bank_span * 0.20, bank_span * 0.20)
				off_y = rng.randf_range(135.0, 340.0)
				w = bank_span * rng.randf_range(0.38, 0.56)
				h = w * rng.randf_range(0.50, 0.68)
			else:
				tier_t = rng.randf_range(0.88, 1.0)
				along = rng.randf_range(-bank_span * 0.16, bank_span * 0.16)
				across = rng.randf_range(-bank_span * 0.12, bank_span * 0.12)
				off_y = rng.randf_range(330.0, 560.0)
				w = bank_span * rng.randf_range(0.30, 0.44)
				h = w * rng.randf_range(0.58, 0.76)

			var off_xz: Vector2 = bank_dir * along + bank_perp * across
			var b := Basis().scaled(Vector3(w, h, 1.0))
			var xf := Transform3D(b, Vector3(cx + off_xz.x, cy + off_y, cz + off_xz.y))
			mm.set_instance_transform(idx, xf)

			var tint_v: float = lerpf(0.88, 1.0, tier_t)
			var alpha_v: float = rng.randf_range(0.70, 0.88)
			mm.set_instance_color(idx, Color(tint_v, tint_v, tint_v, alpha_v))
			mm.set_instance_custom_data(idx, Color(
				rng.randf_range(0.1, 16.0),
				rng.randf_range(0.1, 16.0),
				tier_t,
				rng.randf_range(0.80, 0.98)
			))
			idx += 1

	_mm_inst = MultiMeshInstance3D.new()
	_mm_inst.name = "CumulusBanks3D"
	_mm_inst.multimesh = mm
	_mm_inst.material_override = _mat
	_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm_inst.custom_aabb = AABB(Vector3(-24000.0, -500.0, -24000.0), Vector3(48000.0, 6500.0, 48000.0))
	add_child(_mm_inst)


func update_sun_params(sun_dir: Vector3, lit_col: Color, sh_col: Color, horiz_col: Color) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("sun_dir", sun_dir)
	_mat.set_shader_parameter("cloud_lit_color", Vector3(lit_col.r, lit_col.g, lit_col.b))
	_mat.set_shader_parameter("cloud_shadow_color", Vector3(sh_col.r, sh_col.g, sh_col.b))
	_mat.set_shader_parameter("horizon_color", Vector3(horiz_col.r, horiz_col.g, horiz_col.b))


func get_cloud_immersion(world_pos: Vector3) -> float:
	if world_pos.y < 1050.0 or world_pos.y > 3950.0:
		return 0.0
	var offset: Vector3 = _mm_inst.position if _mm_inst else Vector3.ZERO
	var max_imm: float = 0.0
	for cl: Dictionary in _clusters:
		var c: Vector3 = (cl["center"] as Vector3) + offset
		var r_xz: float = float(cl["radius_xz"])
		var h_y: float = float(cl["half_h"])
		var dy: float = absf(world_pos.y - c.y) / h_y
		if dy >= 1.0:
			continue
		var dx: float = world_pos.x - c.x
		var dz: float = world_pos.z - c.z
		var d_xz: float = sqrt(dx * dx + dz * dz) / r_xz
		if d_xz >= 1.0:
			continue
		var ellip: float = sqrt(d_xz * d_xz + dy * dy)
		if ellip < 1.0:
			var imm: float = clampf(1.0 - smoothstep(0.22, 1.0, ellip), 0.0, 1.0)
			if imm > max_imm:
				max_imm = imm
	return max_imm


func _process(delta: float) -> void:
	if _mm_inst == null:
		return
	_wind_pos += Vector2(14.0, 6.0) * delta
	_mm_inst.position = Vector3(fmod(_wind_pos.x, 3000.0) - 1500.0, 0.0, fmod(_wind_pos.y, 3000.0) - 1500.0)
	if GameState.aircraft_ref and is_instance_valid(GameState.aircraft_ref):
		var target_imm: float = get_cloud_immersion((GameState.aircraft_ref as Node3D).global_position)
		GameState.cloud_immersion = lerpf(GameState.cloud_immersion, target_imm, clampf(delta * 4.5, 0.0, 1.0))
