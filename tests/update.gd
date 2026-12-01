extends "res://tests/extras.gd"
## Updating from inside the game: the real download code against a small local web server.
##   godot --headless -- --run=update

var _server := TCPServer.new()
var _routes := {}                      # path -> [status line, bytes, announced length]
var _peers: Array[StreamPeerTCP] = []
var _sending: Array = []               # [peer, bytes still to go, close afterwards]

## Feeds the open answers a little at a time: the game's download runs on this same thread,
## so a call that waited until everything was sent could wait for ever.
func _pump() -> void:
	for job in _sending.duplicate():
		var peer: StreamPeerTCP = job[0]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_sending.erase(job)
			continue
		var rest: PackedByteArray = job[1]
		if not rest.is_empty():
			var sent: Array = peer.put_partial_data(rest.slice(0, 262144))
			job[1] = rest.slice(int(sent[1]))
		elif job[2]:
			_sending.erase(job)

func _process(_delta: float) -> void:
	_pump()
	while _server.is_listening() and _server.is_connection_available():
		_peers.append(_server.take_connection())
	for peer in _peers.duplicate():
		peer.poll()
		if peer.get_available_bytes() == 0:
			continue
		var ask: String = (peer.get_data(peer.get_available_bytes())[1] as PackedByteArray).get_string_from_utf8()
		var path := ask.get_slice(" ", 1)
		var r: Array = _routes.get(path, ["404 Not Found", "missing".to_utf8_buffer(), -1])
		var length: int = r[2] if r[2] >= 0 else (r[1] as PackedByteArray).size()
		var answer := ("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [r[0], length]).to_utf8_buffer()
		answer.append_array(r[1])
		# a route with a false length is never finished: a stalled download
		_sending.append([peer, answer, r[2] < 0])
		_peers.erase(peer)

func until(what: Callable, seconds := 20.0) -> bool:
	var stop := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < stop:
		if what.call():
			return true
		await get_tree().process_frame
	return false

func version_file(payload: PackedByteArray, base: String, build := 21, sum := "") -> PackedByteArray:
	if sum == "":
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(payload)
		sum = h.finish().hex_encode()
	var entry := {"size": payload.size(), "sha256": sum}
	return JSON.stringify({"version": "2.0", "build": build, "key": "", "base": base,
		"patches": {"android": entry, "ios": entry, "windows": entry}}).to_utf8_buffer()

func look() -> void:
	var u: Updater = game.updater
	u.check()
	await until(func() -> bool: return u.status != Updater.CHECKING)

func fetch() -> void:
	var u: Updater = game.updater
	u.download(Updater.platform())
	await until(func() -> bool: return u.status != Updater.DOWNLOADING)

func leftovers() -> PackedStringArray:
	var dir := DirAccess.open("user://patch")
	return dir.get_files() if dir else PackedStringArray()

func wipe() -> void:
	for f in leftovers():
		DirAccess.remove_absolute("user://patch/" + f)

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	wipe()
	var u: Updater = game.updater
	var boot := Updater.BOOT

	check(boot.usable({"base": "aa", "build": 5}, {"base": "aa", "build": 4}), "a newer update for this app is used")
	check(not boot.usable({"base": "aa", "build": 4}, {"base": "aa", "build": 4}), "an installed app that caught up ignores it")
	check(not boot.usable({"base": "bb", "build": 9}, {"base": "aa", "build": 4}), "an update for another app is ignored")
	check(not boot.usable({"base": "", "build": 9}, {"base": "", "build": 0}), "running from source never patches")
	var odd := Updater.parse('{"version":"2.0","build":3,"base":"../x","patches":{"android":{"size":5,"sha256":"zz"},"evil":{"size":1}}}')
	check(odd.base == "" and odd.patches.is_empty(), "malformed update entries are dropped")

	check(_server.listen(47998, "127.0.0.1") == OK, "local server")
	u.release = "http://127.0.0.1:47998/"
	u.source = u.release + "version.json"
	u.here = {"version": "1.9", "build": 20, "key": "", "base": "abcd"}
	var payload := PackedByteArray()
	payload.resize(12_000_000)
	for i in payload.size():
		payload[i] = (i * 31 + i / 977) % 256
	var file: String = "/" + Updater.PATCHES[Updater.platform()]

	_routes["/version.json"] = ["200 OK", version_file(payload, "ffff"), -1]
	await look()
	check(u.status == Updater.AVAILABLE and not u.can_patch(Updater.platform()), "another base needs a full install")
	check("تثبيتاً كاملاً" in u.message("android"), "and the screen says so")

	_routes["/version.json"] = ["200 OK", version_file(payload, "abcd"), -1]
	await look()
	check(u.can_patch(Updater.platform()), "same base can update from inside")
	game.show_menu()
	check("تحديث جديد متوفر" in buttons(), "one tap from the main menu")
	game.show_updates(game.show_menu)
	check("حدّث الآن" in buttons() and "دون إعادة تثبيت" in screen_text(), "the screen offers to update in place")

	_routes[file] = ["404 Not Found", "no".to_utf8_buffer(), -1]
	await fetch()
	check(u.status == Updater.AVAILABLE and "لم يكتمل" in screen_text(), "a missing file is reported")

	var wrong := payload.duplicate()
	wrong[1234] = wrong[1234] ^ 1
	_routes[file] = ["200 OK", wrong, -1]
	await fetch()
	check(u.status == Updater.AVAILABLE and "لا يطابق" in screen_text(), "one changed byte is refused")
	check(leftovers().is_empty(), "and nothing is kept %s" % leftovers())

	_routes[file] = ["200 OK", payload.slice(0, 1000), payload.size()]
	u.download(Updater.platform())
	await until(func() -> bool: return u.status == Updater.DOWNLOADING)
	await get_tree().create_timer(0.5).timeout
	check("إلغاء التنزيل" in buttons() and buttons().size() == 1, "while downloading, only cancel")
	game.go_back()
	check(u.status == Updater.AVAILABLE and leftovers().is_empty(), "the back button cancels cleanly")

	_sending.clear()
	_routes[file] = ["200 OK", payload, -1]
	game.show_updates(game.show_menu)
	await fetch()
	check(u.status == Updater.READY, "a good download is accepted (status %d, %s)" % [u.status, u.problem])
	var state: Dictionary = boot.read_json("user://patch/state.json")
	check(int(state.get("build", 0)) == 21 and state.get("base") == "abcd" and state.get("file") == "game-21.pck", "and recorded %s" % state)
	check(FileAccess.get_file_as_bytes("user://patch/game-21.pck") == payload, "the saved file is exactly what was sent")
	check("أعد تشغيل اللعبة الآن" in buttons() and "اكتمل التحديث" in screen_text(), "and asks to restart")
	game.show_menu()
	check("التحديث جاهز" in buttons(), "the main menu remembers it is ready")
	u.check()
	check(u.status == Updater.READY, "checking again does not forget it")

	state.pending = 1
	boot.write_json("user://patch/state.json", state)
	boot.confirm()
	check(int(boot.read_json("user://patch/state.json").pending) == 0, "a good start is confirmed")
	wipe()
	_server.stop()
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
