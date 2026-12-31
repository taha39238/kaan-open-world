class_name CockpitHUD
extends CanvasLayer

const HUD_GREEN := Color(0.22, 1.0, 0.48, 0.98)
const HUD_GREEN_GLOW := Color(0.16, 1.0, 0.44, 0.34)
const HUD_TACTICAL := Color(0.32, 0.95, 0.62, 0.52)
const HUD_WHITE := Color(0.94, 0.98, 1.0, 0.96)
const HUD_CYAN := Color(0.54, 0.92, 1.0, 0.96)
const HUD_AMBER := Color(1.0, 0.78, 0.24, 0.98)
const HUD_RED := Color(1.0, 0.24, 0.22, 0.98)
const HUD_SHADOW := Color(0.0, 0.02, 0.04, 0.72)
const HUD_BACKDROP := Color(0.02, 0.04, 0.06, 0.44)

const CARDINALS := {
	0: "K",
	45: "KD",
	90: "D",
	135: "GD",
	180: "G",
	225: "GB",
	270: "B",
	315: "KB",
}

const VIGNETTE_SHADER_CODE := """shader_type canvas_item;

uniform float cloud_mist = 0.0;
uniform float time_sec = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.7777, 1.0);
	float r = length(p);
	float alpha = 0.0;
	if (cloud_mist > 0.03) {
		float ang = atan(p.y, p.x);
		float wisp = 0.06 * sin(ang * 5.0 + time_sec * 1.4) + 0.04 * cos(ang * 9.0 - time_sec * 1.9);
		float mist_mask = smoothstep(0.42, 1.06, r + wisp);
		alpha = clamp(mist_mask * cloud_mist * 0.62, 0.0, 0.65);
	}
	COLOR = vec4(vec3(0.92, 0.95, 0.99), alpha);
}
"""

var _aircraft: KaanAircraft = null
var _camera: AircraftCamera = null
var _3d_vp: SubViewport = null
var _3d_canvas: _VectorHudDraw = null
var _2d_canvas: _ScreenHudDraw = null
var _mfd_display: MFDDisplay = null
var _vignette_rect: ColorRect = null
var _vignette_mat: ShaderMaterial = null
var _hide_ui: bool = false
var _show_fps: bool = true
var _smooth_fps: float = 60.0

var _toast_title: String = ""
var _toast_body: String = ""
var _toast_color: Color = HUD_CYAN
var _toast_timer: float = 0.0

var _sub_speaker: String = ""
var _sub_text: String = ""
var _sub_timer: float = 0.0

var _landing_grade: Dictionary = {}
var _landing_timer: float = 0.0
var _landing_max_time: float = 9.0
var _last_landing_ms: int = -10000

var _is_crashed: bool = false
var _crash_reason: String = ""


static func _get_telemetry_weapon_kind(telemetry: Dictionary) -> int:
	var sel: int = int(telemetry.get("selected_weapon", 0))
	if not telemetry.has("bozdogan_count") and sel == 1:
		return 2
	return sel


static func _bearing_deg_to(from_pos: Vector3, to_pos: Vector3) -> float:
	var dx: float = to_pos.x - from_pos.x
	var dz: float = to_pos.z - from_pos.z
	return fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)


static func _draw_text_shadowed(canvas: CanvasItem, font: Font, pos: Vector2, text: String, align: HorizontalAlignment, fsize: int, col: Color) -> void:
	canvas.draw_string(font, pos + Vector2(1.2, 1.2), text, align, -1, fsize, HUD_SHADOW)
	canvas.draw_string(font, pos, text, align, -1, fsize, col)


static func _valid_node3d(v: Variant) -> Node3D:
	if is_instance_valid(v) and v is Node3D:
		return v as Node3D
	return null


static func _get_target_velocity(tgt: Node3D) -> Vector3:
	if tgt == null or not is_instance_valid(tgt):
		return Vector3.ZERO
	var v_prop: Variant = tgt.get("velocity")
	if v_prop is Vector3:
		return v_prop as Vector3
	var lv_prop: Variant = tgt.get("linear_velocity")
	if lv_prop is Vector3:
		return lv_prop as Vector3
	return Vector3.ZERO


static func _compute_cannon_lead(ac_pos: Vector3, ac_vel: Vector3, tgt: Node3D) -> Vector3:
	var tpos: Vector3 = tgt.global_position
	var tvel: Vector3 = _get_target_velocity(tgt)
	var rel_p: Vector3 = tpos - ac_pos
	var dist: float = rel_p.length()
	var los: Vector3 = rel_p / maxf(1.0, dist)
	var rel_v: Vector3 = tvel - ac_vel
	var closing_v: float = maxf(280.0, 960.0 - rel_v.dot(los))
	var tof: float = clampf(dist / closing_v, 0.0, 2.2)
	return tpos + rel_v * tof + Vector3(0.0, 4.905 * tof * tof, 0.0)


class _VectorHudDraw extends Control:
	var telemetry: Dictionary = {}
	var aircraft: KaanAircraft = null
	var is_3d_glass: bool = false

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var cy: float = (h * 0.43) if is_3d_glass else (h * 0.5)
		var font: Font = ThemeDB.fallback_font
		var gcol: Color = HUD_GREEN if is_3d_glass else HUD_TACTICAL
		var glow: Color = HUD_GREEN_GLOW if is_3d_glass else Color(0.2, 0.85, 0.55, 0.12)

		var pitch: float = float(telemetry.get("pitch_deg", 0.0))
		var roll_deg: float = float(telemetry.get("roll_deg", 0.0))
		var roll: float = deg_to_rad(roll_deg)
		var hdg: float = float(telemetry.get("heading_deg", 0.0))
		var kts: float = float(telemetry.get("ias_knots", 0.0))
		var mach: float = float(telemetry.get("mach", 0.0))
		var alt_m: float = float(telemetry.get("alt_msl_m", 0.0))
		var agl_m: float = float(telemetry.get("alt_agl_m", 0.0))
		var g_load: float = float(telemetry.get("g_load", 1.0))
		var aoa: float = float(telemetry.get("aoa_deg", 0.0))
		var vsi: float = float(telemetry.get("vsi_mps", 0.0))
		var gear_down: bool = bool(telemetry.get("gear_down", false))
		var flaps_down: bool = bool(telemetry.get("flaps_down", false))
		var tailhook: bool = bool(telemetry.get("tailhook_down", false))
		var fuel_pct: float = float(telemetry.get("fuel_pct", 100.0))
		var thr: float = float(telemetry.get("throttle", 0.0))
		var ab: bool = bool(telemetry.get("ab_active", false))

		var px_per_deg: float = (h * 0.0145) if is_3d_glass else (h * 0.0085)
		var ladder_half: float = (w * 0.115) if is_3d_glass else 56.0
		var max_dy: float = (h * 0.175) if is_3d_glass else 108.0
		var lw: float = 5.2 if is_3d_glass else 2.2

		# 1. Pitch Ladder (rotated around center by -roll)
		draw_set_transform(Vector2(cx, cy), -roll, Vector2.ONE)
		var step_deg: int = 10
		for deg_i: int in range(-60, 65, step_deg):
			var dy: float = (pitch - float(deg_i)) * px_per_deg
			if absf(dy) > max_dy:
				continue
			if deg_i == 0:
				if is_3d_glass:
					draw_line(Vector2(-ladder_half * 1.42, dy), Vector2(-ladder_half * 0.36, dy), glow, lw + 4.5)
					draw_line(Vector2(ladder_half * 0.36, dy), Vector2(ladder_half * 1.42, dy), glow, lw + 4.5)
				draw_line(Vector2(-ladder_half * 1.42, dy), Vector2(-ladder_half * 0.36, dy), gcol, lw)
				draw_line(Vector2(ladder_half * 0.36, dy), Vector2(ladder_half * 1.42, dy), gcol, lw)
			else:
				var tick_dir: float = 14.0 if deg_i > 0 else -14.0
				if deg_i < 0:
					for seg_pts: Array in [
						[-ladder_half, -ladder_half * 0.70],
						[-ladder_half * 0.54, -ladder_half * 0.28],
						[ladder_half * 0.28, ladder_half * 0.54],
						[ladder_half * 0.70, ladder_half],
					]:
						if is_3d_glass:
							draw_line(Vector2(float(seg_pts[0]), dy), Vector2(float(seg_pts[1]), dy), glow, lw + 3.5)
						draw_line(Vector2(float(seg_pts[0]), dy), Vector2(float(seg_pts[1]), dy), gcol, lw * 0.92)
					draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half, dy + tick_dir), gcol, lw * 0.92)
					draw_line(Vector2(ladder_half, dy), Vector2(ladder_half, dy + tick_dir), gcol, lw * 0.92)
				else:
					if is_3d_glass:
						draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half * 0.28, dy), glow, lw + 3.5)
						draw_line(Vector2(ladder_half * 0.28, dy), Vector2(ladder_half, dy), glow, lw + 3.5)
					draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half * 0.28, dy), gcol, lw)
					draw_line(Vector2(ladder_half * 0.28, dy), Vector2(ladder_half, dy), gcol, lw)
					draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half, dy + tick_dir), gcol, lw)
					draw_line(Vector2(ladder_half, dy), Vector2(ladder_half, dy + tick_dir), gcol, lw)
				if is_3d_glass:
					CockpitHUD._draw_text_shadowed(self, font, Vector2(ladder_half + 12.0, dy + 11.0), "%+d" % deg_i, HORIZONTAL_ALIGNMENT_LEFT, 36, gcol)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# 2. Waterline / Nose Boresight W
		draw_line(Vector2(cx - 28.0, cy), Vector2(cx - 9.0, cy), gcol, lw)
		draw_line(Vector2(cx - 9.0, cy), Vector2(cx, cy + 9.0), gcol, lw)
		draw_line(Vector2(cx, cy + 9.0), Vector2(cx + 9.0, cy), gcol, lw)
		draw_line(Vector2(cx + 9.0, cy), Vector2(cx + 28.0, cy), gcol, lw)

		if is_3d_glass:
			# 3. Bank Angle Scale Arc (upper arc above pitch ladder)
			var bank_r: float = h * 0.225
			var bank_center := Vector2(cx, cy)
			draw_arc(bank_center, bank_r, deg_to_rad(-135.0), deg_to_rad(-45.0), 32, Color(gcol.r, gcol.g, gcol.b, 0.65), 3.6)
			for bdeg: int in [-45, -30, -20, -10, 0, 10, 20, 30, 45]:
				var ang: float = deg_to_rad(-90.0 + float(bdeg))
				var p_in: Vector2 = bank_center + Vector2(cos(ang), sin(ang)) * bank_r
				var tlen: float = 18.0 if (bdeg % 30 == 0) else 11.0
				var p_out: Vector2 = bank_center + Vector2(cos(ang), sin(ang)) * (bank_r + tlen)
				draw_line(p_in, p_out, gcol, 4.2 if bdeg == 0 else 3.2)
			var ptr_ang: float = deg_to_rad(-90.0 - clampf(roll_deg, -52.0, 52.0))
			var ptr_dir := Vector2(cos(ptr_ang), sin(ptr_ang))
			var ptr_tan := Vector2(-ptr_dir.y, ptr_dir.x)
			var tip: Vector2 = bank_center + ptr_dir * (bank_r - 4.0)
			var bl: Vector2 = bank_center + ptr_dir * (bank_r - 24.0) - ptr_tan * 12.0
			var br: Vector2 = bank_center + ptr_dir * (bank_r - 24.0) + ptr_tan * 12.0
			draw_polyline(PackedVector2Array([tip, bl, br, tip]), gcol, 4.4)

			# 4. True Flight Path Vector (FPV)
			var fpv_dx: float = 0.0
			var fpv_dy: float = clampf(aoa * px_per_deg, -h * 0.19, h * 0.19)
			if aircraft and is_instance_valid(aircraft):
				var vel_v: Vector3 = telemetry.get("flight_path_vel", Vector3.ZERO) as Vector3
				if vel_v.length() > 12.0:
					var loc_v: Vector3 = aircraft.global_transform.basis.inverse() * vel_v.normalized()
					var beta_r: float = atan2(loc_v.x, maxf(0.1, -loc_v.z))
					var alpha_r: float = atan2(-loc_v.y, maxf(0.1, -loc_v.z))
					fpv_dx = clampf(rad_to_deg(beta_r) * px_per_deg, -w * 0.16, w * 0.16)
					fpv_dy = clampf(rad_to_deg(alpha_r) * px_per_deg, -h * 0.19, h * 0.19)
			var fpv := Vector2(cx + fpv_dx, cy + fpv_dy)
			draw_arc(fpv, 22.0, 0.0, TAU, 24, glow, 8.5)
			draw_arc(fpv, 22.0, 0.0, TAU, 24, gcol, 5.0)
			draw_line(fpv + Vector2(-46.0, 0.0), fpv + Vector2(-22.0, 0.0), gcol, 5.0)
			draw_line(fpv + Vector2(22.0, 0.0), fpv + Vector2(46.0, 0.0), gcol, 5.0)
			draw_line(fpv + Vector2(0.0, -22.0), fpv + Vector2(0.0, -40.0), gcol, 5.0)

			# 5. AoA E-Bracket when Landing Gear is Down
			if gear_down:
				var e_dy: float = clampf((aoa - 8.0) * px_per_deg * 0.65, -75.0, 75.0)
				var ex: float = fpv.x - 68.0
				var ey: float = fpv.y + e_dy
				var e_col: Color = gcol if absf(aoa - 8.0) <= 2.2 else HUD_AMBER
				draw_polyline(PackedVector2Array([
					Vector2(ex + 16.0, ey - 32.0),
					Vector2(ex, ey - 32.0),
					Vector2(ex, ey + 32.0),
					Vector2(ex + 16.0, ey + 32.0),
				]), e_col, 4.8)
				draw_line(Vector2(ex, ey), Vector2(ex + 14.0, ey), e_col, 4.8)

			# 6. ILS Localizer / Glideslope Needles (when ils_active)
			if bool(telemetry.get("ils_active", false)):
				var loc_dev: float = clampf(float(telemetry.get("ils_loc_err", telemetry.get("ils_loc_dev", 0.0))), -1.0, 1.0)
				var gs_dev: float = clampf(float(telemetry.get("ils_gs_err", telemetry.get("ils_gs_dev", 0.0))), -1.0, 1.0)
				var ils_x: float = cx + loc_dev * 95.0
				var ils_y: float = cy + gs_dev * 75.0
				draw_line(Vector2(cx - 100.0, cy + 128.0), Vector2(cx + 100.0, cy + 128.0), Color(gcol.r, gcol.g, gcol.b, 0.55), 3.2)
				draw_line(Vector2(ils_x, cy + 112.0), Vector2(ils_x, cy + 144.0), HUD_CYAN, 5.2)
				draw_line(Vector2(cx + 132.0, cy - 80.0), Vector2(cx + 132.0, cy + 80.0), Color(gcol.r, gcol.g, gcol.b, 0.55), 3.2)
				draw_line(Vector2(cx + 116.0, ils_y), Vector2(cx + 148.0, ils_y), HUD_CYAN, 5.2)
				var ils_dist: float = float(telemetry.get("ils_dist_km", 0.0))
				CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 150.0, cy + 184.0), "ILS %.1f KM" % ils_dist, HORIZONTAL_ALIGNMENT_CENTER, 36, HUD_CYAN)

			# 7. Top Heading Scale Tape (y = 148, well inside HUD combiner)
			var hdg_y: float = 148.0
			var hdg_half_w: float = 215.0
			var hdg_px_deg: float = 5.4
			draw_line(Vector2(cx - hdg_half_w, hdg_y), Vector2(cx + hdg_half_w, hdg_y), gcol, 4.4)
			var base_h: int = int(floor(hdg / 5.0)) * 5
			for off_d: int in range(-40, 45, 5):
				var tick_hdg: int = posmod(base_h + off_d, 360)
				var delta_deg: float = wrapf(float(tick_hdg) - hdg, -180.0, 180.0)
				var tx: float = cx + delta_deg * hdg_px_deg
				if absf(tx - cx) > hdg_half_w:
					continue
				var is_maj: bool = (tick_hdg % 10 == 0)
				draw_line(Vector2(tx, hdg_y), Vector2(tx, hdg_y - (18.0 if is_maj else 10.0)), gcol, 4.2 if is_maj else 3.0)
				if tick_hdg % 30 == 0 and absf(tx - cx) > 64.0:
					var h_lbl: String = "%02d" % (tick_hdg / 10)
					CockpitHUD._draw_text_shadowed(self, font, Vector2(tx - 20.0, hdg_y - 26.0), h_lbl, HORIZONTAL_ALIGNMENT_LEFT, 36, gcol)
			draw_rect(Rect2(cx - 72.0, hdg_y - 96.0, 144.0, 58.0), Color(0.0, 0.12, 0.06, 0.65))
			draw_rect(Rect2(cx - 72.0, hdg_y - 96.0, 144.0, 58.0), gcol, false, 4.6)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 56.0, hdg_y - 50.0), "%03d°" % int(round(hdg)), HORIZONTAL_ALIGNMENT_LEFT, 44, gcol)
			draw_polyline(PackedVector2Array([Vector2(cx, hdg_y + 4.0), Vector2(cx - 12.0, hdg_y + 22.0), Vector2(cx + 12.0, hdg_y + 22.0), Vector2(cx, hdg_y + 4.0)]), gcol, 4.2)

			var tgt_n_hdg: Node3D = CockpitHUD._valid_node3d(telemetry.get("locked_target"))
			if tgt_n_hdg and is_instance_valid(aircraft):
				var tb: float = CockpitHUD._bearing_deg_to(aircraft.global_position, tgt_n_hdg.global_position)
				var td: float = clampf(wrapf(tb - hdg, -180.0, 180.0) * hdg_px_deg, -hdg_half_w, hdg_half_w)
				var bx: float = cx + td
				draw_polyline(PackedVector2Array([Vector2(bx, hdg_y + 4.0), Vector2(bx - 10.0, hdg_y + 22.0), Vector2(bx + 10.0, hdg_y + 22.0), Vector2(bx, hdg_y + 4.0)]), HUD_RED, 4.2)

			# 8. Left Airspeed Ladder & Readout (tightened inward to lx = w * 0.21 = 215, span h * 0.24)
			var lx: float = w * 0.21
			var tape_half_h: float = h * 0.135
			var spd_px_kt: float = 1.65
			draw_line(Vector2(lx, cy - tape_half_h), Vector2(lx, cy + tape_half_h), gcol, 4.2)
			var base_spd: int = int(floor(kts / 10.0)) * 10
			for s_off: int in range(-80, 90, 10):
				var sv: int = base_spd + s_off
				if sv < 0:
					continue
				var sy: float = cy - (float(sv) - kts) * spd_px_kt
				if absf(sy - cy) > tape_half_h:
					continue
				var is_maj_s: bool = (sv % 50 == 0)
				draw_line(Vector2(lx - (20.0 if is_maj_s else 11.0), sy), Vector2(lx, sy), gcol, 4.0 if is_maj_s else 2.8)
				if is_maj_s and absf(sy - cy) > 46.0:
					CockpitHUD._draw_text_shadowed(self, font, Vector2(lx - 110.0, sy + 12.0), "%d" % sv, HORIZONTAL_ALIGNMENT_LEFT, 36, gcol)
			draw_rect(Rect2(lx - 166.0, cy - 34.0, 148.0, 68.0), Color(0.0, 0.12, 0.06, 0.72))
			draw_rect(Rect2(lx - 166.0, cy - 34.0, 148.0, 68.0), gcol, false, 5.0)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(lx - 150.0, cy + 16.0), "%d" % int(round(kts)), HORIZONTAL_ALIGNMENT_LEFT, 50, gcol)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(lx - 166.0, cy + tape_half_h + 46.0), "M %.2f" % mach, HORIZONTAL_ALIGNMENT_LEFT, 38, HUD_AMBER if mach > 0.98 else gcol)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(lx - 166.0, cy + tape_half_h + 90.0), "G %.1f" % g_load, HORIZONTAL_ALIGNMENT_LEFT, 38, HUD_AMBER if g_load > 7.0 else gcol)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(lx - 166.0, cy + tape_half_h + 134.0), "α %.1f°" % aoa, HORIZONTAL_ALIGNMENT_LEFT, 38, gcol)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(lx - 166.0, cy + tape_half_h + 178.0), "GAZ %d%%" % int(thr * 100.0), HORIZONTAL_ALIGNMENT_LEFT, 36, HUD_AMBER if ab else gcol)

			# 9. Right Altitude Ladder & Readout (tightened inward to rx = w * 0.79 = 809)
			var rx: float = w * 0.79
			var alt_px_m: float = 0.42
			draw_line(Vector2(rx, cy - tape_half_h), Vector2(rx, cy + tape_half_h), gcol, 4.2)
			var base_alt: int = int(floor(alt_m / 50.0)) * 50
			for a_off: int in range(-300, 350, 50):
				var av: int = base_alt + a_off
				if av < 0:
					continue
				var ay: float = cy - (float(av) - alt_m) * alt_px_m
				if absf(ay - cy) > tape_half_h:
					continue
				var is_maj_a: bool = (av % 100 == 0)
				draw_line(Vector2(rx, ay), Vector2(rx + (20.0 if is_maj_a else 11.0), ay), gcol, 4.0 if is_maj_a else 2.8)
				if is_maj_a and absf(ay - cy) > 46.0:
					CockpitHUD._draw_text_shadowed(self, font, Vector2(rx + 26.0, ay + 12.0), "%d" % av, HORIZONTAL_ALIGNMENT_LEFT, 36, gcol)
			draw_rect(Rect2(rx + 18.0, cy - 34.0, 166.0, 68.0), Color(0.0, 0.12, 0.06, 0.72))
			draw_rect(Rect2(rx + 18.0, cy - 34.0, 166.0, 68.0), gcol, false, 5.0)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(rx + 28.0, cy + 16.0), "%dm" % int(round(alt_m)), HORIZONTAL_ALIGNMENT_LEFT, 46, gcol)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(rx + 18.0, cy + tape_half_h + 46.0), "R %dm" % int(round(agl_m)), HORIZONTAL_ALIGNMENT_LEFT, 38, HUD_AMBER if agl_m < 80.0 else gcol)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(rx + 18.0, cy + tape_half_h + 90.0), "V %+d" % int(round(vsi)), HORIZONTAL_ALIGNMENT_LEFT, 38, gcol)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(rx + 18.0, cy + tape_half_h + 134.0), "YKT %.0f%%" % fuel_pct, HORIZONTAL_ALIGNMENT_LEFT, 36, HUD_AMBER if fuel_pct < 20.0 else gcol)

			# 10. Collimated Target Box + Closure Rate (Vc) + DLZ Range Staple
			if tgt_n_hdg and is_instance_valid(aircraft):
				var tgt_n: Node3D = tgt_n_hdg
				var rel_p: Vector3 = tgt_n.global_position - aircraft.global_position
				var dist_m: float = rel_p.length()
				var dist_km: float = dist_m / 1000.0
				var loc_dir: Vector3 = aircraft.global_transform.basis.inverse() * rel_p.normalized()
				var prog: float = float(telemetry.get("lock_progress", 0.0))
				var tcol: Color = HUD_RED if prog >= 0.99 else HUD_AMBER

				var az_deg: float = rad_to_deg(atan2(loc_dir.x, maxf(0.05, -loc_dir.z)))
				var el_deg: float = rad_to_deg(atan2(loc_dir.y, maxf(0.05, -loc_dir.z)))
				var on_glass: bool = (-loc_dir.z > 0.05) and absf(az_deg) < 18.0 and absf(el_deg) < 14.0
				var tx_p: float = clampf(cx + az_deg * px_per_deg, lx + 70.0, rx - 140.0)
				var ty_p: float = clampf(cy - el_deg * px_per_deg, 185.0, h - 310.0)
				var t_scr := Vector2(tx_p, ty_p)
				var half_sz: float = 30.0
				draw_rect(Rect2(t_scr - Vector2(half_sz, half_sz), Vector2(half_sz * 2.0, half_sz * 2.0)), tcol, false, 4.6)
				if not on_glass:
					draw_line(t_scr + Vector2(-16.0, -16.0), t_scr + Vector2(16.0, 16.0), tcol, 3.8)

				var tvel: Vector3 = CockpitHUD._get_target_velocity(tgt_n)
				var ac_vel: Vector3 = telemetry.get("flight_path_vel", Vector3.ZERO) as Vector3
				var vc_mps: float = (ac_vel - tvel).dot(rel_p.normalized())
				var vc_kts: int = int(round(vc_mps * 1.94384))
				CockpitHUD._draw_text_shadowed(self, font, t_scr + Vector2(-60.0, half_sz + 38.0), "%.1f KM" % dist_km, HORIZONTAL_ALIGNMENT_LEFT, 36, tcol)
				CockpitHUD._draw_text_shadowed(self, font, t_scr + Vector2(-72.0, half_sz + 76.0), "Vc %+d" % vc_kts, HORIZONTAL_ALIGNMENT_LEFT, 34, tcol)

				# DLZ Range Staple
				var dlz_x: float = rx - 58.0
				var dlz_top: float = cy - 105.0
				var dlz_bot: float = cy + 105.0
				var dlz_h: float = dlz_bot - dlz_top
				var max_dlz_km: float = 22.0
				draw_line(Vector2(dlz_x, dlz_top), Vector2(dlz_x, dlz_bot), gcol, 4.2)
				draw_line(Vector2(dlz_x - 22.0, dlz_top), Vector2(dlz_x, dlz_top), gcol, 4.2)
				draw_line(Vector2(dlz_x - 22.0, dlz_bot), Vector2(dlz_x, dlz_bot), gcol, 4.2)
				var rne_y: float = dlz_bot - (11.0 / max_dlz_km) * dlz_h
				var rmin_y: float = dlz_bot - (1.2 / max_dlz_km) * dlz_h
				draw_line(Vector2(dlz_x - 24.0, rne_y), Vector2(dlz_x + 6.0, rne_y), HUD_AMBER, 4.2)
				draw_line(Vector2(dlz_x - 18.0, rmin_y), Vector2(dlz_x + 6.0, rmin_y), gcol, 3.8)
				var rng_y: float = dlz_bot - clampf(dist_km / max_dlz_km, 0.0, 1.0) * dlz_h
				draw_polyline(PackedVector2Array([
					Vector2(dlz_x + 6.0, rng_y),
					Vector2(dlz_x + 26.0, rng_y - 11.0),
					Vector2(dlz_x + 26.0, rng_y + 11.0),
					Vector2(dlz_x + 6.0, rng_y),
				]), tcol, 4.2)
				if dist_km <= 11.0 and prog >= 0.99:
					CockpitHUD._draw_text_shadowed(self, font, Vector2(dlz_x - 90.0, dlz_bot + 40.0), "ATIŞ", HORIZONTAL_ALIGNMENT_LEFT, 36, HUD_RED)

			# 11. Bottom Weapon & Config Summary (above glareshield!)
			var wk: int = CockpitHUD._get_telemetry_weapon_kind(telemetry)
			var w_str: String = "GÖKDOĞAN (%d)" % int(telemetry.get("gokdogan_count", 6))
			if wk == 1:
				w_str = "BOZDOĞAN (%d)" % int(telemetry.get("bozdogan_count", 4))
			elif wk == 2:
				w_str = "20MM TOP (%d)" % int(telemetry.get("cannon_ammo", 500))
			CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 170.0, h - 220.0), w_str, HORIZONTAL_ALIGNMENT_CENTER, 38, gcol)
			var cfg_str: String = ""
			if gear_down:
				cfg_str += "TAKIM "
			if flaps_down:
				cfg_str += "FLAP "
			if tailhook:
				cfg_str += "KANCA "
			if not cfg_str.is_empty():
				CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 170.0, h - 172.0), cfg_str, HORIZONTAL_ALIGNMENT_CENTER, 36, HUD_CYAN)

		# 12. Critical Flight Safety & RWR Alerts inside HUD glass
		var warn_sz: int = 44 if is_3d_glass else 22
		if bool(telemetry.get("pullup_warn", false)):
			if fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.35:
				CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - (180.0 if is_3d_glass else 88.0), cy + (135.0 if is_3d_glass else 110.0)), "▲ ÇEK YUKARI ▲", HORIZONTAL_ALIGNMENT_LEFT, warn_sz, HUD_RED)
		elif bool(telemetry.get("stall_warn", false)):
			CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - (140.0 if is_3d_glass else 56.0), cy + (135.0 if is_3d_glass else 110.0)), "STALL UYARI", HORIZONTAL_ALIGNMENT_LEFT, warn_sz, HUD_AMBER)

		if is_3d_glass and (bool(telemetry.get("rwr_threat", false)) or not GameState.active_enemy_missiles.is_empty()):
			if fmod(Time.get_ticks_msec() * 0.007, 1.0) > 0.25:
				var flare_key_3d: String = "[L3]" if GameState.control_mode == GameState.ControlMode.GAMEPAD else "[Z]"
				CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 185.0, cy - 165.0), "⚠ FÜZE İKAZI %s" % flare_key_3d, HORIZONTAL_ALIGNMENT_LEFT, 42, HUD_RED)


class _ScreenHudDraw extends Control:
	var hud_owner: CockpitHUD = null
	var telemetry: Dictionary = {}
	var camera: AircraftCamera = null
	var aircraft: KaanAircraft = null
	var is_cockpit: bool = false
	var vector_overlay: _VectorHudDraw = null

	func _draw() -> void:
		if hud_owner == null or hud_owner._hide_ui:
			return
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var cy: float = h * 0.5
		var font: Font = ThemeDB.fallback_font

		# Subtle top-left live FPS / Quality / Control badge (toggled by F3, hidden in photo/QA mode)
		if hud_owner._show_fps and not GameState.is_photo_mode and not GameState.qa_mode:
			var q_names: Array[String] = ["YÜKSEK", "ORTA", "DÜŞÜK"]
			var q_str: String = q_names[clampi(GameState.quality_level, 0, 2)]
			var m_str: String = GameState.get_control_mode_short_label()
			var fps_i: int = int(round(hud_owner._smooth_fps))
			var fps_col: Color = HUD_GREEN if fps_i >= 50 else (HUD_AMBER if fps_i >= 30 else HUD_RED)
			draw_rect(Rect2(18.0, 16.0, 194.0, 28.0), Color(0.02, 0.04, 0.06, 0.56))
			draw_rect(Rect2(18.0, 16.0, 194.0, 28.0), Color(0.45, 0.72, 0.78, 0.28), false, 1.0)
			CockpitHUD._draw_text_shadowed(self, font, Vector2(26.0, 34.0), "%d FPS · %s · %s" % [fps_i, q_str, m_str], HORIZONTAL_ALIGNMENT_LEFT, 11, fps_col)

		# Optional TACTICAL compact center pitch reference (ONLY when [H] cycles to TACTICAL in external view)
		var show_tactical: bool = (not is_cockpit) and (GameState.hud_mode == GameState.HudMode.TACTICAL)
		if vector_overlay:
			vector_overlay.visible = show_tactical
			if show_tactical:
				vector_overlay.telemetry = telemetry
				vector_overlay.aircraft = aircraft
				vector_overlay.queue_redraw()

		# Critical Pull-Up / Stall alert (always visible in external views)
		if not is_cockpit:
			if bool(telemetry.get("pullup_warn", false)) and fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.35:
				CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 96.0, h * 0.22), "▲ ÇEK YUKARI ▲", HORIZONTAL_ALIGNMENT_LEFT, 22, HUD_RED)
			elif bool(telemetry.get("stall_warn", false)):
				CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 64.0, h * 0.22), "STALL UYARI", HORIZONTAL_ALIGNMENT_LEFT, 20, HUD_AMBER)

		# Target Lock Diamond + World Targets / Aggressors
		if GameState.hud_mode != GameState.HudMode.HIDDEN:
			_draw_targets_and_lock(font, w, h)

		# External Chase / Wing / Tail Fighter Tape HUD (MINIMAL & TACTICAL)
		if not is_cockpit and GameState.hud_mode != GameState.HudMode.HIDDEN:
			_draw_landmark_pips(font, w, h)
			_draw_compass_ribbon(font, w, cx)
			_draw_airspeed_tape(font, h)
			_draw_altitude_tape(font, w, h)
			_draw_center_aim_and_fpv(font, w, h)
			_draw_ils_director(font, cx, cy)
			_draw_rwr_and_caution(font, w, h, cx, cy)
			_draw_bottom_left_status(font, h)
			_draw_bottom_right_weapons(font, w, h)

		# Military Radio Subtitle Card with Callsign Pill & Animated Waveform
		if hud_owner._sub_timer > 0.0:
			_draw_radio_card(font, w, h)

		# Right-Side Carrier / Runway Landing Evaluation Scorecard (only when not crashed)
		if not hud_owner._is_crashed and hud_owner._landing_timer > 0.0 and not hud_owner._landing_grade.is_empty():
			_draw_landing_scorecard(font, w, h)

		# Toast Notification (top-right, cleanly away from top compass ribbon)
		if hud_owner._toast_timer > 0.0:
			var tw: float = 350.0
			var tx: float = w - tw - 24.0
			draw_rect(Rect2(tx, 20.0, tw, 60.0), Color(0.03, 0.05, 0.07, 0.84))
			draw_rect(Rect2(tx, 20.0, 3.5, 60.0), hud_owner._toast_color)
			draw_rect(Rect2(tx, 20.0, tw, 60.0), Color(0.45, 0.72, 0.78, 0.34), false, 1.0)
			draw_string(font, Vector2(tx + 14.0, 42.0), hud_owner._toast_title, HORIZONTAL_ALIGNMENT_LEFT, int(tw - 24.0), 15, hud_owner._toast_color)
			draw_string(font, Vector2(tx + 14.0, 64.0), hud_owner._toast_body, HORIZONTAL_ALIGNMENT_LEFT, int(tw - 24.0), 13, Color(0.92, 0.96, 0.98))

		# Dramatic Crash / Retry Cinematic Overlay
		if hud_owner._is_crashed:
			_draw_crash_banner(font, w, h, cx, cy)

	func _draw_targets_and_lock(font: Font, w: float, h: float) -> void:
		if camera == null:
			return
		var locked_n: Node3D = CockpitHUD._valid_node3d(telemetry.get("locked_target"))

		for ag in get_tree().get_nodes_in_group("aggressors"):
			var ag_n: Node3D = CockpitHUD._valid_node3d(ag)
			if ag_n and ag_n != locked_n:
				var ap: Vector3 = ag_n.global_position
				if not camera.is_position_behind(ap):
					var asp: Vector2 = camera.unproject_position(ap)
					if asp.x > 30.0 and asp.x < w - 30.0 and asp.y > 30.0 and asp.y < h - 30.0:
						var dk: float = camera.global_position.distance_to(ap) / 1000.0
						draw_rect(Rect2(asp - Vector2(10.0, 10.0), Vector2(20.0, 20.0)), Color(1.0, 0.36, 0.28, 0.85), false, 1.8)
						CockpitHUD._draw_text_shadowed(self, font, asp + Vector2(14.0, 5.0), "DÜŞMAN · %.1f km" % dk, HORIZONTAL_ALIGNMENT_LEFT, 13, Color(1.0, 0.45, 0.35, 0.92))

		if locked_n:
			var tpos: Vector3 = locked_n.global_position
			if not camera.is_position_behind(tpos):
				var sp: Vector2 = camera.unproject_position(tpos)
				var prog: float = float(telemetry.get("lock_progress", 0.0))
				var col: Color = HUD_RED if prog >= 0.99 else HUD_AMBER
				var r: float = 20.0 - prog * 4.5
				draw_polyline(PackedVector2Array([
					sp + Vector2(0.0, -r), sp + Vector2(r, 0.0), sp + Vector2(0.0, r), sp + Vector2(-r, 0.0), sp + Vector2(0.0, -r)
				]), col, 2.2)
				var dist_km: float = camera.global_position.distance_to(tpos) / 1000.0
				var status_txt: String = "KİLİT · %.1f km" % dist_km if prog >= 0.99 else "TAKİP · %.1f km" % dist_km
				CockpitHUD._draw_text_shadowed(self, font, sp + Vector2(-42.0, r + 17.0), status_txt, HORIZONTAL_ALIGNMENT_LEFT, 13, col)

	func _draw_compass_ribbon(font: Font, _w: float, cx: float) -> void:
		var hdg: float = float(telemetry.get("heading_deg", 0.0))
		var rib_w: float = 360.0
		var half_w: float = rib_w * 0.5
		var top_y: float = 16.0
		var px_deg: float = 4.5

		draw_rect(Rect2(cx - half_w - 10.0, top_y, rib_w + 20.0, 42.0), HUD_BACKDROP)

		var tick_lines := PackedVector2Array([Vector2(cx - half_w, top_y + 28.0), Vector2(cx + half_w, top_y + 28.0)])
		var labels: Array[Array] = []
		var base_h: int = int(floor(hdg / 5.0)) * 5
		for off_d: int in range(-45, 50, 5):
			var tick_h: int = posmod(base_h + off_d, 360)
			var delta_d: float = wrapf(float(tick_h) - hdg, -180.0, 180.0)
			var tx: float = cx + delta_d * px_deg
			if absf(tx - cx) > half_w:
				continue
			var is_card: bool = CockpitHUD.CARDINALS.has(tick_h)
			var is_maj: bool = (tick_h % 15 == 0) or is_card
			var tick_len: float = 10.0 if is_maj else 6.0
			tick_lines.append(Vector2(tx, top_y + 28.0))
			tick_lines.append(Vector2(tx, top_y + 28.0 - tick_len))
			if is_card and absf(tx - cx) > 42.0:
				var c_lbl: String = str(CockpitHUD.CARDINALS[tick_h])
				labels.append([Vector2(tx - float(c_lbl.length()) * 4.5, top_y + 15.0), c_lbl, 14, HUD_CYAN])
			elif tick_h % 30 == 0 and absf(tx - cx) > 42.0:
				var n_lbl: String = "%03d" % tick_h
				labels.append([Vector2(tx - 13.0, top_y + 15.0), n_lbl, 13, Color(0.90, 0.95, 0.98, 0.90)])

		draw_multiline(tick_lines, Color(0.90, 0.96, 1.0, 0.78), 1.8)

		if is_instance_valid(aircraft):
			var tgt_n_rib: Node3D = CockpitHUD._valid_node3d(telemetry.get("locked_target"))
			if tgt_n_rib:
				var tb: float = CockpitHUD._bearing_deg_to(aircraft.global_position, tgt_n_rib.global_position)
				var td: float = clampf(wrapf(tb - hdg, -180.0, 180.0) * px_deg, -half_w, half_w)
				var bx: float = cx + td
				draw_colored_polygon(PackedVector2Array([Vector2(bx, top_y + 29.0), Vector2(bx - 5.5, top_y + 37.0), Vector2(bx + 5.5, top_y + 37.0)]), HUD_RED)
			elif GameState.world_ref and GameState.world_ref.tcg_anadolu and is_instance_valid(GameState.world_ref.tcg_anadolu):
				var cb: float = CockpitHUD._bearing_deg_to(aircraft.global_position, GameState.world_ref.tcg_anadolu.global_position)
				var cd: float = clampf(wrapf(cb - hdg, -180.0, 180.0) * px_deg, -half_w, half_w)
				var cx_c: float = cx + cd
				draw_colored_polygon(PackedVector2Array([Vector2(cx_c, top_y + 29.0), Vector2(cx_c - 5.0, top_y + 36.0), Vector2(cx_c + 5.0, top_y + 36.0)]), HUD_CYAN)

		draw_rect(Rect2(cx - 34.0, top_y + 3.0, 68.0, 23.0), Color(0.03, 0.06, 0.09, 0.86))
		draw_rect(Rect2(cx - 34.0, top_y + 3.0, 68.0, 23.0), Color(0.76, 0.93, 1.0, 0.82), false, 1.5)
		draw_colored_polygon(PackedVector2Array([Vector2(cx, top_y + 29.0), Vector2(cx - 4.5, top_y + 35.0), Vector2(cx + 4.5, top_y + 35.0)]), HUD_WHITE)

		for lbl_item: Array in labels:
			draw_string(font, lbl_item[0] as Vector2, str(lbl_item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(lbl_item[2]), lbl_item[3] as Color)
		draw_string(font, Vector2(cx - 21.0, top_y + 20.0), "%03d°" % int(round(hdg)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HUD_WHITE)

	func _draw_airspeed_tape(font: Font, h: float) -> void:
		var kts: float = float(telemetry.get("ias_knots", 0.0))
		var mach: float = float(telemetry.get("mach", 0.0))
		var g_v: float = float(telemetry.get("g_load", 1.0))
		var aoa: float = float(telemetry.get("aoa_deg", 0.0))

		var box_x: float = 68.0
		var spine_x: float = 152.0
		var tape_cy: float = h * 0.48
		var half_h: float = 114.0
		var px_kt: float = 1.45

		draw_rect(Rect2(box_x - 10.0, tape_cy - half_h - 24.0, 96.0, half_h * 2.0 + 32.0), HUD_BACKDROP)
		draw_rect(Rect2(box_x - 10.0, tape_cy + half_h + 10.0, 184.0, 26.0), HUD_BACKDROP)

		var tick_lines := PackedVector2Array([Vector2(spine_x, tape_cy - half_h), Vector2(spine_x, tape_cy + half_h)])
		var labels: Array[Array] = []
		var base_s: int = int(floor(kts / 10.0)) * 10
		for off_s: int in range(-90, 100, 10):
			var sv: int = base_s + off_s
			if sv < 0:
				continue
			var sy: float = tape_cy - (float(sv) - kts) * px_kt
			if absf(sy - tape_cy) > half_h:
				continue
			var is_maj: bool = (sv % 50 == 0)
			tick_lines.append(Vector2(spine_x - (13.0 if is_maj else 7.0), sy))
			tick_lines.append(Vector2(spine_x, sy))
			if is_maj and absf(sy - tape_cy) > 30.0:
				labels.append([Vector2(spine_x - 50.0, sy + 5.0), "%d" % sv])

		draw_multiline(tick_lines, Color(0.92, 0.97, 1.0, 0.78), 1.8)

		var pts := PackedVector2Array([
			Vector2(box_x, tape_cy - 17.0),
			Vector2(spine_x - 12.0, tape_cy - 17.0),
			Vector2(spine_x - 2.0, tape_cy),
			Vector2(spine_x - 12.0, tape_cy + 17.0),
			Vector2(box_x, tape_cy + 17.0),
			Vector2(box_x, tape_cy - 17.0),
		])
		draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4]]), Color(0.03, 0.06, 0.09, 0.86))
		draw_polyline(pts, Color(0.76, 0.93, 1.0, 0.86), 1.8)

		draw_string(font, Vector2(box_x + 4.0, tape_cy - half_h - 6.0), "HIZ KT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.76, 0.92, 0.98, 0.90))
		for lbl_item: Array in labels:
			draw_string(font, lbl_item[0] as Vector2, str(lbl_item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.90, 0.96, 0.99, 0.90))
		draw_string(font, Vector2(box_x + 9.0, tape_cy + 7.0), "%d" % int(round(kts)), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, HUD_WHITE)
		var sub_col: Color = HUD_AMBER if (mach > 0.98 or g_v > 6.5) else Color(0.88, 0.95, 0.99, 0.95)
		draw_string(font, Vector2(box_x - 4.0, tape_cy + half_h + 28.0), "M %.2f · %.1fG · α %.1f°" % [mach, g_v, aoa], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, sub_col)

	func _draw_altitude_tape(font: Font, w: float, h: float) -> void:
		var alt_m: float = float(telemetry.get("alt_msl_m", 0.0))
		var agl_m: float = float(telemetry.get("alt_agl_m", 0.0))
		var vsi: float = float(telemetry.get("vsi_mps", 0.0))

		var spine_x: float = w - 152.0
		var box_r: float = w - 62.0
		var tape_cy: float = h * 0.48
		var half_h: float = 114.0
		var px_m: float = 0.38

		draw_rect(Rect2(spine_x - 4.0, tape_cy - half_h - 24.0, 96.0, half_h * 2.0 + 32.0), HUD_BACKDROP)
		draw_rect(Rect2(spine_x - 38.0, tape_cy + half_h + 10.0, 158.0, 26.0), HUD_BACKDROP)

		var tick_lines := PackedVector2Array([Vector2(spine_x, tape_cy - half_h), Vector2(spine_x, tape_cy + half_h)])
		var labels: Array[Array] = []
		var base_a: int = int(floor(alt_m / 50.0)) * 50
		for off_a: int in range(-350, 400, 50):
			var av: int = base_a + off_a
			if av < 0:
				continue
			var ay: float = tape_cy - (float(av) - alt_m) * px_m
			if absf(ay - tape_cy) > half_h:
				continue
			var is_maj: bool = (av % 100 == 0)
			tick_lines.append(Vector2(spine_x, ay))
			tick_lines.append(Vector2(spine_x + (13.0 if is_maj else 7.0), ay))
			if is_maj and absf(ay - tape_cy) > 30.0:
				labels.append([Vector2(spine_x + 17.0, ay + 5.0), "%d" % av])

		draw_multiline(tick_lines, Color(0.92, 0.97, 1.0, 0.78), 1.8)

		var pts := PackedVector2Array([
			Vector2(box_r, tape_cy - 17.0),
			Vector2(spine_x + 12.0, tape_cy - 17.0),
			Vector2(spine_x + 2.0, tape_cy),
			Vector2(spine_x + 12.0, tape_cy + 17.0),
			Vector2(box_r, tape_cy + 17.0),
			Vector2(box_r, tape_cy - 17.0),
		])
		draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4]]), Color(0.03, 0.06, 0.09, 0.86))
		draw_polyline(pts, Color(0.76, 0.93, 1.0, 0.86), 1.8)

		draw_string(font, Vector2(spine_x + 12.0, tape_cy - half_h - 6.0), "İRT m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.76, 0.92, 0.98, 0.90))
		for lbl_item: Array in labels:
			draw_string(font, lbl_item[0] as Vector2, str(lbl_item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.90, 0.96, 0.99, 0.90))
		draw_string(font, Vector2(spine_x + 17.0, tape_cy + 7.0), "%d" % int(round(alt_m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, HUD_WHITE)
		var sub_col: Color = HUD_AMBER if agl_m < 80.0 else Color(0.88, 0.95, 0.99, 0.95)
		draw_string(font, Vector2(spine_x - 32.0, tape_cy + half_h + 28.0), "R %dm · VS %+d" % [int(round(agl_m)), int(round(vsi))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, sub_col)

	func _draw_center_aim_and_fpv(font: Font, w: float, h: float) -> void:
		if camera == null or aircraft == null or not is_instance_valid(aircraft):
			return

		var ac_pos: Vector3 = aircraft.global_position
		var ac_fwd: Vector3 = -aircraft.global_transform.basis.z
		var vel_v: Vector3 = telemetry.get("flight_path_vel", Vector3.ZERO) as Vector3

		if vel_v.length() > 15.0:
			var fpv_w: Vector3 = ac_pos + vel_v.normalized() * 450.0
			if not camera.is_position_behind(fpv_w):
				var fpv_sp: Vector2 = camera.unproject_position(fpv_w)
				if fpv_sp.x > 40.0 and fpv_sp.x < w - 40.0 and fpv_sp.y > 40.0 and fpv_sp.y < h - 40.0:
					var fc := Color(0.38, 0.96, 0.70, 0.68)
					draw_arc(fpv_sp, 8.5, 0.0, TAU, 20, fc, 1.6)
					draw_line(fpv_sp + Vector2(-16.0, 0.0), fpv_sp + Vector2(-8.5, 0.0), fc, 1.6)
					draw_line(fpv_sp + Vector2(8.5, 0.0), fpv_sp + Vector2(16.0, 0.0), fc, 1.6)
					draw_line(fpv_sp + Vector2(0.0, -8.5), fpv_sp + Vector2(0.0, -15.0), fc, 1.6)

		if camera.mode == AircraftCamera.Mode.CHASE or camera.mode == AircraftCamera.Mode.TAIL_CLOSE:
			var bore_w: Vector3 = ac_pos + ac_fwd * 450.0
			var aim_v: Vector3 = telemetry.get("aim_dir", ac_fwd) as Vector3
			var aim_w: Vector3 = ac_pos + aim_v * 450.0

			var bore_sp := Vector2(w * 0.5, h * 0.5)
			var has_bore: bool = false
			if not camera.is_position_behind(bore_w):
				bore_sp = camera.unproject_position(bore_w)
				has_bore = true
				var bc := Color(0.55, 0.96, 0.78, 0.72)
				draw_line(bore_sp + Vector2(-9.0, 0.0), bore_sp + Vector2(-3.0, 0.0), bc, 1.8)
				draw_line(bore_sp + Vector2(3.0, 0.0), bore_sp + Vector2(9.0, 0.0), bc, 1.8)
				draw_line(bore_sp + Vector2(0.0, -9.0), bore_sp + Vector2(0.0, -3.0), bc, 1.8)
				draw_line(bore_sp + Vector2(0.0, 3.0), bore_sp + Vector2(0.0, 9.0), bc, 1.8)

			if int(telemetry.get("control_mode", 0)) == GameState.ControlMode.MOUSE_AIM and not camera.is_free_looking():
				if not camera.is_position_behind(aim_w):
					var aim_sp: Vector2 = camera.unproject_position(aim_w)
					if has_bore and bore_sp.distance_to(aim_sp) > 22.0:
						draw_line(bore_sp, aim_sp, Color(0.85, 0.95, 1.0, 0.24), 1.4)
					draw_arc(aim_sp, 15.0, 0.0, TAU, 28, Color(0.92, 0.97, 1.0, 0.80), 1.8)
					draw_circle(aim_sp, 2.4, Color(0.95, 0.99, 1.0, 0.92))

		var wk: int = CockpitHUD._get_telemetry_weapon_kind(telemetry)
		var tgt_n: Node3D = CockpitHUD._valid_node3d(telemetry.get("locked_target"))
		if wk == 2 and tgt_n:
			var lead_w: Vector3 = CockpitHUD._compute_cannon_lead(ac_pos, vel_v, tgt_n)
			if not camera.is_position_behind(lead_w):
				var lead_sp: Vector2 = camera.unproject_position(lead_w)
				var tgt_sp: Vector2 = camera.unproject_position(tgt_n.global_position) if not camera.is_position_behind(tgt_n.global_position) else lead_sp
				var dist_m: float = ac_pos.distance_to(tgt_n.global_position)
				var p_col: Color = HUD_GREEN if dist_m < 2200.0 else HUD_AMBER
				draw_line(tgt_sp, lead_sp, Color(p_col.r, p_col.g, p_col.b, 0.45), 1.4)
				draw_arc(lead_sp, 13.0, 0.0, TAU, 24, p_col, 2.2)
				draw_circle(lead_sp, 2.8, p_col)
				if dist_m < 2200.0:
					CockpitHUD._draw_text_shadowed(self, font, lead_sp + Vector2(18.0, 5.0), "TOP MENZİL", HORIZONTAL_ALIGNMENT_LEFT, 13, p_col)

	func _draw_ils_director(font: Font, cx: float, cy: float) -> void:
		if not bool(telemetry.get("ils_active", false)):
			return
		var loc_dev: float = clampf(float(telemetry.get("ils_loc_err", telemetry.get("ils_loc_dev", 0.0))), -1.0, 1.0)
		var gs_dev: float = clampf(float(telemetry.get("ils_gs_err", telemetry.get("ils_gs_dev", 0.0))), -1.0, 1.0)
		var kts: int = int(round(float(telemetry.get("ias_knots", 0.0))))
		var dist_km: float = float(telemetry.get("ils_dist_km", 0.0))
		var is_app_cfg: bool = bool(telemetry.get("gear_down", false)) or bool(telemetry.get("flaps_down", false)) or float(telemetry.get("alt_agl_m", 999.0)) < 420.0 or kts < 220
		var ia: float = 0.94 if is_app_cfg else 0.48

		var loc_y: float = cy - 118.0
		var loc_w: float = 96.0
		draw_line(Vector2(cx - loc_w, loc_y), Vector2(cx + loc_w, loc_y), Color(0.75, 0.92, 1.0, 0.55 * ia), 1.8)
		for dot_x: float in [-loc_w * 0.66, -loc_w * 0.33, loc_w * 0.33, loc_w * 0.66]:
			draw_circle(Vector2(cx + dot_x, loc_y), 2.2, Color(0.8, 0.95, 1.0, 0.62 * ia))
		var loc_nx: float = cx + loc_dev * loc_w
		draw_line(Vector2(loc_nx, loc_y - 11.0), Vector2(loc_nx, loc_y + 11.0), Color(HUD_CYAN.r, HUD_CYAN.g, HUD_CYAN.b, ia), 3.0)

		var gs_x: float = cx + 186.0
		var gs_h: float = 72.0
		draw_line(Vector2(gs_x, cy - gs_h), Vector2(gs_x, cy + gs_h), Color(0.75, 0.92, 1.0, 0.55 * ia), 1.8)
		for dot_y: float in [-gs_h * 0.66, -gs_h * 0.33, gs_h * 0.33, gs_h * 0.66]:
			draw_circle(Vector2(gs_x, cy + dot_y), 2.2, Color(0.8, 0.95, 1.0, 0.62 * ia))
		var gs_ny: float = cy + gs_dev * gs_h
		draw_line(Vector2(gs_x - 11.0, gs_ny), Vector2(gs_x + 11.0, gs_ny), Color(HUD_CYAN.r, HUD_CYAN.g, HUD_CYAN.b, ia), 3.0)

		var spd_col: Color = HUD_GREEN if (kts >= 125 and kts <= 158) else HUD_AMBER
		spd_col.a = ia
		draw_rect(Rect2(cx - 102.0, loc_y - 34.0, 204.0, 22.0), Color(0.02, 0.04, 0.06, 0.42 * ia))
		CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 94.0, loc_y - 18.0), "YAKLAŞMA: %d KT · %.1f km" % [kts, dist_km], HORIZONTAL_ALIGNMENT_LEFT, 14, spd_col)

	func _draw_rwr_and_caution(font: Font, _w: float, _h: float, cx: float, cy: float) -> void:
		var has_rwr: bool = bool(telemetry.get("rwr_threat", false)) or not GameState.active_enemy_missiles.is_empty()
		var eng_dmg: float = float(telemetry.get("engine_damage", 0.0))
		var hull_hp: float = float(telemetry.get("hull_hp", 100.0))
		var pulse: float = 0.55 + 0.45 * sin(float(Time.get_ticks_msec()) * 0.012)

		if has_rwr:
			var rwr_col := Color(1.0, 0.22, 0.20, clampf(0.45 + pulse * 0.55, 0.0, 1.0))
			var brg_deg: float = float(telemetry.get("rwr_bearing_deg", 0.0))
			var hdg: float = float(telemetry.get("heading_deg", 0.0))
			if not telemetry.has("rwr_bearing_deg") and not GameState.active_enemy_missiles.is_empty() and is_instance_valid(aircraft):
				var m0: Node3D = CockpitHUD._valid_node3d(GameState.active_enemy_missiles[0])
				if m0:
					brg_deg = CockpitHUD._bearing_deg_to(aircraft.global_position, m0.global_position)
			var rel_rad: float = deg_to_rad(brg_deg - hdg) - PI * 0.5
			draw_arc(Vector2(cx, cy), 148.0, rel_rad - 0.35, rel_rad + 0.35, 18, rwr_col, 3.4)

			var bw: float = 304.0
			draw_rect(Rect2(cx - bw * 0.5, 64.0, bw, 32.0), Color(0.28, 0.02, 0.02, 0.82))
			draw_rect(Rect2(cx - bw * 0.5, 64.0, bw, 32.0), rwr_col, false, 1.8)
			var rwr_txt: String = "⚠ FÜZE İKAZI — FLARE [L3]" if GameState.control_mode == GameState.ControlMode.GAMEPAD else "⚠ FÜZE İKAZI — FLARE [Z]"
			CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 128.0, 85.0), rwr_txt, HORIZONTAL_ALIGNMENT_LEFT, 15, HUD_RED)

		if eng_dmg > 0.2 or hull_hp < 80.0:
			var c_y: float = 102.0 if has_rwr else 66.0
			var c_col := Color(1.0, 0.70, 0.18, clampf(0.50 + pulse * 0.50, 0.0, 1.0))
			draw_rect(Rect2(cx - 134.0, c_y, 268.0, 26.0), Color(0.18, 0.10, 0.02, 0.78))
			draw_rect(Rect2(cx - 134.0, c_y, 268.0, 26.0), c_col, false, 1.4)
			var dmg_pct: int = maxi(int(eng_dmg * 100.0), int(100.0 - hull_hp))
			CockpitHUD._draw_text_shadowed(self, font, Vector2(cx - 114.0, c_y + 18.0), "⚠ ANA İKAZ — HASAR %d%%" % dmg_pct, HORIZONTAL_ALIGNMENT_LEFT, 13, c_col)

	func _draw_bottom_left_status(font: Font, h: float) -> void:
		var thr: float = float(telemetry.get("throttle", 0.0))
		var ab: bool = bool(telemetry.get("ab_active", false))
		var fuel: float = float(telemetry.get("fuel_pct", 100.0))
		var thr_col: Color = Color(1.0, 0.56, 0.16) if ab else Color(0.32, 0.94, 0.66)

		var chip_x: float = 24.0
		var chip_y: float = h - 76.0
		var chips: Array[Array] = []
		if bool(telemetry.get("gear_down", false)):
			chips.append(["TAKIM", HUD_CYAN])
		if bool(telemetry.get("flaps_down", false)):
			chips.append(["FLAP", HUD_GREEN])
		if bool(telemetry.get("tailhook_down", false)):
			chips.append(["KANCA", HUD_AMBER])
		if bool(telemetry.get("brake_on", false)):
			chips.append(["FREN", HUD_AMBER])
		if bool(telemetry.get("autopilot_on", false)):
			chips.append(["OTO", HUD_CYAN])
		if bool(telemetry.get("canopy_open", false)):
			chips.append(["KANOPİ", HUD_AMBER])
		if GameState.score_kills > 0:
			chips.append(["İMHA %d" % GameState.score_kills, HUD_RED])

		var chip_labels: Array[Array] = []
		for ch: Array in chips:
			var lbl: String = str(ch[0])
			var col: Color = ch[1] as Color
			var cw: float = float(lbl.length()) * 8.4 + 18.0
			draw_rect(Rect2(chip_x, chip_y, cw, 22.0), Color(0.02, 0.05, 0.07, 0.72))
			draw_rect(Rect2(chip_x, chip_y, cw, 22.0), Color(col.r, col.g, col.b, 0.72), false, 1.2)
			chip_labels.append([Vector2(chip_x + 8.0, chip_y + 16.0), lbl, col])
			chip_x += cw + 6.0

		var bar_y: float = h - 46.0
		draw_rect(Rect2(24.0, bar_y, 294.0, 26.0), Color(0.02, 0.04, 0.06, 0.56))
		draw_rect(Rect2(114.0, bar_y + 10.0, 88.0, 6.0), Color(0.15, 0.22, 0.26, 0.78))
		draw_rect(Rect2(114.0, bar_y + 10.0, 88.0 * clampf(thr / 1.2, 0.0, 1.0), 6.0), thr_col)

		for cl_item: Array in chip_labels:
			draw_string(font, cl_item[0] as Vector2, str(cl_item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, cl_item[2] as Color)
		draw_string(font, Vector2(32.0, bar_y + 18.0), "GAZ %d%%" % int(thr * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, thr_col)
		var f_col: Color = HUD_AMBER if fuel < 20.0 else Color(0.84, 0.94, 0.98, 0.96)
		draw_string(font, Vector2(212.0, bar_y + 18.0), "YAKIT %.0f%%" % fuel, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, f_col)

	func _draw_bottom_right_weapons(font: Font, w: float, h: float) -> void:
		var wk: int = CockpitHUD._get_telemetry_weapon_kind(telemetry)
		var gd_cnt: int = int(telemetry.get("gokdogan_count", 6))
		var bz_cnt: int = int(telemetry.get("bozdogan_count", 4))
		var top_cnt: int = int(telemetry.get("cannon_ammo", 500))
		var fl_cnt: int = int(telemetry.get("flare_count", 60))

		var rows: Array[Array] = [
			["GÖKDOĞAN BVR", "x%d" % gd_cnt, wk == 0],
			["BOZDOĞAN WVR", "x%d" % bz_cnt, wk == 1],
			["20MM TOP", "%d" % top_cnt, wk == 2],
			["FLARE", "x%d" % fl_cnt, false],
		]

		var rx: float = w - 232.0
		var y_base: float = h - 126.0
		var is_gp: bool = GameState.control_mode == GameState.ControlMode.GAMEPAD
		var hint_txt: String = "[RT/LT] Gaz · [A] Top · [B] Füze · [L3] Flare · [Start] Menü" if is_gp else "[H] HUD · [U] Fare · [Z] Flare · [Esc] Menü"
		var hint_w: float = 416.0 if is_gp else 320.0
		draw_rect(Rect2(rx - 14.0, y_base - 18.0, 222.0, 94.0), Color(0.02, 0.04, 0.06, 0.48))
		draw_rect(Rect2(w - hint_w - 24.0, h - 38.0, hint_w, 22.0), Color(0.02, 0.04, 0.06, 0.48))
		var y_cur: float = y_base
		for r: Array in rows:
			if bool(r[2]):
				draw_rect(Rect2(rx - 12.0, y_cur - 15.0, 218.0, 20.0), Color(0.04, 0.07, 0.09, 0.68))
				draw_rect(Rect2(rx - 12.0, y_cur - 15.0, 3.5, 20.0), HUD_AMBER)
			y_cur += 22.0

		y_cur = y_base
		for r: Array in rows:
			var col: Color = HUD_AMBER if bool(r[2]) else Color(0.88, 0.95, 0.98, 0.92)
			draw_string(font, Vector2(rx, y_cur), str(r[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
			draw_string(font, Vector2(w - 64.0, y_cur), str(r[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
			y_cur += 22.0
		draw_string(font, Vector2(w - hint_w - 14.0, h - 22.0), hint_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.86, 0.94, 0.98, 0.90))

	func _draw_radio_card(font: Font, w: float, h: float) -> void:
		var spk: String = hud_owner._sub_speaker
		var txt: String = hud_owner._sub_text
		var bx: float = 24.0 if not is_cockpit else (w - 560.0) * 0.5
		var bw: float = clampf(maxf(float(txt.length()) * 8.2 + 56.0, float(spk.length()) * 9.5 + 140.0), 340.0, 580.0)
		var by: float = (h - 150.0) if not is_cockpit else (h - 88.0)
		var bh: float = 60.0

		draw_rect(Rect2(bx, by, bw, bh), Color(0.03, 0.05, 0.07, 0.84))
		draw_rect(Rect2(bx, by, 3.5, bh), HUD_CYAN)
		draw_rect(Rect2(bx, by, bw, bh), Color(0.32, 0.75, 0.72, 0.45), false, 1.0)

		var pill_w: float = float(spk.length()) * 8.5 + 20.0
		draw_rect(Rect2(bx + 12.0, by + 7.0, pill_w, 19.0), Color(0.14, 0.34, 0.38, 0.86))
		draw_string(font, Vector2(bx + 20.0, by + 21.0), spk, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HUD_CYAN)

		var t_ms: float = float(Time.get_ticks_msec()) * 0.015
		var wx0: float = bx + 20.0 + pill_w
		for bi: int in range(6):
			var amp: float = 3.0 + 7.5 * (0.5 + 0.5 * sin(t_ms + float(bi) * 1.45))
			draw_rect(Rect2(wx0 + float(bi) * 5.0, by + 16.5 - amp * 0.5, 3.0, amp), HUD_GREEN)

		draw_string(font, Vector2(bx + 12.0, by + 46.0), txt, HORIZONTAL_ALIGNMENT_LEFT, int(bw - 24.0), 14, Color(0.95, 0.98, 0.96))

	func _draw_landing_scorecard(font: Font, w: float, h: float) -> void:
		var gr: Dictionary = hud_owner._landing_grade
		var alpha: float = clampf(hud_owner._landing_timer / 0.8, 0.0, 1.0)
		var card_w: float = 368.0
		var card_h: float = 242.0
		var cx0: float = w - card_w - 24.0
		var cy0: float = h * 0.135

		var score: int = clampi(int(gr.get("score", 0)), 0, 100)
		var score_col: Color = HUD_GREEN if score >= 80 else (HUD_AMBER if score >= 55 else HUD_RED)
		score_col.a *= alpha

		var label_raw: String = str(gr.get("label", ""))
		var site_s: String = str(gr.get("site", "")).to_upper()
		var surface_s: String = str(gr.get("surface", "")).to_upper()
		var is_runway: bool = surface_s.contains("RUNWAY") or surface_s.contains("PİST") or site_s.contains("SARIYAR") or label_raw.to_upper().contains("SARIYAR") or label_raw.to_upper().contains("PİST")
		var header_txt: String = "PİSTE İNİŞ — SARIYAR ÜSSÜ" if is_runway else "GÜVERTEYE İNİŞ — TCG ANADOLU"

		var verdict: String = str(gr.get("verdict", ""))
		if verdict.is_empty():
			if score >= 88:
				verdict = "Mükemmel iniş!"
			elif score >= 70:
				verdict = "Başarılı iniş"
			elif score >= 50:
				verdict = "Biraz sert oldu"
			else:
				verdict = "Çok sert — hasar riski!"

		draw_rect(Rect2(cx0, cy0, card_w, card_h), Color(0.03, 0.05, 0.07, 0.88 * alpha))
		draw_rect(Rect2(cx0, cy0, card_w, 3.0), score_col)
		draw_rect(Rect2(cx0, cy0, card_w, card_h), Color(0.45, 0.72, 0.78, 0.44 * alpha), false, 1.2)

		draw_string(font, Vector2(cx0 + 18.0, cy0 + 28.0), header_txt, HORIZONTAL_ALIGNMENT_LEFT, 250, 13, Color(0.65, 0.88, 0.94, alpha))
		draw_string(font, Vector2(cx0 + 18.0, cy0 + 62.0), verdict, HORIZONTAL_ALIGNMENT_LEFT, 250, 22, Color(0.96, 0.98, 1.0, alpha))

		var ring_c := Vector2(cx0 + card_w - 50.0, cy0 + 50.0)
		var ring_r: float = 29.0
		draw_arc(ring_c, ring_r, 0.0, TAU, 36, Color(0.18, 0.25, 0.30, 0.85 * alpha), 5.0)
		var fill_ang: float = (float(score) / 100.0) * TAU
		draw_arc(ring_c, ring_r, -PI * 0.5, -PI * 0.5 + fill_ang, 36, score_col, 5.0)
		var s_txt: String = "%d" % score
		var s_off: float = 16.0 if score >= 100 else (11.0 if score >= 10 else 6.0)
		draw_string(font, ring_c + Vector2(-s_off, 7.0), s_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.96, 0.99, 1.0, alpha))

		draw_line(Vector2(cx0 + 18.0, cy0 + 96.0), Vector2(cx0 + card_w - 18.0, cy0 + 96.0), Color(0.5, 0.7, 0.8, 0.25 * alpha), 1.0)

		var sink_v: float = absf(float(gr.get("sink_mps", 0.0)))
		var cl_err: float = absf(float(gr.get("centerline_err_m", 0.0)))
		var wire_n: int = int(gr.get("wire_idx", gr.get("wire", gr.get("arrestor_wire", 0))))
		var stop_m: float = float(gr.get("stop_dist_m", gr.get("stopping_dist_m", gr.get("rollout_m", -1.0))))
		var row3_lbl: String = "Yakalanan Tel" if (not is_runway and wire_n > 0) else "Durma Mesafesi"
		var row3_val: String = "%d. Tel" % wire_n if (not is_runway and wire_n > 0) else (
			"%d m" % int(round(stop_m)) if stop_m >= 0.0 else "%.1f m/s" % float(gr.get("rollout_mps", 0.0))
		)
		var row3_q: float = 1.0 if wire_n == 3 else (0.75 if wire_n > 0 else clampf(1.0 - maxf(0.0, stop_m) / 220.0, 0.35, 1.0))

		var metrics: Array[Array] = [
			["Dikey Hız", "%.1f m/s" % sink_v, clampf(1.0 - sink_v / 6.0, 0.15, 1.0)],
			["Merkez Çizgi", "%.1f m" % cl_err, clampf(1.0 - cl_err / 10.0, 0.15, 1.0)],
			[row3_lbl, row3_val, row3_q],
		]

		var ry: float = cy0 + 124.0
		for m: Array in metrics:
			var m_lbl: String = str(m[0])
			var m_val: String = str(m[1])
			var m_q: float = float(m[2])
			var bar_c: Color = HUD_GREEN if m_q >= 0.72 else (HUD_AMBER if m_q >= 0.42 else HUD_RED)
			bar_c.a *= alpha
			draw_string(font, Vector2(cx0 + 18.0, ry), m_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.78, 0.88, 0.92, alpha))
			draw_rect(Rect2(cx0 + 148.0, ry - 9.0, 118.0, 7.0), Color(0.14, 0.20, 0.24, 0.85 * alpha))
			draw_rect(Rect2(cx0 + 148.0, ry - 9.0, 118.0 * m_q, 7.0), bar_c)
			draw_string(font, Vector2(cx0 + 278.0, ry), m_val, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.99, 1.0, alpha))
			ry += 38.0

	func _draw_crash_banner(font: Font, w: float, h: float, cx: float, cy: float) -> void:
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.02, 0.0, 0.0, 0.42))
		var band_h: float = 154.0
		var by: float = cy - band_h * 0.5
		draw_rect(Rect2(0.0, by, w, band_h), Color(0.03, 0.03, 0.04, 0.84))
		draw_line(Vector2(0.0, by), Vector2(w, by), HUD_RED, 2.0)
		draw_line(Vector2(0.0, by + band_h), Vector2(w, by + band_h), HUD_RED, 2.0)

		var title_s: String = "UÇAK DÜŞTÜ"
		draw_string(font, Vector2(cx - 108.0, by + 54.0), title_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, HUD_RED)
		var r_txt: String = hud_owner._crash_reason if not hud_owner._crash_reason.is_empty() else "Uçuş kritik hasarla sonlandı."
		var r_x: float = cx - clampf(float(r_txt.length()) * 4.5, 40.0, 320.0)
		draw_string(font, Vector2(r_x, by + 90.0), r_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.94, 0.96, 0.98))
		var use_gp_hint: bool = GameState.control_mode == GameState.ControlMode.GAMEPAD or GameState.gamepad_connected
		var act_s: String = "[A / Enter] Yeniden Dene   ·   [R] Tekrarı İzle   ·   [Start / Esc] Senaryo Seç" if use_gp_hint else "[Enter] Yeniden Dene   ·   [R] Tekrarı İzle   ·   [Esc] Senaryo Seç"
		var act_x: float = cx - (278.0 if use_gp_hint else 246.0)
		draw_string(font, Vector2(act_x, by + 128.0), act_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HUD_AMBER)

	func _draw_landmark_pips(font: Font, w: float, h: float) -> void:
		if camera == null or GameState.world_ref == null:
			return
		var candidates: Array[Dictionary] = []
		_collect_landmark_node(candidates, GameState.world_ref.tcg_anadolu, "TCG ANADOLU", Color(0.45, 0.85, 1.0, 0.82), w, h)
		_collect_landmark_node(candidates, GameState.world_ref.airbase, "SARIYAR ÜS", Color(0.55, 0.95, 0.68, 0.80), w, h)
		if GameState.world_ref.scenery:
			var sc: WorldScenery = GameState.world_ref.scenery
			_collect_landmark_point(candidates, sc.viaduct_pos + Vector3(0.0, 58.0, 0.0), "VİYADÜK", Color(1.0, 0.72, 0.35, 0.80), w, h)
			_collect_landmark_point(candidates, sc.marina_pos + Vector3(0.0, 18.0, 0.0), "KEMER MARİNA", Color(0.50, 0.92, 0.95, 0.78), w, h)
			_collect_landmark_point(candidates, sc.summit_pos + Vector3(0.0, 32.0, 0.0), "TAHTALI RADAR", Color(0.95, 0.92, 0.86, 0.78), w, h)

		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["dist"]) < float(b["dist"])
		)
		var shown: int = mini(3, candidates.size())
		for i: int in range(shown):
			var item: Dictionary = candidates[i]
			var sp: Vector2 = item["sp"] as Vector2
			var col: Color = item["col"] as Color
			var lbl: String = str(item["label"])
			var dist_m: float = float(item["dist"])
			draw_circle(sp, 3.2, col)
			CockpitHUD._draw_text_shadowed(self, font, sp + Vector2(6.0, 4.0), "%s (%.1f km)" % [lbl, dist_m / 1000.0], HORIZONTAL_ALIGNMENT_LEFT, 12, col)

	func _collect_landmark_node(out: Array[Dictionary], node: Node3D, label: String, col: Color, w: float, h: float) -> void:
		if node == null or not is_instance_valid(node):
			return
		_collect_landmark_point(out, node.global_position + Vector3(0.0, 26.0, 0.0), label, col, w, h)

	func _collect_landmark_point(out: Array[Dictionary], wp: Vector3, label: String, col: Color, w: float, h: float) -> void:
		if camera == null:
			return
		var dist: float = camera.global_position.distance_to(wp)
		if dist < 650.0 or camera.is_position_behind(wp):
			return
		var sp: Vector2 = camera.unproject_position(wp)
		# Exclude left/right tape safe margins, top compass/toast zone, bottom HUD zone, and center KAAN box
		if sp.x < 195.0 or sp.x > w - 195.0 or sp.y < 82.0 or sp.y > h - 160.0:
			return
		if absf(sp.x - w * 0.5) < 200.0 and absf(sp.y - h * 0.5) < 130.0:
			return
		out.append({"sp": sp, "label": label, "col": col, "dist": dist})


func _ready() -> void:
	layer = 5
	GameState.toast_requested.connect(_on_toast)
	GameState.radio_subtitle.connect(_on_subtitle)
	GameState.landing_graded.connect(_on_landing_graded)
	GameState.crash_state_changed.connect(_on_crash_state_changed)
	GameState.scenario_requested.connect(_on_scenario_requested)

	var vig_shader := Shader.new()
	vig_shader.code = VIGNETTE_SHADER_CODE
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = vig_shader
	_vignette_rect = ColorRect.new()
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.material = _vignette_mat
	_vignette_rect.visible = false
	add_child(_vignette_rect)

	_2d_canvas = _ScreenHudDraw.new()
	_2d_canvas.hud_owner = self
	_2d_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_2d_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_2d_canvas)

	var vec := _VectorHudDraw.new()
	vec.is_3d_glass = false
	vec.set_anchors_preset(Control.PRESET_FULL_RECT)
	vec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vec.visible = false
	_2d_canvas.add_child(vec)
	_2d_canvas.vector_overlay = vec


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo:
			if ek.keycode == KEY_F11 and not GameState.qa_mode and not GameState.is_paused:
				if DisplayServer.get_name() != "headless":
					var cur_mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
					var is_fs: bool = (cur_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or cur_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
					if is_fs:
						var scr: Rect2i = DisplayServer.screen_get_usable_rect()
						var win_sz := Vector2i(mini(1600, scr.size.x - 80), mini(900, scr.size.y - 80))
						DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
						DisplayServer.window_set_size(win_sz)
						DisplayServer.window_set_position(scr.position + (scr.size - win_sz) / 2)
					else:
						DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
				get_viewport().set_input_as_handled()
				return
			if ek.keycode == KEY_F3 and not GameState.is_paused and not GameState.is_photo_mode:
				_show_fps = not _show_fps
				if _2d_canvas:
					_2d_canvas.queue_redraw()
				get_viewport().set_input_as_handled()
				return
	if GameState.is_paused or GameState.is_photo_mode:
		return
	if event.is_action_pressed("cycle_hud"):
		var hm: int = GameState.cycle_hud_mode()
		var names: Array[String] = ["SADE (ÖNERİLEN)", "TAKTİK", "GİZLİ"]
		GameState.notify("HUD MODU", names[hm])


func bind_aircraft(kaan: KaanAircraft, cam: AircraftCamera) -> void:
	_aircraft = kaan
	_camera = cam
	_2d_canvas.camera = cam
	_2d_canvas.aircraft = kaan

	if kaan.hud_glass_mesh:
		_3d_vp = SubViewport.new()
		_3d_vp.size = Vector2i(1024, 1024)
		_3d_vp.disable_3d = true
		_3d_vp.transparent_bg = true
		_3d_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(_3d_vp)

		_3d_canvas = _VectorHudDraw.new()
		_3d_canvas.is_3d_glass = true
		_3d_canvas.aircraft = kaan
		_3d_canvas.custom_minimum_size = Vector2(1024, 1024)
		_3d_canvas.size = Vector2(1024, 1024)
		_3d_vp.add_child(_3d_canvas)

		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _3d_vp.get_texture()
		mat.emission_enabled = true
		mat.emission = Color(0.20, 1.0, 0.46)
		mat.emission_energy_multiplier = 1.45
		mat.emission_texture = _3d_vp.get_texture()
		mat.uv1_scale = Vector3(1.0, -1.0, 1.0)
		mat.uv1_offset = Vector3(0.0, 1.0, 0.0)
		kaan.hud_glass_mesh.material_override = mat

	_mfd_display = MFDDisplay.new()
	_mfd_display.name = "MFDDisplay"
	add_child(_mfd_display)
	_mfd_display.setup(kaan)


func clear_overlays() -> void:
	_landing_timer = 0.0
	_landing_grade = {}
	_toast_timer = 0.0
	_sub_timer = 0.0
	_is_crashed = false
	_crash_reason = ""
	if _2d_canvas:
		_2d_canvas.queue_redraw()


func set_photo_hidden(hidden: bool) -> void:
	_hide_ui = hidden
	visible = not hidden
	if _2d_canvas:
		_2d_canvas.queue_redraw()


func set_ui_hidden(hidden: bool) -> void:
	set_photo_hidden(hidden)


func _on_toast(title: String, body: String, col: Color) -> void:
	# Suppress redundant top-right landing toast when right-side Landing Scorecard just opened
	var now_ms: int = Time.get_ticks_msec()
	if _landing_timer > 0.0 and (now_ms - _last_landing_ms) < 500:
		return
	_toast_title = title
	_toast_body = body
	_toast_color = col
	_toast_timer = 4.0


func _on_subtitle(speaker: String, text: String, dur: float) -> void:
	_sub_speaker = speaker
	_sub_text = text
	_sub_timer = dur


func _on_landing_graded(grade: Dictionary) -> void:
	_landing_grade = grade
	_landing_timer = _landing_max_time
	_toast_timer = 0.0
	_last_landing_ms = Time.get_ticks_msec()


func _on_crash_state_changed(is_crashed: bool, reason: String) -> void:
	if not is_crashed:
		# Reset overlays cleanly when scenario resets or checkpoint retries
		clear_overlays()
		return
	_is_crashed = true
	_crash_reason = reason


func _on_scenario_requested(_scenario: int) -> void:
	clear_overlays()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
	if _sub_timer > 0.0:
		_sub_timer = maxf(0.0, _sub_timer - delta)
	if _landing_timer > 0.0:
		_landing_timer = maxf(0.0, _landing_timer - delta)
	if _aircraft == null:
		return

	var inst_fps: float = Engine.get_frames_per_second()
	if inst_fps > 0.0:
		_smooth_fps = lerpf(_smooth_fps, inst_fps, clampf(delta * 4.0, 0.05, 0.35))

	var tel: Dictionary = _aircraft.get_flight_telemetry()
	var in_cockpit: bool = _camera != null and _camera.is_cockpit_view()

	if _vignette_rect and _vignette_mat:
		var cm: float = clampf(GameState.cloud_immersion, 0.0, 1.0)
		var vig_active: bool = (not _hide_ui) and (cm > 0.03)
		_vignette_rect.visible = vig_active
		if vig_active:
			_vignette_mat.set_shader_parameter("cloud_mist", cm)
			_vignette_mat.set_shader_parameter("time_sec", float(Time.get_ticks_msec()) * 0.001)

	if _3d_vp:
		if in_cockpit:
			_3d_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		elif _3d_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			_3d_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _3d_canvas and in_cockpit:
		_3d_canvas.telemetry = tel
		_3d_canvas.aircraft = _aircraft
		_3d_canvas.queue_redraw()
	if _mfd_display:
		_mfd_display.set_cockpit_active(in_cockpit)
	if _2d_canvas:
		_2d_canvas.telemetry = tel
		_2d_canvas.is_cockpit = in_cockpit
		_2d_canvas.queue_redraw()
