class_name PhotoModeUI
extends CanvasLayer

var _panel: PanelContainer = null
var _camera: AircraftCamera = null
var _aircraft: KaanAircraft = null
var _hud: CockpitHUD = null

var _orbit_yaw: float = 0.65
var _orbit_pitch: float = 0.18
var _orbit_dist: float = 24.0
var _target_yaw: float = 0.65
var _target_pitch: float = 0.18
var _target_dist: float = 24.0
var _pan_offset: Vector3 = Vector3.ZERO
var _target_pan: Vector3 = Vector3.ZERO
var _target_fov: float = 52.0
var _dof_strength: float = 0.0

var _saved_cam_pos: Vector3 = Vector3.ZERO
var _saved_cam_rot: Vector3 = Vector3.ZERO
var _saved_fov: float = 65.0
var _saved_cam_attrs: CameraAttributes = null
var _photo_attrs: CameraAttributesPractical = null
var _dragging: bool = false
var _ui_hidden: bool = false

var _sl_fov: HSlider = null
var _sl_dof: HSlider = null
var _sl_time: HSlider = null
var _sl_fog: HSlider = null
var _sl_exp: HSlider = null
var _status_lbl: Label = null

var _sb_btn_normal: StyleBoxFlat = null
var _sb_btn_hover: StyleBoxFlat = null
var _sb_btn_pressed: StyleBoxFlat = null
var _sb_slider_track: StyleBoxFlat = null
var _sb_slider_fill: StyleBoxFlat = null
var _sb_slider_fill_hi: StyleBoxFlat = null
var _grabber_tex: ImageTexture = null
var _grabber_hi_tex: ImageTexture = null


func _ready() -> void:
	layer = 15
	visible = false
	_photo_attrs = CameraAttributesPractical.new()
	_init_theme_styles()
	_build_ui()


func _init_theme_styles() -> void:
	_sb_btn_normal = StyleBoxFlat.new()
	_sb_btn_normal.bg_color = Color(0.07, 0.13, 0.17, 0.92)
	_sb_btn_normal.border_color = Color(0.24, 0.60, 0.58, 0.55)
	_sb_btn_normal.set_border_width_all(1)
	_sb_btn_normal.set_corner_radius_all(5)
	_sb_btn_normal.set_content_margin_all(8)

	_sb_btn_hover = StyleBoxFlat.new()
	_sb_btn_hover.bg_color = Color(0.12, 0.25, 0.29, 0.96)
	_sb_btn_hover.border_color = Color(0.38, 0.92, 0.80, 0.90)
	_sb_btn_hover.set_border_width_all(1)
	_sb_btn_hover.set_corner_radius_all(5)
	_sb_btn_hover.set_content_margin_all(8)

	_sb_btn_pressed = StyleBoxFlat.new()
	_sb_btn_pressed.bg_color = Color(0.11, 0.34, 0.32, 0.98)
	_sb_btn_pressed.border_color = Color(0.32, 0.96, 0.72, 1.0)
	_sb_btn_pressed.set_border_width_all(2)
	_sb_btn_pressed.set_corner_radius_all(5)
	_sb_btn_pressed.set_content_margin_all(8)

	_sb_slider_track = StyleBoxFlat.new()
	_sb_slider_track.bg_color = Color(0.08, 0.14, 0.18, 0.95)
	_sb_slider_track.border_color = Color(0.20, 0.45, 0.48, 0.50)
	_sb_slider_track.set_border_width_all(1)
	_sb_slider_track.set_corner_radius_all(4)
	_sb_slider_track.content_margin_top = 4
	_sb_slider_track.content_margin_bottom = 4

	_sb_slider_fill = StyleBoxFlat.new()
	_sb_slider_fill.bg_color = Color(0.22, 0.74, 0.64, 0.92)
	_sb_slider_fill.set_corner_radius_all(4)

	_sb_slider_fill_hi = StyleBoxFlat.new()
	_sb_slider_fill_hi.bg_color = Color(0.34, 0.94, 0.76, 0.98)
	_sb_slider_fill_hi.set_corner_radius_all(4)

	_grabber_tex = _make_grabber_tex(Color(0.34, 0.95, 0.76), Color(0.04, 0.10, 0.12))
	_grabber_hi_tex = _make_grabber_tex(Color(0.62, 1.0, 0.90), Color(0.08, 0.22, 0.24))


func _make_grabber_tex(fill_col: Color, rim_col: Color) -> ImageTexture:
	var sz: int = 16
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(float(sz) * 0.5 - 0.5, float(sz) * 0.5 - 0.5)
	for y: int in range(sz):
		for x: int in range(sz):
			var d: float = Vector2(float(x), float(y)).distance_to(c)
			if d <= 5.2:
				img.set_pixel(x, y, fill_col)
			elif d <= 7.0:
				img.set_pixel(x, y, rim_col)
			else:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	return ImageTexture.create_from_image(img)


func _style_button(b: Button, accent: bool = false) -> void:
	b.add_theme_stylebox_override("normal", _sb_btn_pressed if accent else _sb_btn_normal)
	b.add_theme_stylebox_override("hover", _sb_btn_hover)
	b.add_theme_stylebox_override("pressed", _sb_btn_pressed)
	b.add_theme_stylebox_override("focus", _sb_btn_hover)
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.90, 0.97, 0.96))
	b.add_theme_color_override("font_hover_color", Color(0.55, 1.0, 0.86))


func _style_slider(sl: HSlider) -> void:
	sl.custom_minimum_size = Vector2(0.0, 22.0)
	sl.add_theme_stylebox_override("slider", _sb_slider_track)
	sl.add_theme_stylebox_override("grabber_area", _sb_slider_fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", _sb_slider_fill_hi)
	sl.add_theme_icon_override("grabber", _grabber_tex)
	sl.add_theme_icon_override("grabber_highlight", _grabber_hi_tex)


func bind_refs(kaan: KaanAircraft, cam: AircraftCamera, hud: CockpitHUD) -> void:
	_aircraft = kaan
	_camera = cam
	_hud = hud


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(24.0, 24.0)
	_panel.custom_minimum_size = Vector2(324.0, 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.032, 0.052, 0.072, 0.90)
	sb.border_color = Color(0.28, 0.86, 0.64, 0.82)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_panel.add_child(vb)

	var title := Label.new()
	title.text = "FOTOĞRAF MODU (F12)"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.38, 0.96, 0.68))
	vb.add_child(title)

	var hint := Label.new()
	hint.text = "Sürükle: Döndür · Tekerlek: Yakınlaş · WASD: Kaydır\nH: Arayüz Gizle · F12 / Esc: Çık"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.76, 0.88, 0.90))
	vb.add_child(hint)

	_sl_fov = _add_slider(vb, "Görüş Açısı (FOV)", 22.0, 95.0, 0.5, 52.0, func(v: float) -> void:
		_target_fov = v
	)
	_sl_dof = _add_slider(vb, "Alan Derinliği (DOF)", 0.0, 1.0, 0.02, 0.0, func(v: float) -> void:
		_dof_strength = v
		_apply_photo_dof()
	)
	_sl_time = _add_slider(vb, "Günün Saati", 0.0, 23.9, 0.05, GameState.time_of_day_hours, func(v: float) -> void:
		GameState.set_time_of_day(v)
	)
	_sl_fog = _add_slider(vb, "Sis Yoğunluğu", 0.0, 0.0005, 0.00001, GameState.fog_density, func(v: float) -> void:
		GameState.fog_density = v
	)
	_sl_exp = _add_slider(vb, "Pozlama", 0.5, 1.8, 0.02, GameState.exposure, func(v: float) -> void:
		GameState.exposure = v
	)

	var btn_snap := Button.new()
	btn_snap.text = "FOTOĞRAF ÇEK (PNG)"
	_style_button(btn_snap, true)
	btn_snap.pressed.connect(_capture_screenshot)
	vb.add_child(btn_snap)

	var btn_hide := Button.new()
	btn_hide.text = "ARAYÜZÜ GİZLE (H)"
	_style_button(btn_hide, false)
	btn_hide.pressed.connect(_toggle_hide_ui)
	vb.add_child(btn_hide)

	var btn_close := Button.new()
	btn_close.text = "UÇUŞA DÖN (F12)"
	_style_button(btn_close, false)
	btn_close.pressed.connect(toggle_photo_mode)
	vb.add_child(btn_close)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.42, 0.96, 0.72))
	vb.add_child(_status_lbl)


func _add_slider(parent: Control, label_txt: String, mn: float, mx: float, step_v: float, init_v: float, cb: Callable) -> HSlider:
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.94, 0.95))
	parent.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = step_v
	sl.value = init_v
	_style_slider(sl)
	sl.value_changed.connect(cb)
	parent.add_child(sl)
	return sl


func toggle_photo_mode() -> void:
	if GameState.is_paused:
		return
	GameState.is_photo_mode = not GameState.is_photo_mode
	visible = GameState.is_photo_mode
	if GameState.is_photo_mode:
		GameState.stop_gamepad_rumble()
		GameState.is_map_open = false
		_ui_hidden = false
		_dragging = false
		_panel.visible = true
		_status_lbl.text = ""
		if _hud:
			_hud.set_photo_hidden(true)
		if _camera:
			_saved_cam_pos = _camera.global_position
			_saved_cam_rot = _camera.rotation
			_saved_fov = _camera.fov
			_saved_cam_attrs = _camera.attributes
			_target_fov = 52.0
			_camera.fov = 52.0
			_camera.attributes = _photo_attrs
		_sl_fov.set_value_no_signal(52.0)
		_sl_dof.set_value_no_signal(_dof_strength)
		_sl_time.set_value_no_signal(GameState.time_of_day_hours)
		_sl_fog.set_value_no_signal(GameState.fog_density)
		_sl_exp.set_value_no_signal(GameState.exposure)
		_target_yaw = _orbit_yaw
		_target_pitch = _orbit_pitch
		_target_dist = _orbit_dist
		_pan_offset = Vector3.ZERO
		_target_pan = Vector3.ZERO
		_apply_photo_dof()
		_update_orbit_camera()
	else:
		_dragging = false
		if _hud:
			_hud.set_photo_hidden(false)
		if _camera:
			_camera.fov = _saved_fov
			_camera.global_position = _saved_cam_pos
			_camera.rotation = _saved_cam_rot
			_camera.attributes = _saved_cam_attrs
	GameState.sync_mouse_capture()


func _apply_photo_dof() -> void:
	if _photo_attrs == null:
		return
	var active: bool = _dof_strength > 0.02
	_photo_attrs.dof_blur_far_enabled = active
	_photo_attrs.dof_blur_near_enabled = active
	_photo_attrs.dof_blur_far_distance = maxf(6.0, _orbit_dist * 1.45)
	_photo_attrs.dof_blur_far_transition = maxf(8.0, _orbit_dist * 1.25)
	_photo_attrs.dof_blur_near_distance = maxf(1.0, _orbit_dist * 0.55)
	_photo_attrs.dof_blur_near_transition = maxf(2.0, _orbit_dist * 0.45)
	_photo_attrs.dof_blur_amount = clampf(_dof_strength * 0.14, 0.0, 0.14)


func _toggle_hide_ui() -> void:
	_ui_hidden = not _ui_hidden
	_panel.visible = not _ui_hidden


func _capture_screenshot() -> void:
	var was_vis: bool = _panel.visible
	_panel.visible = false
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		var ts: String = Time.get_datetime_string_from_system().replace(":", "-")
		var filename: String = "KAAN_%s.png" % ts
		var is_editor: bool = OS.has_feature("editor")
		var dir_abs: String = (
			ProjectSettings.globalize_path("res://screenshots")
			if is_editor
			else OS.get_executable_path().get_base_dir().path_join("screenshots")
		)
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(dir_abs)
		var save_path: String = dir_abs.path_join(filename)
		var save_err: Error = img.save_png(save_path) if mk_err == OK else ERR_CANT_CREATE
		if save_err != OK and not is_editor:
			dir_abs = ProjectSettings.globalize_path("user://screenshots")
			mk_err = DirAccess.make_dir_recursive_absolute(dir_abs)
			save_path = dir_abs.path_join(filename)
			save_err = img.save_png(save_path) if mk_err == OK else ERR_CANT_CREATE
		if save_err == OK:
			_status_lbl.text = "Kaydedildi: " + (("screenshots/%s" % filename) if is_editor else save_path)
		else:
			_status_lbl.text = "Kayıt hatası (%d): %s" % [save_err, save_path]
	_panel.visible = was_vis


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("photo_mode"):
		toggle_photo_mode()
		return
	if not GameState.is_photo_mode:
		return
	if event.is_action_pressed("toggle_pause"):
		toggle_photo_mode()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_B:
			toggle_photo_mode()
			get_viewport().set_input_as_handled()
			return
		elif jb.button_index == JOY_BUTTON_X:
			_toggle_hide_ui()
			get_viewport().set_input_as_handled()
			return
		elif jb.button_index == JOY_BUTTON_Y:
			_capture_screenshot()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_H:
		_toggle_hide_ui()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_dist = clampf(_target_dist * 0.88, 6.0, 220.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_dist = clampf(_target_dist * 1.12, 6.0, 220.0)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_target_yaw -= mm.relative.x * 0.006
		_target_pitch = clampf(_target_pitch + mm.relative.y * 0.005, -1.2, 1.35)


func _process(delta: float) -> void:
	if not GameState.is_photo_mode or _camera == null:
		return
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move -= _camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_S):
		move += _camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_A):
		move -= _camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_D):
		move += _camera.global_transform.basis.x
	if move.length_squared() > 0.001:
		_target_pan += move.normalized() * 35.0 * delta

	var gp_look: Vector2 = GameState.get_gamepad_look_axis()
	if gp_look.length() > 0.01:
		_target_yaw -= gp_look.x * 2.2 * delta
		_target_pitch = clampf(_target_pitch + gp_look.y * 1.6 * delta, -1.2, 1.35)

	var gp_f: Dictionary = GameState.get_gamepad_flight_axes()
	var gp_r: float = float(gp_f.get("roll", 0.0))
	var gp_p: float = float(gp_f.get("pitch", 0.0))
	if absf(gp_r) > 0.01 or absf(gp_p) > 0.01:
		var gp_move := _camera.global_transform.basis.x * gp_r - _camera.global_transform.basis.z * gp_p
		_target_pan += gp_move * 32.0 * delta
	var gp_lt: float = float(gp_f.get("lt", 0.0))
	var gp_rt: float = float(gp_f.get("rt", 0.0))
	if absf(gp_lt - gp_rt) > 0.01:
		_target_dist = clampf(_target_dist * (1.0 + (gp_lt - gp_rt) * 1.4 * delta), 6.0, 220.0)

	var sm: float = clampf(delta * 10.0, 0.0, 1.0)
	_orbit_yaw = lerpf(_orbit_yaw, _target_yaw, sm)
	_orbit_pitch = lerpf(_orbit_pitch, _target_pitch, sm)
	_orbit_dist = lerpf(_orbit_dist, _target_dist, sm)
	_pan_offset = _pan_offset.lerp(_target_pan, sm)
	_camera.fov = lerpf(_camera.fov, _target_fov, sm)
	_apply_photo_dof()
	_update_orbit_camera()


func _update_orbit_camera() -> void:
	if _camera == null or _aircraft == null:
		return
	var center: Vector3 = _aircraft.global_position + _pan_offset
	var off := Vector3(
		cos(_orbit_pitch) * sin(_orbit_yaw),
		sin(_orbit_pitch),
		cos(_orbit_pitch) * cos(_orbit_yaw)
	) * _orbit_dist
	_camera.global_position = center + off
	_camera.look_at(center, Vector3.UP)
