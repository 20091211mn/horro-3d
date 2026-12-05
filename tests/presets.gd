extends Node
## Checks the automatic preset choice and that every preset can be applied and undone.
##   godot --headless -- --run=presets
var game: Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var fails := 0
	var cases := [["Adreno (TM) 610", true, 0], ["Adreno (TM) 506", true, 0], ["Adreno (TM) 619", true, 1],
		["Adreno (TM) 740", true, 1], ["Mali-G57 MC2", true, 1], ["NVIDIA GeForce RTX 3060", false, 3]]
	for c in cases:
		var got: int = game.default_quality(c[0], c[1])
		print(("PASS  " if got == c[2] else "FAIL  ") + "%s -> %d" % [c[0], got])
		fails += int(got != c[2])
	game.start()
	for q in [0, 3, 0, 1, 2, 0, 3]:
		game.quality = q
		game.apply_quality()
		for i in 30:
			await get_tree().process_frame
		var cheap: bool = q == 0
		var ok: bool = game.player.torch.shadow_enabled == (not cheap) and game.monster.model._low == cheap \
			and (game.level.rubble.multimesh.visible_instance_count >= 0) == cheap
		var hidden := 0
		for l in game.level.find_children("*", "Light3D", true, false):
			if absf(l.global_position.y - game.player.global_position.y) < 2.2:    # lamps on the other floor are always off
				hidden += int(not l.visible)
		ok = ok and (hidden > 0) == cheap
		print(("PASS  " if ok else "FAIL  ") + "preset %d applied (lamps switched off: %d)" % [q, hidden])
		fails += int(not ok)
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
