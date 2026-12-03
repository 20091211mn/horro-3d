class_name Updater
extends Node
## Asks the project's GitHub releases whether a newer build exists and, when only the game
## itself changed, downloads it so the next start runs it: no website and no reinstall.
## The version file gives numbers and checksums only; every address is fixed here.

const RELEASE := "https://github.com/20091211mn/horro-3d/releases/download/latest/"
const PAGE := "https://github.com/20091211mn/horro-3d/releases/tag/latest"
const FILES := {"android": "NightShift.apk", "ios": "NightShift-iOS-unsigned.ipa", "windows": "NightShift-Windows.zip"}
const PATCHES := {"android": "update-android.pck", "ios": "update-ios.pck", "windows": "update-windows.pck"}
const LARGEST := 400_000_000
const STALL := 45.0                          # seconds without a single new byte
const BOOT := preload("res://scripts/boot.gd")
const INFO := "res://build_info.json"       # written by the build server into every release

signal changed

enum { IDLE, CHECKING, CURRENT, AVAILABLE, FAILED, DOWNLOADING, READY }

var status := IDLE
var release := RELEASE                       # the tests point both at a local server
var source := RELEASE + "version.json"
var here: Dictionary                         # this build: {version, build, key, base}
var latest := {}
var problem := ""                            # why the last download failed
var _http: HTTPRequest
var _download: HTTPRequest
var _want := {}                              # the patch being fetched
var _seen := 0
var _still := 0.0
var _shown := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	here = local_info()
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.body_size_limit = 4096
	add_child(_http)
	_http.request_completed.connect(_done)

static func local_info() -> Dictionary:
	var info := parse(FileAccess.get_file_as_string(INFO)) if FileAccess.file_exists(INFO) else {}
	if info.is_empty():      # run from the source code, not from a release
		return {"version": str(ProjectSettings.get_setting("application/config/version", "?")), "build": 0, "key": "", "base": ""}
	# after an update the version is the new one, but the app that is installed is the old one
	if BOOT.running > 0:
		info.key = str(BOOT.installed.get("key", ""))
		info.base = str(BOOT.installed.get("base", ""))
	return info

static func _hex(value, longest: int) -> String:
	var text := str(value)
	return text if text.length() <= longest and RegEx.create_from_string("^[0-9a-f]*$").search(text) != null else ""

static func _whole(value) -> int:
	return int(value) if value is float or value is int else 0

## Returns {} for anything that is not a sensible version file.
static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	var version := str(d.get("version", ""))
	var number := _whole(d.get("build", 0))
	if RegEx.create_from_string("^\\d{1,3}(\\.\\d{1,3}){1,2}$").search(version) == null or number < 1:
		return {}
	var patches := {}
	var listed = d.get("patches", {})
	if listed is Dictionary:
		for system in PATCHES:
			var p = listed.get(system)
			if p is Dictionary:
				var size := _whole(p.get("size", 0))
				var sum := _hex(p.get("sha256", ""), 64)
				if size > 0 and size <= LARGEST and sum.length() == 64:
					patches[system] = {"size": size, "sha256": sum}
	return {"version": version, "build": number, "key": _hex(d.get("key", ""), 64),
		"base": _hex(d.get("base", ""), 64), "ios": d.get("ios", false) == true, "patches": patches}

func check() -> void:
	if status in [CHECKING, DOWNLOADING, READY]:
		return
	status = CHECKING
	problem = ""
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

# ------------------------------------------------------------------ updating from inside

## True when the new version can be fetched and used without installing anything.
func can_patch(system: String) -> bool:
	return str(here.get("base", "")) != "" and latest.get("base", "") == here.base and latest.get("patches", {}).has(system)

func download(system: String) -> void:
	if status != AVAILABLE or not can_patch(system):
		return
	problem = ""
	_want = latest.patches[system].duplicate()
	_want["build"] = latest.build
	_want["file"] = "game-%d.pck" % latest.build
	DirAccess.make_dir_recursive_absolute(BOOT.DIR)
	_download = HTTPRequest.new()
	_download.download_file = BOOT.DIR + "/download.part"
	_download.body_size_limit = int(_want.size) + 1024
	# no thread: a threaded request reads with blocking calls, and cancelling a stalled one would freeze the game
	_download.download_chunk_size = 524288
	add_child(_download)
	_download.request_completed.connect(_downloaded)
	_seen = 0
	_still = 0.0
	_shown = -1
	status = DOWNLOADING
	if _download.request(release + PATCHES[system], ["Cache-Control: no-cache"]) != OK:
		_abort(tr("تعذر بدء التنزيل"))
		return
	changed.emit()

func cancel() -> void:
	if status == DOWNLOADING:
		_abort("")

## Megabytes received and expected, for the progress line.
func progress_text() -> String:
	if _download == null or _want.is_empty():
		return ""
	return "%s / %s" % [size_text(_download.get_downloaded_bytes()), size_text(int(_want.size))]

## 0..100
func percent() -> int:
	if _download == null or _want.is_empty():
		return 0
	return clampi(int(100.0 * _download.get_downloaded_bytes() / float(_want.size)), 0, 100)

func _process(delta: float) -> void:
	if status != DOWNLOADING or _download == null:
		return
	var got := _download.get_downloaded_bytes()
	_still = 0.0 if got != _seen else _still + delta
	_seen = got
	if _still > STALL:
		_abort(tr("توقف التنزيل. تأكد من الإنترنت"))
	elif percent() != _shown:
		_shown = percent()
		changed.emit()

func _downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_abort(tr("لم يكتمل التنزيل. تأكد من الإنترنت والمساحة الفارغة"))
		return
	_drop_request()          # closes the file before it is read back
	var part := BOOT.DIR + "/download.part"
	var file := FileAccess.open(part, FileAccess.READ)
	var size := file.get_length() if file else 0
	if file:
		file.close()
	if size != int(_want.size) or FileAccess.get_sha256(part) != _want.sha256:
		_abort(tr("الملف المنزَّل لا يطابق الإصدار فحُذف. حاول مجدداً"))
		return
	var dir := DirAccess.open(BOOT.DIR)
	if dir == null or dir.rename("download.part", _want.file) != OK \
			or not BOOT.adopt(_want.file, int(_want.build), str(here.base), _want.sha256):
		_abort(tr("تعذر حفظ التحديث. تأكد من المساحة الفارغة"))
		return
	_finish(READY)

func _drop_request() -> void:
	if _download:
		_download.cancel_request()
		_download.queue_free()
		_download = null

func _abort(why: String) -> void:
	_drop_request()
	DirAccess.remove_absolute(BOOT.DIR + "/download.part")
	problem = why
	_finish(AVAILABLE)

# ------------------------------------------------------------------ what to show

static func platform() -> String:
	if OS.has_feature("android"):
		return "android"
	if OS.has_feature("ios"):
		return "ios"
	return "windows"

## For a full install: opened in the phone's browser, which downloads the file.
static func download_url(system: String) -> String:
	if system == "ios":
		return PAGE       # the page, so the file can be handed to the installing tool
	return RELEASE + FILES.get(system, FILES.windows)

## Android only installs over the old app when both builds carry the same signature.
func needs_uninstall() -> bool:
	return str(latest.get("key", "")) == "" or latest.get("key") != here.get("key")

static func describe(info: Dictionary) -> String:
	var text := "\u2066" + str(info.get("version", "?")) + "\u2069"     # keep 1.6 left to right
	if int(info.get("build", 0)) > 0:
		text += TranslationServer.translate(" (بناء %d)") % int(info.build)
	return text

static func size_text(bytes: int) -> String:
	if bytes < 1048576:
		return "\u2066%d KB\u2069" % maxi(roundi(bytes / 1024.0), 1)
	return "\u2066%.1f MB\u2069" % (bytes / 1048576.0)

static func megabytes(bytes: int) -> int:
	return maxi(roundi(bytes / 1048576.0), 1)

## What the update screen says.
func message(system: String) -> String:
	var text := tr("نسختك: ") + describe(here) + "\n"
	match status:
		CHECKING:
			return text + tr("جارٍ التحقق...")
		CURRENT:
			return text + tr("لديك أحدث نسخة")
		FAILED:
			return text + tr("تعذر التحقق. تأكد من اتصال الإنترنت وحاول مجدداً")
		DOWNLOADING:
			return text + tr("جارٍ تنزيل التحديث... \u2066%d%%\u2069\nلا تغلق اللعبة") % percent()
		READY:
			return text + tr("اكتمل التحديث. أغلق اللعبة وافتحها ليبدأ العمل")
		AVAILABLE:
			text += tr("يتوفر تحديث: ") + describe(latest) + "\n"
			if problem != "":
				return text + problem
			if can_patch(system):
				return text + tr("إضافات فقط (%s) تُحمَّل من داخل اللعبة دون إعادة تثبيت\nوتبقى إعداداتك") % size_text(latest.patches[system].size)
			text += tr("هذا التحديث يحتاج تثبيتاً كاملاً لمرة واحدة\n")
			if system == "ios":
				return text + tr("نزّل ملف الأيفون وثبّته بالأداة التي ثبّت بها اللعبة")
			if system != "android":
				return text + tr("نزّل الملف وفكّ ضغطه فوق النسخة القديمة")
			if needs_uninstall():
				return text + tr("توقيعه مختلف: احذف اللعبة أولاً ثم ثبّت الملف (تُمسح الإعدادات)")
			return text + tr("بعد التنزيل افتح الملف واضغط «تحديث». تبقى إعداداتك")
	return text + tr("اضغط «تحقق الآن»")
