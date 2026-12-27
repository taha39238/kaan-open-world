class_name TargetDrone
extends Node3D

var patrol_center: Vector3 = Vector3.ZERO
var patrol_radius: float = 2800.0
var patrol_speed: float = 135.0
var patrol_alt_offset: float = 650.0
var patrol_phase: float = 0.0
var patrol_dir: float = 1.0
var hp: float = 100.0
var alive: bool = true
var velocity: Vector3 = Vector3.ZERO

signal destroyed(drone_pos: Vector3)


func _ready() -> void:
	add_to_group("target_drones")


func setup_patrol(center: Vector3, radius: float, speed: float, alt_off: float, phase: float) -> void:
	patrol_center = center
	patrol_radius = radius
	patrol_speed = speed
	patrol_alt_offset = alt_off
	patrol_phase = phase
	patrol_dir = 1.0 if int(phase * 10.0) % 2 == 0 else -1.0
	alive = true
	hp = 100.0
	_update_pose(0.0)


func _physics_process(delta: float) -> void:
	if not alive or GameState.is_paused or GameState.is_photo_mode or GameState.is_replay_mode:
		return
	var ang_vel := (patrol_speed / maxf(400.0, patrol_radius)) * patrol_dir
	patrol_phase += ang_vel * delta
	_update_pose(delta)


func _update_pose(delta: float) -> void:
	var prev_pos := global_position
	var x := patrol_center.x + cos(patrol_phase) * patrol_radius
	var z := patrol_center.z + sin(patrol_phase) * (patrol_radius * 0.72)
	var th := 0.0
	if GameState.world_ref and GameState.world_ref.terrain:
		th = GameState.world_ref.terrain.get_height_at(x, z)
	var target_y := maxf(0.0, th) + patrol_alt_offset + sin(patrol_phase * 2.0) * 140.0
	var new_pos := Vector3(x, target_y, z)

	var next_phase := patrol_phase + 0.04 * patrol_dir
	var nx := patrol_center.x + cos(next_phase) * patrol_radius
	var nz := patrol_center.z + sin(next_phase) * (patrol_radius * 0.72)
	var fwd := Vector3(nx - x, 0.0, nz - z).normalized()
	if fwd.length_squared() < 0.001:
		fwd = Vector3(0, 0, -1)

	global_position = new_pos
	look_at(new_pos + fwd, Vector3.UP)
	rotate_object_local(Vector3.FORWARD, 0.35 * patrol_dir)
	if delta > 0.0001:
		velocity = (new_pos - prev_pos) / delta
	else:
		velocity = fwd * patrol_speed


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0.0:
		alive = false
		var p := global_position
		destroyed.emit(p)
		if GameState.aircraft_ref and GameState.aircraft_ref.vfx_controller:
			GameState.aircraft_ref.vfx_controller.spawn_explosion(p, 1.45)
		if GameState.aircraft_ref:
			AudioManager.play_delayed_explosion(p, GameState.aircraft_ref.global_position, 1.2)
		GameState.score_kills += 1
		GameState.notify("HEDEF İMHA EDİLDİ", "Toplam İmha: %d" % GameState.score_kills, Color(0.25, 0.95, 0.45))
		AudioManager.play_radio("hedef_imha", "Hedef dron imha edildi, iyi atış KAAN!", "HAREKÂT")
		queue_free()
