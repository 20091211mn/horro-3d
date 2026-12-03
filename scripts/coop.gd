class_name Coop
extends Node
## Co-op rules on top of Net. The host owns the hunter, the objectives and the verdicts;
## every player owns their own movement.

var game: Node
var net: Net
var running := false
var survivors := {}          # peer id -> Survivor
var _send_t := 0.0
var _last_sent := []         # what the others last heard from this device
var _quiet := 0.0            # seconds since then
var _monster_pos := Vector3(0, -20, 0)
var _monster_rot := 0.0
var _over := false

func setup(game_ref: Node, net_ref: Net) -> void:
	game = game_ref
	net = net_ref
	for id in net.players:
		if id != net.my_id():
			var s := Survivor.new()
			game.level.get_parent().add_child(s)
			s.setup(game, id, net.players[id])
			survivors[id] = s
			s.global_position = spawn_point(net.players[id])
	net.coop = self
	net.report_ready()

static func spawn_point(number: int) -> Vector3:
	return [Vector3(0, 0.02, 6.6), Vector3(-1.0, 0.02, 5.7), Vector3(1.1, 0.02, 5.7), Vector3(0.9, 0.02, 7.1)][(number - 1) % 4]

## Everybody has built the level.
func go() -> void:
	if running:
		return
	running = true
	game.start_coop(spawn_point(net.my_number()))

## Everyone the hunter may go after (the host's own player included).
func prey() -> Array:
	var out: Array = []
	var me: Player = game.player
	if not me.downed and not me.immune():
		out.append(me)
	for s in survivors.values():
		if not s.downed and not s.immune:
			out.append(s)
	return out

func peer_of(target: Node3D) -> int:
	return (target as Survivor).peer if target is Survivor else 1

func peer_left(id: int) -> void:
	if survivors.has(id):
		var s: Survivor = survivors[id]
		survivors.erase(id)
		game.monster.forget(s)
		s.queue_free()
		game.hud.say(tr("غادر أحد اللاعبين"), 3.0)
	if net.is_host:
		_check_defeat()

func player_state(id: int, pos: Vector3, yaw: float, pitch: float, flags: int) -> void:
	if survivors.has(id) and pos.is_finite():
		survivors[id].apply_state(pos, yaw, pitch, flags)

func monster_state(pos: Vector3, rot: float, st: int, gait: float, reach: float, shown: bool) -> void:
	var m: Monster = game.monster
	if net.is_host or game.state == "caught":
		return
	if shown and not m.visible:
		m.appear(pos)
	elif not shown and m.visible:
		m.vanish()
	m.state = st as Monster.State
	_monster_pos = pos
	_monster_rot = rot
	m.model.gait = gait
	m.model.reach = reach

func _process(delta: float) -> void:
	if not running or not net.active:
		return
	var m: Monster = game.monster
	if not net.is_host and m.visible and game.state != "caught":
		var k := minf(delta * 12.0, 1.0)
		m.global_position = _monster_pos if m.global_position.distance_to(_monster_pos) > 2.5 else m.global_position.lerp(_monster_pos, k)
		m.rotation.y = lerp_angle(m.rotation.y, _monster_rot, k)
	_send_t -= delta
	if _send_t > 0.0:
		return
	_send_t = 0.033
	var p: Player = game.player
	var fallen: bool = p.downed or game.state == "caught"
	var flags := int(p.flashlight_on()) | int(p.hidden) << 1 | int(fallen) << 2 | int(p.immune()) << 3 | int(p.crouching) << 4 | int(p.holding_breath()) << 5
	_quiet += 0.033
	var now := [p.global_position, p.yaw, p.pitch, flags]
	if now != _last_sent or _quiet >= 0.25:     # standing still costs nothing, but a lost packet is repaired
		_last_sent = now
		_quiet = 0.0
		net.send_player_state(p.global_position, p.yaw, p.pitch, flags)
	if net.is_host:
		net.send_monster_state(m.global_position, m.rotation.y, m.state, m.model.gait, m.model.reach, m.visible)

# ------------------------------------------------------------------ requests (run on the host)

func host_event(from: int, kind: String, args: Array) -> void:
	if not net.is_host or _over:
		return
	match kind:
		"pickup":
			var id := int(args[0])
			if game.level.pickups.has(id):
				_everyone("pickup", [id, from])
		"panel":
			if game.carried > 0 and not game.level.powered:
				_everyone("panel", [game.installed + game.carried])
		"door":
			var i := int(args[0])
			if i >= 0 and i < game.level.doors.size() and not game.level.doors[i].locked:
				if from != 1:
					game.level.doors[i].set_open(bool(args[1]), bool(args[2]))
					game.emit_noise(game.level.doors[i].center(), 6.0)
				for other in net.players:
					if other != 1 and other != from:
						net.to_one(other, "door", [i, bool(args[1]), bool(args[2])])
		"throw":
			if not (args[0] as Vector3).is_finite() or not (args[1] as Vector3).is_finite():
				return
			var speed: Vector3 = (args[1] as Vector3).limit_length(20.0)
			for other in net.players:
				if other != from:
					net.to_one(other, "thrown", [args[0], speed])
		"noise":
			game.monster.hear(args[0], clampf(float(args[1]), 0.0, 20.0))
		"gasp":
			var who: Node3D = game.player if from == 1 else survivors.get(from)
			if who:
				game.monster.hear_gasp(who)
		"hid":
			var i := int(args[0])
			var who: Node3D = game.player if from == 1 else survivors.get(from)
			if who and i >= 0 and i < game.level.lockers.size():
				game.monster.player_hid(who, game.level.lockers[i])
		"revive":
			var id := int(args[0])
			var down: bool = game.player.downed if id == 1 else (survivors.has(id) and survivors[id].downed)
			if down and id != from:
				if survivors.has(id):
					survivors[id].downed = false
					survivors[id].immune = true
				net.to_one(id, "revived")
		"down":
			_check_defeat()
		"escaped":
			_over = true
			_everyone("end", [true])

## The hunter (on the host) got somebody.
func catch_player(target: Node3D) -> void:
	var id := peer_of(target)
	if target is Survivor:
		target.downed = true      # at once, so it is not caught twice
		target._refresh()
		net.to_one(id, "caught")
		game.audio.play_at("scream", target.global_position + Vector3.UP, 2.0, 1.0, 40.0)
	else:
		game.caught()

func _check_defeat() -> void:
	if _over or not running:
		return
	if not game.player.downed:
		return
	for s in survivors.values():
		if not s.downed:
			return
	_over = true
	_everyone("end", [false])

func _everyone(kind: String, args: Array) -> void:
	net.to_clients(kind, args)
	client_event(kind, args)

# ------------------------------------------------------------------ events (run on every device)

func client_event(kind: String, args: Array) -> void:
	match kind:
		"pickup":
			game.apply_pickup(int(args[0]), int(args[1]), int(args[1]) == net.my_id())
		"panel":
			game.apply_panel(int(args[0]))
		"door":
			game.level.doors[int(args[0])].set_open(bool(args[1]), bool(args[2]))
		"thrown":
			Bottle.throw(game, args[0], args[1])
		"scare":
			game.play_scare(str(args[0]), args[1])
		"say":
			game.monster.voice_now(str(args[0]))
		"sting":
			game.audio.play("sting", -7.0)
		"caught":
			_caught_here()
		"revived":
			game.revived()
		"left":
			peer_left(int(args[0]))
		"end":
			game.coop_end(bool(args[0]))

## A client was caught: bring the local copy of the hunter over for the jumpscare.
func _caught_here() -> void:
	var m: Monster = game.monster
	if not m.visible:
		m.appear(game.player.global_position + Vector3(0, 0, -1))
	m.model.gait = 0.0
	m.model.reach = 0.75
	m.model.staring = true
	game.caught()

func request_revive(id: int) -> void:
	net.to_host("revive", [id])
