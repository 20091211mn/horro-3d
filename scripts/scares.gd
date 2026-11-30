class_name Scares
extends Node
## Now and then the building itself frightens the players: the lights die, a door slams,
## something knocks or whispers. The host (or the solo game) decides; everyone sees it.

var game: Node
var _next := 60.0
var _last := ""

func setup(game_ref: Node) -> void:
	game = game_ref
	_next = _gap() * 0.8

func _gap() -> float:
	var range_: Vector2 = game.rules.scare
	return randf_range(range_.x, range_.y)

## Called every frame while the round is running, on the deciding device only.
func update(delta: float) -> void:
	var m: Monster = game.monster
	if not game.player.has_torch or m.state in [Monster.State.CHASE, Monster.State.CATCH]:
		_next = maxf(_next, 12.0)       # never on top of a chase
		return
	_next -= delta
	if _next > 0.0:
		return
	var around: Array = game.targets()
	if around.is_empty():
		return
	var who: Node3D = around.pick_random()
	var kinds := ["blackout", "knock", "slam", "whisper"]
	kinds.erase(_last)
	kinds.shuffle()
	for kind in kinds:
		if trigger(kind, who):
			_last = kind
			_next = _gap()
			return
	_next = 8.0

## Starts one scare near a player. Returns false if it cannot happen where they are.
func trigger(kind: String, who: Node3D) -> bool:
	var at := who.global_position
	match kind:
		"blackout":
			if game.level.powered:
				return false
			_send("blackout", [randf_range(3.0, 4.5)])
		"whisper":
			var behind: Vector3 = who.global_basis.z * 1.4
			_send("whisper", [at + Vector3(behind.x, 1.55, behind.z)])
		"knock":
			var pick := _door_near(at, 3.0, 12.0, false)
			if pick < 0:
				return false
			_send("knock", [game.level.doors[pick].center() + Vector3.UP * 1.2])
		"slam":
			var pick := _door_near(at, 2.6, 10.0, true)
			if pick < 0:
				return false
			var door: Door = game.level.doors[pick]
			door.set_open(false, true)
			game.tell_others("door", [pick, false, true])
			_send("slam", [door.center() + Vector3.UP * 1.2])
		_:
			return false
	return true

func _door_near(at: Vector3, from: float, to: float, open: bool) -> int:
	var found: Array[int] = []
	for i in game.level.doors.size():
		var door: Door = game.level.doors[i]
		if door.locked or door.is_open != open:
			continue
		var d := door.center().distance_to(at)
		if d < from or d > to:
			continue
		# a door must never swing through anybody
		var clear := true
		for t in game.targets():
			clear = clear and door.center().distance_to(t.global_position) > 2.4
		if clear:
			found.append(i)
	return found.pick_random() if not found.is_empty() else -1

func _send(kind: String, args: Array) -> void:
	game.tell_others("scare", [kind, args])
	game.play_scare(kind, args)
