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
		draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.05, 0.045))
		var font := ThemeDB.fallback_font

		if panel_type == 0:
			# LEFT MFD: TACTICAL RADAR
			var c := Vector2(w * 0.5, h * 0.54)
			var rad := minf(w, h) * 0.42
			var gcol := Color(0.18, 0.92, 0.55)
			for r_frac in [0.33, 0.66, 1.0]:
				draw_arc(c, rad * r_frac, 0.0, TAU, 36, Color(0.12, 0.55, 0.35, 0.55), 1.5)
			draw_line(c + Vector2(-rad, 0), c + Vector2(rad, 0), Color(0.12, 0.45, 0.3, 0.4), 1.0)
			draw_line(c + Vector2(0, -rad), c + Vector2(0, rad), Color(0.12, 0.45, 0.3, 0.4), 1.0)

			var sweep_dir := Vector2(sin(sweep), -cos(sweep))
			draw_line(c, c + sweep_dir * rad, Color(0.25, 1.0, 0.6, 0.85), 2.0)

			# Plot relative to KAAN heading
			var hdg := deg_to_rad(float(telemetry.get("heading_deg", 0.0)))
			var max_range := 16000.0
			_plot_radar_blip(c, rad, max_range, hdg, carrier_pos, Color(0.25, 0.85, 1.0), 6.0, "TCG")
			_plot_radar_blip(c, rad, max_range, hdg, airbase_pos, Color(0.35, 0.95, 0.45), 5.0, "ÜS")
			var locked = telemetry.get("locked_target")
			for d in drones:
				if d is Node3D and is_instance_valid(d):
					var is_l: bool = (d == locked)
					_plot_radar_blip(c, rad, max_range, hdg, (d as Node3D).global_position, Color(1.0, 0.28, 0.22) if is_l else Color(1.0, 0.72, 0.2), 5.5 if is_l else 4.0, "KİLİT" if is_l else "")

			# Center KAAN triangle
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(-5, 6), c + Vector2(5, 6)]), gcol)
			draw_string(font, Vector2(10, 20), "RADAR · 16 KM", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, gcol)

		elif panel_type == 1:
			# CENTER MFD: PRIMARY FLIGHT DISPLAY (PFD)
			var cx := w * 0.5
			var cy := h * 0.5
			var pitch := float(telemetry.get("pitch_deg", 0.0))
			var roll := deg_to_rad(float(telemetry.get("roll_deg", 0.0)))
			draw_set_transform(Vector2(cx, cy), -roll, Vector2.ONE)
			var y_off := clampf(pitch * 2.4, -140.0, 140.0)
			draw_rect(Rect2(-w, -h + y_off, w * 2.0, h), Color(0.10, 0.30, 0.52))
			draw_rect(Rect2(-w, y_off, w * 2.0, h), Color(0.32, 0.20, 0.10))
			draw_line(Vector2(-w, y_off), Vector2(w, y_off), Color(0.95, 0.98, 1.0), 2.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# Aircraft boresight symbol
			draw_line(Vector2(cx - 26, cy), Vector2(cx - 8, cy), Color(1.0, 0.85, 0.2), 3.0)
			draw_line(Vector2(cx + 8, cy), Vector2(cx + 26, cy), Color(1.0, 0.85, 0.2), 3.0)
			draw_circle(Vector2(cx, cy), 3.0, Color(1.0, 0.85, 0.2))

			# Side digital boxes
			draw_rect(Rect2(6, cy - 16, 66, 32), Color(0.02, 0.05, 0.05, 0.88))
			draw_string(font, Vector2(12, cy + 5), "%d KT" % int(telemetry.get("ias_knots", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 1.0, 0.6))
			draw_rect(Rect2(w - 78, cy - 16, 72, 32), Color(0.02, 0.05, 0.05, 0.88))
			draw_string(font, Vector2(w - 72, cy + 5), "%d M" % int(telemetry.get("alt_msl_m", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 1.0, 0.6))
			draw_string(font, Vector2(cx - 32, 22), "BAŞ %03d°" % int(telemetry.get("heading_deg", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.98, 0.9))

		else:
			# RIGHT MFD: ENGINES & STORES
			var gcol := Color(0.24, 0.95, 0.58)
			draw_string(font, Vector2(12, 22), "MOTOR & MÜHİMMAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, gcol)
			var rpm_pct := int(clampf(float(telemetry.get("engine_rpm", 0.0)) * 100.0, 0.0, 120.0))
			var ab := bool(telemetry.get("ab_active", false))
			var bar_col := Color(1.0, 0.58, 0.16) if ab else gcol
			for idx in range(2):
				var bx := 18.0 + float(idx) * 165.0
				draw_string(font, Vector2(bx, 50), "TF-%d: %d%%" % [idx + 1, rpm_pct], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, bar_col)
				draw_rect(Rect2(bx, 58, 140, 14), Color(0.1, 0.2, 0.16))
				draw_rect(Rect2(bx, 58, 140.0 * clampf(float(rpm_pct) / 120.0, 0.0, 1.0), 14), bar_col)

			var fuel := float(telemetry.get("fuel_pct", 100.0))
			draw_string(font, Vector2(18, 102), "YAKIT: %.0f%%" % fuel, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, gcol)
			draw_rect(Rect2(18, 110, 310, 12), Color(0.1, 0.2, 0.16))
			draw_rect(Rect2(18, 110, 310.0 * (fuel / 100.0), 12), Color(0.25, 0.88, 0.95))

			var gd_cnt := int(telemetry.get("gokdogan_count", 6))
			var top_cnt := int(telemetry.get("cannon_ammo", 500))
			draw_string(font, Vector2(18, 152), "GÖKDOĞAN BVR: %d / 6" % gd_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.35, 1.0, 0.55))
			draw_string(font, Vector2(18, 178), "20MM DÖNER TOP: %d" % top_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.85, 0.95, 0.45))

			var gear_s := "AÇIK" if bool(telemetry.get("gear_down", false)) else "KAPALI"
			var knp_s := "AÇIK" if bool(telemetry.get("canopy_open", false)) else "KİLİTLİ"
			draw_string(font, Vector2(18, 214), "TAKIM: %s   KANOPİ: %s" % [gear_s, knp_s], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.9, 0.85))

		# Crisp border
		draw_rect(Rect2(1, 1, w - 2, h - 2), Color(0.16, 0.58, 0.42), false, 2.0)

	func _plot_radar_blip(c: Vector2, rad: float, max_rng: float, hdg_rad: float, wp: Vector3, col: Color, sz: float, lbl: String) -> void:
		var rel := Vector2(wp.x - kaan_pos.x, wp.z - kaan_pos.z)
		var rot := rel.rotated(-hdg_rad) / max_rng * rad
		if rot.length() > rad * 0.95:
			rot = rot.normalized() * (rad * 0.95)
		var p := c + rot
		draw_rect(Rect2(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz), col)
		if not lbl.is_empty():
			draw_string(ThemeDB.fallback_font, p + Vector2(6, 4), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)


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
		vp.size = Vector2i(360, 240)
		vp.disable_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)

		var canvas := _MFDCanvas.new()
		canvas.panel_type = p_idx
		canvas.custom_minimum_size = Vector2(360, 240)
		canvas.size = Vector2(360, 240)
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
