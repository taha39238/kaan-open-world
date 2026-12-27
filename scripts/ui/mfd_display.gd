class_name MFDDisplay
extends Node

var _vp_left: SubViewport = null
var _vp_center: SubViewport = null
var _vp_right: SubViewport = null
var _draw_left: _MFDCanvas = null
var _draw_center: _MFDCanvas = null
var _draw_right: _MFDCanvas = null
var _aircraft: KaanAircraft = null
var _sweep_angle: float = 0.0


class _MFDCanvas extends Control:
	var panel_type: int = 0
	var telemetry: Dictionary = {}
	var kaan_pos: Vector3 = Vector3.ZERO
	var kaan_fwd: Vector3 = Vector3(0, 0, -1)
	var carrier_pos: Vector3 = Vector3.ZERO
	var airbase_pos: Vector3 = Vector3.ZERO
	var drones: Array = []
	var sweep: float = 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.014, 0.030, 0.038))
		var font := ThemeDB.fallback_font

		if panel_type == 0:
			# LEFT MFD: TACTICAL AESA RADAR
			var c := Vector2(w * 0.5, h * 0.55)
			var rad := minf(w, h) * 0.40
			var gcol := Color(0.20, 0.94, 0.65)
			for r_frac in [0.33, 0.66, 1.0]:
				draw_arc(c, rad * r_frac, 0.0, TAU, 40, Color(0.14, 0.58, 0.42, 0.50), 1.5)
			draw_line(c + Vector2(-rad, 0), c + Vector2(rad, 0), Color(0.14, 0.48, 0.36, 0.38), 1.0)
			draw_line(c + Vector2(0, -rad), c + Vector2(0, rad), Color(0.14, 0.48, 0.36, 0.38), 1.0)

			var sweep_dir := Vector2(sin(sweep), -cos(sweep))
			draw_line(c, c + sweep_dir * rad, Color(0.30, 1.0, 0.68, 0.85), 2.2)

			var hdg := deg_to_rad(float(telemetry.get("heading_deg", 0.0)))
			var max_range := 16000.0
			_plot_radar_blip(c, rad, max_range, hdg, carrier_pos, Color(0.32, 0.88, 1.0), 7.0, "TCG")
			_plot_radar_blip(c, rad, max_range, hdg, airbase_pos, Color(0.38, 0.96, 0.50), 6.0, "ÜS")
			var locked = telemetry.get("locked_target")
			for d in drones:
				if d is Node3D and is_instance_valid(d):
					var is_l: bool = (d == locked)
					_plot_radar_blip(c, rad, max_range, hdg, (d as Node3D).global_position, Color(1.0, 0.30, 0.24) if is_l else Color(1.0, 0.75, 0.22), 6.5 if is_l else 4.5, "KİLİT" if is_l else "")

			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(-6, 7), c + Vector2(6, 7)]), gcol)
			draw_string(font, Vector2(14, 24), "MURAD AESA · 16 KM", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, gcol)

		elif panel_type == 1:
			# CENTER MFD: PRIMARY FLIGHT DISPLAY (PFD)
			var cx := w * 0.5
			var cy := h * 0.52
			var pitch := float(telemetry.get("pitch_deg", 0.0))
			var roll := deg_to_rad(float(telemetry.get("roll_deg", 0.0)))
			draw_set_transform(Vector2(cx, cy), -roll, Vector2.ONE)
			var y_off := clampf(pitch * 3.0, -180.0, 180.0)
			draw_rect(Rect2(-w, -h + y_off, w * 2.0, h), Color(0.11, 0.34, 0.58))
			draw_rect(Rect2(-w, y_off, w * 2.0, h), Color(0.34, 0.22, 0.11))
			draw_line(Vector2(-w, y_off), Vector2(w, y_off), Color(0.95, 0.98, 1.0), 2.8)
			for p_mark in [-20, -10, 10, 20]:
				var py := y_off - float(p_mark) * 3.0
				draw_line(Vector2(-28, py), Vector2(28, py), Color(0.92, 0.95, 0.98, 0.75), 1.6)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			draw_line(Vector2(cx - 32, cy), Vector2(cx - 10, cy), Color(1.0, 0.85, 0.2), 3.4)
			draw_line(Vector2(cx + 10, cy), Vector2(cx + 32, cy), Color(1.0, 0.85, 0.2), 3.4)
			draw_circle(Vector2(cx, cy), 3.5, Color(1.0, 0.85, 0.2))

			draw_rect(Rect2(10, cy - 18, 86, 36), Color(0.02, 0.04, 0.05, 0.90))
			draw_rect(Rect2(10, cy - 18, 86, 36), Color(0.25, 0.85, 0.65, 0.6), false, 1.2)
			draw_string(font, Vector2(18, cy + 6), "%d KT" % int(telemetry.get("ias_knots", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.35, 1.0, 0.68))

			draw_rect(Rect2(w - 102, cy - 18, 92, 36), Color(0.02, 0.04, 0.05, 0.90))
			draw_rect(Rect2(w - 102, cy - 18, 92, 36), Color(0.25, 0.85, 0.65, 0.6), false, 1.2)
			draw_string(font, Vector2(w - 94, cy + 6), "%d M" % int(telemetry.get("alt_msl_m", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.35, 1.0, 0.68))
			draw_string(font, Vector2(cx - 42, 26), "BAŞ %03d°" % int(telemetry.get("heading_deg", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.92, 0.98, 0.95))

		else:
			# RIGHT MFD: ENGINES & STORES
			var gcol := Color(0.28, 0.95, 0.66)
			draw_string(font, Vector2(14, 24), "MOTOR & MÜHİMMAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, gcol)
			var rpm_pct := int(clampf(float(telemetry.get("engine_rpm", 0.0)) * 100.0, 0.0, 120.0))
			var ab := bool(telemetry.get("ab_active", false))
			var bar_col := Color(1.0, 0.58, 0.16) if ab else gcol
			for idx in range(2):
				var bx := 20.0 + float(idx) * 224.0
				draw_string(font, Vector2(bx, 62), "F110-%d: %d%%" % [idx + 1, rpm_pct], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, bar_col)
				draw_rect(Rect2(bx, 72, 196, 16), Color(0.09, 0.17, 0.18))
				draw_rect(Rect2(bx, 72, 196.0 * clampf(float(rpm_pct) / 120.0, 0.0, 1.0), 16), bar_col)

			var fuel := float(telemetry.get("fuel_pct", 100.0))
			draw_string(font, Vector2(20, 126), "DAHİLİ YAKIT: %.0f%%" % fuel, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.65, 0.92, 0.98))
			draw_rect(Rect2(20, 136, 420, 14), Color(0.09, 0.17, 0.18))
			draw_rect(Rect2(20, 136, 420.0 * (fuel / 100.0), 14), Color(0.28, 0.88, 0.96))

			var gd_cnt := int(telemetry.get("gokdogan_count", 6))
			var top_cnt := int(telemetry.get("cannon_ammo", 500))
			draw_string(font, Vector2(20, 192), "GÖKDOĞAN BVR: %d / 6" % gd_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.38, 1.0, 0.60))
			draw_string(font, Vector2(20, 224), "20MM DÖNER TOP: %d" % top_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.92, 0.95, 0.45))

			var gear_s := "AÇIK" if bool(telemetry.get("gear_down", false)) else "KAPALI"
			var knp_s := "AÇIK" if bool(telemetry.get("canopy_open", false)) else "KİLİTLİ"
			draw_string(font, Vector2(20, 276), "TAKIM: %s    KANOPİ: %s" % [gear_s, knp_s], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.74, 0.90, 0.88))

		draw_rect(Rect2(2, 2, w - 4, h - 4), Color(0.20, 0.68, 0.54, 0.72), false, 2.0)

	func _plot_radar_blip(c: Vector2, rad: float, max_rng: float, hdg_rad: float, wp: Vector3, col: Color, sz: float, lbl: String) -> void:
		var rel := Vector2(wp.x - kaan_pos.x, wp.z - kaan_pos.z)
		var rot := rel.rotated(-hdg_rad) / max_rng * rad
		if rot.length() > rad * 0.95:
			rot = rot.normalized() * (rad * 0.95)
		var p := c + rot
		draw_rect(Rect2(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz), col)
		if not lbl.is_empty():
			draw_string(ThemeDB.fallback_font, p + Vector2(8, 5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


func setup(kaan: KaanAircraft) -> void:
	_aircraft = kaan
	var pairs := [
		[0, kaan.mfd_left_mesh],
		[1, kaan.mfd_center_mesh],
		[2, kaan.mfd_right_mesh],
	]
	for item in pairs:
		var p_idx: int = item[0]
		var mesh_inst: MeshInstance3D = item[1]
		var vp := SubViewport.new()
		vp.size = Vector2i(480, 320)
		vp.disable_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)

		var canvas := _MFDCanvas.new()
		canvas.panel_type = p_idx
		canvas.custom_minimum_size = Vector2(480, 320)
		canvas.size = Vector2(480, 320)
		vp.add_child(canvas)

		if mesh_inst:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_texture = vp.get_texture()
			mat.uv1_scale = Vector3(1.0, -1.0, 1.0)
			mat.uv1_offset = Vector3(0.0, 1.0, 0.0)
			mesh_inst.material_override = mat

		if p_idx == 0:
			_vp_left = vp
			_draw_left = canvas
		elif p_idx == 1:
			_vp_center = vp
			_draw_center = canvas
		else:
			_vp_right = vp
			_draw_right = canvas


func _process(delta: float) -> void:
	if _aircraft == null:
		return
	_sweep_angle = fmod(_sweep_angle + delta * 2.2, TAU)
	var tel := _aircraft.get_flight_telemetry()
	var cr_p := Vector3.ZERO
	var ab_p := Vector3.ZERO
	if GameState.world_ref:
		if GameState.world_ref.tcg_anadolu:
			cr_p = GameState.world_ref.tcg_anadolu.global_position
		if GameState.world_ref.airbase:
			ab_p = GameState.world_ref.airbase.global_position
	var drones := get_tree().get_nodes_in_group("target_drones")

	for cv in [_draw_left, _draw_center, _draw_right]:
		if cv:
			cv.telemetry = tel
			cv.kaan_pos = _aircraft.global_position
			cv.carrier_pos = cr_p
			cv.airbase_pos = ab_p
			cv.drones = drones
			cv.sweep = _sweep_angle
			cv.queue_redraw()
