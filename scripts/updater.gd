class_name Updater
extends Node
## Asks the project's GitHub releases whether a newer build exists. It only reads a small
## version file; the download addresses are fixed here and never taken from that file.

const RELEASE := "https://github.com/20091211mn/horro-3d/releases/download/latest/"
const PAGE := "https://github.com/20091211mn/horro-3d/releases/tag/latest"
const FILES := {"android": "NightShift.apk", "ios": "NightShift-iOS-unsigned.ipa", "windows": "NightShift-Windows.zip"}
const INFO := "res://build_info.json"       # written by the build server into every release

signal changed

enum { IDLE, CHECKING, CURRENT, AVAILABLE, FAILED }

var status := IDLE
var source := RELEASE + "version.json"     # the tests point this at a local server
var here: Dictionary                        # this build: {version, build, key}
var latest := {}
var _http: HTTPRequest

func _ready() -> void:
	here = local_info()
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.body_size_limit = 4096
	add_child(_http)
	_http.request_completed.connect(_done)

static func local_info() -> Dictionary:
	var info := parse(FileAccess.get_file_as_string(INFO)) if FileAccess.file_exists(INFO) else {}
	if info.is_empty():      # run from the source code, not from a release
		info = {"version": str(ProjectSettings.get_setting("application/config/version", "?")), "build": 0, "key": ""}
	return info

## Returns {} for anything that is not a sensible version file.
static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	var version := str(d.get("version", ""))
	var number = d.get("build", 0)
	if RegEx.create_from_string("^\\d{1,3}(\\.\\d{1,3}){1,2}$").search(version) == null:
		return {}
	if not (number is float or number is int) or int(number) < 1:
		return {}
	var key := str(d.get("key", ""))
	if RegEx.create_from_string("^[0-9a-f]{0,64}$").search(key) == null:
		key = ""
	return {"version": version, "build": int(number), "key": key, "ios": d.get("ios", false) == true}

func check() -> void:
	if status == CHECKING:
		return
	status = CHECKING
	changed.emit()
	if _http.request(source, ["Cache-Control: no-cache"]) != OK:
		_finish(FAILED)

func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_finish(FAILED)
		return
	latest = parse(body.get_string_from_utf8())
	if latest.is_empty():
		_finish(FAILED)
	else:
		_finish(AVAILABLE if latest.build > int(here.build) else CURRENT)

func _finish(result: int) -> void:
	status = result
	changed.emit()

static func platform() -> String:
	if OS.has_feature("android"):
		return "android"
	if OS.has_feature("ios"):
		return "ios"
	return "windows"

## Opened in the phone's browser, which downloads the file.
static func download_url(system: String) -> String:
	if system == "ios":
		return PAGE       # the page, so the file can be handed to the installing tool
	return RELEASE + FILES.get(system, FILES.windows)

## Android only updates in place when both builds carry the same signature.
func needs_uninstall() -> bool:
	return str(latest.get("key", "")) == "" or latest.get("key") != here.get("key")

static func describe(info: Dictionary) -> String:
	var text := "\u2066" + str(info.get("version", "?")) + "\u2069"     # keep 1.6 left to right
	if int(info.get("build", 0)) > 0:
		text += " (بناء %d)" % int(info.build)
	return text

## What the update screen says.
func message(system: String) -> String:
	var text := "نسختك: " + describe(here) + "\n"
	match status:
		CHECKING:
			return text + "جارٍ التحقق..."
		CURRENT:
			return text + "لديك أحدث نسخة"
		FAILED:
			return text + "تعذر التحقق. تأكد من اتصال الإنترنت وحاول مجدداً"
		AVAILABLE:
			text += "يتوفر تحديث: " + describe(latest) + "\n"
			if system == "ios":
				return text + "نزّل ملف الأيفون وثبّته بالأداة التي ثبّت بها اللعبة"
			if system != "android":
				return text + "نزّل الملف وفكّ ضغطه فوق النسخة القديمة"
			if needs_uninstall():
				return text + "توقيعه مختلف: احذف اللعبة أولاً ثم ثبّت الملف (تُمسح الإعدادات)"
			return text + "بعد التنزيل افتح الملف واضغط «تحديث». تبقى إعداداتك"
	return text + "اضغط «تحقق الآن»"
