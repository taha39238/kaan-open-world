class_name TacticalMapUI
extends CanvasLayer

var _draw_ctrl: _MapCanvas = null
var _sat_tex: Texture2D = null
var _aircraft: KaanAircraft = null


class _MapCanvas extends Control:
	var sat_tex: Texture2D = null
	var aircraft: KaanAircraft = null

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.015, 0.028, 0.038, 0.90))
		var map_size: float = minf(w, h) * 0.85
		var origin := Vector2((w - map_size) * 0.5, (h - map_size) * 0.5 + 10.0)
		var map_rect := Rect2(origin, Vector2(map_size, map_size))
		var font: Font = ThemeDB.fallback_font

		if sat_tex:
			draw_texture_rect(sat_tex, map_rect, false)
		draw_rect(map_rect, Color(0.26, 0.88, 0.62, 0.85), false, 2.2)

		# Subtle 4 km tactical coordinate grid overlay
		for gi: int in range(1, 8):
			var frac: float = float(gi) / 8.0
			var gx: float = origin.x + frac * map_size
			var gy: float = origin.y + frac * map_size
			draw_line(Vector2(gx, origin.y), Vector2(gx, origin.y + map_size), Color(0.32, 0.82, 0.72, 0.14), 1.0)
			draw_line(Vector2(origin.x, gy), Vector2(origin.x + map_size, gy), Color(0.32, 0.82, 0.72, 0.14), 1.0)

		var map_hint: String = "TAKTİK HARİTA — ANTALYA / KEMER (32 × 32 KM)   ·   [M / B] KAPAT" if (GameState.gamepad_connected or GameState.control_mode == GameState.ControlMode.GAMEPAD) else "TAKTİK HARİTA — ANTALYA / KEMER (32 × 32 KM)   ·   [M] KAPAT"
		draw_string(font, origin + Vector2(6.0, -12.0), map_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.34, 0.96, 0.66))

		var ws: float = TurkeyTerrain.WORLD_SIZE
		var to_map := func(wp: Vector3) -> Vector2:
			var u: float = clampf((wp.x + ws * 0.5) / ws, 0.0, 1.0)
			var v: float = clampf((wp.z + ws * 0.5) / ws, 0.0, 1.0)
			return origin + Vector2(u * map_size, v * map_size)

		var sc: WorldScenery = GameState.world_ref.scenery if (GameState.world_ref and GameState.world_ref.scenery) else null

		# 1. D400 Coastal Highway Path
		var d400_world: Array[Vector3] = _resolve_d400_path(sc)
		if d400_world.size() >= 2:
			var d400_pts := PackedVector2Array()
			for wp: Vector3 in d400_world:
				d400_pts.append(to_map.call(wp))
			draw_polyline(d400_pts, Color(0.08, 0.05, 0.02, 0.70), 4.2)
			draw_polyline(d400_pts, Color(0.98, 0.76, 0.24, 0.88), 2.0)
			var mid_p: Vector2 = d400_pts[d400_pts.size() / 2]
			draw_string(font, mid_p + Vector2(-98.0, -10.0), "D400 KARAYOLU", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.84, 0.34))

		# 2. All 6+ Landmarks & Naval Task Group
		if GameState.world_ref:
			if GameState.world_ref.airbase:
				var ab_p: Vector2 = to_map.call(GameState.world_ref.airbase.global_position)
				draw_rect(Rect2(ab_p - Vector2(5.0, 14.0), Vector2(10.0, 28.0)), Color(0.24, 0.96, 0.48))
				draw_string(font, ab_p + Vector2(10.0, 4.0), "1. SARIYAR ÜS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.40, 1.0, 0.58))

			if GameState.world_ref.tcg_anadolu:
				var cr_pos: Vector3 = GameState.world_ref.tcg_anadolu.global_position
				var cr_p: Vector2 = to_map.call(cr_pos)
				# Task group security perimeter ring
				draw_arc(cr_p, (1400.0 / ws) * map_size, 0.0, TAU, 36, Color(0.28, 0.82, 1.0, 0.42), 1.4)
				draw_rect(Rect2(cr_p - Vector2(6.0, 14.0), Vector2(12.0, 28.0)), Color(0.25, 0.86, 1.0))
				draw_string(font, cr_p + Vector2(12.0, 2.0), "2. TCG ANADOLU (L-400)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.45, 0.92, 1.0))

			if sc:
				# Escort Frigates in Naval Task Group
				for fi: int in range(sc.frigates.size()):
					var fr: Node3D = sc.frigates[fi]
					if is_instance_valid(fr):
						var fp: Vector2 = to_map.call(fr.global_position)
						draw_polyline(PackedVector2Array([
							fp + Vector2(0.0, -7.0), fp + Vector2(5.0, 0.0),
							fp + Vector2(0.0, 7.0), fp + Vector2(-5.0, 0.0), fp + Vector2(0.0, -7.0)
						]), Color(0.35, 0.85, 1.0), 1.8)
						draw_string(font, fp + Vector2(8.0, 4.0), "FİRKATEYN-%d" % (fi + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.45, 0.86, 0.98))

				var lm_defs: Array[Array] = [
					[sc.viaduct_pos, "3. KEMER VİYADÜĞÜ", Color(1.0, 0.68, 0.28), Vector2(10.0, 4.0)],
					[sc.marina_pos, "4. KEMER MARİNA", Color(0.45, 0.94, 0.96), Vector2(10.0, 4.0)],
					[sc.kemer_pos, "5. KEMER ŞEHİR", Color(0.95, 0.85, 0.55), Vector2(-108.0, 4.0)],
					[sc.summit_pos, "6. TAHTALI RADAR (2330m)", Color(0.96, 0.94, 0.88), Vector2(10.0, 4.0)],
				]
				for lm: Array in lm_defs:
					var lp: Vector2 = to_map.call(lm[0] as Vector3)
					var lc: Color = lm[2] as Color
					var l_off: Vector2 = lm[3] as Vector2
					draw_rect(Rect2(lp - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), lc)
					draw_string(font, lp + l_off, str(lm[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lc)

		# 3. Live Aggressors, Target Drones & Active Missiles with Heading Vectors
		var locked_n: Node3D = null
		if is_instance_valid(aircraft) and is_instance_valid(aircraft.locked_target):
			locked_n = aircraft.locked_target

		for d in get_tree().get_nodes_in_group("target_drones"):
			if is_instance_valid(d) and d is Node3D:
				var dn: Node3D = d as Node3D
				var dp: Vector2 = to_map.call(dn.global_position)
				var is_l: bool = (dn == locked_n)
				var d_col: Color = Color(1.0, 0.25, 0.22) if is_l else Color(1.0, 0.72, 0.22)
				var dfwd: Vector3 = -dn.global_transform.basis.z
				var d2 := Vector2(dfwd.x, dfwd.z).normalized()
				draw_line(dp, dp + d2 * 18.0, d_col, 1.8)
				draw_circle(dp, 5.0 if is_l else 4.0, d_col)
				if is_l:
					draw_arc(dp, 9.0, 0.0, TAU, 20, Color(1.0, 0.25, 0.22), 1.6)

		for ag in get_tree().get_nodes_in_group("aggressors"):
			if is_instance_valid(ag) and ag is Node3D:
				var an: Node3D = ag as Node3D
				var ap: Vector2 = to_map.call(an.global_position)
				var is_la: bool = (an == locked_n)
				var afwd: Vector3 = -an.global_transform.basis.z
				var a2 := Vector2(afwd.x, afwd.z).normalized()
				var aperp := Vector2(-a2.y, a2.x)
				var acol := Color(1.0, 0.24, 0.20)
				draw_line(ap, ap + a2 * 22.0, acol, 2.0)
				draw_colored_polygon(PackedVector2Array([
					ap + a2 * 10.0, ap - a2 * 6.0 + aperp * 6.0, ap - a2 * 6.0 - aperp * 6.0
				]), acol)
				if is_la:
					draw_arc(ap, 11.0, 0.0, TAU, 20, Color(1.0, 0.85, 0.25), 1.8)
				draw_string(font, ap + Vector2(10.0, 4.0), "SALDIRGAN (%dm)" % int(an.global_position.y), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, acol)

		for ms in GameState.active_enemy_missiles:
			if is_instance_valid(ms) and ms is Node3D:
				var mp: Vector2 = to_map.call((ms as Node3D).global_position)
				draw_circle(mp, 3.5, Color(1.0, 0.20, 0.20))

		# 4. KAAN Heading Cone & Aircraft Symbol
		if aircraft and is_instance_valid(aircraft):
			var kp: Vector2 = to_map.call(aircraft.global_position)
			var fwd: Vector3 = -aircraft.global_transform.basis.z
			var dir2 := Vector2(fwd.x, fwd.z).normalized()
			if dir2.length_squared() < 0.01:
				dir2 = Vector2(0.0, -1.0)
			var perp := Vector2(-dir2.y, dir2.x)

			# Radar / Heading Scan Cone (±42 deg, ~8.5 km range)
			var cone_len: float = (8500.0 / ws) * map_size
			var cone_ang: float = deg_to_rad(42.0)
			var cone_pts := PackedVector2Array([kp])
			for ci: int in range(13):
				var a: float = lerpf(-cone_ang, cone_ang, float(ci) / 12.0)
				cone_pts.append(kp + dir2.rotated(a) * cone_len)
			draw_colored_polygon(cone_pts, Color(0.28, 0.92, 0.78, 0.14))
			draw_line(kp, kp + dir2.rotated(-cone_ang) * cone_len, Color(0.38, 0.96, 0.82, 0.45), 1.2)
			draw_line(kp, kp + dir2.rotated(cone_ang) * cone_len, Color(0.38, 0.96, 0.82, 0.45), 1.2)
			draw_line(kp, kp + dir2 * cone_len * 1.15, Color(1.0, 0.92, 0.35, 0.35), 1.0)

			var tri := PackedVector2Array([
				kp + dir2 * 14.0,
				kp - dir2 * 8.0 + perp * 8.0,
				kp - dir2 * 4.0,
				kp - dir2 * 8.0 - perp * 8.0,
			])
			draw_colored_polygon(tri, Color(1.0, 0.92, 0.22))
			draw_string(font, kp + Vector2(14.0, 4.0), "KAAN-02 (%d m · %d KT)" % [int(aircraft.global_position.y), int(round(aircraft.ias_mps * 1.94384))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.95, 0.35))

		# Compact Legend Box (bottom-left inside map)
		var lx: float = origin.x + 14.0
		var ly: float = origin.y + map_size - 108.0
		draw_rect(Rect2(lx, ly, 198.0, 96.0), Color(0.02, 0.04, 0.06, 0.78))
		draw_rect(Rect2(lx, ly, 198.0, 96.0), Color(0.28, 0.72, 0.65, 0.55), false, 1.0)
		var leg: Array[Array] = [
			["KAAN-02 & Tarama Konisi", Color(1.0, 0.92, 0.22)],
			["Donanma Görev Grubu", Color(0.35, 0.86, 1.0)],
			["D400 Kıyı Karayolu", Color(0.98, 0.76, 0.24)],
			["Hedef Dron / Saldırgan", Color(1.0, 0.36, 0.26)],
		]
		for li: int in range(leg.size()):
			var row_y: float = ly + 20.0 + float(li) * 20.0
			draw_rect(Rect2(lx + 10.0, row_y - 8.0, 10.0, 10.0), leg[li][1] as Color)
			draw_string(font, Vector2(lx + 26.0, row_y + 1.0), str(leg[li][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.88, 0.94, 0.96))

	func _resolve_d400_path(sc: WorldScenery) -> Array[Vector3]:
		if GameState.world_ref:
			var w_pts: Variant = GameState.world_ref.get("d400_waypoints")
			if w_pts is Array and not (w_pts as Array).is_empty():
				var out_w: Array[Vector3] = []
				for p in (w_pts as Array):
					if p is Vector3:
						out_w.append(p as Vector3)
				if out_w.size() >= 2:
					return out_w
		if sc:
			var s_pts: Variant = sc.get("d400_points")
			if s_pts is Array and not (s_pts as Array).is_empty():
				var out_s: Array[Vector3] = []
				for p in (s_pts as Array):
					if p is Vector3:
						out_s.append(p as Vector3)
				if out_s.size() >= 2:
					return out_s

		var vd: Vector3 = sc.viaduct_pos if sc else Vector3(2937.5, 0.0, 1875.0)
		var km: Vector3 = sc.kemer_pos if sc else Vector3(2875.0, 6.8, -2375.0)
		var ab: Vector3 = GameState.world_ref.airbase.global_position if (GameState.world_ref and GameState.world_ref.airbase) else Vector3(-906.25, 14.0, 6750.0)
		return [
			Vector3(2150.0, 0.0, -15400.0),
			Vector3(1650.0, 0.0, -12200.0),
			Vector3(1450.0, 0.0, -8600.0),
			Vector3(1650.0, 0.0, -5200.0),
			Vector3(km.x - 320.0, 0.0, km.z),
			Vector3(vd.x - 280.0, 0.0, 200.0),
			vd,
			Vector3(vd.x - 1150.0, 0.0, 3800.0),
			Vector3(ab.x - 340.0, 0.0, ab.z - 400.0),
			Vector3(ab.x - 520.0, 0.0, ab.z + 2200.0),
			Vector3(-3400.0, 0.0, 11800.0),
			Vector3(-5600.0, 0.0, 15400.0),
		]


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
	var p: String = "res://assets/terrain/satellite_4k.jpg"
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
	if visible and (event.is_action_pressed("toggle_map") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_pause") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B)):
		GameState.is_map_open = false
		visible = false
		GameState.sync_mouse_capture()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_map"):
		GameState.is_map_open = true
		visible = true
		GameState.sync_mouse_capture()
		if _draw_ctrl:
			_draw_ctrl.queue_redraw()


func _process(_delta: float) -> void:
	if visible and _draw_ctrl:
		_draw_ctrl.queue_redraw()
