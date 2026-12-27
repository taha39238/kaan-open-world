class_name TacticalMapUI
extends CanvasLayer

var _draw_ctrl: _MapCanvas = null
var _sat_tex: Texture2D = null
var _aircraft: KaanAircraft = null


class _MapCanvas extends Control:
	var sat_tex: Texture2D = null
	var aircraft: KaanAircraft = null

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.04, 0.05, 0.85))
		var map_size := minf(w, h) * 0.84
		var origin := Vector2((w - map_size) * 0.5, (h - map_size) * 0.5)
		var map_rect := Rect2(origin, Vector2(map_size, map_size))

		if sat_tex:
			draw_texture_rect(sat_tex, map_rect, false)
		draw_rect(map_rect, Color(0.25, 0.9, 0.55, 0.85), false, 2.5)

		var font := ThemeDB.fallback_font
		draw_string(font, origin + Vector2(10, -10), "TAKTİK HARİTA — ANTALYA / KEMER (32 × 32 KM)   [M] KAPAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.3, 0.98, 0.6))

		var ws := TurkeyTerrain.WORLD_SIZE
		var to_map := func(wp: Vector3) -> Vector2:
			var u := clampf((wp.x + ws * 0.5) / ws, 0.0, 1.0)
			var v := clampf((wp.z + ws * 0.5) / ws, 0.0, 1.0)
			return origin + Vector2(u * map_size, v * map_size)

		if GameState.world_ref:
			if GameState.world_ref.airbase:
				var ab_p: Vector2 = to_map.call(GameState.world_ref.airbase.global_position)
				draw_rect(Rect2(ab_p - Vector2(6, 12), Vector2(12, 24)), Color(0.25, 0.95, 0.45))
				draw_string(font, ab_p + Vector2(10, 4), "SARIYAR ÜS", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.35, 1.0, 0.55))
			if GameState.world_ref.tcg_anadolu:
				var cr_p: Vector2 = to_map.call(GameState.world_ref.tcg_anadolu.global_position)
				draw_rect(Rect2(cr_p - Vector2(7, 14), Vector2(14, 28)), Color(0.25, 0.82, 1.0))
				draw_string(font, cr_p + Vector2(10, 4), "TCG ANADOLU", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.35, 0.88, 1.0))
			if GameState.world_ref.scenery:
				var sc: WorldScenery = GameState.world_ref.scenery
				var lm_defs := [
					[sc.viaduct_pos, "VİYADÜK", Color(1.0, 0.65, 0.25)],
					[sc.marina_pos, "KEMER MARİNA", Color(0.45, 0.92, 0.95)],
					[sc.summit_pos, "TAHTALI RADAR", Color(0.95, 0.92, 0.85)],
				]
				for lm in lm_defs:
					var lp: Vector2 = to_map.call(lm[0])
					draw_rect(Rect2(lp - Vector2(5, 5), Vector2(10, 10)), lm[2])
					draw_string(font, lp + Vector2(9, 4), lm[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, lm[2])

		for d in get_tree().get_nodes_in_group("target_drones"):
			if d is Node3D and is_instance_valid(d):
				var dp: Vector2 = to_map.call((d as Node3D).global_position)
				draw_circle(dp, 5.0, Color(1.0, 0.28, 0.22))

		if aircraft and is_instance_valid(aircraft):
			var kp: Vector2 = to_map.call(aircraft.global_position)
			var fwd := -aircraft.global_transform.basis.z
			var dir2 := Vector2(fwd.x, fwd.z).normalized()
			var perp := Vector2(-dir2.y, dir2.x)
			var tri := PackedVector2Array([kp + dir2 * 13.0, kp - dir2 * 8.0 + perp * 7.0, kp - dir2 * 8.0 - perp * 7.0])
			draw_colored_polygon(tri, Color(1.0, 0.92, 0.22))
			draw_string(font, kp + Vector2(12, 4), "KAAN-02 (%d m)" % int(aircraft.global_position.y), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.95, 0.35))


func _ready() -> void:
	layer = 14
	visible = false
	_load_sat()
	_draw_ctrl = _MapCanvas.new()
	_draw_ctrl.sat_tex = _sat_tex
	_draw_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_draw_ctrl)


func bind_aircraft(kaan: KaanAircraft) -> void:
	_aircraft = kaan
	if _draw_ctrl:
		_draw_ctrl.aircraft = kaan


func _load_sat() -> void:
	var p := "res://assets/terrain/satellite_4k.jpg"
	if ResourceLoader.exists(p):
		_sat_tex = ResourceLoader.load(p)
	else:
		var img := Image.load_from_file(ProjectSettings.globalize_path(p))
		if img:
			_sat_tex = ImageTexture.create_from_image(img)
	if _draw_ctrl:
		_draw_ctrl.sat_tex = _sat_tex


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_paused or GameState.is_photo_mode:
		return
	if event.is_action_pressed("toggle_map"):
		GameState.is_map_open = not GameState.is_map_open
		visible = GameState.is_map_open
		GameState.sync_mouse_capture()
		if visible and _draw_ctrl:
			_draw_ctrl.queue_redraw()


func _process(_delta: float) -> void:
	if visible and _draw_ctrl:
		_draw_ctrl.queue_redraw()
