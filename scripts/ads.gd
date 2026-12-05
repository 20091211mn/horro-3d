class_name Ads
extends RefCounted
## Optional rewarded ads: the only place the game touches an ad network.
## The player always chooses to watch; nothing plays by itself. Without the native plugin
## (PC, iPhone, builds made without the Start.io SDK) there is no ad and the reward is free.
##
## Plugin contract (Android, singleton "StartioRewarded", see docs/ads.md):
##   set_consent(agreed: bool)  -> the player's answer to the in-game prompt
##   load_and_show()            -> starts one rewarded video (answers false at once without consent)
##   signal finished(rewarded)  -> true when the player watched it to the end, false otherwise

const SINGLETON := "StartioRewarded"

const CONSENT_FILE := "user://ads.cfg"

static func available() -> bool:
	return Engine.has_singleton(SINGLETON)

## The player agreed (in the game's own prompt) to let the ad network use their device data for ads.
static func has_consent() -> bool:
	var c := ConfigFile.new()
	return c.load(CONSENT_FILE) == OK and bool(c.get_value("ads", "consent", false))

static func set_consent(agreed: bool) -> void:
	var c := ConfigFile.new()
	c.set_value("ads", "consent", agreed)
	c.save(CONSENT_FILE)
	if available():
		Engine.get_singleton(SINGLETON).call("set_consent", agreed)

## Calls on_done(true) when the reward is granted, on_done(false) when no ad could be shown.
static func show_rewarded(owner: Node, on_done: Callable) -> void:
	if not available():
		on_done.call(true)
		return
	var plugin := Engine.get_singleton(SINGLETON)
	plugin.call("set_consent", has_consent())
	var timeout := owner.get_tree().create_timer(30.0, true)       # runs while the game is paused
	var state := {"done": false}
	var finish := func(ok: bool) -> void:
		if state.done:
			return
		state.done = true
		on_done.call(ok)
	plugin.connect("finished", func(rewarded: bool) -> void: finish.call(rewarded), CONNECT_ONE_SHOT)
	timeout.timeout.connect(func() -> void: finish.call(false))
	plugin.call("load_and_show")

## What the ad code last did (empty when all is well); shown on the menu after a crash.
static func report() -> String:
	if not available():
		return ""
	var text := String(Engine.get_singleton(SINGLETON).call("last_trace")).strip_edges()
	if text == "" or text.ends_with("hidden rewarded=true") or text.ends_with("hidden rewarded=false") or text.ends_with("failed: ?"):
		return ""
	return text

static func clear_report() -> void:
	if available():
		Engine.get_singleton(SINGLETON).call("clear_trace")
