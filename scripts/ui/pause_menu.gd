class_name PauseMenuUI
extends CanvasLayer

var _panel: PanelContainer = null
var _grade_lbl: Label = null
var _btn_ctrl: Button = null
var _btn_inv: Button = null
var _btn_hud: Button = null


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.02, 0.03, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(820, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.10, 0.94)
	sb.border_color = Color(0.32, 0.72, 0.72, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 26)
	_panel.add_child(hb)

	# Left column: Scenarios, Controls & Quality
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 7)
	hb.add_child(left)

	var title := Label.new()
	title.text = "KAAN AÇIK DÜNYA"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.42, 0.92, 0.84))
	left.add_child(title)

	_grade_lbl = Label.new()
	_grade_lbl.add_theme_font_size_override("font_size", 13)
	_grade_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	left.add_child(_grade_lbl)

	var btn_resume := Button.new()
	btn_resume.text = "DEVAM ET (Esc)"
	btn_resume.pressed.connect(toggle_pause)
	left.add_child(btn_resume)

	var lbl_sc := Label.new()
	lbl_sc.text = "SENARYO SEÇ (BÖLÜMLER)"
	lbl_sc.add_theme_font_size_override("font_size", 13)
	left.add_child(lbl_sc)

	var scenarios := [
		["Serbest Uçuş (Havada Başla)", GameState.Scenario.FREE_FLIGHT_AIR],
		["TCG Anadolu İniş Yaklaşması", GameState.Scenario.CARRIER_APPROACH],
		["Hedef Dron Önleme", GameState.Scenario.DRONE_INTERCEPT],
		["Gece Uçuşu (Uçuş İzi Aktif)", GameState.Scenario.NIGHT_FLIGHT],
		["Kıyı Üssü Pistten Kalkış", GameState.Scenario.RUNWAY_TAKEOFF],
		["Viyadük Alçak Geçişi (Mach 0.85)", GameState.Scenario.VIADUCT_LOW_PASS],
	]
	for item in scenarios:
		var b := Button.new()
		b.text = item[0]
		var sc_id: int = item[1]
		b.pressed.connect(func():
			toggle_pause()
			GameState.request_scenario(sc_id)
		)
		left.add_child(b)

	var lbl_c := Label.new()
	lbl_c.text = "UÇUŞ & ARAYÜZ AYARLARI"
	lbl_c.add_theme_font_size_override("font_size", 13)
	left.add_child(lbl_c)

	_btn_ctrl = Button.new()
	_btn_ctrl.pressed.connect(func():
		GameState.cycle_control_mode()
		_refresh_setting_labels()
	)
	left.add_child(_btn_ctrl)

	var set_row := HBoxContainer.new()
	left.add_child(set_row)

	_btn_inv = Button.new()
	_btn_inv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_inv.pressed.connect(func():
		GameState.invert_pitch = not GameState.invert_pitch
		_refresh_setting_labels()
	)
	set_row.add_child(_btn_inv)

	_btn_hud = Button.new()
	_btn_hud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_hud.pressed.connect(func():
		GameState.cycle_hud_mode()
		_refresh_setting_labels()
	)
	set_row.add_child(_btn_hud)

	var lbl_q := Label.new()
	lbl_q.text = "GÖRÜNTÜ KALİTESİ"
	lbl_q.add_theme_font_size_override("font_size", 13)
	left.add_child(lbl_q)

	var q_row := HBoxContainer.new()
	left.add_child(q_row)
	for q_item in [["Yüksek", GameState.QualityLevel.HIGH], ["Orta", GameState.QualityLevel.MEDIUM], ["Düşük", GameState.QualityLevel.LOW]]:
		var qb := Button.new()
		qb.text = q_item[0]
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var qid: int = q_item[1]
		qb.pressed.connect(func(): GameState.set_quality(qid))
		q_row.add_child(qb)

	var btn_quit := Button.new()
	btn_quit.text = "OYUNDAN ÇIK"
	btn_quit.pressed.connect(func(): get_tree().quit())
	left.add_child(btn_quit)

	# Right column: Turkish Controls Cheat Sheet
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	hb.add_child(right)

	var c_title := Label.new()
	c_title.text = "TUŞ REHBERİ"
	c_title.add_theme_font_size_override("font_size", 18)
	c_title.add_theme_color_override("font_color", Color(0.85, 0.95, 0.94))
	right.add_child(c_title)

	var controls := Label.new()
	controls.text = """Akıllı Fare (Önerilen): Nişan dairesini nereye çevirirsen KAAN yumuşakça oraya döner
Sağ Tık (Basılı): Etrafa Serbest Bakış
A / D veya Ok Tuşları: Manuel Yatış / Yunuslama
Q / E: Dümen (Yön)
W / S veya Tekerlek: Gaz / Art Yakıcı (%0–%120)
U: Akıllı Fare / Klavye Simülasyon Değiştir
H: HUD Yoğunluğu (Sade / Taktik / Gizli)
K: Kanopi Aç-Kapa   |   I: Motor Kes / Başlat
G / F: İniş Takımı / Flap   |   B / X: Fren / Hava Freni
Tab / 1: Hedef Kilitle / Silah Seç
Enter / Boşluk (veya Sol Tık): Gökdoğan Füze / 20mm Top
C / V: 5 Kamera Modu / Füze Kamerası
O: Otopilot   |   M: Harita   |   F12: Fotoğraf Modu
R / L / T: Son 60 sn Tekrar / Gece İzi / Günün Saati"""
	controls.add_theme_font_size_override("font_size", 12)
	controls.add_theme_color_override("font_color", Color(0.82, 0.88, 0.90))
	right.add_child(controls)

	_refresh_setting_labels()


func _refresh_setting_labels() -> void:
	if _btn_ctrl:
		_btn_ctrl.text = "Kontrol: Akıllı Fare (Önerilen)" if GameState.control_mode == GameState.ControlMode.MOUSE_AIM else "Kontrol: Klavye Simülasyon"
	if _btn_inv:
		_btn_inv.text = "Yunuslama: Ters" if GameState.invert_pitch else "Yunuslama: Normal"
	if _btn_hud:
		var hnames := ["HUD: Sade", "HUD: Taktik", "HUD: Gizli"]
		_btn_hud.text = hnames[GameState.hud_mode]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_pause"):
		if GameState.is_photo_mode:
			return
		toggle_pause()


func toggle_pause() -> void:
	GameState.is_paused = not GameState.is_paused
	get_tree().paused = GameState.is_paused
	visible = GameState.is_paused
	GameState.sync_mouse_capture()
	if visible:
		_refresh_setting_labels()
		if _grade_lbl:
			if not GameState.last_landing_grade.is_empty():
				_grade_lbl.text = "Son Gemi İnişi: %d/100 · Toplam İmha: %d" % [
					int(GameState.last_landing_grade.get("score", 0)),
					GameState.score_kills
				]
			else:
				_grade_lbl.text = "Toplam İmha: %d" % GameState.score_kills
