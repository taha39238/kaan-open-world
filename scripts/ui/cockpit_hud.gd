class_name CockpitHUD
extends CanvasLayer

const HUD_GREEN := Color(0.24, 1.0, 0.50, 0.96)
const HUD_TACTICAL := Color(0.32, 0.95, 0.62, 0.46)
const HUD_CYAN := Color(0.76, 0.93, 1.0, 0.95)
const HUD_AMBER := Color(1.0, 0.78, 0.24, 0.96)
const HUD_RED := Color(1.0, 0.26, 0.22, 0.98)

var _aircraft: KaanAircraft = null
var _camera: AircraftCamera = null
var _3d_vp: SubViewport = null
var _3d_canvas: _VectorHudDraw = null
var _2d_canvas: _ScreenHudDraw = null
var _hide_ui: bool = false

var _toast_title: String = ""
var _toast_body: String = ""
var _toast_color: Color = HUD_CYAN
var _toast_timer: float = 0.0

var _sub_speaker: String = ""
var _sub_text: String = ""
var _sub_timer: float = 0.0


class _VectorHudDraw extends Control:
	var telemetry: Dictionary = {}
	var is_3d_glass: bool = false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var cy := h * 0.5
		var font := ThemeDB.fallback_font
		var gcol := HUD_GREEN if is_3d_glass else HUD_TACTICAL

		var pitch := float(telemetry.get("pitch_deg", 0.0))
		var roll := deg_to_rad(float(telemetry.get("roll_deg", 0.0)))
		var hdg := float(telemetry.get("heading_deg", 0.0))
		var kts := float(telemetry.get("ias_knots", 0.0))
		var mach := float(telemetry.get("mach", 0.0))
		var alt_m := float(telemetry.get("alt_msl_m", 0.0))
		var agl_m := float(telemetry.get("alt_agl_m", 0.0))
		var g_load := float(telemetry.get("g_load", 1.0))
		var aoa := float(telemetry.get("aoa_deg", 0.0))
		var vsi := float(telemetry.get("vsi_mps", 0.0))
		var tas := maxf(20.0, float(telemetry.get("tas_mps", 100.0)))

		# Compact Pitch Ladder (tight center window in 2D Tactical, full collimated in 3D glass)
		var px_per_deg := (h * 0.022) if is_3d_glass else (h * 0.0085)
		var ladder_half := (w * 0.16) if is_3d_glass else 56.0
		var max_dy := (h * 0.30) if is_3d_glass else 108.0
		var lw := 3.0 if is_3d_glass else 2.0

		draw_set_transform(Vector2(cx, cy), -roll, Vector2.ONE)
		for deg_i in range(-60, 65, 10):
			var dy := (pitch - float(deg_i)) * px_per_deg
			if absf(dy) > max_dy:
				continue
			if deg_i == 0:
				draw_line(Vector2(-ladder_half * 1.35, dy), Vector2(-ladder_half * 0.38, dy), gcol, lw)
				draw_line(Vector2(ladder_half * 0.38, dy), Vector2(ladder_half * 1.35, dy), gcol, lw)
			else:
				if deg_i < 0:
					draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half * 0.65, dy), gcol, lw * 0.9)
					draw_line(Vector2(-ladder_half * 0.48, dy), Vector2(-ladder_half * 0.28, dy), gcol, lw * 0.9)
					draw_line(Vector2(ladder_half * 0.28, dy), Vector2(ladder_half * 0.48, dy), gcol, lw * 0.9)
					draw_line(Vector2(ladder_half * 0.65, dy), Vector2(ladder_half, dy), gcol, lw * 0.9)
				else:
					draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half * 0.28, dy), gcol, lw)
					draw_line(Vector2(ladder_half * 0.28, dy), Vector2(ladder_half, dy), gcol, lw)
				if is_3d_glass:
					draw_string(font, Vector2(ladder_half + 8, dy + 6), "%+d" % deg_i, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, gcol)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Waterline / Nose boresight W
		draw_line(Vector2(cx - 18, cy), Vector2(cx - 6, cy), gcol, lw)
		draw_line(Vector2(cx - 6, cy), Vector2(cx, cy + 6), gcol, lw)
		draw_line(Vector2(cx, cy + 6), Vector2(cx + 6, cy), gcol, lw)
		draw_line(Vector2(cx + 6, cy), Vector2(cx + 18, cy), gcol, lw)

		if is_3d_glass:
			var fpa_dy := clampf(aoa * px_per_deg, -h * 0.28, h * 0.28)
			var fpv := Vector2(cx, cy + fpa_dy)
			draw_arc(fpv, 13.0, 0.0, TAU, 24, gcol, 2.8)
			draw_line(fpv + Vector2(-26, 0), fpv + Vector2(-13, 0), gcol, 2.8)
			draw_line(fpv + Vector2(13, 0), fpv + Vector2(26, 0), gcol, 2.8)
			draw_line(fpv + Vector2(0, -13), fpv + Vector2(0, -24), gcol, 2.8)

			var top_y := h * 0.13
			draw_line(Vector2(cx - w * 0.17, top_y), Vector2(cx + w * 0.17, top_y), gcol, 2.8)
			draw_string(font, Vector2(cx - 30, top_y - 12), "%03d°" % int(round(hdg)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, gcol)

			var lx := w * 0.12
			draw_rect(Rect2(lx - 60, cy - 22, 98, 40), gcol, false, 2.8)
			draw_string(font, Vector2(lx - 50, cy + 7), "%d" % int(round(kts)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, gcol)
			draw_string(font, Vector2(lx - 56, cy + 44), "M %.2f" % mach, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, gcol)
			draw_string(font, Vector2(lx - 56, cy + 72), "G %.1f" % g_load, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HUD_AMBER if g_load > 7.2 else gcol)
			draw_string(font, Vector2(lx - 56, cy + 100), "α %.1f°" % aoa, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, gcol)

			var rx := w * 0.85
			draw_rect(Rect2(rx - 32, cy - 22, 108, 40), gcol, false, 2.8)
			draw_string(font, Vector2(rx - 22, cy + 7), "%dm" % int(round(alt_m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, gcol)
			draw_string(font, Vector2(rx - 28, cy + 44), "R %dm" % int(round(agl_m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HUD_AMBER if agl_m < 80.0 else gcol)
			draw_string(font, Vector2(rx - 28, cy + 72), "V %+d" % int(round(vsi)), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, gcol)

		# Critical flight safety alert inside HUD view
		if bool(telemetry.get("pullup_warn", false)):
			var blink := fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.35
			if blink:
				draw_string(font, Vector2(cx - 88, cy + 110), "▲ ÇEK YUKARI ▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HUD_RED)
		elif bool(telemetry.get("stall_warn", false)):
			draw_string(font, Vector2(cx - 52, cy + 110), "STALL UYARI", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HUD_AMBER)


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
		var w := size.x
		var h := size.y
		var font := ThemeDB.fallback_font

		# 1. G-LOC Blackout & Redout radial vignette (always active for safety/realism)
		var bo := float(telemetry.get("g_blackout", 0.0))
		var ro := float(telemetry.get("g_redout", 0.0))
		if bo > 0.02:
			draw_rect(Rect2(0, 0, w, h), Color(0.0, 0.0, 0.0, clampf(bo * 0.92, 0.0, 0.94)))
			if bo > 0.55:
				draw_string(font, Vector2(w * 0.5 - 96, h * 0.5), "AŞIRI G — BİLİNÇ KAYBI", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, HUD_RED)
		elif ro > 0.02:
			draw_rect(Rect2(0, 0, w, h), Color(0.65, 0.04, 0.04, clampf(ro * 0.55, 0.0, 0.6)))

		# Optional TACTICAL compact center pitch reference (ONLY when user cycles [H] to TACTICAL in external view)
		var show_tactical := (not is_cockpit) and (GameState.hud_mode == GameState.HudMode.TACTICAL)
		if vector_overlay:
			vector_overlay.visible = show_tactical
			if show_tactical:
				vector_overlay.telemetry = telemetry
				vector_overlay.queue_redraw()

		# Critical Pull-Up / Stall alert even in Minimal or Hidden HUD
		if not is_cockpit:
			if bool(telemetry.get("pullup_warn", false)) and fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.35:
				draw_string(font, Vector2(w * 0.5 - 84, h * 0.24), "▲ ÇEK YUKARI ▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HUD_RED)
			elif bool(telemetry.get("stall_warn", false)):
				draw_string(font, Vector2(w * 0.5 - 50, h * 0.24), "STALL UYARI", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HUD_AMBER)

		# 2. Target Lock Diamond (shown in all views except HIDDEN)
		if GameState.hud_mode != GameState.HudMode.HIDDEN:
			var tgt = telemetry.get("locked_target")
			if tgt is Node3D and is_instance_valid(tgt) and camera:
				var tpos := (tgt as Node3D).global_position
				if not camera.is_position_behind(tpos):
					var sp := camera.unproject_position(tpos)
					var prog := float(telemetry.get("lock_progress", 0.0))
					var col := HUD_RED if prog >= 0.99 else HUD_AMBER
					var r := 20.0 - prog * 5.0
					draw_polyline(PackedVector2Array([
						sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0), sp + Vector2(0, -r)
					]), col, 2.0)
					var dist_km := camera.global_position.distance_to(tpos) / 1000.0
					var status_txt := "KİLİT · %.1f km" % dist_km if prog >= 0.99 else "TAKİP · %.1f km" % dist_km
					draw_string(font, sp + Vector2(-36, r + 15), status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

		# 3. Clean External Chase Crosshair + Mouse-Aim 3D Reticle + Edge Pills (NO giant center green overlay!)
		if not is_cockpit and GameState.hud_mode != GameState.HudMode.HIDDEN:
			# World landmark subtle navigation pips in Chase / Tactical
			if camera and GameState.world_ref:
				_draw_landmark_pip(font, GameState.world_ref.tcg_anadolu, "TCG ANADOLU", Color(0.45, 0.85, 1.0, 0.65))
				_draw_landmark_pip(font, GameState.world_ref.airbase, "SARIYAR ÜS", Color(0.55, 0.95, 0.68, 0.62))
				if GameState.world_ref.scenery:
					var sc: WorldScenery = GameState.world_ref.scenery
					_draw_landmark_point(font, sc.viaduct_pos + Vector3(0, 58, 0), "VİYADÜK", Color(1.0, 0.72, 0.35, 0.62))
					_draw_landmark_point(font, sc.marina_pos + Vector3(0, 18, 0), "KEMER MARİNA", Color(0.50, 0.92, 0.95, 0.56))
					_draw_landmark_point(font, sc.summit_pos + Vector3(0, 32, 0), "TAHTALI RADAR", Color(0.95, 0.92, 0.86, 0.56))

			# Boresight & Mouse-Aim Ring in CHASE view ONLY
			if camera and camera.mode == AircraftCamera.Mode.CHASE and aircraft and is_instance_valid(aircraft):
				var ac_fwd := -aircraft.global_transform.basis.z
				var bore_w := aircraft.global_position + ac_fwd * 450.0
				var aim_v: Vector3 = telemetry.get("aim_dir", ac_fwd)
				var aim_w := aircraft.global_position + aim_v * 450.0

				var bore_sp := Vector2(w * 0.5, h * 0.5)
				var has_bore := false
				if not camera.is_position_behind(bore_w):
					bore_sp = camera.unproject_position(bore_w)
					has_bore = true
					var bc := Color(0.55, 0.96, 0.78, 0.62)
					draw_line(bore_sp + Vector2(-9, 0), bore_sp + Vector2(-3, 0), bc, 1.6)
					draw_line(bore_sp + Vector2(3, 0), bore_sp + Vector2(9, 0), bc, 1.6)
					draw_line(bore_sp + Vector2(0, -9), bore_sp + Vector2(0, -3), bc, 1.6)
					draw_line(bore_sp + Vector2(0, 3), bore_sp + Vector2(0, 9), bc, 1.6)

				if int(telemetry.get("control_mode", 0)) == GameState.ControlMode.MOUSE_AIM and not camera.is_free_looking():
					if not camera.is_position_behind(aim_w):
						var aim_sp := camera.unproject_position(aim_w)
						if has_bore and bore_sp.distance_to(aim_sp) > 22.0:
							draw_line(bore_sp, aim_sp, Color(0.85, 0.95, 1.0, 0.20), 1.2)
						draw_arc(aim_sp, 15.0, 0.0, TAU, 28, Color(0.92, 0.97, 1.0, 0.70), 1.6)
						draw_circle(aim_sp, 2.2, Color(0.95, 0.99, 1.0, 0.85))

			# Frosted Edge Telemetry Pills (clean corner HUD, zero center obstruction!)
			var bg_pill := Color(0.03, 0.05, 0.07, 0.64)
			var br_pill := Color(0.32, 0.70, 0.72, 0.36)

			# Top-Left: Flight Telemetry Pill
			draw_rect(Rect2(22, 20, 256, 74), bg_pill)
			draw_rect(Rect2(22, 20, 256, 74), br_pill, false, 1.2)
			var kts_i := int(round(float(telemetry.get("ias_knots", 0.0))))
			var mach_v := float(telemetry.get("mach", 0.0))
			var alt_i := int(round(float(telemetry.get("alt_msl_m", 0.0))))
			var agl_i := int(round(float(telemetry.get("alt_agl_m", 0.0))))
			var hdg_i := int(round(float(telemetry.get("heading_deg", 0.0))))
			var g_v := float(telemetry.get("g_load", 1.0))
			var aoa_v := float(telemetry.get("aoa_deg", 0.0))
			draw_string(font, Vector2(34, 43), "%d KT" % kts_i, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HUD_CYAN)
			draw_string(font, Vector2(142, 43), "M %.2f" % mach_v, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HUD_AMBER if mach_v > 0.98 else Color(0.70, 0.92, 0.88))
			draw_string(font, Vector2(34, 65), "İRT %dm" % alt_i, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.86, 0.94, 0.98))
			draw_string(font, Vector2(142, 65), "R %dm" % agl_i, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HUD_AMBER if agl_i < 80 else Color(0.68, 0.86, 0.90))
			draw_string(font, Vector2(34, 84), "BAŞ %03d°  ·  %.1fG  ·  α %.1f°" % [hdg_i, g_v, aoa_v], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.64, 0.80, 0.84))

			# Bottom-Left: Engine, Throttle & Systems Pill
			var thr := float(telemetry.get("throttle", 0.0))
			var ab := bool(telemetry.get("ab_active", false))
			var thr_col := Color(1.0, 0.56, 0.16) if ab else Color(0.32, 0.92, 0.65)
			draw_rect(Rect2(22, h - 104, 232, 84), bg_pill)
			draw_rect(Rect2(22, h - 104, 232, 84), br_pill, false, 1.2)
			draw_string(font, Vector2(34, h - 81), "GAZ: %d%% %s" % [int(thr * 100), "[ART YAKICI]" if ab else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, thr_col)
			draw_rect(Rect2(34, h - 72, 206, 7), Color(0.12, 0.18, 0.22))
			draw_rect(Rect2(34, h - 72, 206.0 * clampf(thr / 1.2, 0.0, 1.0), 7), thr_col)

			var flags := ""
			if bool(telemetry.get("gear_down", false)): flags += "TAKIM "
			if bool(telemetry.get("flaps_down", false)): flags += "FLAP "
			if bool(telemetry.get("brake_on", false)): flags += "FREN "
			if bool(telemetry.get("canopy_open", false)): flags += "KANOPİ "
			if bool(telemetry.get("autopilot_on", false)): flags += "OTO "
			if flags.is_empty(): flags = "SEYİR KONUMU"
			draw_string(font, Vector2(34, h - 46), flags, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.76, 0.95, 0.85))
			draw_string(font, Vector2(34, h - 28), "YAKIT: %.0f%%  ·  İMHA: %d" % [float(telemetry.get("fuel_pct", 100)), GameState.score_kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.84, 0.88))

			# Bottom-Right: Weapon, Camera & Control Mode Pill
			var weap := "GÖKDOĞAN BVR (%d)" % int(telemetry.get("gokdogan_count", 6)) if int(telemetry.get("selected_weapon", 0)) == 0 else "20MM DÖNER TOP (%d)" % int(telemetry.get("cannon_ammo", 500))
			var cam_name := camera.get_mode_name() if camera else "TAKİP"
			var ctrl_name := "FARE" if int(telemetry.get("control_mode", 0)) == GameState.ControlMode.MOUSE_AIM else "KLAVYE"
			draw_rect(Rect2(w - 306, h - 84, 284, 64), bg_pill)
			draw_rect(Rect2(w - 306, h - 84, 284, 64), br_pill, false, 1.2)
			draw_string(font, Vector2(w - 292, h - 58), weap, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HUD_AMBER)
			draw_string(font, Vector2(w - 292, h - 35), "[C] %s · [U] %s · [H] HUD · [Esc]" % [cam_name, ctrl_name], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.88, 0.92))

		# 4. Radio Subtitles (bottom-center)
		if hud_owner._sub_timer > 0.0:
			var msg := "[%s] %s" % [hud_owner._sub_speaker, hud_owner._sub_text]
			var box_w := clampf(float(msg.length()) * 9.0 + 40.0, 280.0, 740.0)
			var bx := (w - box_w) * 0.5
			draw_rect(Rect2(bx, h - 76, box_w, 40), Color(0.02, 0.04, 0.05, 0.78))
			draw_rect(Rect2(bx, h - 76, box_w, 40), Color(0.32, 0.75, 0.65, 0.55), false, 1.2)
			draw_string(font, Vector2(bx + 18, h - 50), msg, HORIZONTAL_ALIGNMENT_LEFT, int(box_w - 36), 14, Color(0.95, 0.98, 0.94))

		# 5. Toast Notification (top-right)
		if hud_owner._toast_timer > 0.0:
			var tw := 350.0
			var tx := w - tw - 22.0
			draw_rect(Rect2(tx, 20, tw, 62), Color(0.03, 0.05, 0.07, 0.82))
			draw_rect(Rect2(tx, 20, tw, 62), hud_owner._toast_color, false, 1.6)
			draw_string(font, Vector2(tx + 14, 44), hud_owner._toast_title, HORIZONTAL_ALIGNMENT_LEFT, int(tw - 28), 15, hud_owner._toast_color)
			draw_string(font, Vector2(tx + 14, 66), hud_owner._toast_body, HORIZONTAL_ALIGNMENT_LEFT, int(tw - 28), 12, Color(0.9, 0.95, 0.94))

	func _draw_landmark_pip(font: Font, node: Node3D, label: String, col: Color) -> void:
		if node == null or not is_instance_valid(node) or camera == null:
			return
		_draw_landmark_point(font, node.global_position + Vector3(0.0, 26.0, 0.0), label, col)

	func _draw_landmark_point(font: Font, wp: Vector3, label: String, col: Color) -> void:
		if camera == null:
			return
		var dist := camera.global_position.distance_to(wp)
		if dist < 650.0 or camera.is_position_behind(wp):
			return
		var sp := camera.unproject_position(wp)
		if sp.x < 40.0 or sp.x > size.x - 40.0 or sp.y < 30.0 or sp.y > size.y - 30.0:
			return
		draw_circle(sp, 3.0, col)
		draw_string(font, sp + Vector2(6, 4), "%s (%.1f km)" % [label, dist / 1000.0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)


func _ready() -> void:
	layer = 5
	GameState.toast_requested.connect(_on_toast)
	GameState.radio_subtitle.connect(_on_subtitle)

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
	if GameState.is_paused or GameState.is_photo_mode:
		return
	if event.is_action_pressed("cycle_hud"):
		var hm := GameState.cycle_hud_mode()
		var names := ["SADE (ÖNERİLEN)", "TAKTİK", "GİZLİ"]
		GameState.notify("HUD MODU", names[hm])


func bind_aircraft(kaan: KaanAircraft, cam: AircraftCamera) -> void:
	_aircraft = kaan
	_camera = cam
	_2d_canvas.camera = cam
	_2d_canvas.aircraft = kaan

	if kaan.hud_glass_mesh:
		_3d_vp = SubViewport.new()
		_3d_vp.size = Vector2i(768, 768)
		_3d_vp.disable_3d = true
		_3d_vp.transparent_bg = true
		_3d_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_3d_vp)

		_3d_canvas = _VectorHudDraw.new()
		_3d_canvas.is_3d_glass = true
		_3d_canvas.custom_minimum_size = Vector2(768, 768)
		_3d_canvas.size = Vector2(768, 768)
		_3d_vp.add_child(_3d_canvas)

		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _3d_vp.get_texture()
		mat.uv1_scale = Vector3(1.0, -1.0, 1.0)
		mat.uv1_offset = Vector3(0.0, 1.0, 0.0)
		kaan.hud_glass_mesh.material_override = mat

	var mfd := MFDDisplay.new()
	mfd.name = "MFDDisplay"
	add_child(mfd)
	mfd.setup(kaan)


func set_ui_hidden(hidden: bool) -> void:
	_hide_ui = hidden
	visible = not hidden
	_2d_canvas.queue_redraw()


func _on_toast(title: String, body: String, col: Color) -> void:
	_toast_title = title
	_toast_body = body
	_toast_color = col
	_toast_timer = 4.0


func _on_subtitle(speaker: String, text: String, dur: float) -> void:
	_sub_speaker = speaker
	_sub_text = text
	_sub_timer = dur


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
	if _sub_timer > 0.0:
		_sub_timer -= delta
	if _aircraft == null:
		return

	var tel := _aircraft.get_flight_telemetry()
	if _3d_canvas:
		_3d_canvas.telemetry = tel
		_3d_canvas.queue_redraw()
	if _2d_canvas:
		_2d_canvas.telemetry = tel
		_2d_canvas.is_cockpit = _camera.is_cockpit_view() if _camera else false
		_2d_canvas.queue_redraw()
