extends Node

enum Scenario {
	FREE_FLIGHT_AIR,
	CARRIER_APPROACH,
	DRONE_INTERCEPT,
	NIGHT_FLIGHT,
	RUNWAY_TAKEOFF,
	VIADUCT_LOW_PASS,
	DOGFIGHT_INTERCEPT,
	FLEET_DEFENSE,
}

enum QualityLevel {
	HIGH,
	MEDIUM,
	LOW,
}

enum ControlMode {
	MOUSE_AIM,
	KEYBOARD_DIRECT,
	GAMEPAD,
}

enum HudMode {
	MINIMAL,
	TACTICAL,
	HIDDEN,
}

signal scenario_requested(scenario: int)
signal time_of_day_changed(hours: float)
signal quality_changed(level: int)
signal toast_requested(title: String, body: String, color: Color)
signal radio_subtitle(speaker: String, text: String, duration: float)
signal landing_graded(grade: Dictionary)
signal crash_state_changed(is_crashed: bool, reason: String)
signal gamepad_connection_changed(connected: bool, joy_name: String)

var current_scenario: int = Scenario.FREE_FLIGHT_AIR
var quality_level: int = QualityLevel.HIGH
var control_mode: int = ControlMode.MOUSE_AIM
var hud_mode: int = HudMode.MINIMAL
var invert_pitch: bool = false
var mouse_sensitivity: float = 1.0
var qa_mode: bool = false

var gamepad_connected: bool = false
var active_gamepad_id: int = -1
var gamepad_name: String = ""
var gamepad_deadzone: float = 0.14
var gamepad_sensitivity: float = 1.0
var gamepad_curve_expo: float = 1.65
var gamepad_vibration_enabled: bool = true

var _rumble_impulse_weak: float = 0.0
var _rumble_impulse_strong: float = 0.0
var _rumble_impulse_timer: float = 0.0
var _rumble_cont_weak: float = 0.0
var _rumble_cont_strong: float = 0.0

var virtual_gamepad_enabled: bool = false
var virtual_gamepad_state: Dictionary = {}

var time_of_day_hours: float = 16.35
var fog_density: float = 0.000045
var exposure: float = 1.08

var is_paused: bool = false
var is_photo_mode: bool = false
var is_replay_mode: bool = false
var is_map_open: bool = false
var show_night_ribbon: bool = true
var mouse_flight_enabled: bool = true

var score_kills: int = 0
var last_landing_grade: Dictionary = {}
var active_enemy_missiles: Array = []
var scenario_title: String = "SERBEST UÇUŞ"
var scenario_objective: String = "Akdeniz Hava Sahası"
var cloud_immersion: float = 0.0
var world_ref: Node = null
var aircraft_ref: Node = null


func _enter_tree() -> void:
	_ensure_input_actions()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_refresh_connected_gamepads(false)


func _exit_tree() -> void:
	stop_gamepad_rumble()


func _process(delta: float) -> void:
	if is_paused or is_photo_mode or is_replay_mode or qa_mode or not gamepad_vibration_enabled or not gamepad_connected or active_gamepad_id < 0:
		if _rumble_impulse_timer > 0.0 or _rumble_cont_strong > 0.0 or _rumble_cont_weak > 0.0:
			stop_gamepad_rumble()
		return
	if _rumble_impulse_timer > 0.0:
		_rumble_impulse_timer = maxf(0.0, _rumble_impulse_timer - delta)
		if _rumble_impulse_timer <= 0.0:
			_rumble_impulse_strong = 0.0
			_rumble_impulse_weak = 0.0
	var s: float = clampf(maxf(_rumble_cont_strong, _rumble_impulse_strong), 0.0, 1.0)
	var w: float = clampf(maxf(_rumble_cont_weak, _rumble_impulse_weak), 0.0, 1.0)
	if s > 0.01 or w > 0.01:
		Input.start_joy_vibration(active_gamepad_id, w, s, 0.12)
	else:
		Input.stop_joy_vibration(active_gamepad_id)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_connected_gamepads(not qa_mode)


func _refresh_connected_gamepads(announce: bool) -> void:
	var pads: PackedInt32Array = Input.get_connected_joypads()
	if pads.size() > 0:
		gamepad_connected = true
		active_gamepad_id = pads[0]
		gamepad_name = Input.get_joy_name(active_gamepad_id).strip_edges()
		if gamepad_name.is_empty():
			gamepad_name = "Gamepad #%d" % active_gamepad_id
		if announce:
			notify("GAMEPAD BAĞLANDI", gamepad_name, Color(0.32, 0.95, 0.72))
	else:
		stop_gamepad_rumble()
		gamepad_connected = false
		active_gamepad_id = -1
		gamepad_name = ""
		if control_mode == ControlMode.GAMEPAD:
			set_control_mode(ControlMode.MOUSE_AIM)
		if announce:
			notify("GAMEPAD AYRILDI", "Klavye / Fare moduna geçildi.", Color(0.95, 0.75, 0.25))
	gamepad_connection_changed.emit(gamepad_connected, gamepad_name)


func _ensure_input_actions() -> void:
	var bindings: Dictionary = {
		"pitch_up": [KEY_UP],
		"pitch_down": [KEY_DOWN],
		"roll_left": [KEY_LEFT, KEY_A],
		"roll_right": [KEY_RIGHT, KEY_D],
		"yaw_left": [KEY_Q],
		"yaw_right": [KEY_E],
		"throttle_up": [KEY_W],
		"throttle_down": [KEY_S],
		"toggle_canopy": [KEY_K],
		"toggle_engine": [KEY_I],
		"toggle_gear": [KEY_G],
		"toggle_flaps": [KEY_F],
		"wheel_brake": [KEY_B],
		"air_brake": [KEY_X],
		"weapon_switch": [KEY_1],
		"target_lock": [KEY_TAB],
		"fire_missile": [KEY_ENTER, KEY_KP_ENTER],
		"fire_cannon": [KEY_SPACE],
		"cycle_camera": [KEY_C],
		"cycle_hud": [KEY_H],
		"toggle_autopilot": [KEY_O],
		"toggle_map": [KEY_M],
		"photo_mode": [KEY_F12],
		"toggle_replay": [KEY_R],
		"toggle_ribbon": [KEY_L],
		"cycle_time_of_day": [KEY_T],
		"toggle_pause": [KEY_ESCAPE],
		"missile_cam": [KEY_V],
		"toggle_mouse_flight": [KEY_U],
		"deploy_flare": [KEY_Z],
		"retry_checkpoint": [KEY_ENTER, KEY_KP_ENTER],
		"toggle_tailhook": [KEY_J],
	}
	for action_name: String in bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		if InputMap.action_get_events(action_name).is_empty():
			for kc: int in bindings[action_name]:
				var ev := InputEventKey.new()
				ev.keycode = kc as Key
				InputMap.action_add_event(action_name, ev)

	var joy_bindings: Dictionary = {
		"yaw_left": [JOY_BUTTON_LEFT_SHOULDER],
		"yaw_right": [JOY_BUTTON_RIGHT_SHOULDER],
		"fire_cannon": [JOY_BUTTON_A],
		"retry_checkpoint": [JOY_BUTTON_A],
		"fire_missile": [JOY_BUTTON_B],
		"weapon_switch": [JOY_BUTTON_X],
		"target_lock": [JOY_BUTTON_Y],
		"deploy_flare": [JOY_BUTTON_LEFT_STICK],
		"cycle_camera": [JOY_BUTTON_RIGHT_STICK],
		"toggle_autopilot": [JOY_BUTTON_DPAD_UP],
		"toggle_gear": [JOY_BUTTON_DPAD_DOWN],
		"toggle_flaps": [JOY_BUTTON_DPAD_LEFT],
		"air_brake": [JOY_BUTTON_DPAD_RIGHT],
		"toggle_map": [JOY_BUTTON_BACK],
		"toggle_pause": [JOY_BUTTON_START],
	}
	for action_name: String in joy_bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		var existing: Array[InputEvent] = InputMap.action_get_events(action_name)
		for btn_id: int in joy_bindings[action_name]:
			var has_btn := false
			for ex_ev: InputEvent in existing:
				if ex_ev is InputEventJoypadButton and (ex_ev as InputEventJoypadButton).button_index == (btn_id as JoyButton):
					has_btn = true
					break
			if not has_btn:
				var jb := InputEventJoypadButton.new()
				jb.button_index = btn_id as JoyButton
				jb.device = -1
				InputMap.action_add_event(action_name, jb)


func set_control_mode(mode: int) -> void:
	control_mode = clampi(mode, 0, 2)
	mouse_flight_enabled = (control_mode == ControlMode.MOUSE_AIM)
	sync_mouse_capture()


func cycle_control_mode() -> int:
	set_control_mode((control_mode + 1) % 3)
	return control_mode


func get_control_mode_short_label() -> String:
	match control_mode:
		ControlMode.MOUSE_AIM:
			return "FARE"
		ControlMode.KEYBOARD_DIRECT:
			return "KLAVYE"
		_:
			return "GAMEPAD"


static func shape_stick_2d(raw: Vector2, deadzone: float = 0.14, expo: float = 1.65) -> Vector2:
	var mag: float = raw.length()
	if mag <= deadzone:
		return Vector2.ZERO
	var norm: float = clampf((mag - deadzone) / maxf(0.001, 1.0 - deadzone), 0.0, 1.0)
	return (raw / mag) * pow(norm, expo)


func _get_active_joy_raw() -> Dictionary:
	if virtual_gamepad_enabled:
		return virtual_gamepad_state
	if qa_mode or not gamepad_connected or active_gamepad_id < 0:
		return {}
	return {
		"lx": Input.get_joy_axis(active_gamepad_id, JOY_AXIS_LEFT_X),
		"ly": Input.get_joy_axis(active_gamepad_id, JOY_AXIS_LEFT_Y),
		"rx": Input.get_joy_axis(active_gamepad_id, JOY_AXIS_RIGHT_X),
		"ry": Input.get_joy_axis(active_gamepad_id, JOY_AXIS_RIGHT_Y),
		"lt": Input.get_joy_axis(active_gamepad_id, JOY_AXIS_TRIGGER_LEFT),
		"rt": Input.get_joy_axis(active_gamepad_id, JOY_AXIS_TRIGGER_RIGHT),
	}


func get_gamepad_flight_axes() -> Dictionary:
	var raw: Dictionary = _get_active_joy_raw()
	if raw.is_empty():
		return {"pitch": 0.0, "roll": 0.0, "rt": 0.0, "lt": 0.0, "active": false}
	var lx: float = float(raw.get("lx", 0.0))
	var ly: float = float(raw.get("ly", 0.0))
	var shaped: Vector2 = shape_stick_2d(Vector2(lx, ly), gamepad_deadzone, gamepad_curve_expo) * gamepad_sensitivity
	var roll: float = clampf(shaped.x, -1.0, 1.0)
	var pitch: float = clampf(-shaped.y if invert_pitch else shaped.y, -1.0, 1.0)
	var raw_rt: float = clampf(float(raw.get("rt", 0.0)), 0.0, 1.0)
	var raw_lt: float = clampf(float(raw.get("lt", 0.0)), 0.0, 1.0)
	var rt: float = ((raw_rt - 0.06) / 0.94) if raw_rt > 0.06 else 0.0
	var lt: float = ((raw_lt - 0.06) / 0.94) if raw_lt > 0.06 else 0.0
	var active: bool = (absf(roll) > 0.001 or absf(pitch) > 0.001 or rt > 0.001 or lt > 0.001)
	return {"pitch": pitch, "roll": roll, "rt": rt, "lt": lt, "active": active}


func get_gamepad_look_axis() -> Vector2:
	var raw: Dictionary = _get_active_joy_raw()
	if raw.is_empty():
		return Vector2.ZERO
	var rx: float = float(raw.get("rx", 0.0))
	var ry: float = float(raw.get("ry", 0.0))
	return shape_stick_2d(Vector2(rx, ry), gamepad_deadzone, 1.45)


func rumble_pulse(strong: float, weak: float, duration: float = 0.22) -> void:
	if not gamepad_vibration_enabled or qa_mode or not gamepad_connected or active_gamepad_id < 0:
		return
	_rumble_impulse_strong = maxf(_rumble_impulse_strong, clampf(strong, 0.0, 1.0))
	_rumble_impulse_weak = maxf(_rumble_impulse_weak, clampf(weak, 0.0, 1.0))
	_rumble_impulse_timer = maxf(_rumble_impulse_timer, duration)


func set_continuous_rumble(strong: float, weak: float) -> void:
	_rumble_cont_strong = clampf(strong, 0.0, 1.0)
	_rumble_cont_weak = clampf(weak, 0.0, 1.0)


func stop_gamepad_rumble() -> void:
	_rumble_impulse_weak = 0.0
	_rumble_impulse_strong = 0.0
	_rumble_impulse_timer = 0.0
	_rumble_cont_weak = 0.0
	_rumble_cont_strong = 0.0
	if active_gamepad_id >= 0:
		Input.stop_joy_vibration(active_gamepad_id)


func cycle_hud_mode() -> int:
	hud_mode = (hud_mode + 1) % 3
	return hud_mode


func sync_mouse_capture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if qa_mode or is_paused or is_photo_mode or is_map_open or control_mode != ControlMode.MOUSE_AIM:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func request_scenario(scenario: int) -> void:
	current_scenario = scenario
	scenario_requested.emit(scenario)


func set_time_of_day(hours: float) -> void:
	time_of_day_hours = fposmod(hours, 24.0)
	time_of_day_changed.emit(time_of_day_hours)


func set_quality(level: int) -> void:
	quality_level = level
	quality_changed.emit(level)


func notify(title: String, body: String, color: Color = Color(0.25, 0.85, 0.55)) -> void:
	toast_requested.emit(title, body, color)
