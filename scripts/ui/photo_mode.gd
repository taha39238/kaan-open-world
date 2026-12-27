class_name PhotoModeUI
extends CanvasLayer

var _panel: PanelContainer = null
var _camera: AircraftCamera = null
var _aircraft: KaanAircraft = null
var _hud: CockpitHUD = null

var _orbit_yaw: float = 0.65
var _orbit_pitch: float = 0.18
var _orbit_dist: float = 24.0
var _pan_offset: Vector3 = Vector3.ZERO
var _saved_cam_pos: Vector3 = Vector3.ZERO
var _saved_cam_rot: Vector3 = Vector3.ZERO
var _saved_fov: float = 65.0
var _dragging: bool = false
var _ui_hidden: bool = false

var _sl_fov: HSlider = null
var _sl_time: HSlider = null
var _sl_fog: HSlider = null
var _sl_exp: HSlider = null
var _status_lbl: Label = null


func _ready() -> void:
	layer = 15
	visible = false
	_build_ui()


func bind_refs(kaan: KaanAircraft, cam: AircraftCamera, hud: CockpitHUD) -> void:
	_aircraft = kaan
	_camera = cam
	_hud = hud


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(24, 24)
	_panel.custom_minimum_size = Vector2(300, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.09, 0.84)
	sb.border_color = Color(0.25, 0.85, 0.55, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_panel.add_child(vb)

	var title := Label.new()
	title.text = "FOTOĞRAF MODU (F12)"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.58))
	vb.add_child(title)

	var hint := Label.new()
	hint.text = "Sürükle: Döndür · Tekerlek: Yakınlaş\nH: Arayüz Gizle · F12: Çık"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.84))
	vb.add_child(hint)

	_sl_fov = _add_slider(vb, "Görüş Açısı (FOV)", 24.0, 95.0, 1.0, 58.0, func(v: float):
		if _camera: _camera.fov = v
	)
	_sl_time = _add_slider(vb, "Günün Saati", 0.0, 23.9, 0.1, GameState.time_of_day_hours, func(v: float):
		GameState.set_time_of_day(v)
	)
	_sl_fog = _add_slider(vb, "Sis Yoğunluğu", 0.0, 0.0005, 0.00001, GameState.fog_density, func(v: float):
		GameState.fog_density = v
	)
	_sl_exp = _add_slider(vb, "Pozlama", 0.5, 1.8, 0.05, GameState.exposure, func(v: float):
		GameState.exposure = v
	)

	var btn_snap := Button.new()
	btn_snap.text = "FOTOĞRAF ÇEK (PNG)"
	btn_snap.pressed.connect(_capture_screenshot)
	vb.add_child(btn_snap)

	var btn_hide := Button.new()
	btn_hide.text = "ARAYÜZÜ GİZLE (H)"
	btn_hide.pressed.connect(_toggle_hide_ui)
	vb.add_child(btn_hide)

	var btn_close := Button.new()
	btn_close.text = "UÇUŞA DÖN (F12)"
	btn_close.pressed.connect(toggle_photo_mode)
	vb.add_child(btn_close)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.4, 0.95, 0.7))
	vb.add_child(_status_lbl)


func _add_slider(parent: Control, label_txt: String, mn: float, mx: float, step_v: float, init_v: float, cb: Callable) -> HSlider:
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.add_theme_font_size_override("font_size", 13)
	parent.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = step_v
	sl.value = init_v
	sl.value_changed.connect(cb)
	parent.add_child(sl)
	return sl


func toggle_photo_mode() -> void:
	if GameState.is_paused:
		return
	GameState.is_photo_mode = not GameState.is_photo_mode
	visible = GameState.is_photo_mode
	GameState.sync_mouse_capture()
	if GameState.is_photo_mode:
		_ui_hidden = false
		_panel.visible = true
		if _hud:
			_hud.set_ui_hidden(true)
		if _camera:
			_saved_cam_pos = _camera.global_position
			_saved_cam_rot = _camera.rotation
			_saved_fov = _camera.fov
			_camera.fov = 52.0
		_sl_fov.value = 52.0
		_sl_time.value = GameState.time_of_day_hours
		_sl_fog.value = GameState.fog_density
		_sl_exp.value = GameState.exposure
		_pan_offset = Vector3.ZERO
		_update_orbit_camera()
	else:
		if _hud:
			_hud.set_ui_hidden(false)
		if _camera:
			_camera.fov = _saved_fov
			_camera.global_position = _saved_cam_pos
			_camera.rotation = _saved_cam_rot


func _toggle_hide_ui() -> void:
	_ui_hidden = not _ui_hidden
	_panel.visible = not _ui_hidden


func _capture_screenshot() -> void:
	var was_vis := _panel.visible
	_panel.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		var ts := Time.get_datetime_string_from_system().replace(":", "-")
		var path := "res://screenshots/KAAN_%s.png" % ts
		img.save_png(path)
		_status_lbl.text = "Kaydedildi: screenshots/KAAN_%s.png" % ts
	_panel.visible = was_vis


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("photo_mode"):
		toggle_photo_mode()
		return
	if not GameState.is_photo_mode:
		return
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_H:
		_toggle_hide_ui()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_orbit_dist = clampf(_orbit_dist * 0.88, 6.0, 220.0)
			_update_orbit_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_dist = clampf(_orbit_dist * 1.12, 6.0, 220.0)
			_update_orbit_camera()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.006
		_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * 0.005, -1.2, 1.35)
		_update_orbit_camera()


func _process(delta: float) -> void:
	if not GameState.is_photo_mode or _camera == null:
		return
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): move -= _camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_S): move += _camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_A): move -= _camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_D): move += _camera.global_transform.basis.x
	if move.length_squared() > 0.001:
		_pan_offset += move.normalized() * 35.0 * delta
		_update_orbit_camera()


func _update_orbit_camera() -> void:
	if _camera == null or _aircraft == null:
		return
	var center := _aircraft.global_position + _pan_offset
	var off := Vector3(
		cos(_orbit_pitch) * sin(_orbit_yaw),
		sin(_orbit_pitch),
		cos(_orbit_pitch) * cos(_orbit_yaw)
	) * _orbit_dist
	_camera.global_position = center + off
	_camera.look_at(center, Vector3.UP)
