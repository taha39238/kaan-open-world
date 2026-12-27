class_name MFDDisplay
extends Node

const MFD_W: int = 960
const MFD_H: int = 640

var _vp_left: SubViewport = null
var _vp_center: SubViewport = null
var _vp_right: SubViewport = null
var _draw_left: _MFDCanvas = null
var _draw_center: _MFDCanvas = null
var _draw_right: _MFDCanvas = null
var _aircraft: KaanAircraft = null
var _sweep_angle: float = 0.0
var _terrain_points: Array[Dictionary] = []
var _terrain_baked: bool = false
var _cockpit_active: bool = false
var _has_explicit_active: bool = false


class _MFDCanvas extends Control:
	var panel_type: int = 0
	var telemetry: Dictionary = {}
	var kaan_pos: Vector3 = Vector3.ZERO
	var carrier_pos: Vector3 = Vector3.ZERO
	var airbase_pos: Vector3 = Vector3.ZERO
	var viaduct_pos: Vector3 = Vector3.ZERO
	var frigates: Array[Node3D] = []
	var drones: Array = []
	var aggressors: Array = []
	var terrain_points: Array[Dictionary] = []
	var sweep: float = 0.0

	const COL_BG := Color(0.012, 0.024, 0.032)
	const COL_BEZEL := Color(0.18, 0.62, 0.54, 0.85)
	const COL_OSB_BG := Color(0.04, 0.09, 0.12, 0.94)
	const COL_GREEN := Color(0.24, 0.96, 0.64)
	const COL_CYAN := Color(0.46, 0.92, 1.0)
	const COL_AMBER := Color(1.0, 0.78, 0.24)
	const COL_RED := Color(1.0, 0.28, 0.24)

	const MARGIN_L: float = 88.0
	const MARGIN_R: float = 88.0
	const MARGIN_T: float = 46.0
	const MARGIN_B: float = 98.0  # Clears 3D physical bezel buttons at bottom of WAD!

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var font: Font = ThemeDB.fallback_font
		draw_rect(Rect2(0.0, 0.0, w, h), COL_BG)

		if panel_type == 0:
			_draw_left_aesa(font, w, h)
			_draw_osb_frame(font, w, h,
				["AESA", "SAR", "RWR", "HARİTA", "MENZİL"],
				["32KM", "MOD", "TEMİZ", "KİLİT", "TWS"],
				["GÖK", "BOZ", "20MM", "FLR"],
				["İFF", "DTL", "OTO", "TEST"], 0)
		elif panel_type == 1:
			_draw_center_pfd_hsi(font, w, h)
			_draw_osb_frame(font, w, h,
				["PFD", "HSI", "ILS", "HUD", "VERİ"],
				["BARO", "RAD", "YEDEK", "TRİM", "SIFIR"],
				["IAS", "MACH", "G", "AOA"],
				["İRT", "VS", "BAŞ", "YAK"], 0)
		else:
			_draw_right_eicas_stores(font, w, h)
			_draw_osb_frame(font, w, h,
				["SİLAH", "F110", "YAKIT", "HASAR", "TAKIM"],
				["MÜH", "OTO", "TEST", "BİLGİ", "SIFIR"],
				["GÖK", "BOZ", "TOP", "FLR"],
				["SOL", "SAĞ", "HİD", "ELK"], 0)

		draw_rect(Rect2(2.0, 2.0, w - 4.0, h - 4.0), COL_BEZEL, false, 2.5)

	func _draw_osb_frame(font: Font, w: float, h: float, top_k: Array[String], bot_k: Array[String], left_k: Array[String], right_k: Array[String], active_top: int) -> void:
		draw_rect(Rect2(MARGIN_L, MARGIN_T, w - MARGIN_L - MARGIN_R, h - MARGIN_T - MARGIN_B), Color(0.16, 0.48, 0.42, 0.50), false, 1.5)

		var top_span: float = (w - 200.0) / float(maxi(1, top_k.size()))
		for i: int in range(top_k.size()):
			var bw: float = 114.0
			var bx: float = 100.0 + float(i) * top_span + (top_span - bw) * 0.5
			var is_act: bool = (i == active_top)
			draw_rect(Rect2(bx, 8.0, bw, 32.0), Color(0.12, 0.40, 0.36, 0.90) if is_act else COL_OSB_BG)
			draw_rect(Rect2(bx, 8.0, bw, 32.0), COL_CYAN if is_act else Color(0.24, 0.58, 0.52, 0.65), false, 1.5)
			draw_string(font, Vector2(bx + 4.0, 30.0), top_k[i], HORIZONTAL_ALIGNMENT_CENTER, int(bw - 8.0), 19, COL_CYAN if is_act else Color(0.80, 0.92, 0.90))

		# Bottom OSB row placed at y = h - 92..h - 60 so 3D physical bezel cubes never overlap it!
		var bot_y: float = h - 92.0
		var bot_span: float = (w - 200.0) / float(maxi(1, bot_k.size()))
		for i: int in range(bot_k.size()):
			var bw: float = 114.0
			var bx: float = 100.0 + float(i) * bot_span + (bot_span - bw) * 0.5
			draw_rect(Rect2(bx, bot_y, bw, 32.0), COL_OSB_BG)
			draw_rect(Rect2(bx, bot_y, bw, 32.0), Color(0.24, 0.58, 0.52, 0.65), false, 1.5)
			draw_string(font, Vector2(bx + 4.0, bot_y + 22.0), bot_k[i], HORIZONTAL_ALIGNMENT_CENTER, int(bw - 8.0), 19, Color(0.80, 0.92, 0.90))

		var side_top: float = MARGIN_T + 14.0
		var side_h: float = h - MARGIN_T - MARGIN_B - 28.0
		var side_span: float = side_h / float(maxi(1, left_k.size()))
		for i: int in range(left_k.size()):
			var by: float = side_top + float(i) * side_span + (side_span - 44.0) * 0.5
			draw_rect(Rect2(8.0, by, 72.0, 44.0), COL_OSB_BG)
			draw_rect(Rect2(8.0, by, 72.0, 44.0), Color(0.24, 0.58, 0.52, 0.65), false, 1.5)
			draw_string(font, Vector2(10.0, by + 28.0), left_k[i], HORIZONTAL_ALIGNMENT_CENTER, 68, 18, Color(0.80, 0.92, 0.90))

		for i: int in range(right_k.size()):
			var by: float = side_top + float(i) * side_span + (side_span - 44.0) * 0.5
			draw_rect(Rect2(w - 80.0, by, 72.0, 44.0), COL_OSB_BG)
			draw_rect(Rect2(w - 80.0, by, 72.0, 44.0), Color(0.24, 0.58, 0.52, 0.65), false, 1.5)
			draw_string(font, Vector2(w - 78.0, by + 28.0), right_k[i], HORIZONTAL_ALIGNMENT_CENTER, 68, 18, Color(0.80, 0.92, 0.90))

	func _draw_left_aesa(font: Font, w: float, h: float) -> void:
		var c := Vector2(w * 0.5, 314.0)
		var rad: float = 204.0
		var max_range: float = 32000.0
		var hdg: float = deg_to_rad(float(telemetry.get("heading_deg", 0.0)))

		for pt: Dictionary in terrain_points:
			var wp: Vector2 = pt["xz"] as Vector2
			var rel := Vector2(wp.x - kaan_pos.x, wp.y - kaan_pos.z)
			var rot: Vector2 = rel.rotated(-hdg) / max_range * rad
			if rot.length() < rad * 0.96:
				var p: Vector2 = c + rot
				var kind: int = int(pt["kind"])
				if kind == 0:
					draw_rect(Rect2(p.x - 2.2, p.y - 2.2, 4.4, 4.4), Color(0.24, 0.84, 0.74, 0.70))
				else:
					draw_rect(Rect2(p.x - 1.6, p.y - 1.6, 3.2, 3.2), Color(0.36, 0.58, 0.28, 0.45))

		for r_info: Array in [[0.125, "4"], [0.25, "8"], [0.50, "16"], [1.0, "32 km"]]:
			var rr: float = rad * float(r_info[0])
			draw_arc(c, rr, 0.0, TAU, 48, Color(0.18, 0.58, 0.46, 0.55), 1.5)
			var lbl_p: Vector2 = c + Vector2(rr * 0.707 + 4.0, -rr * 0.707 + 5.0)
			draw_string(font, lbl_p, str(r_info[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.40, 0.88, 0.70, 0.86))

		draw_line(c + Vector2(-rad, 0.0), c + Vector2(rad, 0.0), Color(0.16, 0.48, 0.38, 0.40), 1.2)
		draw_line(c + Vector2(0.0, -rad), c + Vector2(0.0, rad), Color(0.16, 0.48, 0.38, 0.40), 1.2)

		var cone_rad: float = deg_to_rad(60.0)
		draw_line(c, c + Vector2(-sin(cone_rad), -cos(cone_rad)) * rad, Color(0.24, 0.88, 0.62, 0.50), 1.6)
		draw_line(c, c + Vector2(sin(cone_rad), -cos(cone_rad)) * rad, Color(0.24, 0.88, 0.62, 0.50), 1.6)
		var beam_ang: float = sin(sweep * 1.4) * cone_rad
		var w0: Vector2 = c + Vector2(sin(beam_ang - 0.14), -cos(beam_ang - 0.14)) * rad
		var w1: Vector2 = c + Vector2(sin(beam_ang), -cos(beam_ang)) * rad
		draw_colored_polygon(PackedVector2Array([c, w0, w1]), Color(0.22, 0.96, 0.66, 0.18))
		draw_line(c, w1, Color(0.32, 1.0, 0.70, 0.88), 2.5)

		var rwr_active: bool = bool(telemetry.get("rwr_threat", false)) or not GameState.active_enemy_missiles.is_empty()
		if rwr_active:
			draw_arc(c, rad + 10.0, 0.0, TAU, 56, Color(1.0, 0.25, 0.22, 0.80), 2.5)
			var brg_d: float = float(telemetry.get("rwr_bearing_deg", 0.0))
			var rel_r: float = deg_to_rad(brg_d) - hdg - PI * 0.5
			draw_arc(c, rad + 10.0, rel_r - 0.25, rel_r + 0.25, 16, COL_RED, 5.5)

		_plot_radar_symbol(font, c, rad, max_range, hdg, airbase_pos, COL_GREEN, 9.0, "ÜS", true)
		_plot_radar_symbol(font, c, rad, max_range, hdg, carrier_pos, COL_CYAN, 10.0, "TCG", true)
		if viaduct_pos != Vector3.ZERO:
			_plot_radar_symbol(font, c, rad, max_range, hdg, viaduct_pos, Color(0.75, 0.72, 0.52, 0.75), 6.0, "VİY", false)
		for fr: Node3D in frigates:
			if is_instance_valid(fr):
				_plot_radar_symbol(font, c, rad, max_range, hdg, fr.global_position, Color(0.38, 0.84, 0.98, 0.88), 7.0, "FRK", false)

		var locked_n: Node3D = CockpitHUD._valid_node3d(telemetry.get("locked_target"))
		var contact_count: int = 0

		for grp_name: String in ["target_drones", "aggressors"]:
			var grp_col: Color = COL_AMBER if grp_name == "target_drones" else COL_RED
			for d in get_tree().get_nodes_in_group(grp_name):
				var dn: Node3D = CockpitHUD._valid_node3d(d)
				if dn:
					contact_count += 1
					var is_l: bool = (dn == locked_n)
					var col: Color = COL_RED if is_l else grp_col
					var p: Vector2 = _plot_radar_symbol(font, c, rad, max_range, hdg, dn.global_position, col, 9.5 if is_l else 6.5, "KİLİT" if is_l else "", is_l)
					var t_fwd: Vector3 = -dn.global_transform.basis.z
					var lead_v: Vector2 = Vector2(t_fwd.x, t_fwd.z).rotated(-hdg).normalized() * 18.0
					draw_line(p, p + lead_v, col, 2.0)
					if is_l:
						draw_line(c, p, Color(1.0, 0.30, 0.25, 0.48), 1.6)

		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0.0, -13.0),
			c + Vector2(-9.0, 10.0),
			c + Vector2(0.0, 5.0),
			c + Vector2(9.0, 10.0),
		]), COL_GREEN)

		draw_string(font, Vector2(104.0, 74.0), "MURAD AESA · TAKTİK DURUM", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COL_GREEN)
		if locked_n:
			var d_km: float = kaan_pos.distance_to(locked_n.global_position) / 1000.0
			var l_pct: int = int(round(float(telemetry.get("lock_progress", 0.0)) * 100.0))
			draw_string(font, Vector2(610.0, 74.0), "KİLİT: %.1f KM (%d%%)" % [d_km, l_pct], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, COL_RED)
		else:
			draw_string(font, Vector2(610.0, 74.0), "TEMAS: %d  ·  32 KM" % contact_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, COL_CYAN)

		if rwr_active:
			draw_string(font, Vector2(104.0, h - 108.0), "⚠ RWR: FÜZE TEHDİDİ", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COL_RED)

	func _plot_radar_symbol(font: Font, c: Vector2, rad: float, max_rng: float, hdg_rad: float, wp: Vector3, col: Color, sz: float, lbl: String, draw_box: bool) -> Vector2:
		var rel := Vector2(wp.x - kaan_pos.x, wp.z - kaan_pos.z)
		var rot: Vector2 = rel.rotated(-hdg_rad) / max_rng * rad
		if rot.length() > rad * 0.94:
			rot = rot.normalized() * (rad * 0.94)
		var p: Vector2 = c + rot
		draw_rect(Rect2(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz), col, not draw_box, 2.2 if draw_box else -1.0)
		if not lbl.is_empty():
			draw_string(font, p + Vector2(10.0, 5.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
		return p

	func _draw_center_pfd_hsi(font: Font, w: float, h: float) -> void:
		var cx: float = w * 0.5
		var ball_c := Vector2(cx, 192.0)
		var ball_r: float = 124.0

		var pitch: float = float(telemetry.get("pitch_deg", 0.0))
		var roll_deg: float = float(telemetry.get("roll_deg", 0.0))
		var roll: float = deg_to_rad(roll_deg)
		var hdg: float = float(telemetry.get("heading_deg", 0.0))
		var kts: float = float(telemetry.get("ias_knots", 0.0))
		var mach: float = float(telemetry.get("mach", 0.0))
		var alt_m: float = float(telemetry.get("alt_msl_m", 0.0))
		var agl_m: float = float(telemetry.get("alt_agl_m", 0.0))
		var vsi: float = float(telemetry.get("vsi_mps", 0.0))

		# 1. Circular Masked Artificial Horizon Ball
		draw_set_transform(ball_c, -roll, Vector2.ONE)
		draw_circle(Vector2.ZERO, ball_r, Color(0.11, 0.36, 0.64))

		var px_deg: float = 3.1
		var y_off: float = clampf(pitch * px_deg, -ball_r * 0.90, ball_r * 0.90)
		var theta: float = asin(clampf(y_off / ball_r, -0.998, 0.998))
		var g_pts := PackedVector2Array()
		var steps: int = 36
		for si: int in range(steps + 1):
			var a: float = lerpf(theta, PI - theta, float(si) / float(steps))
			g_pts.append(Vector2(cos(a) * ball_r, sin(a) * ball_r))
		draw_colored_polygon(g_pts, Color(0.37, 0.23, 0.11))

		var chord_hw: float = sqrt(maxf(0.0, ball_r * ball_r - y_off * y_off))
		draw_line(Vector2(-chord_hw, y_off), Vector2(chord_hw, y_off), Color(0.95, 0.98, 1.0), 3.0)

		for pm: int in [-30, -20, -10, -5, 5, 10, 20, 30]:
			var py: float = y_off - float(pm) * px_deg
			if absf(py) >= ball_r * 0.86:
				continue
			var max_hw: float = sqrt(maxf(0.0, ball_r * ball_r - py * py)) - 14.0
			var bar_hw: float = minf(40.0 if (pm % 10 == 0) else 20.0, max_hw)
			if bar_hw > 8.0:
				draw_line(Vector2(-bar_hw, py), Vector2(bar_hw, py), Color(0.94, 0.97, 1.0, 0.85), 2.2)
				if pm % 10 == 0 and bar_hw > 24.0:
					draw_string(font, Vector2(bar_hw + 6.0, py + 5.0), "%d" % absf(pm), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.92, 0.96, 1.0, 0.90))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		draw_arc(ball_c, ball_r, 0.0, TAU, 56, Color(0.28, 0.78, 0.72, 0.92), 3.2)
		for bdeg: int in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60]:
			var ang: float = deg_to_rad(-90.0 + float(bdeg))
			var p0: Vector2 = ball_c + Vector2(cos(ang), sin(ang)) * ball_r
			var p1: Vector2 = ball_c + Vector2(cos(ang), sin(ang)) * (ball_r + (11.0 if bdeg % 30 == 0 else 6.0))
			draw_line(p0, p1, Color(0.88, 0.95, 1.0, 0.88), 2.2 if bdeg == 0 else 1.5)
		var ptr_a: float = deg_to_rad(-90.0 - clampf(roll_deg, -62.0, 62.0))
		var p_dir := Vector2(cos(ptr_a), sin(ptr_a))
		var p_tan := Vector2(-p_dir.y, p_dir.x)
		draw_colored_polygon(PackedVector2Array([
			ball_c + p_dir * (ball_r - 2.0),
			ball_c + p_dir * (ball_r - 15.0) - p_tan * 8.0,
			ball_c + p_dir * (ball_r - 15.0) + p_tan * 8.0,
		]), COL_AMBER)

		draw_line(ball_c + Vector2(-36.0, 0.0), ball_c + Vector2(-12.0, 0.0), COL_AMBER, 4.0)
		draw_line(ball_c + Vector2(-12.0, 0.0), ball_c + Vector2(0.0, 10.0), COL_AMBER, 3.6)
		draw_line(ball_c + Vector2(0.0, 10.0), ball_c + Vector2(12.0, 0.0), COL_AMBER, 3.6)
		draw_line(ball_c + Vector2(12.0, 0.0), ball_c + Vector2(36.0, 0.0), COL_AMBER, 4.0)
		draw_circle(ball_c, 3.5, COL_AMBER)

		if bool(telemetry.get("ils_active", false)):
			var loc_dev: float = clampf(float(telemetry.get("ils_loc_err", telemetry.get("ils_loc_dev", 0.0))), -1.0, 1.0)
			var gs_dev: float = clampf(float(telemetry.get("ils_gs_err", telemetry.get("ils_gs_dev", 0.0))), -1.0, 1.0)
			var lx: float = ball_c.x + loc_dev * 68.0
			var gy: float = ball_c.y + gs_dev * 68.0
			draw_line(Vector2(lx, ball_c.y - 54.0), Vector2(lx, ball_c.y + 54.0), Color(0.95, 0.42, 0.95, 0.90), 2.6)
			draw_line(Vector2(ball_c.x - 54.0, gy), Vector2(ball_c.x + 54.0, gy), Color(0.95, 0.42, 0.95, 0.90), 2.6)
			draw_string(font, Vector2(ball_c.x - 16.0, ball_c.y + ball_r - 14.0), "ILS", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.42, 0.95))

		# 2. Speed Drum (left of ball)
		var sp_x: float = 224.0
		var drum_hh: float = 112.0
		draw_rect(Rect2(104.0, ball_c.y - drum_hh, 120.0, drum_hh * 2.0), Color(0.02, 0.04, 0.06, 0.88))
		draw_line(Vector2(sp_x, ball_c.y - drum_hh), Vector2(sp_x, ball_c.y + drum_hh), COL_BEZEL, 1.8)
		var base_s: int = int(floor(kts / 10.0)) * 10
		for off_s: int in range(-80, 90, 10):
			var sv: int = base_s + off_s
			if sv < 0:
				continue
			var sy: float = ball_c.y - (float(sv) - kts) * 1.55
			if absf(sy - ball_c.y) > drum_hh - 8.0:
				continue
			var maj_s: bool = (sv % 50 == 0)
			draw_line(Vector2(sp_x - (13.0 if maj_s else 7.0), sy), Vector2(sp_x, sy), COL_GREEN, 1.6)
			if maj_s and absf(sy - ball_c.y) > 26.0:
				draw_string(font, Vector2(114.0, sy + 5.0), "%d" % sv, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.78, 0.95, 0.90))
		draw_rect(Rect2(106.0, ball_c.y - 22.0, 118.0, 44.0), Color(0.02, 0.05, 0.07))
		draw_rect(Rect2(106.0, ball_c.y - 22.0, 118.0, 44.0), COL_GREEN, false, 2.0)
		draw_string(font, Vector2(114.0, ball_c.y + 8.0), "%d KT" % int(round(kts)), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, COL_GREEN)
		draw_string(font, Vector2(108.0, ball_c.y + drum_hh + 24.0), "M %.2f" % mach, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_CYAN)

		# 3. Altitude Drum (right of ball)
		var al_x: float = w - 224.0
		draw_rect(Rect2(al_x, ball_c.y - drum_hh, 120.0, drum_hh * 2.0), Color(0.02, 0.04, 0.06, 0.88))
		draw_line(Vector2(al_x, ball_c.y - drum_hh), Vector2(al_x, ball_c.y + drum_hh), COL_BEZEL, 1.8)
		var base_a: int = int(floor(alt_m / 50.0)) * 50
		for off_a: int in range(-300, 350, 50):
			var av: int = base_a + off_a
			if av < 0:
				continue
			var ay: float = ball_c.y - (float(av) - alt_m) * 0.40
			if absf(ay - ball_c.y) > drum_hh - 8.0:
				continue
			var maj_a: bool = (av % 100 == 0)
			draw_line(Vector2(al_x, ay), Vector2(al_x + (13.0 if maj_a else 7.0), ay), COL_GREEN, 1.6)
			if maj_a and absf(ay - ball_c.y) > 26.0:
				draw_string(font, Vector2(al_x + 18.0, ay + 5.0), "%d" % av, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.78, 0.95, 0.90))
		draw_rect(Rect2(al_x, ball_c.y - 22.0, 118.0, 44.0), Color(0.02, 0.05, 0.07))
		draw_rect(Rect2(al_x, ball_c.y - 22.0, 118.0, 44.0), COL_GREEN, false, 2.0)
		draw_string(font, Vector2(al_x + 12.0, ball_c.y + 8.0), "%d M" % int(round(alt_m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, COL_GREEN)
		draw_string(font, Vector2(al_x + 4.0, ball_c.y + drum_hh + 24.0), "R %d · V %+d" % [int(round(agl_m)), int(round(vsi))], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COL_AMBER if agl_m < 80.0 else COL_CYAN)

		# 4. Lower Digital HSI Compass Rose (compactly positioned cleanly above bottom margin!)
		var hsi_c := Vector2(cx, 448.0)
		var hsi_r: float = 68.0
		draw_circle(hsi_c, hsi_r, Color(0.02, 0.04, 0.06, 0.92))
		draw_arc(hsi_c, hsi_r, 0.0, TAU, 48, COL_BEZEL, 2.2)
		for deg_k: int in range(0, 360, 10):
			var a: float = deg_to_rad(float(deg_k) - hdg) - PI * 0.5
			var d_vec := Vector2(cos(a), sin(a))
			var is_c: bool = (deg_k % 90 == 0)
			var is_m: bool = (deg_k % 30 == 0)
			draw_line(hsi_c + d_vec * (hsi_r - (12.0 if is_m else 6.0)), hsi_c + d_vec * hsi_r, COL_CYAN if is_c else Color(0.75, 0.92, 0.90, 0.80), 2.0 if is_m else 1.2)
			if is_c:
				var clbl: String = "K" if deg_k == 0 else ("D" if deg_k == 90 else ("G" if deg_k == 180 else "B"))
				draw_string(font, hsi_c + d_vec * (hsi_r - 24.0) + Vector2(-5.0, 5.0), clbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COL_CYAN)

		var brg_target_pos: Vector3 = carrier_pos
		var brg_col: Color = COL_CYAN
		var brg_name: String = "TCG"
		var tgt_n_hsi: Node3D = CockpitHUD._valid_node3d(telemetry.get("locked_target"))
		if tgt_n_hsi:
			brg_target_pos = tgt_n_hsi.global_position
			brg_col = COL_RED
			brg_name = "HEDEF"
		var brg_deg: float = CockpitHUD._bearing_deg_to(kaan_pos, brg_target_pos)
		var brg_a: float = deg_to_rad(brg_deg - hdg) - PI * 0.5
		var bv := Vector2(cos(brg_a), sin(brg_a))
		draw_line(hsi_c - bv * 18.0, hsi_c + bv * (hsi_r - 8.0), brg_col, 2.8)
		draw_circle(hsi_c + bv * (hsi_r - 10.0), 4.5, brg_col)

		draw_colored_polygon(PackedVector2Array([
			hsi_c + Vector2(0.0, -11.0),
			hsi_c + Vector2(-8.0, 9.0),
			hsi_c + Vector2(8.0, 9.0),
		]), COL_AMBER)

		draw_rect(Rect2(cx - 52.0, hsi_c.y - hsi_r - 30.0, 104.0, 26.0), Color(0.02, 0.05, 0.07))
		draw_rect(Rect2(cx - 52.0, hsi_c.y - hsi_r - 30.0, 104.0, 26.0), COL_GREEN, false, 1.8)
		draw_string(font, Vector2(cx - 52.0, hsi_c.y - hsi_r - 11.0), "BAŞ %03d°" % int(round(hdg)), HORIZONTAL_ALIGNMENT_CENTER, 104, 15, COL_GREEN)

		var dist_km: float = kaan_pos.distance_to(brg_target_pos) / 1000.0
		draw_string(font, Vector2(104.0, h - 112.0), "%s: %.1f KM" % [brg_name, dist_km], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, brg_col)
		draw_string(font, Vector2(688.0, h - 112.0), "G: %.1f · α %.1f°" % [float(telemetry.get("g_load", 1.0)), float(telemetry.get("aoa_deg", 0.0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_CYAN)

	func _draw_right_eicas_stores(font: Font, _w: float, h: float) -> void:
		draw_string(font, Vector2(104.0, 74.0), "MÜHİMMAT & ÇİFT F110 EICAS", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COL_GREEN)

		# 1. Top-Down Vector Silhouette of TUSAŞ KAAN
		var ac := Vector2(292.0, 232.0)
		var wing_poly := PackedVector2Array([
			ac + Vector2(0.0, -118.0),
			ac + Vector2(16.0, -76.0),
			ac + Vector2(27.0, -39.0),
			ac + Vector2(118.0, 27.0),
			ac + Vector2(118.0, 52.0),
			ac + Vector2(49.0, 47.0),
			ac + Vector2(76.0, 84.0),
			ac + Vector2(66.0, 108.0),
			ac + Vector2(25.0, 93.0),
			ac + Vector2(15.0, 103.0),
			ac + Vector2(0.0, 95.0),
			ac + Vector2(-15.0, 103.0),
			ac + Vector2(-25.0, 93.0),
			ac + Vector2(-66.0, 108.0),
			ac + Vector2(-76.0, 84.0),
			ac + Vector2(-49.0, 47.0),
			ac + Vector2(-118.0, 52.0),
			ac + Vector2(-118.0, 27.0),
			ac + Vector2(-27.0, -39.0),
			ac + Vector2(-16.0, -76.0),
		])
		draw_colored_polygon(wing_poly, Color(0.06, 0.14, 0.18, 0.94))
		var outline := wing_poly
		outline.append(wing_poly[0])
		draw_polyline(outline, COL_CYAN, 2.2)
		draw_arc(ac + Vector2(0.0, -64.0), 11.0, 0.0, TAU, 16, Color(0.45, 0.85, 0.95, 0.45), 1.5)
		draw_rect(Rect2(ac + Vector2(-21.0, -15.0), Vector2(42.0, 54.0)), Color(0.24, 0.72, 0.64, 0.45), false, 1.4)

		var wk: int = CockpitHUD._get_telemetry_weapon_kind(telemetry)
		var gd_cnt: int = int(telemetry.get("gokdogan_count", 6))
		var bz_cnt: int = int(telemetry.get("bozdogan_count", 4))
		var top_cnt: int = int(telemetry.get("cannon_ammo", 500))
		var fl_cnt: int = int(telemetry.get("flare_count", 60))

		for gi: int in range(6):
			var gx: float = ac.x - 16.0 + float(gi) * 6.4
			var loaded: bool = gi < gd_cnt
			var g_c: Color = COL_GREEN if (loaded and wk == 0) else (COL_CYAN if loaded else Color(0.2, 0.3, 0.32, 0.5))
			draw_rect(Rect2(gx, ac.y - 8.0, 4.2, 40.0), g_c)

		for bi: int in range(4):
			var bx: float = ac.x + (-76.0 if bi < 2 else 66.0) + (float(bi % 2) * 18.0 if bi < 2 else -float(bi % 2) * 18.0)
			var loaded_b: bool = bi < bz_cnt
			var b_c: Color = COL_AMBER if (loaded_b and wk == 1) else (COL_CYAN if loaded_b else Color(0.2, 0.3, 0.32, 0.5))
			draw_rect(Rect2(bx, ac.y + 18.0, 5.0, 26.0), b_c)

		draw_string(font, Vector2(104.0, 384.0), "GÖKDOĞAN: %d/6" % gd_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_AMBER if wk == 0 else COL_GREEN)
		draw_string(font, Vector2(104.0, 412.0), "BOZDOĞAN: %d/4" % bz_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_AMBER if wk == 1 else COL_CYAN)
		draw_string(font, Vector2(304.0, 384.0), "20MM TOP: %d" % top_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_AMBER if wk == 2 else Color(0.86, 0.95, 0.92))
		draw_string(font, Vector2(304.0, 412.0), "FLARE: %d" % fl_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.86, 0.95, 0.92))

		var gear_dn: bool = bool(telemetry.get("gear_down", false))
		var flap_dn: bool = bool(telemetry.get("flaps_down", false))
		var hook_dn: bool = bool(telemetry.get("tailhook_down", false))
		var g_col: Color = COL_GREEN if gear_dn else Color(0.18, 0.30, 0.32)
		for g_pt: Array in [[176.0, 456.0, "BURUN"], [130.0, 496.0, "SOL"], [222.0, 496.0, "SAĞ"]]:
			var gp := Vector2(float(g_pt[0]), float(g_pt[1]))
			draw_circle(gp, 9.0, g_col)
			draw_string(font, gp + Vector2(14.0, 5.0), str(g_pt[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, COL_GREEN if gear_dn else Color(0.60, 0.76, 0.78))
		draw_string(font, Vector2(316.0, 462.0), "TAKIM: %s" % ("AÇIK" if gear_dn else "KAPALI"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COL_GREEN if gear_dn else Color(0.68, 0.84, 0.86))
		draw_string(font, Vector2(316.0, 486.0), "FLAP: %s" % ("AÇIK" if flap_dn else "DÜZ"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COL_CYAN)
		draw_string(font, Vector2(316.0, 510.0), "KANCA: %s" % ("AÇIK" if hook_dn else "YOK"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COL_AMBER if hook_dn else Color(0.68, 0.84, 0.86))

		# 2. Dual Circular Arc Gauges for F110-L & F110-R
		var rpm_pct: float = clampf(float(telemetry.get("engine_rpm", 0.0)) * 100.0, 0.0, 120.0)
		var ab: bool = bool(telemetry.get("ab_active", false))
		var eng_dmg: float = float(telemetry.get("engine_damage", 0.0))
		var hull_hp: float = float(telemetry.get("hull_hp", 100.0))
		var health_pct: float = clampf(minf(hull_hp, (1.0 - eng_dmg) * 100.0), 0.0, 100.0)

		for idx: int in range(2):
			var gc := Vector2(612.0 + float(idx) * 172.0, 188.0)
			var gr: float = 62.0
			var rpm_i: float = rpm_pct * (1.0 - eng_dmg * 0.35 if idx == 1 else 1.0)
			var arc_col: Color = COL_RED if (eng_dmg > 0.35 and idx == 1) else (Color(1.0, 0.54, 0.16) if ab else COL_GREEN)
			var a_start: float = deg_to_rad(135.0)
			var a_span: float = deg_to_rad(270.0)
			draw_arc(gc, gr, a_start, a_start + a_span, 36, Color(0.10, 0.18, 0.22), 10.0)
			var fill_t: float = clampf(rpm_i / 120.0, 0.0, 1.0)
			draw_arc(gc, gr, a_start, a_start + a_span * fill_t, 36, arc_col, 10.0)
			var lbl_e: String = "F110-L" if idx == 0 else "F110-R"
			draw_string(font, gc + Vector2(-50.0, -72.0), lbl_e, HORIZONTAL_ALIGNMENT_CENTER, 100, 17, COL_CYAN)
			draw_string(font, gc + Vector2(-50.0, 8.0), "%d%%" % int(round(rpm_i)), HORIZONTAL_ALIGNMENT_CENTER, 100, 24, arc_col)
			var egt_c: int = int(round(320.0 + (rpm_i / 100.0) * 480.0 + (160.0 if ab else 0.0)))
			draw_string(font, gc + Vector2(-50.0, 35.0), "%d°C" % egt_c, HORIZONTAL_ALIGNMENT_CENTER, 100, 15, Color(0.80, 0.90, 0.94))
			if ab:
				draw_string(font, gc + Vector2(-50.0, 72.0), "AB", HORIZONTAL_ALIGNMENT_CENTER, 100, 16, COL_AMBER)

		# 3. Fuel Tanks & Hull/Engine Health Bars
		var fuel: float = clampf(float(telemetry.get("fuel_pct", 100.0)), 0.0, 100.0)
		var bx0: float = 526.0
		var bw: float = 322.0
		draw_string(font, Vector2(bx0, 326.0), "DAHİLİ YAKIT: %.0f%%  (%d KG)" % [fuel, int(round(fuel * 65.0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_CYAN)
		draw_rect(Rect2(bx0, 338.0, bw, 18.0), Color(0.08, 0.16, 0.20))
		draw_rect(Rect2(bx0, 338.0, bw * (fuel / 100.0), 18.0), COL_AMBER if fuel < 20.0 else COL_CYAN)

		var h_col: Color = COL_GREEN if health_pct >= 75.0 else (COL_AMBER if health_pct >= 40.0 else COL_RED)
		draw_string(font, Vector2(bx0, 404.0), "GÖVDE & MOTOR SAĞLIĞI: %.0f%%" % health_pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, h_col)
		draw_rect(Rect2(bx0, 416.0, bw, 18.0), Color(0.08, 0.16, 0.20))
		draw_rect(Rect2(bx0, 416.0, bw * (health_pct / 100.0), 18.0), h_col)

		var thr: float = float(telemetry.get("throttle", 0.0))
		draw_string(font, Vector2(bx0, h - 114.0), "GAZ KOLU: %d%%  ·  %s" % [int(round(thr * 100.0)), "ART YAKICI" if ab else "ASKERİ İTKİ"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_AMBER if ab else COL_GREEN)


func setup(kaan: KaanAircraft) -> void:
	_aircraft = kaan
	_bake_terrain_contours()
	var pairs: Array[Array] = [
		[0, kaan.mfd_left_mesh],
		[1, kaan.mfd_center_mesh],
		[2, kaan.mfd_right_mesh],
	]
	for item: Array in pairs:
		var p_idx: int = int(item[0])
		var mesh_inst: MeshInstance3D = item[1] as MeshInstance3D
		var vp := SubViewport.new()
		vp.size = Vector2i(MFD_W, MFD_H)
		vp.disable_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)

		var canvas := _MFDCanvas.new()
		canvas.panel_type = p_idx
		canvas.terrain_points = _terrain_points
		canvas.custom_minimum_size = Vector2(float(MFD_W), float(MFD_H))
		canvas.size = Vector2(float(MFD_W), float(MFD_H))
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


func set_cockpit_active(active: bool) -> void:
	_cockpit_active = active
	_has_explicit_active = true
	for vp: SubViewport in [_vp_left, _vp_center, _vp_right]:
		if vp:
			if active:
				vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			elif vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
				vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _bake_terrain_contours() -> void:
	if _terrain_baked:
		return
	if GameState.world_ref == null or GameState.world_ref.terrain == null:
		return
	var terr: TurkeyTerrain = GameState.world_ref.terrain
	var ws: float = TurkeyTerrain.WORLD_SIZE
	var grid_n: int = 56
	var step: float = ws / float(grid_n)
	var prev_land: Array[bool] = []
	prev_land.resize(grid_n * grid_n)
	var h_vals: PackedFloat32Array = PackedFloat32Array()
	h_vals.resize(grid_n * grid_n)

	for gz: int in range(grid_n):
		for gx: int in range(grid_n):
			var wx: float = -ws * 0.5 + (float(gx) + 0.5) * step
			var wz: float = -ws * 0.5 + (float(gz) + 0.5) * step
			var h: float = terr.get_height_at(wx, wz)
			h_vals[gz * grid_n + gx] = h
			prev_land[gz * grid_n + gx] = (h > 0.5)

	_terrain_points.clear()
	for gz: int in range(1, grid_n - 1):
		for gx: int in range(1, grid_n - 1):
			var idx: int = gz * grid_n + gx
			var is_l: bool = prev_land[idx]
			var is_coast: bool = is_l and (
				not prev_land[idx - 1] or not prev_land[idx + 1] or
				not prev_land[idx - grid_n] or not prev_land[idx + grid_n]
			)
			var wx: float = -ws * 0.5 + (float(gx) + 0.5) * step
			var wz: float = -ws * 0.5 + (float(gz) + 0.5) * step
			if is_coast:
				_terrain_points.append({"xz": Vector2(wx, wz), "kind": 0})
			elif h_vals[idx] > 750.0 and ((gx + gz) % 2 == 0):
				_terrain_points.append({"xz": Vector2(wx, wz), "kind": 1})
	_terrain_baked = true


func _process(delta: float) -> void:
	if _aircraft == null:
		return
	var in_cockpit: bool = _cockpit_active
	if not _has_explicit_active:
		if GameState.world_ref and GameState.world_ref.camera:
			in_cockpit = GameState.world_ref.camera.is_cockpit_view()
		for vp: SubViewport in [_vp_left, _vp_center, _vp_right]:
			if vp:
				if in_cockpit:
					vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				elif vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
					vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not in_cockpit:
		return

	if not _terrain_baked:
		_bake_terrain_contours()
		if _draw_left:
			_draw_left.terrain_points = _terrain_points

	_sweep_angle = fmod(_sweep_angle + delta * 2.2, TAU)
	var tel: Dictionary = _aircraft.get_flight_telemetry()
	var cr_p := Vector3.ZERO
	var ab_p := Vector3.ZERO
	var vd_p := Vector3.ZERO
	var frig_list: Array[Node3D] = []
	if GameState.world_ref:
		if GameState.world_ref.tcg_anadolu:
			cr_p = GameState.world_ref.tcg_anadolu.global_position
		if GameState.world_ref.airbase:
			ab_p = GameState.world_ref.airbase.global_position
		if GameState.world_ref.scenery:
			vd_p = GameState.world_ref.scenery.viaduct_pos
			frig_list = GameState.world_ref.scenery.frigates
	var drones: Array = get_tree().get_nodes_in_group("target_drones")
	var aggs: Array = get_tree().get_nodes_in_group("aggressors")

	for cv: _MFDCanvas in [_draw_left, _draw_center, _draw_right]:
		if cv:
			cv.telemetry = tel
			cv.kaan_pos = _aircraft.global_position
			cv.carrier_pos = cr_p
			cv.airbase_pos = ab_p
			cv.viaduct_pos = vd_p
			cv.frigates = frig_list
			cv.drones = drones
			cv.aggressors = aggs
			cv.sweep = _sweep_angle
			cv.queue_redraw()
