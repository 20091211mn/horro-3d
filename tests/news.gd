extends "res://tests/features.gd"
## Version 2.1: pickups that glow, the torch hint, the noise meter, hints and the update bar.
##   godot --headless -- --run=news --touch

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.start()
	game.scares.set_process(false)
	game.monster.set_physics_process(false)
	var p: Player = game.player
	await settle(10)
	# the torch on the table glows, and the objective says where it is
	check(game.hud.objective.text.contains("المصباح"), "the objective points to the torch (%s)" % game.hud.objective.text)
	var torch_id := -1
	var bottles := 0
	for id in game.level.pickups:
		var e: Dictionary = game.level.pickups[id]
		check(e.nodes.size() == 4 and e.nodes[3] is MeshInstance3D, "%s has a glow" % e.kind)
		if e.kind == "flashlight":
			torch_id = id
		if e.kind == "bottle":
			bottles += 1
	check(torch_id >= 0 and bottles > 0, "torch and bottles lie in the building (%d bottles)" % bottles)
	game.apply_pickup(torch_id, 1, true)
	await settle(2)
	check(p.has_torch and not game.hud.objective.text.contains("المصباح"), "taking the torch changes the objective")
	# noise follows how you move
	p.auto_move = Vector2(0, -1)
	await settle(40)
	check(p.noise > 0.3, "walking makes noise (%.2f)" % p.noise)
	p.crouching = true
	await settle(80)
	check(p.noise < 0.3, "creeping is quiet (%.2f)" % p.noise)
	p.auto_move = Vector2.ZERO
	await settle(60)
	check(p.noise < 0.05, "standing still is silent")
	# hint
	var line: String = game.hint_line()
	check(line.begins_with("تلميح"), "a hint names the nearest fuse (%s)" % line)
	check(not Ads.available(), "no ad plugin on this machine, so the hint is free")
	var got := [false]
	Ads.show_rewarded(game, func(ok: bool) -> void: got[0] = ok)
	check(got[0], "without a plugin the reward is granted at once")
	game.found = 3
	check(game.hint_line().contains("لوحة"), "after three fuses the hint points at the panel (%s)" % game.hint_line())
	game.found = 0
	# the update bar
	game.updater.status = Updater.DOWNLOADING
	game.show_updates(game.show_menu)
	await settle(2)
	check(game.hud.screen.find_children("*", "ProgressBar", true, false).size() == 1, "the update screen has a loading bar")
	game.updater.status = Updater.READY
	game.show_updates(game.show_menu)
	await settle(2)
	var bar: ProgressBar = game.hud.screen.find_children("*", "ProgressBar", true, false)[0]
	check(is_equal_approx(bar.value, 1.0), "a finished update shows a full bar")
	# speed: a door is a handful of draw calls, and the building is merged into few meshes
	var door_meshes := 0
	for d in game.level.doors:
		for m in d.leaf.find_children("*", "MeshInstance3D", true, false):
			door_meshes += 1
	check(door_meshes <= game.level.doors.size() * 10, "doors are merged (%d meshes for %d doors)" % [door_meshes, game.level.doors.size()])
	for d in game.level.doors:      # the slab itself must survive the merging: some mesh spans the whole leaf
		var widest := 0.0
		var tall := 0.0
		for m in d.leaf.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = (m as MeshInstance3D).mesh.get_aabb()
			widest = maxf(widest, box.size.x)
			tall = maxf(tall, box.size.y)
		check(widest > 0.6 and tall > 2.0, "a door keeps its slab (%.2f x %.2f)" % [widest, tall])
	var level_meshes: int = game.level.find_children("*", "MeshInstance3D", true, false).size()
	check(level_meshes < 950, "the building is merged (%d meshes)" % level_meshes)
	# the frame limit
	game.fps_cap = 0
	game.apply_quality()
	check(Engine.max_fps == game.fps_limit(), "automatic frame limit applied (%d)" % Engine.max_fps)
	game.fps_cap = 60
	game.apply_quality()
	check(Engine.max_fps == 60, "a chosen limit of 60 is applied")
	game.fps_cap = 0
	game.apply_quality()
	check(game.get_viewport().use_occlusion_culling, "walls hide what is behind them")
	var occluders: int = game.level.find_children("*", "OccluderInstance3D", true, false).size()
	check(occluders > 20, "walls carry occluders (%d)" % occluders)
	# languages
	Lang.install()
	var holes := 0
	for row in LangTable.ROWS:
		var want: int = (row[0] as String).count("%")
		for c in LangTable.CODES.size():
			var text: String = row[c + 1]
			if text != "" and text.count("%") != want:
				holes += 1
				print("placeholder mismatch: ", row[0].left(30), " / ", LangTable.CODES[c])
	check(holes == 0, "every translation keeps the same placeholders")
	Lang.apply("en")
	check(game.tr("ابدأ اللعب") == "Start game", "English: " + game.tr("ابدأ اللعب"))
	Lang.apply("tr")
	check(game.tr("ابدأ اللعب") == "Oyuna başla", "Turkish: " + game.tr("ابدأ اللعب"))
	check(game.tr("غادر أحد اللاعبين") == "A player left", "a missing cell falls back to English")
	check(game.tr("جارٍ التحميل...") != "جارٍ التحميل...", "Turkish loading text")
	Lang.apply("ar")
	check(game.tr("ابدأ اللعب") == "ابدأ اللعب", "Arabic stays Arabic")
	for code in Lang.ORDER:
		check(Lang.NAMES.has(code), "language %s has a name" % code)
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
