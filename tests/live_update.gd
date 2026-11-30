extends Node
## Asks the real GitHub release for its version, as a phone would (needs the internet).
##   godot --headless -- --run=live_update --build=<number that was just published>
var game: Node
var fails := 0

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func ask(pretend_build: int) -> int:
	var u: Updater = game.updater
	u.here = {"version": "1.0", "build": pretend_build, "key": ""}
	for attempt in 4:          # a release that was just published can take a moment
		u.check()
		while u.status == Updater.CHECKING:
			await get_tree().process_frame
		if u.status != Updater.FAILED:
			break
		await get_tree().create_timer(8.0).timeout
	return u.status

func _run() -> void:
	var published := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--build="):
			published = a.trim_prefix("--build=").to_int()
	while not game.booted:
		await get_tree().process_frame
	check(await ask(published - 1) == Updater.AVAILABLE, "an older build is told to update (status %d)" % game.updater.status)
	check(int(game.updater.latest.get("build", 0)) == published, "the published build number arrives %s" % game.updater.latest)
	check(game.updater.latest.get("key", "") != "", "the release says which key signed it")
	check(await ask(published) == Updater.CURRENT, "the newest build is told it is up to date")
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
