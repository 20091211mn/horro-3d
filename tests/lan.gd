extends Node
## Two real instances talking over the network on this machine.
##   godot --headless -- --run=lan --role=host   (and a second one with --role=join)
var game: Node
var fails := 0
var role := "host"
var out := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.trim_prefix("--role=")
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + "[%s] %s" % [role, what])
	if not ok:
		fails += 1

func until(what: String, cond: Callable, seconds := 300.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if is_instance_valid(game) and game.booted and game.quality != 0 and DisplayServer.get_name() != "headless":
			game.quality = 0          # software rendering here is very slow
			game.apply_quality()
		if is_instance_valid(game) and game.booted and cond.call():
			check(true, "%s  (at %.0fs)" % [what, Time.get_ticks_msec() / 1000.0])
			return
		await get_tree().process_frame
	check(false, what + "  (timed out)")
	finish()
	await get_tree().create_timer(100.0).timeout

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func shot(name_: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, role, name_])

func finish() -> void:
	print("RESULT: %d failure(s) [%s]" % [fails, role])
	get_tree().quit(1 if fails else 0)

func playing() -> bool:
	return game.coop != null and game.coop.running and game.state == "play"

func fuses() -> Array:
	return game.level.pickups.keys().filter(func(id: int) -> bool: return game.level.pickups[id].kind == "fuse")

func flying() -> int:
	return game.level.get_parent().get_children().filter(func(n: Node) -> bool: return n is Bottle).size()

## Both logs must show the same line (lan.sh compares them).
func print_loot() -> void:
	var list: Array = []
	for id in game.level.pickups:
		var e: Dictionary = game.level.pickups[id]
		if e.kind in ["fuse", "bottle"]:
			list.append("%d:%s%s" % [id, e.kind, e.nodes[2].position])
	list.sort()
	print("LOOT ", list)

func friend() -> Survivor:
	return game.coop.survivors.values()[0] if game.coop and not game.coop.survivors.is_empty() else null

func put(pos: Vector3, look: Vector3) -> void:
	game.player.global_position = pos
	game.player.face(look)

func _run() -> void:
	await until("menu ready", func() -> bool: return game.state == "menu")
	if role == "host":
		await _host()
	else:
		await _join()
	finish()

func _host() -> void:
	game.show_lan()
	await shot("lan_menu")
	game.difficulty = Rules.NIGHTMARE
	game._host_room()
	check(game.net.active and game.net.is_host, "room created")
	await until("a friend joined the room", func() -> bool: return game.net.players.size() == 2)
	await shot("lobby")
	await wait(0.5)
	game.net.start_match()
	await until("match started", playing)
	await until("friend's avatar exists", func() -> bool: return friend() != null)
	print_loot()
	check(game.round_level == Rules.NIGHTMARE, "round uses the host's difficulty")
	await until("friend's movement arrives", func() -> bool: return friend().global_position.distance_to(Vector3(0, 0, 1.0)) < 0.3)
	put(Vector3(0, 0.02, 3.4), Vector3(0, 1.2, 1.0))
	await wait(1.2)
	await shot("friend")
	await until("friend's fuse is shared", func() -> bool: return game.found == 1 and game.carried == 1 and fuses().size() == 2)
	await until("friend's door opens here", func() -> bool: return game.level.doors[0].is_open)
	await until("friend's thrown bottle flies here", func() -> bool: return flying() > 0 or get_tree().get_nodes_in_group("litter").size() > 0)
	game._set_level(game.round_level)
	game.scares.trigger("blackout", game.player)
	game.take_pickup(fuses()[0])
	check(game.found == 2, "host picked the second fuse")
	await until("hunter wakes", func() -> bool: return game.monster.visible)
	await wait(3.0)
	game.monster.stop_hunting()
	await wait(0.5)
	# the hunter takes the friend
	put(Vector3(0, 0.02, 6.6), Vector3(0, 1.2, 0))
	game.monster.appear(friend().global_position + Vector3(0, 0, -0.8))
	game.monster.state = Monster.State.PATROL
	game.monster._catch(friend())
	check(friend().downed and game.state == "play", "friend is caught, host keeps playing")
	await wait(4.5)
	game.monster.stop_hunting()
	await until("friend lies waiting", func() -> bool: return friend().downed and friend().revive.collision_layer == 4)
	put(friend().global_position + Vector3(0, 0, 1.3), friend().global_position + Vector3(0, 0.3, -0.2))
	await until("can aim at the fallen friend", func() -> bool: return game.player.target == friend().revive, 6.0)
	await shot("revive")
	game.player.interact()
	await until("friend is back up", func() -> bool: return not friend().downed)
	game.take_pickup(fuses()[0])
	check(game.found == 3, "third fuse")
	await until("friend powered the panel", func() -> bool: return game.level.powered and game.installed == 3)
	await until("team wins", func() -> bool: return game.state == "won")
	await shot("won")
	await wait(1.0)
	game.net.start_match()
	await until("second round", func() -> bool: return playing() and game.found == 0 and friend() != null)
	await wait(5.0)      # let a slow second device see the new round first
	game.monster.appear(friend().global_position + Vector3(0, 0, -0.8))
	game.monster.state = Monster.State.PATROL
	game.monster._catch(friend())
	await until("friend down again", func() -> bool: return friend().downed)
	await wait(3.0)
	game.monster.stop_hunting()
	game.monster.appear(game.player.global_position + Vector3(0, 0, -0.8))
	game.monster.state = Monster.State.PATROL
	game.monster._catch(game.player)
	await until("everyone down means defeat", func() -> bool: return game.state == "over")
	await until("leaving friend is removed", func() -> bool: return game.coop.survivors.is_empty() and game.net.players.size() == 1)
	await wait(0.5)
	game.leave_coop()
	await until("host back in the menu", func() -> bool: return game.state == "menu" and not game.net.active)

func _join() -> void:
	game.show_lan()
	game._search_rooms()
	await until("room found automatically", func() -> bool: return not game._hosts.is_empty())
	await shot("search")
	game._join_room(game._hosts.keys()[0])
	await until("joined the room", func() -> bool: return game._lan_screen == "joined")
	await until("match started", playing)
	print_loot()
	check(game.round_level == Rules.NIGHTMARE, "round uses the host's difficulty")
	put(Vector3(0, 0.02, 1.0), Vector3(0, 1.2, 4.0))
	await wait(2.0)
	await until("host's avatar follows", func() -> bool: return friend() != null and friend().global_position.distance_to(Vector3(0, 0, 3.4)) < 0.3)
	await shot("friend")
	game.take_pickup(fuses()[0])
	await until("fuse granted by the host", func() -> bool: return game.found == 1 and fuses().size() == 2)
	game.level.doors[0]._use()
	var bottle: int = game.level.pickups.keys().filter(func(id: int) -> bool: return game.level.pickups[id].kind == "bottle")[0]
	game.take_pickup(bottle)
	await until("bottle granted to me", func() -> bool: return game.player.bottles == 1)
	await wait(1.0)
	game.player.throw_bottle()
	check(game.player.bottles == 0, "guest threw it")
	await until("host's blackout reaches me", func() -> bool: return game.level.dark())
	await until("host's fuse is shared", func() -> bool: return game.found == 2)
	await until("hunter is mirrored here", func() -> bool: return game.monster.visible)
	await until("caught by the host's hunter", func() -> bool: return game.state == "caught")
	await until("lying down afterwards", func() -> bool: return game.state == "play" and game.player.downed)
	await wait(0.5)
	await shot("downed")
	await until("revived by the friend", func() -> bool: return not game.player.downed)
	await until("third fuse arrives", func() -> bool: return game.found == 3)
	game.use_panel()
	await until("power restored", func() -> bool: return game.level.powered and game.carried == 0)
	put(Vector3(0, 0.02, -31.2), Vector3(0, 1.2, -40))
	await until("team wins", func() -> bool: return game.state == "won")
	# a slow device may already be caught by the time it draws its first frame of the new round
	await until("second round", func() -> bool: return game.coop != null and game.found == 0 and game.state in ["play", "caught", "over"])
	await until("everyone down means defeat", func() -> bool: return game.state == "over")
	await wait(0.5)
	game.leave_coop()
	await until("back in the menu", func() -> bool: return game.state == "menu" and not game.net.active)
