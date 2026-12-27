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

var current_scenario: int = Scenario.FREE_FLIGHT_AIR
var quality_level: int = QualityLevel.HIGH
var control_mode: int = ControlMode.MOUSE_AIM
var hud_mode: int = HudMode.MINIMAL
var invert_pitch: bool = false
var mouse_sensitivity: float = 1.0
var qa_mode: bool = false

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


func set_control_mode(mode: int) -> void:
	control_mode = clampi(mode, 0, 1)
	mouse_flight_enabled = (control_mode == ControlMode.MOUSE_AIM)
	sync_mouse_capture()


func cycle_control_mode() -> int:
	set_control_mode(ControlMode.KEYBOARD_DIRECT if control_mode == ControlMode.MOUSE_AIM else ControlMode.MOUSE_AIM)
	return control_mode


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
