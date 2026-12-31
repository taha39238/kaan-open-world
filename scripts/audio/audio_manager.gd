extends Node

const SFX_PATH := "res://assets/audio/sfx/"
const RADIO_PATH := "res://assets/audio/radio/"
const SFX_POOL_SIZE: int = 12

var _sfx_streams: Dictionary = {}
var _radio_streams: Dictionary = {}

var _ext_lpf: AudioEffectLowPassFilter = null
var _ext_bus_idx: int = 0
var _canopy_muffle_ratio: float = 1.0

# Continuous layered loop players
var _p_idle: AudioStreamPlayer = null
var _p_mil: AudioStreamPlayer = null
var _p_ab: AudioStreamPlayer = null
var _p_wind: AudioStreamPlayer = null
var _p_gbreath: AudioStreamPlayer = null
var _p_ocean: AudioStreamPlayer = null
var _p_cannon: AudioStreamPlayer = null
var _p_radio: AudioStreamPlayer = null
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _warn_cooldown: float = 0.0
var _ab_announced: bool = false
var _mach_announced: bool = false


func _ready() -> void:
	_setup_audio_buses()
	_load_streams()
	_setup_loop_players()


func _setup_audio_buses() -> void:
	for bus_name in ["Exterior", "Cockpit", "Radio", "Warnings"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")

	_ext_bus_idx = AudioServer.get_bus_index("Exterior")
	_ext_lpf = AudioEffectLowPassFilter.new()
	_ext_lpf.cutoff_hz = 19500.0
	_ext_lpf.resonance = 0.55
	AudioServer.add_bus_effect(_ext_bus_idx, _ext_lpf, 0)


func _load_ogg_dir(dir_path: String, target: Dictionary, loop_names: Array = []) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		var clean := fname
		if clean.ends_with(".import"):
			clean = clean.trim_suffix(".import")
		elif clean.ends_with(".remap"):
			clean = clean.trim_suffix(".remap")
		if clean.ends_with(".ogg"):
			var key := clean.get_basename()
			if not target.has(key):
				var stream := ResourceLoader.load(dir_path + clean)
				if stream is AudioStreamOggVorbis and key in loop_names:
					(stream as AudioStreamOggVorbis).loop = true
				if stream:
					target[key] = stream
		fname = dir.get_next()
	dir.list_dir_end()


func _load_streams() -> void:
	var loop_names := ["jet_idle", "jet_mil", "afterburner_roar", "wind_rush", "g_breath", "ocean_ambience", "cannon_loop"]
	_load_ogg_dir(SFX_PATH, _sfx_streams, loop_names)
	_load_ogg_dir(RADIO_PATH, _radio_streams)


func _make_loop_player(key: String, bus_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	p.volume_db = -80.0
	if _sfx_streams.has(key):
		p.stream = _sfx_streams[key]
	add_child(p)
	if p.stream:
		p.play()
	return p


func _setup_loop_players() -> void:
	_p_idle = _make_loop_player("jet_idle", "Exterior")
	_p_mil = _make_loop_player("jet_mil", "Exterior")
	_p_ab = _make_loop_player("afterburner_roar", "Exterior")
	_p_wind = _make_loop_player("wind_rush", "Exterior")
	_p_ocean = _make_loop_player("ocean_ambience", "Exterior")
	_p_gbreath = _make_loop_player("g_breath", "Cockpit")
	_p_cannon = _make_loop_player("cannon_loop", "Exterior")

	for _i in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.bus = "Exterior"
		add_child(sp)
		_sfx_pool.append(sp)

	_p_radio = AudioStreamPlayer.new()
	_p_radio.bus = "Radio"
	_p_radio.volume_db = -1.5
	add_child(_p_radio)


func _process(delta: float) -> void:
	_warn_cooldown = maxf(0.0, _warn_cooldown - delta)
	if GameState.is_paused or GameState.is_photo_mode:
		for p in [_p_idle, _p_mil, _p_ab, _p_wind, _p_gbreath, _p_ocean, _p_cannon]:
			if p:
				p.volume_db = -80.0


func update_aircraft_audio(
	rpm_pct: float,
	ab_pct: float,
	ias_mps: float,
	mach: float,
	_aoa_deg: float,
	canopy_closed: bool,
	is_interior_cam: bool,
	_g_load: float,
	agl_m: float
) -> void:
	# Canopy physical acoustic muffle when inside cockpit with canopy closed
	var target_muffle := 1.0 if (canopy_closed and is_interior_cam) else 0.0
	set_canopy_muffle(lerpf(_canopy_muffle_ratio, target_muffle, 0.14))

	if GameState.is_paused or GameState.is_photo_mode:
		for p in [_p_idle, _p_mil, _p_ab, _p_wind, _p_gbreath, _p_ocean, _p_cannon]:
			if p:
				p.volume_db = -80.0
		return

	var eng_on := rpm_pct > 0.03
	if _p_idle:
		_p_idle.volume_db = linear_to_db(clampf((1.0 - rpm_pct) * 0.45, 0.01, 0.45)) if eng_on else -80.0
		_p_idle.pitch_scale = lerpf(0.75, 1.18, clampf(rpm_pct, 0.0, 1.0))
	if _p_mil:
		_p_mil.volume_db = linear_to_db(clampf(rpm_pct * 0.58, 0.001, 0.60)) if eng_on else -80.0
		_p_mil.pitch_scale = lerpf(0.78, 1.16, clampf(rpm_pct, 0.0, 1.0))
	if _p_ab:
		_p_ab.volume_db = linear_to_db(clampf(ab_pct * 0.78, 0.0001, 0.80)) if (eng_on and ab_pct > 0.02) else -80.0
		_p_ab.pitch_scale = lerpf(0.95, 1.14, ab_pct)
	if _p_wind:
		var wind_lin := clampf((ias_mps - 30.0) / 260.0, 0.0, 0.55)
		_p_wind.volume_db = linear_to_db(maxf(0.0001, wind_lin))
		_p_wind.pitch_scale = lerpf(0.75, 1.35, clampf(ias_mps / 320.0, 0.0, 1.0))
	if _p_ocean:
		var sea_lin := clampf(1.0 - agl_m / 110.0, 0.0, 0.30)
		_p_ocean.volume_db = linear_to_db(maxf(0.0001, sea_lin))
	if _p_gbreath:
		_p_gbreath.volume_db = -80.0

	# One-shot tactical audio cues
	if ab_pct > 0.4 and not _ab_announced:
		_ab_announced = true
		play_radio("02_art_yakici", "Art yakıcı devrede, ses duvarına yaklaşılıyor.", "KAAN-02")
	elif ab_pct < 0.1:
		_ab_announced = false

	if mach >= 1.0 and not _mach_announced:
		_mach_announced = true
		play_radio("03_ses_hizi", "Mach bir aşıldı, süpersonik seyir aktif.", "HAREKÂT")
	elif mach < 0.92:
		_mach_announced = false


func set_canopy_muffle(closed_ratio: float) -> void:
	_canopy_muffle_ratio = clampf(closed_ratio, 0.0, 1.0)
	if _ext_lpf:
		_ext_lpf.cutoff_hz = lerpf(19500.0, 960.0, _canopy_muffle_ratio)
	AudioServer.set_bus_volume_db(_ext_bus_idx, lerpf(0.0, -7.2, _canopy_muffle_ratio))


func set_cannon_firing(active: bool) -> void:
	if _p_cannon == null:
		return
	if GameState.is_paused or GameState.is_photo_mode or not active:
		_p_cannon.volume_db = -80.0
	else:
		if _p_cannon.stream and not _p_cannon.playing:
			_p_cannon.play()
		_p_cannon.volume_db = -5.5
		_p_cannon.pitch_scale = randf_range(0.97, 1.03)


func play_sfx(id: String, bus: String = "Exterior", volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _sfx_streams.has(id) or _sfx_pool.is_empty():
		return
	var target: AudioStreamPlayer = null
	for p in _sfx_pool:
		if not p.playing:
			target = p
			break
	if target == null:
		target = _sfx_pool[_pool_cursor % SFX_POOL_SIZE]
		_pool_cursor = (_pool_cursor + 1) % SFX_POOL_SIZE
	target.stop()
	target.stream = _sfx_streams[id]
	target.bus = bus
	target.volume_db = volume_db
	target.pitch_scale = pitch
	target.play()


func play_delayed_explosion(world_pos: Vector3, listener_pos: Vector3, intensity: float = 1.0) -> void:
	var dist := world_pos.distance_to(listener_pos)
	var delay := clampf(dist / 343.0, 0.0, 14.0)
	var near_gain := clampf(1.0 - dist / 1400.0, 0.0, 1.0)
	var far_gain := clampf(dist / 450.0, 0.15, 1.0) * clampf(1.0 - dist / 18000.0, 0.08, 1.0)

	var trigger := func():
		if near_gain > 0.05:
			play_sfx("explosion_near", "Exterior", linear_to_db(near_gain * intensity * 0.9))
		if far_gain > 0.05:
			play_sfx("explosion_far", "Exterior", linear_to_db(far_gain * intensity * 0.85))
		if GameState.world_ref and GameState.world_ref.camera:
			var shake := clampf((1.0 - dist / 3500.0) * 0.55 * intensity, 0.0, 0.7)
			if shake > 0.02:
				GameState.world_ref.camera.add_trauma(shake)

	if delay <= 0.03:
		trigger.call()
	else:
		get_tree().create_timer(delay).timeout.connect(trigger)


func play_radio(line_id: String, subtitle_text: String, speaker: String = "HAREKÂT") -> void:
	GameState.radio_subtitle.emit(speaker, subtitle_text, 4.2)
	var matched_key := ""
	if _radio_streams.has(line_id):
		matched_key = line_id
	else:
		for k: String in _radio_streams.keys():
			if k.ends_with(line_id) or k.contains(line_id):
				matched_key = k
				break
	if not matched_key.is_empty() and _p_radio and not _p_radio.playing:
		_p_radio.stream = _radio_streams[matched_key]
		_p_radio.play()
