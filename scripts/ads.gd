class_name Ads
extends RefCounted
## Optional rewarded ads: the only place the game touches an ad network.
## The player always chooses to watch; nothing plays by itself. Without the native plugin
## (PC, iPhone, builds made without the Start.io SDK) there is no ad and the reward is free.
##
## Plugin contract (Android, singleton "StartioRewarded", see docs/ads.md):
##   load_and_show()            -> starts one rewarded video
##   signal finished(rewarded)  -> true when the player watched it to the end, false otherwise

const SINGLETON := "StartioRewarded"

static func available() -> bool:
	return Engine.has_singleton(SINGLETON)

## Calls on_done(true) when the reward is granted, on_done(false) when no ad could be shown.
static func show_rewarded(owner: Node, on_done: Callable) -> void:
	if not available():
		on_done.call(true)
		return
	var plugin := Engine.get_singleton(SINGLETON)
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
