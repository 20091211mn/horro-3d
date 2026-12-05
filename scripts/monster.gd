class_name Monster
extends Node3D
## The patient from room 13: patrols, listens, hunts.

enum State { DORMANT, GLIMPSE, PATROL, INVESTIGATE, CHASE, SEARCH, CATCH }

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
var prey: Node3D = null       # Player (this device) or Survivor (a friend over LAN)
var _rest := 0.0              # co-op: pause after catching someone
var stun := 0.0               # reeling after a bottle to the head
var heard := 0.0              # how sure it is that somebody is breathing inside a locker
var checking: Node3D = null   # the locker it has decided to listen at
var _linger := 0.0
const EARSHOT := 2.1
const LINGER := 3.2           # shorter than the lungs of every difficulty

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
	stun = 0.0
	path = PackedVector3Array()    # never walk an old route from a new place
	path_i = 0
	heard = 0.0
	checking = null
	state = State.DORMANT
	prey = null
	model.staring = false
	visible = false
	global_position = Vector3(0, -20, 0)
	breath.stop()

func appear(pos: Vector3) -> void:
	visible = true
	global_position = pos
	if not breath.playing:
		breath.play()

func stop_hunting() -> void:
	_rest = 0.0
	vanish()

## Scripted first sighting: crosses the far end of the corridor and is gone.
func glimpse(from: Vector3, to: Vector3) -> void:
	appear(from)
	state = State.GLIMPSE
	target = to
	_go(to)

func activate() -> void:
	if state != State.DORMANT and state != State.GLIMPSE:
		return
	var others: Array = game.targets()
	var best := Vector3.ZERO
	var score := -1.0
	for p in Level.PATROL:
		var d := INF
		for t in others:
			d = minf(d, p.distance_to(t.global_position))
		if d > score:
			score = d
			best = p
	appear(best)
	model.staring = false
	state = State.PATROL
	_next_patrol()
	_say("growl")

## Plays a vocal sound here only.
func voice_now(snd: String) -> void:
	voice.stream = game.audio.stream(snd)
	voice.pitch_scale = randf_range(0.88, 1.08)
	voice.play()

func _say(snd: String) -> void:
	voice_now(snd)
	game.tell_others("say", [snd])

func _go(to: Vector3) -> void:
	target = to
	path = game.level.find_path(global_position, to)
	path_i = 0

func _next_patrol() -> void:
	var around: Array = game.targets()
	var pp: Vector3 = around.pick_random().global_position if not around.is_empty() else global_position
	# drifts towards the player's neighbourhood so the tension never dies
	var options := Level.PATROL.duplicate()
	options.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(pp) < b.distance_to(pp))
	var span := 5 if randf() < (0.8 if enraged else 0.55) else options.size()
	_go(options[randi() % span])

func hear(pos: Vector3, radius: float) -> void:
	if state in [State.DORMANT, State.GLIMPSE, State.CHASE, State.CATCH]:
		return
	if global_position.distance_to(pos) < radius * game.rules.hear * (1.5 if enraged else 1.0):
		if state != State.INVESTIGATE:
			_say("growl")
		state = State.INVESTIGATE
		timer = 0.0
		_go(pos)

## A bottle smashing is louder than footsteps, and can even pull it off a trail it has lost.
func lure(pos: Vector3) -> void:
	if not visible or state in [State.DORMANT, State.GLIMPSE, State.CATCH]:
		return
	if state == State.CHASE:
		if lost_time < 0.6 or knows_locker:
			return
		state = State.SEARCH
		prey = null
		seen_time = 0.0
	if global_position.distance_to(pos) < 26.0:
		if state != State.INVESTIGATE:
			_say("growl")
		state = State.INVESTIGATE
		timer = 0.0
		_go(pos)

## Struck by a thrown bottle: it reels for a moment.
func stagger(seconds: float) -> void:
	if state in [State.DORMANT, State.GLIMPSE, State.CATCH]:
		return
	stun = seconds
	seen_time = 0.0
	_say("growl")

func can_see(p: Node3D) -> bool:
	if p.hidden:
		return false
	var eye := global_position + Vector3(0, 1.95, 0)
	var to: Vector3 = p.eye_position() - eye
	var dist := to.length()
	var sight := 13.0 if p.flashlight_on() else 7.0
	if state == State.CHASE:
		sight = 15.0
	sight *= game.rules.sight
	if p.crouching and state != State.CHASE:
		sight *= 0.6
	if dist > sight:
		return false
	if dist > 2.2 and state != State.CHASE:
		var fwd := global_transform.basis.z
		var flat := Vector3(to.x, 0, to.z).normalized()
		if fwd.dot(flat) < 0.34:
			return false
	var q := PhysicsRayQueryParameters3D.create(eye, p.eye_position(), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func can_see_player() -> bool:
	return can_see(game.player)

## Keeps chasing the same victim while they are in sight, otherwise picks the nearest visible one.
func _look_around() -> bool:
	var options: Array = game.targets()
	if prey != null and (not is_instance_valid(prey) or not options.has(prey)):
		prey = null
		if state == State.CHASE:
			state = State.SEARCH
			timer = 5.0
			knows_locker = null
	if prey and state == State.CHASE and can_see(prey):
		return true
	var best: Node3D = null
	for t in options:
		if can_see(t) and (best == null or global_position.distance_to(t.global_position) < global_position.distance_to(best.global_position)):
			best = t
	if best:
		# while chasing, only switch once the old victim has been out of sight a moment
		if state != State.CHASE or lost_time > 0.8 or prey == null:
			prey = best
			return true
	return false

func forget(who: Node3D) -> void:
	if prey == who:
		prey = null
		knows_locker = null
		if state == State.CHASE:
			state = State.SEARCH
			timer = 5.0

func _physics_process(delta: float) -> void:
	var coop_game: bool = game.coop != null
	if state == State.DORMANT or (not coop_game and game.state != "play"):
		if _rest > 0.0:
			_tick_rest(delta)
		elif state != State.CATCH:
			model.gait = 0.0
		return
	if state == State.CATCH:
		_tick_rest(delta)
		return
	_growl_cd -= delta
	if stun > 0.0:
		stun -= delta
		model.gait = 0.0
		model.reach = 0.2
		rotation.y += sin(stun * 23.0) * delta * 2.2
		return
	var speed := 0.0
	if state == State.GLIMPSE:
		speed = 2.4
		if _follow(delta, speed):
			vanish()
		model.gait = 1.3
		return

	if _look_around():
		var dist := global_position.distance_to(prey.global_position)
		var quick := 3.0 if dist < 3.5 else 1.0
		if prey.crouching and dist > 2.2:
			quick *= 0.6
		seen_time += delta * quick
		if seen_time > float(game.rules.notice) and state != State.CHASE:
			state = State.CHASE
			knows_locker = null
			repath = 0.0
			if _growl_cd <= 0.0:
				_say("scream")
				if prey == game.player:
					game.audio.play("sting", -7.0)
				else:
					game.coop.net.to_one(game.coop.peer_of(prey), "sting")
				_growl_cd = 9.0
		if state == State.CHASE:
			lost_time = 0.0
	else:
		seen_time = maxf(seen_time - delta * 0.6, 0.0)
		if state == State.CHASE:
			lost_time += delta

	match state:
		State.PATROL:
			speed = game.rules.hunt if enraged else game.rules.walk
			if _follow(delta, speed):
				timer += delta
				speed = 0.0
				if timer > 2.2:
					timer = 0.0
					_next_patrol()
		State.INVESTIGATE:
			speed = game.rules.hunt
			if _follow(delta, speed):
				speed = 0.0
				state = State.SEARCH
				timer = 6.0
				_maybe_check()
		State.SEARCH:
			speed = game.rules.walk
			timer -= delta
			if checking:
				timer = maxf(timer, 0.5)
				if _follow(delta, speed):
					speed = 0.0
					_face(checking.global_position, delta)
					_linger -= delta
					if _linger <= 0.0:
						checking = null
			elif _follow(delta, speed):
				var o := Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
				_go(global_position + o)
			if timer <= 0.0:
				state = State.PATROL
				timer = 0.0
				_next_patrol()
		State.CHASE:
			speed = float(game.rules.sprint) + (0.2 if enraged else 0.0)
			repath -= delta
			if knows_locker:
				if _follow(delta, speed) or global_position.distance_to(knows_locker.global_position) < 1.25:
					if prey:
						_catch(prey)
			else:
				if repath <= 0.0 and lost_time < 1.6 and prey:
					repath = 0.22
					_go(prey.global_position)
				var arrived := _follow(delta, speed)
				if lost_time > 4.5 or (arrived and lost_time > 1.2):
					state = State.SEARCH
					timer = 7.0
					_maybe_check()

	if state != State.SEARCH:
		checking = null
	_listen(delta)
	if state == State.CATCH:
		return

	var closest := INF
	for t in game.targets():
		var d: float = global_position.distance_to(t.global_position)
		closest = minf(closest, d)
		if state != State.CATCH and not t.hidden and d < 0.95 and can_reach(t):
			_catch(t)
	if state != State.CATCH:
		model.gait = 0.0 if speed <= 0.0 else (2.0 if state == State.CHASE else clampf(speed / 1.2, 0.6, 1.2))
		model.reach = 1.0 if state == State.CHASE and closest < 5.0 else (0.45 if state == State.CHASE else 0.0)

## Part of a search: walk up to the nearest locker and stand there listening. It does not
## know whether anybody is inside.
func check_locker(locker: Node3D) -> void:
	checking = locker
	_linger = LINGER
	_go(locker.global_position + locker.global_transform.basis.z * 0.95)

func _maybe_check() -> void:
	if randf() >= float(game.rules.check):
		return
	var best: Node3D = null
	for l in game.level.lockers:
		var d: float = global_position.distance_to(l.global_position)
		if d < 6.0 and (best == null or d < global_position.distance_to(best.global_position)):
			best = l
	if best:
		check_locker(best)

## Somebody breathing in a locker close by gives themselves away, unless they hold it.
func _listen(delta: float) -> void:
	if state == State.CHASE:
		heard = 0.0
		return
	var noisy: Node3D = null
	for t in game.targets():
		if t.hidden and not t.holding_breath() and global_position.distance_to(t.global_position) < EARSHOT and can_reach(t):
			noisy = t
	if noisy == null:
		heard = maxf(heard - delta * 0.7, 0.0)
		return
	heard += delta
	if heard >= float(game.rules.ear):
		heard = 0.0
		_catch(noisy)

## A gasp for air carries a few metres.
func hear_gasp(who: Node3D) -> void:
	if state in [State.DORMANT, State.GLIMPSE, State.CHASE, State.CATCH]:
		return
	if global_position.distance_to(who.global_position) < 4.0 and can_reach(who):
		heard = float(game.rules.ear) * 0.7
		var inside: Node3D = null
		for l in game.level.lockers:
			if inside == null and l.global_position.distance_to(who.global_position) < 0.8:
				inside = l
		if inside:
			state = State.SEARCH
			timer = 5.0
			check_locker(inside)

func _face(point: Vector3, delta: float) -> void:
	var to := point - global_position
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(delta * 5.0, 1.0))

## Co-op: after a catch the hunter slips away for a while so friends can help.
func _tick_rest(delta: float) -> void:
	if _rest <= 0.0:
		return
	var before := _rest
	_rest -= delta
	if before > 9.0 and _rest <= 9.0:
		vanish()
	if _rest <= 0.0:
		activate()

func can_reach(p: Node3D) -> bool:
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
				game.tell_others("door", [game.level.doors.find(door), true, state == State.CHASE])
	global_position += dir * minf(speed * delta, to.length())
	global_position.y = move_toward(global_position.y, goal.y, speed * delta * 1.4)      # up and down the stairs
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(delta * 7.0, 1.0))
	return false

func player_hid(who: Node3D, locker: Node3D) -> void:
	if state == State.CHASE and prey == who and lost_time < 0.25 and global_position.distance_to(locker.global_position) < 9.0:
		knows_locker = locker
		_go(locker.global_position + locker.global_transform.basis.z * 0.9)

func _catch(victim: Node3D) -> void:
	state = State.CATCH
	prey = null
	knows_locker = null
	model.gait = 0.0
	model.reach = 0.75
	model.staring = true
	_say("scream")
	if game.coop:
		_rest = 11.5
		game.coop.catch_player(victim)
	else:
		game.caught()
