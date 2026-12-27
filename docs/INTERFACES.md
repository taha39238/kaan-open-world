# MODÜL ARAYÜZ SÖZLEŞMELERİ (`INTERFACES.md`)

> Her modül birbirine yalnızca buradaki sabit sözleşmeler üzerinden bağlanır; gereksiz dosya yeniden okumayı engeller.

## 1. Autoloads
- **`GameState` (`scripts/world/game_state.gd`)**:
  - `enum Scenario { FREE_FLIGHT_AIR, CARRIER_APPROACH, DRONE_INTERCEPT, NIGHT_FLIGHT, RUNWAY_TAKEOFF }`
  - `enum QualityLevel { HIGH, MEDIUM, LOW }`
  - Properties: `current_scenario`, `quality_level`, `time_of_day_hours` (float 0..24), `fog_density`, `exposure`, `is_paused`, `is_photo_mode`, `is_replay_mode`, `is_map_open`, `score_kills`, `last_landing_grade: Dictionary`.
  - Signals: `scenario_requested(scenario)`, `time_of_day_changed(hours)`, `quality_changed(level)`, `toast_requested(title, body, color)`, `radio_subtitle(speaker, text, duration)`.
- **`AudioManager` (`scripts/audio/audio_manager.gd`)**:
  - Methods: `update_aircraft_audio(rpm_pct, ab_pct, ias_mps, mach, aoa_deg, canopy_closed, is_interior_cam, g_load, agl_m)`, `play_sfx(id, bus="Exterior", volume_db=0.0, pitch=1.0)`, `play_delayed_explosion(world_pos, listener_pos, intensity=1.0)`, `play_radio(line_id, subtitle_text, speaker="HAREKÂT")`, `set_canopy_muffle(closed_ratio)`.

## 2. Terrain (`TurkeyTerrain` — `scripts/world/turkey_terrain.gd`)
- `const WORLD_SIZE: float = 32000.0`
- `get_height_at(world_x: float, world_z: float) -> float` (O(1) bilinear lookup on `heightmap_f32.bin`, returns sea floor < 0 over ocean).
- `get_meta_info() -> Dictionary` (airbase_pos, airbase_yaw, carrier_pos, carrier_yaw, air_start_pos, air_start_yaw).

## 3. Aircraft (`KaanAircraft` — `scripts/flight/flight_model.gd`, `RigidBody3D`)
- `get_flight_telemetry() -> Dictionary`:
  - `ias_knots`, `tas_mps`, `mach`, `alt_msl_m`, `alt_agl_m`, `vsi_mps`, `heading_deg`, `pitch_deg`, `roll_deg`, `aoa_deg`, `g_load`, `throttle`, `ab_active`, `engine_on`, `fuel_pct`, `gear_down`, `flaps_down`, `brake_on`, `canopy_open`, `g_blackout`, `stall_warn`, `pullup_warn`, `on_ground`, `on_carrier`, `selected_weapon`, `gokdogan_count`, `cannon_ammo`, `locked_target` (Node3D or null), `lock_progress` (0..1), `flight_path_vel` (Vector3).
- `apply_replay_frame(frame: Dictionary) -> void` & `capture_replay_frame() -> Dictionary`.
- `reset_to_pose(pos: Vector3, yaw_deg: float, speed_mps: float, gear: bool, engine: bool) -> void`.
