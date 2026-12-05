extends Node
## Renders reference screenshots:  godot -- --run=shots --out=/dir [--only=a,b]
var game: Node
var out := "user://shots"
var only: PackedStringArray = []

# name: [feet position, look-at point, torch]
const VIEWS := {
	"room13": [Vector3(1.4, 0, 7.2), Vector3(-1.8, 0.8, 4.4), true],
	"corridor": [Vector3(0.1, 0, 1.2), Vector3(0.0, 1.35, -9.0), true],
	"corridor_notorch": [Vector3(0.1, 0, 1.2), Vector3(0.0, 1.35, -9.0), false],
	"ward": [Vector3(-2.3, 0, -1.6), Vector3(-6.8, 0.8, -4.2), true],
	"storage": [Vector3(2.4, 0, -2.0), Vector3(5.6, 1.0, -5.0), true],
	"office": [Vector3(-2.4, 0, -9.6), Vector3(-6.4, 0.8, -12.0), true],
	"bathroom": [Vector3(2.5, 0, -9.0), Vector3(6.4, 0.9, -13.8), true],
	"cross": [Vector3(3.5, 0, -16.3), Vector3(-9.0, 1.2, -16.7), true],
	"morgue": [Vector3(-2.7, 0, -19.4), Vector3(-7.6, 0.9, -24.6), true],
	"surgery": [Vector3(2.5, 0, -19.5), Vector3(5.8, 0.9, -23.8), true],
	"exit": [Vector3(0.7, 0, -26.0), Vector3(-0.8, 1.35, -29.6), true],
	"stairs": [Vector3(5.6, 0, -3.6), Vector3(7.2, 1.6, -0.2), true],
	"up_landing": [Vector3(5.2, 3.4, 1.4), Vector3(7.2, 3.0, -2.5), true],
	"up_corridor": [Vector3(0.1, 3.4, 1.2), Vector3(0.0, 4.75, -12.0), true],
	"up_201": [Vector3(1.4, 3.4, 7.2), Vector3(-1.8, 4.2, 4.4), true],
	"up_204": [Vector3(-2.4, 3.4, -9.6), Vector3(-5.6, 4.2, -12.0), true],
	"up_208": [Vector3(3.2, 3.4, -19.8), Vector3(5.6, 4.3, -26.0), true],
}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		if a.begins_with("--quality="): game.quality = int(a.trim_prefix("--quality="))
	DirAccess.make_dir_recursive_absolute(out)
	game.apply_quality()
	_run.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame

func _snap(snd: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, snd])
	print("shot ", snd, "  draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " triangles=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func _want(snd: String) -> bool:
	return only.is_empty() or snd in only

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	if _want("menu"):
		await _wait(14)
		await _snap("menu")
	game.start()
	game.hud.fade.visible = false
	for snd in VIEWS:
		if not _want(snd):
			continue
		var v: Array = VIEWS[snd]
		game.player.global_position = v[0]
		game.player.has_torch = true
		game.player.torch_enabled = v[2]
		game.player.face(v[1])
		game.hud.message.visible = false
		await _wait(14)
		await _snap(snd)
	for snd in ["monster", "monster_close", "chase"]:
		if not _want(snd):
			continue
		game.player.global_position = Vector3(0, 0, -3.0)
		game.player.has_torch = true
		game.player.torch_enabled = true
		var dist: float = {"monster": 3.4, "monster_close": 1.35, "chase": 4.2}[snd]
		game.monster.appear(Vector3(0.05, 0, -3.0 - dist))
		game.monster.state = Monster.State.CHASE if snd == "chase" else Monster.State.PATROL
		game.monster.rotation.y = 0.0
		game.monster.set_physics_process(false)
		game.monster.model.gait = 2.0 if snd == "chase" else 0.0
		game.monster.model.reach = 1.0 if snd == "chase" else 0.0
		game.player.face(Vector3(0, 1.88 if snd == "monster_close" else 1.35, -3.0 - dist))
		await _wait(18)
		await _snap(snd)
	game.hud.message.visible = false
	if _want("locker"):
		game.monster.vanish()
		game.player.global_position = Vector3(-2.7, 0, -5.6)
		game.player.enter_locker(game.level.lockers[2])
		game.monster.appear(Vector3(-3.0, 0, -4.5))
		game.monster.state = Monster.State.PATROL
		game.monster.set_physics_process(false)
		await _wait(18)
		await _snap("locker")
		game.player.leave_locker()
		game.monster.vanish()
	if _want("powered"):
		game.level.set_powered()
		for i in 3:
			game.level.panel_fuses[i].visible = true
			game.level.panel_slots[i].emission = Color(0.1, 1.0, 0.25)
		game.player.global_position = Vector3(0.7, 0, -26.6)
		game.player.torch_enabled = true
		game.player.face(Vector3(-0.8, 1.35, -29.6))
		await _wait(14)
		await _snap("powered")
	if _want("touch"):
		game.hud.touch.visible = true
		game.player.global_position = Vector3(-4.65, 0, -10.8)
		game.player.torch_enabled = true
		game.player.face(Vector3(-5.8, 0.845, -10.8))
		await _wait(14)
		await _snap("touch")
		game.hud.touch.visible = false
	if _want("death"):
		game.player.global_position = Vector3(0, 0, -3.0)
		game.player.has_torch = true
		game.monster.appear(Vector3(0, 0, -5.0))
		game.monster.set_physics_process(false)
		game.caught()
		await _wait(5)
		await _snap("jumpscare_early")
		await _wait(5)
		await _snap("jumpscare")
	if _want("note"):
		game.hud.show_note("ملاحظة بجانب السرير", "إلى من يستيقظ هنا...\n\nتحتاج إلى ثلاثة فيوزات لتشغيل اللوحة.")
		await _wait(6)
		await _snap("note")
	get_tree().quit()
