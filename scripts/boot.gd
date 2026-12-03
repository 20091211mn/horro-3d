extends Node
## The first scene. If a newer version of the game was downloaded from inside the game, it is
## laid over the installed one here, before anything else is loaded; then the game starts.
##
## This script must not name any other script of the game: whatever it touched would be
## loaded from the installed copy and the update could no longer replace it. A change to
## this file reaches players only through a full install (see tools/ci_build_info.sh).

const DIR := "user://patch"
const STATE := DIR + "/state.json"
const INFO := "res://build_info.json"
const GAME := "res://main.tscn"
const TRIES := 2            # starts without success before an update is thrown away

static var installed := {}       # build_info.json of the installed app, read before any update
static var running := 0          # build number of the update in use (0: the installed app)
static var rolled_back := false  # an update was just thrown away because it did not work

func _ready() -> void:
	installed = read_json(INFO)
	running = 0
	if OS.get_cmdline_user_args().is_empty():       # the tests always run the plain game
		_apply()
	_start.call_deferred()

func _apply() -> void:
	var state := read_json(STATE)
	if state.is_empty():
		_clean("")
		return
	var path := DIR + "/" + str(state.get("file", "")).get_file()
	if not usable(state, installed) or not FileAccess.file_exists(path):
		_clean("")       # older than the app, made for another app, or gone
		return
	if int(state.get("pending", 0)) >= TRIES or FileAccess.get_sha256(path) != str(state.get("sha256", "")):
		rolled_back = true
		_clean("")
		return
	# counted before loading: if the game dies now, the next start knows
	state["pending"] = int(state.get("pending", 0)) + 1
	write_json(STATE, state)
	if ProjectSettings.load_resource_pack(path, true):
		running = int(state.build)
		_clean(path.get_file())
		print("boot: running downloaded update, build ", running)
	else:
		rolled_back = true
		_clean("")

## Is a downloaded update meant for this installed app, and newer than it?
static func usable(state: Dictionary, app: Dictionary) -> bool:
	var base := str(app.get("base", ""))
	return base != "" and str(state.get("base", "")) == base and int(state.get("build", 0)) > int(app.get("build", 0))

func _start() -> void:
	var scene: PackedScene = load(GAME)
	var probe: Node = scene.instantiate() if scene else null
	var script: Script = probe.get_script() if probe else null
	var sound := script != null and script.can_instantiate()
	if probe:
		probe.free()
	if sound or running == 0:
		get_tree().change_scene_to_file(GAME)
		return
	# the update cannot even load: remove it, and the next start is the installed game again
	_clean("")
	var l := Label.new()
	l.text = tr("تعذر تشغيل التحديث فأُلغي.\nأغلق اللعبة وافتحها من جديد.")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 28)
	add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## The game drew its first frames: the update works.
static func confirm() -> void:
	var state := read_json(STATE)
	if not state.is_empty() and int(state.get("pending", 0)) != 0:
		state["pending"] = 0
		write_json(STATE, state)

## Records a finished, checked download so the next start uses it.
static func adopt(file: String, build: int, base: String, sha256: String) -> bool:
	return write_json(STATE, {"file": file, "build": build, "base": base, "sha256": sha256, "pending": 0})

## Deletes every downloaded file except `keep`; with nothing to keep, the record goes too.
static func _clean(keep: String) -> void:
	var dir := DirAccess.open(DIR)
	if dir == null:
		return
	for f in dir.get_files():
		if f != keep and not (keep != "" and f == "state.json"):
			dir.remove(f)

static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	return json.data

static func write_json(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	return true
