class_name CockpitHUD
extends CanvasLayer

const HUD_GREEN := Color(0.22, 1.0, 0.45, 0.94)
const HUD_AMBER := Color(1.0, 0.78, 0.22, 0.96)
const HUD_RED := Color(1.0, 0.24, 0.20, 0.98)

var _aircraft: KaanAircraft = null
var _camera: AircraftCamera = null
var _3d_vp: SubViewport = null
var _3d_canvas: _VectorHudDraw = null
var _2d_canvas: _ScreenHudDraw = null
var _hide_ui: bool = false

var _toast_title: String = ""
var _toast_body: String = ""
var _toast_color: Color = HUD_GREEN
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
		var gcol := HUD_GREEN

		var pitch := float(telemetry.get("pitch_deg", 0.0))
		var roll := deg_to_rad(float(telemetry.get("roll_deg", 0.0)))
		var hdg := float(telemetry.get("heading_deg", 0.0))
		var kts := float(telemetry.get("ias_knots", 0.0))
		var mach := float(telemetry.get("mach", 0.0))
		var alt_m := float(telemetry.get("alt_msl_m", 0.0))
		var agl_m := float(telemetry.get("alt_agl_m", 0.0))
		var g_load := float(telemetry.get("g_load", 1.0))
		var aoa := float(telemetry.get("aoa_deg", 0.0))

		# Pitch ladder centered around aircraft boresight
		var px_per_deg := (h * 0.024) if is_3d_glass else (h * 0.015)
		var ladder_half := (w * 0.16) if is_3d_glass else (w * 0.085)

		draw_set_transform(Vector2(cx, cy), -roll, Vector2.ONE)
		for deg_i in range(-60, 65, 10):
			var dy := (pitch - float(deg_i)) * px_per_deg
			if absf(dy) > h * 0.34:
				continue
			if deg_i == 0:
				# Horizon line with center gap
				draw_line(Vector2(-ladder_half * 1.45, dy), Vector2(-ladder_half * 0.35, dy), gcol, 2.2)
				draw_line(Vector2(ladder_half * 0.35, dy), Vector2(ladder_half * 1.45, dy), gcol, 2.2)
			else:
				var dash := deg_i < 0
				if dash:
					draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half * 0.65, dy), gcol, 1.8)
					draw_line(Vector2(-ladder_half * 0.5, dy), Vector2(-ladder_half * 0.28, dy), gcol, 1.8)
					draw_line(Vector2(ladder_half * 0.28, dy), Vector2(ladder_half * 0.5, dy), gcol, 1.8)
					draw_line(Vector2(ladder_half * 0.65, dy), Vector2(ladder_half, dy), gcol, 1.8)
				else:
					draw_line(Vector2(-ladder_half, dy), Vector2(-ladder_half * 0.28, dy), gcol, 2.0)
					draw_line(Vector2(ladder_half * 0.28, dy), Vector2(ladder_half, dy), gcol, 2.0)
				draw_string(font, Vector2(ladder_half + 6, dy + 4), "%+d" % deg_i, HORIZONTAL_ALIGNMENT_LEFT, -1, 13 if not is_3d_glass else 16, gcol)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Waterline / Nose boresight W
		draw_line(Vector2(cx - 16, cy), Vector2(cx - 6, cy), gcol, 2.2)
		draw_line(Vector2(cx - 6, cy), Vector2(cx, cy + 6), gcol, 2.2)
		draw_line(Vector2(cx, cy + 6), Vector2(cx + 6, cy), gcol, 2.2)
		draw_line(Vector2(cx + 6, cy), Vector2(cx + 16, cy), gcol, 2.2)

		# Heading tape at top
		var top_y := h * 0.14 if is_3d_glass else h * 0.08
		draw_line(Vector2(cx - w * 0.16, top_y), Vector2(cx + w * 0.16, top_y), gcol, 1.8)
		draw_string(font, Vector2(cx - 22, top_y - 10), "%03d°" % int(round(hdg)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18 if is_3d_glass else 16, gcol)

		# Left Speed Box (IAS KTS + Mach)
		var lx := w * 0.14 if is_3d_glass else w * 0.25
		draw_rect(Rect2(lx - 58, cy - 16, 72, 30), Color(0, 0, 0, 0.22 if not is_3d_glass else 0.0))
		draw_rect(Rect2(lx - 58, cy - 16, 72, 30), gcol, false, 1.8)
		draw_string(font, Vector2(lx - 50, cy + 5), "%d" % int(round(kts)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, gcol)
		draw_string(font, Vector2(lx - 56, cy + 36), "M %.2f" % mach, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, gcol)
		draw_string(font, Vector2(lx - 56, cy + 58), "G %.1f" % g_load, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HUD_AMBER if g_load > 7.0 else gcol)
		draw_string(font, Vector2(lx - 56, cy + 78), "α %.1f°" % aoa, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, gcol)

		# Right Altitude Box (MSL + Radar AGL)
		var rx := w * 0.86 if is_3d_glass else w * 0.75
		draw_rect(Rect2(rx - 14, cy - 16, 82, 30), Color(0, 0, 0, 0.22 if not is_3d_glass else 0.0))
		draw_rect(Rect2(rx - 14, cy - 16, 82, 30), gcol, false, 1.8)
		draw_string(font, Vector2(rx - 6, cy + 5), "%dm" % int(round(alt_m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, gcol)
		draw_string(font, Vector2(rx - 10, cy + 36), "R %dm" % int(round(agl_m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HUD_AMBER if agl_m < 80.0 else gcol)

		# Warnings
		if bool(telemetry.get("pullup_warn", false)):
			var blink := fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.35
			if blink:
				draw_string(font, Vector2(cx - 72, cy + 68), "▲ ÇEK YUKARI ▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HUD_RED)
		elif bool(telemetry.get("stall_warn", false)):
			draw_string(font, Vector2(cx - 42, cy + 68), "STALL UYARI", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HUD_AMBER)


class _ScreenHudDraw extends Control:
	var hud_owner: CockpitHUD = null
	var telemetry: Dictionary = {}
	var camera: AircraftCamera = null
	var is_cockpit: bool = false
	var vector_overlay: _VectorHudDraw = null

	func _draw() -> void:
		if hud_owner == null or hud_owner._hide_ui:
			return
		var w := size.x
		var h := size.y
		var font := ThemeDB.fallback_font

		# 1. G-LOC Blackout & Redout radial vignette
		var bo := float(telemetry.get("g_blackout", 0.0))
		var ro := float(telemetry.get("g_redout", 0.0))
		if bo > 0.02:
			draw_rect(Rect2(0, 0, w, h), Color(0.0, 0.0, 0.0, clampf(bo * 0.92, 0.0, 0.94)))
			if bo > 0.55:
				draw_string(font, Vector2(w * 0.5 - 88, h * 0.5), "AŞIRI G — BİLİNÇ KAYBI", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HUD_RED)
		elif ro > 0.02:
			draw_rect(Rect2(0, 0, w, h), Color(0.65, 0.04, 0.04, clampf(ro * 0.55, 0.0, 0.6)))

		# 2. External view draws full HUD vectors onto screen (cockpit uses 3D glass SubViewport!)
		if not is_cockpit:
			if vector_overlay:
				vector_overlay.telemetry = telemetry
				vector_overlay.visible = true
				vector_overlay.queue_redraw()
		elif vector_overlay:
			vector_overlay.visible = false

		# 3. Target Lock Diamond (projected cleanly onto screen if in front of camera)
		var tgt = telemetry.get("locked_target")
		if tgt is Node3D and is_instance_valid(tgt) and camera:
			var tpos := (tgt as Node3D).global_position
			if not camera.is_position_behind(tpos):
				var sp := camera.unproject_position(tpos)
				var prog := float(telemetry.get("lock_progress", 0.0))
				var col := HUD_RED if prog >= 0.99 else HUD_AMBER
				var r := 22.0 - prog * 6.0
				draw_polyline(PackedVector2Array([
					sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0), sp + Vector2(0, -r)
				]), col, 2.2)
				var dist_km := camera.global_position.distance_to(tpos) / 1000.0
				var status_txt := "KİLİT · %.1f km" % dist_km if prog >= 0.99 else "TAKİP · %.1f km" % dist_km
				draw_string(font, sp + Vector2(-36, r + 16), status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)

		# 4. Mouse virtual joystick reticle (subtle)
		if GameState.mouse_flight_enabled and not GameState.is_paused and not GameState.is_photo_mode and not GameState.is_map_open:
			var center := size * 0.5
			var mpos := get_viewport().get_mouse_position()
			draw_arc(center, 18.0, 0.0, TAU, 24, Color(0.3, 1.0, 0.5, 0.28), 1.4)
			draw_circle(mpos, 4.5, Color(0.35, 1.0, 0.55, 0.65))

		# 5. Bottom-left compact status & weapon strip
		var thr := float(telemetry.get("throttle", 0.0))
		var ab := bool(telemetry.get("ab_active", false))
		var thr_col := Color(1.0, 0.58, 0.16) if ab else HUD_GREEN
		draw_rect(Rect2(24, h - 108, 220, 86), Color(0.03, 0.06, 0.05, 0.62))
		draw_rect(Rect2(24, h - 108, 220, 86), Color(0.2, 0.7, 0.45, 0.55), false, 1.5)
		draw_string(font, Vector2(36, h - 84), "GAZ: %d%% %s" % [int(thr * 100), "[ART YAKICI]" if ab else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, thr_col)
		draw_rect(Rect2(36, h - 76, 196, 8), Color(0.12, 0.18, 0.16))
		draw_rect(Rect2(36, h - 76, 196.0 * clampf(thr / 1.2, 0.0, 1.0), 8), thr_col)

		var flags := ""
		if bool(telemetry.get("gear_down", false)): flags += "TAKIM "
		if bool(telemetry.get("flaps_down", false)): flags += "FLAP "
		if bool(telemetry.get("brake_on", false)): flags += "FREN "
		if bool(telemetry.get("canopy_open", false)): flags += "KANOPİ "
		if bool(telemetry.get("autopilot_on", false)): flags += "OTO "
		if flags.is_empty(): flags = "SEYİR KONUMU"
		draw_string(font, Vector2(36, h - 48), flags, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HUD_GREEN)
		draw_string(font, Vector2(36, h - 28), "YAKIT: %.0f%%  ·  İMHA: %d" % [float(telemetry.get("fuel_pct", 100)), GameState.score_kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.75, 0.92, 0.85))

		# 6. Bottom-right weapon & camera bar
		var weap := "GÖKDOĞAN BVR (%d)" % int(telemetry.get("gokdogan_count", 6)) if int(telemetry.get("selected_weapon", 0)) == 0 else "20MM DÖNER TOP (%d)" % int(telemetry.get("cannon_ammo", 500))
		var cam_name := camera.get_mode_name() if camera else "TAKİP"
		draw_rect(Rect2(w - 284, h - 86, 260, 64), Color(0.03, 0.06, 0.05, 0.62))
		draw_rect(Rect2(w - 284, h - 86, 260, 64), Color(0.2, 0.7, 0.45, 0.55), false, 1.5)
		draw_string(font, Vector2(w - 270, h - 60), weap, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HUD_AMBER)
		draw_string(font, Vector2(w - 270, h - 36), "KAMERA [C]: %s   [Esc] MENÜ" % cam_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.78, 0.92, 0.85))

		# 7. Radio Subtitles (bottom-center)
		if hud_owner._sub_timer > 0.0:
			var msg := "[%s] %s" % [hud_owner._sub_speaker, hud_owner._sub_text]
			var box_w := clampf(float(msg.length()) * 9.2 + 40.0, 280.0, 760.0)
			var bx := (w - box_w) * 0.5
			draw_rect(Rect2(bx, h - 76, box_w, 42), Color(0.02, 0.04, 0.03, 0.78))
			draw_rect(Rect2(bx, h - 76, box_w, 42), Color(0.25, 0.85, 0.55, 0.65), false, 1.5)
			draw_string(font, Vector2(bx + 18, h - 50), msg, HORIZONTAL_ALIGNMENT_LEFT, int(box_w - 36), 14, Color(0.95, 0.98, 0.92))

		# 8. Toast Notification (top-right)
		if hud_owner._toast_timer > 0.0:
			var tw := 360.0
			var tx := w - tw - 24.0
			draw_rect(Rect2(tx, 24, tw, 64), Color(0.03, 0.06, 0.05, 0.82))
			draw_rect(Rect2(tx, 24, tw, 64), hud_owner._toast_color, false, 2.0)
			draw_string(font, Vector2(tx + 14, 48), hud_owner._toast_title, HORIZONTAL_ALIGNMENT_LEFT, int(tw - 28), 15, hud_owner._toast_color)
			draw_string(font, Vector2(tx + 14, 72), hud_owner._toast_body, HORIZONTAL_ALIGNMENT_LEFT, int(tw - 28), 13, Color(0.9, 0.95, 0.92))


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
	_2d_canvas.add_child(vec)
	_2d_canvas.vector_overlay = vec


func bind_aircraft(kaan: KaanAircraft, cam: AircraftCamera) -> void:
	_aircraft = kaan
	_camera = cam
	_2d_canvas.camera = cam

	# Create 3D Cockpit HUD Glass SubViewport
	if kaan.hud_glass_mesh:
		_3d_vp = SubViewport.new()
		_3d_vp.size = Vector2i(512, 512)
		_3d_vp.disable_3d = true
		_3d_vp.transparent_bg = true
		_3d_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_3d_vp)

		_3d_canvas = _VectorHudDraw.new()
		_3d_canvas.is_3d_glass = true
		_3d_canvas.custom_minimum_size = Vector2(512, 512)
		_3d_canvas.size = Vector2(512, 512)
		_3d_vp.add_child(_3d_canvas)

		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_texture = _3d_vp.get_texture()
		mat.uv1_scale = Vector3(1.0, -1.0, 1.0)
		mat.uv1_offset = Vector3(0.0, 1.0, 0.0)
		kaan.hud_glass_mesh.material_override = mat

	# Bind 3 MFD screens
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
	_toast_timer = 4.2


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
