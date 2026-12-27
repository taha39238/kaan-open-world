class_name TargetDrone
extends Node3D

const ENEMY_MISSILE_SCRIPT := preload("res://scripts/weapons/enemy_missile.gd")

@export var is_aggressor_jet: bool = false
@export var can_fire_missiles: bool = false

var patrol_center: Vector3 = Vector3.ZERO
var patrol_radius: float = 2800.0
var patrol_speed: float = 135.0
var patrol_alt_offset: float = 650.0
var patrol_phase: float = 0.0
var patrol_dir: float = 1.0
var hp: float = 100.0
var alive: bool = true
var velocity: Vector3 = Vector3.ZERO

var _heading_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _bank_rad: float = 0.0
var _break_timer: float = 0.0
var _break_sign: float = 1.0
var _flare_cooldown: float = 0.0
var _missile_cooldown: float = 4.0

signal destroyed(drone_pos: Vector3)


func _ready() -> void:
	add_to_group("target_drones")
	if is_aggressor_jet:
		add_to_group("aggressors")
		hp = 120.0
		patrol_speed = clampf(patrol_speed, 185.0, 235.0)
		_missile_cooldown = randf_range(4.5, 8.5)


func setup_patrol(center: Vector3, radius: float, speed: float, alt_off: float, phase: float) -> void:
	patrol_center = center
	patrol_radius = radius
	patrol_speed = clampf(speed, 185.0, 235.0) if is_aggressor_jet else speed
	patrol_alt_offset = alt_off
	patrol_phase = phase
	patrol_dir = 1.0 if int(phase * 10.0) % 2 == 0 else -1.0
	alive = true
	hp = 120.0 if is_aggressor_jet else 100.0
	_break_timer = 0.0
	_flare_cooldown = 0.0
	_missile_cooldown = randf_range(4.5, 8.5)
	_update_pose(0.0)


func _physics_process(delta: float) -> void:
	if not alive or GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return
	if is_aggressor_jet:
		_update_aggressor(delta)
	else:
		var ang_vel: float = (patrol_speed / maxf(400.0, patrol_radius)) * patrol_dir
		patrol_phase += ang_vel * delta
		_update_pose(delta)


func _update_pose(delta: float) -> void:
	var prev_pos: Vector3 = global_position
	var x: float = patrol_center.x + cos(patrol_phase) * patrol_radius
	var z: float = patrol_center.z + sin(patrol_phase) * (patrol_radius * 0.72)
	var th: float = 0.0
	if GameState.world_ref and GameState.world_ref.terrain:
		th = GameState.world_ref.terrain.get_height_at(x, z)
	var target_y: float = maxf(0.0, th) + patrol_alt_offset + sin(patrol_phase * 2.0) * 140.0
	var new_pos := Vector3(x, target_y, z)

	var next_phase: float = patrol_phase + 0.04 * patrol_dir
	var nx: float = patrol_center.x + cos(next_phase) * patrol_radius
	var nz: float = patrol_center.z + sin(next_phase) * (patrol_radius * 0.72)
	var fwd := Vector3(nx - x, 0.0, nz - z).normalized()
	if fwd.length_squared() < 0.001:
		fwd = Vector3(0.0, 0.0, -1.0)
	_heading_dir = fwd

	global_position = new_pos
	look_at(new_pos + fwd, Vector3.UP)
	rotate_object_local(Vector3.FORWARD, 0.35 * patrol_dir)
	if delta > 0.0001:
		velocity = (new_pos - prev_pos) / delta
	else:
		velocity = fwd * patrol_speed


func _is_threatened() -> bool:
	var kaan: KaanAircraft = GameState.aircraft_ref as KaanAircraft
	if kaan != null and is_instance_valid(kaan) and kaan.locked_target == self:
		return true
	if GameState.world_ref and GameState.world_ref.missiles_root:
		for m in GameState.world_ref.missiles_root.get_children():
			if m is GokdoganMissile and is_instance_valid(m):
				var gm := m as GokdoganMissile
				if gm.target == self and gm.global_position.distance_to(global_position) < 3200.0:
					return true
	return false


func _update_aggressor(delta: float) -> void:
	_flare_cooldown = maxf(0.0, _flare_cooldown - delta)
	_missile_cooldown = maxf(0.0, _missile_cooldown - delta)

	var prev_pos: Vector3 = global_position
	var kaan: KaanAircraft = GameState.aircraft_ref as KaanAircraft
	var threatened: bool = _is_threatened()

	var cur_fwd: Vector3 = _heading_dir.normalized()
	if cur_fwd.length_squared() < 0.001:
		cur_fwd = Vector3(0.0, 0.0, -1.0)

	# Compute desired heading: either evasive break turn when locked/engaged, or fast patrol orbit
	var target_dir: Vector3 = cur_fwd
	var turn_rate: float = 0.36
	var target_bank: float = 0.42 * patrol_dir

	var th: float = 0.0
	if GameState.world_ref and GameState.world_ref.terrain:
		th = GameState.world_ref.terrain.get_height_at(prev_pos.x, prev_pos.z)
	var min_safe_y: float = maxf(0.0, th) + 420.0
	var cruise_y: float = maxf(min_safe_y, patrol_alt_offset + sin(patrol_phase * 1.4) * 240.0)

	if threatened:
		_break_timer -= delta
		if _break_timer <= 0.0:
			_break_timer = randf_range(3.0, 4.5)
			_break_sign = -_break_sign if randf() > 0.3 else _break_sign
		if _flare_cooldown <= 0.0:
			_flare_cooldown = 4.2
			_pop_aggressor_flares()

		var side_vec: Vector3 = Vector3(-cur_fwd.z, 0.0, cur_fwd.x).normalized() * _break_sign
		var alt_weave: float = clampf((cruise_y - prev_pos.y) * 0.002, -0.25, 0.30)
		target_dir = (cur_fwd * 0.62 + side_vec * 0.78 + Vector3(0.0, alt_weave, 0.0)).normalized()
		turn_rate = 0.62
		target_bank = 1.05 * _break_sign
	else:
		patrol_phase += (patrol_speed / maxf(600.0, patrol_radius)) * patrol_dir * delta
		var wp_x: float = patrol_center.x + cos(patrol_phase + 0.35 * patrol_dir) * patrol_radius
		var wp_z: float = patrol_center.z + sin(patrol_phase + 0.35 * patrol_dir) * (patrol_radius * 0.78)
		var wp := Vector3(wp_x, cruise_y, wp_z)
		target_dir = (wp - prev_pos).normalized()
		turn_rate = 0.42
		target_bank = 0.48 * patrol_dir

	# Keep aggressor inside 10km of patrol center and safely above mountain peaks
	var from_center := Vector3(prev_pos.x - patrol_center.x, 0.0, prev_pos.z - patrol_center.z)
	if from_center.length() > maxf(patrol_radius * 1.45, 5200.0):
		var back_dir: Vector3 = (-from_center.normalized() + Vector3(0.0, clampf((cruise_y - prev_pos.y) * 0.002, -0.2, 0.25), 0.0)).normalized()
		target_dir = back_dir
		turn_rate = 0.68

	var dot_d: float = clampf(cur_fwd.dot(target_dir), -1.0, 1.0)
	var ang: float = acos(dot_d)
	if ang > 0.001:
		var axis: Vector3 = cur_fwd.cross(target_dir)
		if axis.length_squared() > 0.00001:
			cur_fwd = cur_fwd.rotated(axis.normalized(), minf(ang, turn_rate * delta)).normalized()

	_heading_dir = cur_fwd
	_bank_rad = lerpf(_bank_rad, target_bank, clampf(delta * 3.0, 0.0, 1.0))

	var new_pos: Vector3 = prev_pos + cur_fwd * patrol_speed * delta
	if GameState.world_ref and GameState.world_ref.terrain:
		var next_th: float = GameState.world_ref.terrain.get_height_at(new_pos.x, new_pos.z)
		new_pos.y = maxf(new_pos.y, maxf(0.0, next_th) + 320.0)

	global_position = new_pos
	look_at(new_pos + cur_fwd, Vector3.UP)
	rotate_object_local(Vector3.FORWARD, _bank_rad)
	velocity = cur_fwd * patrol_speed

	# Periodic EnemyMissile launch in Dogfight mode when within 4.5 km and favorable forward aspect
	if can_fire_missiles and kaan != null and is_instance_valid(kaan) and not kaan._crashed:
		if GameState.current_scenario == GameState.Scenario.DOGFIGHT_INTERCEPT:
			if _missile_cooldown <= 0.0 and GameState.active_enemy_missiles.size() < 3:
				var to_kaan: Vector3 = kaan.global_position - global_position
				var dist: float = to_kaan.length()
				var aspect: float = cur_fwd.dot(to_kaan.normalized())
				if dist <= 4500.0 and dist >= 450.0 and aspect >= 0.42:
					_fire_enemy_missile(kaan)


func _pop_aggressor_flares() -> void:
	var b: Basis = global_transform.basis
	var p_l: Vector3 = global_position - b.x * 1.1 + b.z * 2.2
	var p_r: Vector3 = global_position + b.x * 1.1 + b.z * 2.2
	if GameState.aircraft_ref and GameState.aircraft_ref.vfx_controller and GameState.aircraft_ref.vfx_controller.has_method("spawn_flare_salvo"):
		GameState.aircraft_ref.vfx_controller.spawn_flare_salvo(p_l, p_r, velocity)


func _fire_enemy_missile(kaan: KaanAircraft) -> void:
	_missile_cooldown = randf_range(9.5, 13.5)
	var em: Node3D = ENEMY_MISSILE_SCRIPT.new() as Node3D
	var parent_node: Node = GameState.world_ref.missiles_root if (GameState.world_ref and GameState.world_ref.missiles_root) else get_parent()
	if parent_node == null or em == null:
		return
	parent_node.add_child(em)
	var b: Basis = global_transform.basis
	var launch_pos: Vector3 = global_position - b.z * 3.0 - b.y * 0.8
	em.call("launch", launch_pos, b, velocity, kaan)
	AudioManager.play_sfx("lock_acquired", "Warnings", -1.0, 1.35)
	AudioManager.play_radio("rwr_missile", "Füze ikazı! Flare at, keskin dön!", "RWR İKAZ")


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0.0:
		alive = false
		var p: Vector3 = global_position
		destroyed.emit(p)
		if GameState.aircraft_ref and GameState.aircraft_ref.vfx_controller:
			GameState.aircraft_ref.vfx_controller.spawn_explosion(p, 1.65 if is_aggressor_jet else 1.45)
		if GameState.aircraft_ref:
			AudioManager.play_delayed_explosion(p, GameState.aircraft_ref.global_position, 1.25 if is_aggressor_jet else 1.2)
		GameState.score_kills += 1
		if is_aggressor_jet:
			GameState.notify("DÜŞMAN JETİ İMHA EDİLDİ!", "Toplam İmha: %d" % GameState.score_kills, Color(0.25, 0.95, 0.45))
			AudioManager.play_radio("hedef_imha", "Düşman savaş uçağı düşürüldü, temiz atış KAAN!", "HAREKÂT")
		else:
			GameState.notify("HEDEF İMHA EDİLDİ", "Toplam İmha: %d" % GameState.score_kills, Color(0.25, 0.95, 0.45))
			AudioManager.play_radio("hedef_imha", "Hedef dron imha edildi, iyi atış KAAN!", "HAREKÂT")
		queue_free()
