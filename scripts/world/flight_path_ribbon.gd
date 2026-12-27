class_name FlightPathRibbon
extends Node3D

const MAX_POINTS: int = 450

var _points: Array[Vector3] = []
var _imm: ImmediateMesh = null
var _mesh_inst: MeshInstance3D = null
var _mat: StandardMaterial3D = null
var _timer: float = 0.0
var _aircraft: KaanAircraft = null


func _ready() -> void:
	_imm = ImmediateMesh.new()
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.vertex_color_use_as_albedo = true

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "NightFlightRibbon"
	_mesh_inst.mesh = _imm
	_mesh_inst.material_override = _mat
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_inst)


func bind_aircraft(kaan: KaanAircraft) -> void:
	_aircraft = kaan


func clear_trail() -> void:
	_points.clear()
	_imm.clear_surfaces()


func _process(delta: float) -> void:
	if _aircraft == null:
		return
	var is_dusk_or_night := GameState.time_of_day_hours < 7.0 or GameState.time_of_day_hours > 17.5
	_mesh_inst.visible = GameState.show_night_ribbon and is_dusk_or_night

	if not GameState.is_paused and not GameState.is_photo_mode and not GameState.is_replay_mode:
		_timer += delta
		if _timer >= 0.35:
			_timer = 0.0
			var p := _aircraft.global_position
			if _points.is_empty() or p.distance_to(_points.back()) > 24.0:
				_points.append(p)
				if _points.size() > MAX_POINTS:
					_points.pop_front()
				if _mesh_inst.visible:
					_rebuild()
	if _mesh_inst.visible and _imm.get_surface_count() == 0 and _points.size() >= 2:
		_rebuild()


func _rebuild() -> void:
	_imm.clear_surfaces()
	if _points.size() < 2:
		return
	_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _points.size()
	for i in range(n):
		var frac := float(i) / float(n - 1)
		var col := Color(0.22, 0.72, 1.0, 0.10 + frac * 0.52)
		var p := _points[i]
		_imm.surface_set_color(col)
		_imm.surface_add_vertex(p - Vector3(0.0, 1.2, 0.0))
		_imm.surface_set_color(col)
		_imm.surface_add_vertex(p + Vector3(0.0, 1.2, 0.0))
	_imm.surface_end()
