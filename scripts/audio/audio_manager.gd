extends Node

## AudioManager stub (M0) — full layered jet & Edge-TTS radio pipeline implemented in M5.

var canopy_muffle_ratio: float = 1.0


func update_aircraft_audio(
	_rpm_pct: float,
	_ab_pct: float,
	_ias_mps: float,
	_mach: float,
	_aoa_deg: float,
	_canopy_closed: bool,
	_is_interior_cam: bool,
	_g_load: float,
	_agl_m: float
) -> void:
	pass


func play_sfx(_id: String, _bus: String = "Exterior", _volume_db: float = 0.0, _pitch: float = 1.0) -> void:
	pass


func play_delayed_explosion(_world_pos: Vector3, _listener_pos: Vector3, _intensity: float = 1.0) -> void:
	pass


func play_radio(line_id: String, subtitle_text: String, speaker: String = "HAREKÂT") -> void:
	if GameState:
		GameState.radio_subtitle.emit(speaker, subtitle_text, 4.0)
	var _unused := line_id


func set_canopy_muffle(closed_ratio: float) -> void:
	canopy_muffle_ratio = clampf(closed_ratio, 0.0, 1.0)
