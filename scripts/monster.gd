class_name Monster
extends Node3D
## The patient from room 13: patrols, listens, hunts.

enum State { DORMANT, GLIMPSE, PATROL, INVESTIGATE, CHASE, SEARCH, CATCH }

const WALK := 1.05
const HUNT := 1.7
const SPRINT := 3.25

var game: Node
var model: CreatureModel
var state := State.DORMANT
var path := PackedVector3Array()
var path_i := 0
var target := Vector3.ZERO
var timer := 0.0
var repath := 0.0
var seen_time := 0.0
var lost_time := 0.0
var enraged := false
var knows_locker: Node3D = null
var voice: AudioStreamPlayer3D
var breath: AudioStreamPlayer3D
var _growl_cd := 0.0
var _stuck := 0.0

func setup(game_ref: Node) -> void:
	game = game_ref
	model = CreatureModel.new()
	add_child(model)
	model.footfall.connect(func() -> void:
		game.audio.play_at("mstep%d" % (randi() % 3), global_position + Vector3(0, 0.1, 0), 2.0 if state == State.CHASE else -3.0, randf_range(0.85, 1.1), 22.0))
	breath = game.audio.attach(self, "breath", -9.0, 11.0)
	breath.position.y = 1.9
	voice = game.audio.attach(self, "growl", 0.0, 30.0, false)
	voice.position.y = 1.9
	vanish()

func vanish() -> void:
	state = State.DORMANT
	visible = false
	global_position = Vector3(0, -20, 0)
	breath.stop()

func appear(pos: Vector3) -> void:
	visible = true
	global_position = pos
	if not breath.playing:
		breath.play()

## Scripted first sighting: crosses the far end of the corridor and is gone.
func glimpse(from: Vector3, to: Vector3) -> void:
	appear(from)
	state = State.GLIMPSE
	target = to
	_go(to)

func activate() -> void:
	if state != State.DORMANT and state != State.GLIMPSE:
		return
	var pp: Vector3 = game.player.global_position
	var best := Vector3.ZERO
	var score := -1.0
	for p in Level.PATROL:
		var d: float = p.distance_to(pp)
		if d > score:
			score = d
			best = p
	appear(best)
	state = State.PATROL
	_next_patrol()
	_say("growl")

func _say(snd: String) -> void:
	voice.stream = game.audio.stream(snd)
	voice.pitch_scale = randf_range(0.88, 1.08)
	voice.play()

func _go(to: Vector3) -> void:
	target = to
	path = game.level.find_path(global_position, to)
	path_i = 0

func _next_patrol() -> void:
	var pp: Vector3 = game.player.global_position
	# drifts towards the player's neighbourhood so the tension never dies
	var options := Level.PATROL.duplicate()
	options.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(pp) < b.distance_to(pp))
	var span := 5 if randf() < (0.8 if enraged else 0.55) else options.size()
	_go(options[randi() % span])

func hear(pos: Vector3, radius: float) -> void:
	if state in [State.DORMANT, State.GLIMPSE, State.CHASE, State.CATCH]:
		return
	if global_position.distance_to(pos) < radius * (1.5 if enraged else 1.0):
		if state != State.INVESTIGATE:
			_say("growl")
		state = State.INVESTIGATE
		timer = 0.0
		_go(pos)

func can_see_player() -> bool:
	var p: Player = game.player
	if p.hidden:
		return false
	var eye := global_position + Vector3(0, 1.95, 0)
	var to := p.eye_position() - eye
	var dist := to.length()
	var sight := 13.0 if p.flashlight_on() else 7.0
	if state == State.CHASE:
		sight = 15.0
	if dist > sight:
		return false
	if dist > 2.2 and state != State.CHASE:
		var fwd := global_transform.basis.z
		var flat := Vector3(to.x, 0, to.z).normalized()
		if fwd.dot(flat) < 0.34:
			return false
	var q := PhysicsRayQueryParameters3D.create(eye, p.eye_position(), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _physics_process(delta: float) -> void:
	if state == State.DORMANT or game.state != "play":
		if state == State.CATCH:
			return
		model.gait = 0.0
		return
	_growl_cd -= delta
	var speed := 0.0
	var p: Player = game.player
	if state == State.GLIMPSE:
		speed = 2.4
		if _follow(delta, speed):
			vanish()
		model.gait = 1.3
		return

	if can_see_player():
		var dist := global_position.distance_to(p.global_position)
		seen_time += delta * (3.0 if dist < 3.5 else 1.0)
		if seen_time > 0.55 and state != State.CHASE:
			state = State.CHASE
			repath = 0.0
			if _growl_cd <= 0.0:
				_say("scream")
				game.audio.play("sting", -7.0)
				_growl_cd = 9.0
		if state == State.CHASE:
			lost_time = 0.0
	else:
		seen_time = maxf(seen_time - delta * 0.6, 0.0)
		if state == State.CHASE:
			lost_time += delta

	match state:
		State.PATROL:
			speed = HUNT if enraged else WALK
			if _follow(delta, speed):
				timer += delta
				speed = 0.0
				if timer > 2.2:
					timer = 0.0
					_next_patrol()
		State.INVESTIGATE:
			speed = HUNT
			if _follow(delta, speed):
				speed = 0.0
				state = State.SEARCH
				timer = 6.0
		State.SEARCH:
			speed = WALK
			timer -= delta
			if _follow(delta, speed):
				var o := Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
				_go(global_position + o)
			if timer <= 0.0:
				state = State.PATROL
				timer = 0.0
				_next_patrol()
		State.CHASE:
			speed = SPRINT + (0.2 if enraged else 0.0)
			repath -= delta
			if knows_locker:
				if _follow(delta, speed) or global_position.distance_to(knows_locker.global_position) < 1.25:
					_catch()
			else:
				if repath <= 0.0 and lost_time < 1.6:
					repath = 0.22
					_go(p.global_position)
				var arrived := _follow(delta, speed)
				if lost_time > 4.5 or (arrived and lost_time > 1.2):
					state = State.SEARCH
					timer = 7.0

	var d := global_position.distance_to(p.global_position)
	if not p.hidden and d < 0.95 and state != State.CATCH and can_reach(p):
		_catch()
	if state != State.CATCH:
		model.gait = 0.0 if speed <= 0.0 else (2.0 if state == State.CHASE else clampf(speed / 1.2, 0.6, 1.2))
		model.reach = 1.0 if state == State.CHASE and d < 5.0 else (0.45 if state == State.CHASE else 0.0)

func can_reach(p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.2, 0), p.global_position + Vector3(0, 1.2, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _follow(delta: float, speed: float) -> bool:
	if path_i >= path.size():
		return true
	var goal := path[path_i]
	var to := goal - global_position
	to.y = 0
	if to.length() < 0.16:
		path_i += 1
		return path_i >= path.size()
	var dir := to.normalized()
	# open doors in the way
	for door in game.level.doors:
		if not door.is_open and not door.locked and door.center().distance_to(global_position) < 1.35:
			var rel: Vector3 = door.center() - global_position
			if rel.dot(dir) > 0.25:
				door.set_open(true, state == State.CHASE)
	global_position += dir * minf(speed * delta, to.length())
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(delta * 7.0, 1.0))
	return false

func player_hid(locker: Node3D) -> void:
	if state == State.CHASE and lost_time < 0.25 and global_position.distance_to(locker.global_position) < 9.0:
		knows_locker = locker
		_go(locker.global_position + locker.global_transform.basis.z * 0.9)

func _catch() -> void:
	state = State.CATCH
	model.gait = 0.0
	model.reach = 0.75
	model.staring = true
	_say("scream")
	game.caught()
