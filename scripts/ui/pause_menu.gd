class_name PauseMenuUI
extends CanvasLayer

const _GUIDE_KBM_TEXT := """UÇUŞ & KAMERA:
  Akıllı Fare: Nişan halkasını yönlendir, KAAN otomatik hizalanır
  Sağ Tık (Basılı): Kokpit / Dış Kamerada Serbest Bakış
  W / S veya Tekerlek: Gaz / Art Yakıcı (%0–%120)
  A / D veya Ok Tuşları: Manuel Yatış / Yunuslama   |   Q / E: Dümen
  U: Fare / Klavye / Gamepad Geçişi   |   C / V: 5 Kamera / Füze

SİSTEMLER & İNİŞ:
  G / F: İniş Takımı / Flap   |   J: Yakalama Kancası (TCG Anadolu)
  B / X: Tekerlek Freni / Hava Freni   |   K / I: Kanopi / Motor
  O: Otopilot (Kanat Düzle)   |   H: HUD Yoğunluğu (Sade / Taktik / Gizli)

MUHAREBE & SAVUNMA:
  Tab: Hedef Kilitle   |   1: Silah Seç (Gökdoğan / Bozdoğan / 20mm)
  Enter / KP Enter: Füze Ateşle (veya Kaza Sonrası Yeniden Dene)
  Boşluk / Sol Tık: 20mm Top   |   Z: Flare Karşı Tedbir Atışı

DÜNYA & KAYIT:
  M: Taktik Harita   |   F12: Fotoğraf Modu   |   R: 60 sn Tekrar
  L: Gece Uçuş İzi   |   T: Günün Saati   |   F3: FPS   |   F11: Ekran   |   Esc: Menü"""

const _GUIDE_GP_TEXT := """UÇUŞ & KAMERA:
  Sol Analog: Yatış & Yunuslama (Geri Çek = Burun Yukarı)
  Sağ Analog: Kokpit / Dış Kamerada Serbest Bakış
  RT (R2) / LT (L2): Gaz & Art Yakıcı (%0–%120) / Yerde Fren
  LB (L1) / RB (R1): Dümen (Sol / Sağ) ve Pist Yönlendirme
  R3 (Sağ Çubuk Bas): 5 Kamera Geçişi

MUHAREBE & SAVUNMA:
  A (×): 20mm Döner Top (Basılı) / Kaza Sonrası Yeniden Dene
  B (○): Füze Ateşle (Gökdoğan / Bozdoğan) / Menüde Geri
  X (□): Silah Seç (Gökdoğan / Bozdoğan / 20mm)
  Y (△): Hedef Kilitle / Hedef Değiştir
  L3 (Sol Çubuk Bas): Flare Karşı Tedbir Atışı

SİSTEMLER & MENÜ:
  D-Pad Yukarı / Aşağı: Otopilot (Kanat Düzle) / İniş Takımı & Kanca
  D-Pad Sol / Sağ: Flap / Hava Freni
  Back (View/Share): Taktik Harita   |   Start (Menu/Options): Menü"""

var _panel: PanelContainer = null
var _grade_lbl: Label = null
var _gp_status_lbl: Label = null
var _time_lbl: Label = null
var _btn_resume: Button = null
var _btn_ctrl: Button = null
var _btn_inv: Button = null
var _btn_hud: Button = null
var _btn_screen: Button = null
var _btn_vib: Button = null
var _btn_gp_sens: Button = null
var _btn_tab_kbm: Button = null
var _btn_tab_gp: Button = null
var _controls_lbl: Label = null
var _guide_tab_gp: bool = false
var _scenario_btns: Dictionary = {}
var _quality_btns: Dictionary = {}

var _sb_btn_normal: StyleBoxFlat = null
var _sb_btn_hover: StyleBoxFlat = null
var _sb_btn_active: StyleBoxFlat = null


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_init_styles()
	_build_ui()
	GameState.gamepad_connection_changed.connect(func(_c: bool, _n: String) -> void:
		_refresh_setting_labels()
	)


func _init_styles() -> void:
	_sb_btn_normal = StyleBoxFlat.new()
	_sb_btn_normal.bg_color = Color(0.08, 0.13, 0.17, 0.90)
	_sb_btn_normal.border_color = Color(0.24, 0.56, 0.60, 0.45)
	_sb_btn_normal.set_border_width_all(1)
	_sb_btn_normal.set_corner_radius_all(5)
	_sb_btn_normal.set_content_margin_all(7)

	_sb_btn_hover = StyleBoxFlat.new()
	_sb_btn_hover.bg_color = Color(0.13, 0.24, 0.29, 0.96)
	_sb_btn_hover.border_color = Color(0.42, 0.88, 0.82, 0.85)
	_sb_btn_hover.set_border_width_all(1)
	_sb_btn_hover.set_corner_radius_all(5)
	_sb_btn_hover.set_content_margin_all(7)

	_sb_btn_active = StyleBoxFlat.new()
	_sb_btn_active.bg_color = Color(0.12, 0.34, 0.32, 0.96)
	_sb_btn_active.border_color = Color(0.32, 0.95, 0.72, 0.95)
	_sb_btn_active.set_border_width_all(2)
	_sb_btn_active.set_corner_radius_all(5)
	_sb_btn_active.set_content_margin_all(7)


func _style_button(b: Button, active: bool = false, font_sz: int = 13) -> void:
	b.add_theme_stylebox_override("normal", _sb_btn_active if active else _sb_btn_normal)
	b.add_theme_stylebox_override("hover", _sb_btn_hover)
	b.add_theme_stylebox_override("pressed", _sb_btn_active)
	b.add_theme_stylebox_override("focus", _sb_btn_hover)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.90, 0.97, 0.96))
	b.add_theme_color_override("font_hover_color", Color(0.55, 1.0, 0.86))


func _make_section_label(txt: String) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.48, 0.86, 0.82))
	return lbl


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.02, 0.03, 0.76)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(980.0, 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.055, 0.075, 0.94)
	sb.border_color = Color(0.30, 0.78, 0.74, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	_panel.add_child(root_vb)

	# Header bar
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 16)
	root_vb.add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title_box)

	var title := Label.new()
	title.text = "TUSAŞ KAAN — AÇIK DÜNYA KOMUTA MENÜSÜ"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.42, 0.95, 0.84))
	title_box.add_child(title)

	_grade_lbl = Label.new()
	_grade_lbl.add_theme_font_size_override("font_size", 13)
	_grade_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34))
	title_box.add_child(_grade_lbl)

	_gp_status_lbl = Label.new()
	_gp_status_lbl.add_theme_font_size_override("font_size", 12)
	_gp_status_lbl.add_theme_color_override("font_color", Color(0.58, 0.76, 0.82))
	title_box.add_child(_gp_status_lbl)

	_btn_resume = Button.new()
	_btn_resume.text = "UÇUŞA DEVAM ET (Esc)"
	_btn_resume.custom_minimum_size = Vector2(190.0, 38.0)
	_style_button(_btn_resume, true, 14)
	_btn_resume.pressed.connect(toggle_pause)
	hdr.add_child(_btn_resume)

	var btn_quit := Button.new()
	btn_quit.text = "ÇIKIŞ"
	btn_quit.custom_minimum_size = Vector2(96.0, 38.0)
	_style_button(btn_quit, false, 13)
	btn_quit.pressed.connect(func() -> void: get_tree().quit())
	hdr.add_child(btn_quit)

	var sep := HSeparator.new()
	root_vb.add_child(sep)

	# Two main columns
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 24)
	root_vb.add_child(hb)

	# Left column: 8 Scenarios + Time of Day + Settings + Quality
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	hb.add_child(left)

	left.add_child(_make_section_label("HAREKÂT SENARYOLARI (8 BÖLÜM)"))

	var sc_grid := GridContainer.new()
	sc_grid.columns = 2
	sc_grid.add_theme_constant_override("h_separation", 8)
	sc_grid.add_theme_constant_override("v_separation", 6)
	left.add_child(sc_grid)

	var scenarios: Array[Array] = [
		["1. Serbest Uçuş (Havada)", GameState.Scenario.FREE_FLIGHT_AIR],
		["2. TCG Anadolu İnişi", GameState.Scenario.CARRIER_APPROACH],
		["3. Hedef Dron Önleme", GameState.Scenario.DRONE_INTERCEPT],
		["4. Gece Uçuşu (İz Aktif)", GameState.Scenario.NIGHT_FLIGHT],
		["5. Sarıyar Pistten Kalkış", GameState.Scenario.RUNWAY_TAKEOFF],
		["6. Viyadük Alçak Geçiş", GameState.Scenario.VIADUCT_LOW_PASS],
		["7. İt Dalaşı (Saldırgan)", GameState.Scenario.DOGFIGHT_INTERCEPT],
		["8. Donanma Savunması", GameState.Scenario.FLEET_DEFENSE],
	]
	for item: Array in scenarios:
		var b := Button.new()
		b.text = str(item[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var sc_id: int = int(item[1])
		_style_button(b, GameState.current_scenario == sc_id, 12)
		b.pressed.connect(func() -> void:
			toggle_pause()
			GameState.request_scenario(sc_id)
		)
		sc_grid.add_child(b)
		_scenario_btns[sc_id] = b

	left.add_child(_make_section_label("GÜNÜN SAATİ & ATMOSFER (5 ÖN AYAR)"))
	var tod_row := HBoxContainer.new()
	tod_row.add_theme_constant_override("separation", 6)
	left.add_child(tod_row)

	var tod_presets: Array[Array] = [
		["Şafak 06:15", 6.25],
		["Öğle 12:00", 12.0],
		["Altın 16:30", 16.5],
		["Batım 18:15", 18.25],
		["Gece 22:00", 22.0],
	]
	for tp: Array in tod_presets:
		var tb := Button.new()
		tb.text = str(tp[0])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hrs: float = float(tp[1])
		_style_button(tb, false, 11)
		tb.pressed.connect(func() -> void:
			GameState.set_time_of_day(hrs)
			_refresh_setting_labels()
		)
		tod_row.add_child(tb)

	_time_lbl = Label.new()
	_time_lbl.add_theme_font_size_override("font_size", 11)
	_time_lbl.add_theme_color_override("font_color", Color(0.68, 0.85, 0.90))
	left.add_child(_time_lbl)

	left.add_child(_make_section_label("UÇUŞ & ARAYÜZ AYARLARI"))

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 8)
	left.add_child(ctrl_row)

	_btn_ctrl = Button.new()
	_btn_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_ctrl, false, 12)
	_btn_ctrl.pressed.connect(func() -> void:
		GameState.cycle_control_mode()
		_refresh_setting_labels()
	)
	ctrl_row.add_child(_btn_ctrl)

	_btn_screen = Button.new()
	_btn_screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_screen, false, 12)
	_btn_screen.pressed.connect(_toggle_fullscreen)
	ctrl_row.add_child(_btn_screen)

	var set_row := HBoxContainer.new()
	set_row.add_theme_constant_override("separation", 8)
	left.add_child(set_row)

	_btn_inv = Button.new()
	_btn_inv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_inv, false, 12)
	_btn_inv.pressed.connect(func() -> void:
		GameState.invert_pitch = not GameState.invert_pitch
		_refresh_setting_labels()
	)
	set_row.add_child(_btn_inv)

	_btn_hud = Button.new()
	_btn_hud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_hud, false, 12)
	_btn_hud.pressed.connect(func() -> void:
		GameState.cycle_hud_mode()
		_refresh_setting_labels()
	)
	set_row.add_child(_btn_hud)

	var gp_row := HBoxContainer.new()
	gp_row.add_theme_constant_override("separation", 8)
	left.add_child(gp_row)

	_btn_vib = Button.new()
	_btn_vib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_vib, false, 12)
	_btn_vib.pressed.connect(func() -> void:
		GameState.gamepad_vibration_enabled = not GameState.gamepad_vibration_enabled
		if not GameState.gamepad_vibration_enabled:
			GameState.stop_gamepad_rumble()
		_refresh_setting_labels()
	)
	gp_row.add_child(_btn_vib)

	_btn_gp_sens = Button.new()
	_btn_gp_sens.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_gp_sens, false, 12)
	_btn_gp_sens.pressed.connect(func() -> void:
		if absf(GameState.gamepad_sensitivity - 0.75) < 0.05:
			GameState.gamepad_sensitivity = 1.0
		elif absf(GameState.gamepad_sensitivity - 1.0) < 0.05:
			GameState.gamepad_sensitivity = 1.30
		else:
			GameState.gamepad_sensitivity = 0.75
		_refresh_setting_labels()
	)
	gp_row.add_child(_btn_gp_sens)

	left.add_child(_make_section_label("GÖRÜNTÜ KALİTESİ"))
	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 8)
	left.add_child(q_row)
	for q_item: Array in [["Yüksek", GameState.QualityLevel.HIGH], ["Orta", GameState.QualityLevel.MEDIUM], ["Düşük", GameState.QualityLevel.LOW]]:
		var qb := Button.new()
		qb.text = str(q_item[0])
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var qid: int = int(q_item[1])
		_style_button(qb, GameState.quality_level == qid, 12)
		qb.pressed.connect(func() -> void:
			GameState.set_quality(qid)
			_refresh_setting_labels()
		)
		q_row.add_child(qb)
		_quality_btns[qid] = qb

	# Right column: Updated Turkish Controls Guide + Landing Summary Card
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	hb.add_child(right)

	right.add_child(_make_section_label("TÜRKÇE KONTROL & MUHAREBE TUŞ REHBERİ"))

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	right.add_child(tab_row)

	_btn_tab_kbm = Button.new()
	_btn_tab_kbm.text = "KLAVYE / FARE"
	_btn_tab_kbm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_tab_kbm, true, 12)
	_btn_tab_kbm.pressed.connect(func() -> void:
		_guide_tab_gp = false
		_refresh_setting_labels()
	)
	tab_row.add_child(_btn_tab_kbm)

	_btn_tab_gp = Button.new()
	_btn_tab_gp.text = "GAMEPAD (XBOX / PS)"
	_btn_tab_gp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_btn_tab_gp, false, 12)
	_btn_tab_gp.pressed.connect(func() -> void:
		_guide_tab_gp = true
		_refresh_setting_labels()
	)
	tab_row.add_child(_btn_tab_gp)

	var guide_panel := PanelContainer.new()
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color(0.02, 0.04, 0.055, 0.86)
	gsb.border_color = Color(0.22, 0.52, 0.56, 0.40)
	gsb.set_border_width_all(1)
	gsb.set_corner_radius_all(6)
	gsb.set_content_margin_all(12)
	guide_panel.add_theme_stylebox_override("panel", gsb)
	right.add_child(guide_panel)

	_controls_lbl = Label.new()
	_controls_lbl.text = _GUIDE_KBM_TEXT
	_controls_lbl.add_theme_font_size_override("font_size", 12)
	_controls_lbl.add_theme_color_override("font_color", Color(0.84, 0.91, 0.93))
	guide_panel.add_child(_controls_lbl)

	var hint_bar := Label.new()
	hint_bar.text = "[Z / L3] Flare · [O / D-Pad ↑] Otopilot · [Start / Esc] Menü · [F3] FPS"
	hint_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_bar.add_theme_font_size_override("font_size", 12)
	hint_bar.add_theme_color_override("font_color", Color(0.58, 0.88, 0.84))
	root_vb.add_child(hint_bar)

	_refresh_setting_labels()


func _is_fullscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var cur_mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	return cur_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or cur_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _toggle_fullscreen() -> void:
	if DisplayServer.get_name() == "headless" or GameState.qa_mode:
		return
	if _is_fullscreen():
		var scr: Rect2i = DisplayServer.screen_get_usable_rect()
		var win_sz := Vector2i(mini(1600, scr.size.x - 80), mini(900, scr.size.y - 80))
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(win_sz)
		DisplayServer.window_set_position(scr.position + (scr.size - win_sz) / 2)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_refresh_setting_labels()


func _refresh_setting_labels() -> void:
	if _btn_ctrl:
		match GameState.control_mode:
			GameState.ControlMode.MOUSE_AIM:
				_btn_ctrl.text = "Kontrol: Akıllı Fare (Önerilen)"
			GameState.ControlMode.KEYBOARD_DIRECT:
				_btn_ctrl.text = "Kontrol: Klavye Simülasyon"
			_:
				_btn_ctrl.text = "Kontrol: Gamepad (Direkt Stick)"
	if _gp_status_lbl:
		if GameState.gamepad_connected:
			_gp_status_lbl.text = "Gamepad: %s (BAĞLI)" % GameState.gamepad_name
			_gp_status_lbl.add_theme_color_override("font_color", Color(0.32, 0.95, 0.72))
		else:
			_gp_status_lbl.text = "Gamepad: Bağlı Değil (Tak-Çalıştır Hazır)"
			_gp_status_lbl.add_theme_color_override("font_color", Color(0.58, 0.76, 0.82))
	if _btn_vib:
		_btn_vib.text = "Titreşim: Açık" if GameState.gamepad_vibration_enabled else "Titreşim: Kapalı"
	if _btn_gp_sens:
		_btn_gp_sens.text = "Gamepad Hassasiyet: %%%d" % int(round(GameState.gamepad_sensitivity * 100.0))
	if _btn_tab_kbm:
		_style_button(_btn_tab_kbm, not _guide_tab_gp, 12)
	if _btn_tab_gp:
		_style_button(_btn_tab_gp, _guide_tab_gp, 12)
	if _controls_lbl:
		_controls_lbl.text = _GUIDE_GP_TEXT if _guide_tab_gp else _GUIDE_KBM_TEXT
	if _btn_screen:
		_btn_screen.text = "TAM EKRAN (F11)" if _is_fullscreen() else "PENCERELİ (F11)"
	if _btn_inv:
		_btn_inv.text = "Yunuslama: Ters" if GameState.invert_pitch else "Yunuslama: Normal"
	if _btn_hud:
		var hnames: Array[String] = ["HUD: Sade", "HUD: Taktik", "HUD: Gizli"]
		_btn_hud.text = hnames[clampi(GameState.hud_mode, 0, 2)]
	if _time_lbl:
		var hh: int = int(floor(GameState.time_of_day_hours))
		var mm: int = int(round((GameState.time_of_day_hours - float(hh)) * 60.0)) % 60
		_time_lbl.text = "Aktif Saat: %02d:%02d   ·   Senaryo: %s" % [hh, mm, GameState.scenario_title]
	for sc_id: int in _scenario_btns.keys():
		var b: Button = _scenario_btns[sc_id] as Button
		_style_button(b, GameState.current_scenario == sc_id, 12)
	for q_id: int in _quality_btns.keys():
		var qb: Button = _quality_btns[q_id] as Button
		_style_button(qb, GameState.quality_level == q_id, 12)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ek := event as InputEventKey
		if visible and ek.pressed and not ek.echo and ek.keycode == KEY_F11 and not GameState.qa_mode:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
	if visible and (event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B)):
		toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_pause"):
		if not visible and (GameState.is_photo_mode or GameState.is_map_open):
			return
		toggle_pause()
		get_viewport().set_input_as_handled()


func toggle_pause() -> void:
	GameState.is_paused = not GameState.is_paused
	get_tree().paused = GameState.is_paused
	visible = GameState.is_paused
	if GameState.is_paused:
		GameState.stop_gamepad_rumble()
	GameState.sync_mouse_capture()
	if visible:
		if GameState.control_mode == GameState.ControlMode.GAMEPAD or GameState.gamepad_connected:
			_guide_tab_gp = true
		_refresh_setting_labels()
		if _btn_resume:
			_btn_resume.call_deferred("grab_focus")
		if _grade_lbl:
			if not GameState.last_landing_grade.is_empty():
				var sc_v: int = int(GameState.last_landing_grade.get("score", 0))
				var lbl_v: String = str(GameState.last_landing_grade.get("verdict", GameState.last_landing_grade.get("label", "İniş")))
				var sink_v: float = absf(float(GameState.last_landing_grade.get("sink_mps", 0.0)))
				var err_v: float = absf(float(GameState.last_landing_grade.get("centerline_err_m", 0.0)))
				_grade_lbl.text = "Son İniş: %d/100 (%s · %.1f m/s · ±%.1f m)  |  Toplam İmha: %d" % [
					sc_v, lbl_v, sink_v, err_v, GameState.score_kills
				]
			else:
				_grade_lbl.text = "Toplam İmha: %d  |  Aktif Senaryo: %s" % [GameState.score_kills, GameState.scenario_title]
