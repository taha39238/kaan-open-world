class_name ReplayRecorder
extends Node

const SAMPLE_HZ: float = 20.0
const MAX_FRAMES: int = 1200  # 60 seconds at 20 Hz

var _frames: Array[Dictionary] = []
var _sample_accum: float = 0.0
var _playback_cursor: float = 0.0
var _aircraft: KaanAircraft = null


func bind_aircraft(kaan: KaanAircraft) -> void:
	_aircraft = kaan


func _process(delta: float) -> void:
	if _aircraft == null or GameState.is_paused or GameState.is_photo_mode:
		return

	if GameState.is_replay_mode:
		if _frames.size() < 2:
			stop_replay()
			return
		_playback_cursor += delta * SAMPLE_HZ
		if _playback_cursor >= float(_frames.size() - 1):
			_playback_cursor = 0.0
		var i0 := clampi(int(floor(_playback_cursor)), 0, _frames.size() - 1)
		var i1 := clampi(i0 + 1, 0, _frames.size() - 1)
		var t := _playback_cursor - float(i0)
		var f0 := _frames[i0]
		var f1 := _frames[i1]
		var interp := {
			"t": (f0["t"] as Transform3D).interpolate_with(f1["t"] as Transform3D, t),
			"rpm": lerpf(float(f0["rpm"]), float(f1["rpm"]), t),
			"ab": bool(f0["ab"]),
			"gear": lerpf(float(f0["gear"]), float(f1["gear"]), t),
			"flap": lerpf(float(f0["flap"]), float(f1["flap"]), t),
			"canopy": lerpf(float(f0["canopy"]), float(f1["canopy"]), t),
			"pitch": lerpf(float(f0["pitch"]), float(f1["pitch"]), t),
			"roll": lerpf(float(f0["roll"]), float(f1["roll"]), t),
			"yaw": lerpf(float(f0["yaw"]), float(f1["yaw"]), t),
		}
		_aircraft.apply_replay_frame(interp)
	else:
		_sample_accum += delta
		if _sample_accum >= 1.0 / SAMPLE_HZ:
			_sample_accum = 0.0
			_frames.append(_aircraft.capture_replay_frame())
			if _frames.size() > MAX_FRAMES:
				_frames.pop_front()


func toggle_replay() -> void:
	if GameState.is_replay_mode:
		stop_replay()
	else:
		start_replay()


func start_replay() -> void:
	if _frames.size() < 4:
		GameState.notify("TEKRAR YOK", "Henüz yeterli uçuş kaydı birikmedi.", Color(0.95, 0.75, 0.2))
		return
	GameState.is_replay_mode = true
	_playback_cursor = 0.0
	var secs := float(_frames.size()) / SAMPLE_HZ
	GameState.notify("TEKRAR OYNATMA (R)", "Son %.0f saniye oynatılıyor · Çıkmak için R" % secs, Color(0.35, 0.88, 1.0))


func stop_replay() -> void:
	if not GameState.is_replay_mode:
		return
	GameState.is_replay_mode = false
	if _aircraft and not _frames.is_empty():
		_aircraft.apply_replay_frame(_frames.back())
	GameState.notify("CANLI UÇUŞ", "Tekrar modundan çıkıldı.")


func get_recorded_points() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for i in range(0, _frames.size(), 4):
		pts.append((_frames[i]["t"] as Transform3D).origin)
	return pts
