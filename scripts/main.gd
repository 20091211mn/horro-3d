extends Node
## Game flow: menu, objectives, win / lose, graphics settings.

const SETTINGS := "user://settings.cfg"
## 0 is the lightest preset, meant for weak phones (it is picked for Adreno 610 and below).
enum { PERF, LOW, MEDIUM, HIGH }
const QUALITY_NAMES := ["منخفضة", "متوسطة", "عالية", "ممتازة"]

var state := "menu"          # menu, play, pause, note, caught, over, won
var level: Level
var player: Player
var monster: Monster
var hud: Hud
var audio: GameAudio
var env: Environment
var post: ShaderMaterial
var carried := 0
var installed := 0
var found := 0
var quality := HIGH
var show_fps := false
var _base_scale := 1.0
var _scale_now := 1.0
var _frame_acc := 0.0
var _frame_n := 0
var _calm := 0.0
var _dust: CPUParticles3D
var fps_cap := 0                     # 0 = chosen by the game, otherwise the most frames a second
const FPS_CAPS := [0, 30, 45, 60, 90, 120]
var _post_full: Shader
var _post_lite: Shader
var sens := 1.0
var brightness := 1          # 0 dark, 1 normal, 2 bright (useful on phone screens)
const EXPOSURE := [1.0, 1.35, 1.9]
var use_touch := false
var test_mode := false
var _glimpsed := false
var _dormant_time := 0.0
var _catch_t := 0.0
var _danger := 0.0

static var skip_menu := false
const BOOT_MARK := "user://boot.txt"
var booted := false
var crashed_at := ""         # stage reached by a previous run that never finished starting
var _alive_frames := 0
var net: Net
var coop: Coop                # set while playing over the network
static var notice := ""       # message for the next menu (e.g. connection lost)
var _lan_screen := ""         # "", choose, host, search, ip, connecting, joined
var _hosts := {}              # ip -> players, filled by the search
var _escape_sent := false
var _runner: Node
var difficulty := Rules.NORMAL      # chosen in the menu (a network game uses the host's)
var round_level := Rules.NORMAL     # the difficulty of the round being played
var rules: Dictionary = Rules.level(Rules.NORMAL)
var vibrate := true
var language := ""                   # "" until the player chooses; then the language code
const BUTTON_LOOKS := [["خافتة", 0.7], ["عادية", 1.0], ["واضحة", 1.35]]
var button_look := 1                # how strongly the touch controls are drawn
var best := {}                      # difficulty -> fastest escape in seconds
var run_time := 0.0
var stats := {"chases": 0, "hides": 0, "thrown": 0}
var scares: Scares
var last_buzz := 0                  # milliseconds of the latest vibration (tests read it)
var chasing := false
var _quiet := 99.0                  # seconds since the last chase
var updater: Updater
var auto_update := true             # look for a newer build when the game opens
var _menu_view: Control             # the screen showing the main menu, if it is up
var _pause_view: Control            # the first page of the pause menu, if it is up
var _hid_before := false            # the locker hint has been shown
var _update_view: Control           # the screen showing the updates page, if it is up
var _update_back := Callable()
static var _known := {}             # what the last check found, kept across level reloads

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	test_mode = not args.is_empty()
	use_touch = wants_touch(DisplayServer.is_touchscreen_available(), OS.has_feature("mobile"), args)
	quality = default_quality(RenderingServer.get_video_adapter_name(), OS.has_feature("mobile"))
	_load_settings()
	Face.install()
	if not test_mode:
		Lang.install()
		language = language if language in Lang.ORDER else Lang.detect()
		Lang.apply(language)
	_set_level(difficulty)
	updater = Updater.new()
	add_child(updater)
	updater.changed.connect(_on_update_changed)
	if not _known.is_empty():
		updater.status = _known.status
		updater.latest = _known.latest
	if not test_mode:
		var previous := FileAccess.get_file_as_string(BOOT_MARK)
		if previous != "" and previous != "ok":
			crashed_at = previous
			quality = PERF
	net = Net.fetch(get_tree())
	if net == null:
		net = Net.new()
		net.name = "Net"
		get_tree().root.add_child.call_deferred(net)
	net.lobby_changed.connect(_on_lobby_changed)
	net.host_found.connect(_on_host_found)
	net.match_starting.connect(_on_match_starting)
	net.ended.connect(_on_net_ended)
	var loading := _loading_screen()
	if auto_update and not test_mode and _known.is_empty():
		_known = {"status": Updater.IDLE, "latest": {}}      # once per run
		updater.check()
	_mark("loading")
	# let the loading text reach the screen before the heavy work starts
	await get_tree().process_frame
	await get_tree().process_frame
	_mark("building the level")
	audio = GameAudio.new()
	add_child(audio)
	_environment()
	var world := Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	level = Level.new()
	world.add_child(level)
	player = Player.new()
	player.position = Vector3(0, 0.02, 6.6)
	level.game = self
	hud = Hud.new()
	world.add_child(player)
	player.setup(self)
	player.sensitivity = sens
	level.build(self)
	monster = Monster.new()
	world.add_child(monster)
	monster.setup(self)
	_post_layer()
	add_child(hud)
	hud.setup(self)
	apply_quality()
	_update_objective()
	loading.queue_free()
	booted = true
	_mark("first 3D frames")
	if net.active and net.in_match:
		_start_wait()
	elif skip_menu:
		skip_menu = false
		start()
	else:
		show_menu()
	# test scripts live under the root so they keep running across level reloads
	_runner = get_tree().root.get_node_or_null("TestRunner")
	if _runner:
		_runner.set("game", self)
		return
	for a in args:
		if a.begins_with("--run="):
			var script: GDScript = load("res://tests/%s.gd" % a.trim_prefix("--run="))
			_runner = script.new()
			_runner.name = "TestRunner"
			_runner.set("game", self)
			get_tree().root.add_child(_runner)

## Picks a starting preset from the graphics chip. The player can change it in the menu.
static func default_quality(gpu: String, mobile: bool) -> int:
	if not mobile:
		return HIGH
	var name := gpu.to_lower()
	if "adreno" in name:
		var digits := RegEx.create_from_string("\\d{3}").search(name)
		# Adreno 610 (Snapdragon 662 / 665 / 680 / 685) and the weaker 5xx / 50x chips
		return PERF if digits and digits.get_string().to_int() <= 612 else LOW
	return LOW

func _mark(stage: String) -> void:
	if test_mode:
		return
	print("boot: ", stage)      # shows up in the device log when something goes wrong
	if stage == "ok":
		Updater.BOOT.confirm()
	var f := FileAccess.open(BOOT_MARK, FileAccess.WRITE)
	if f:
		f.store_string(stage)

func _loading_screen() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	layer.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := Label.new()
	l.text = tr("جارٍ التحميل...")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(0.86, 0.76, 0.56))
	layer.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer

## One line that tells which build and graphics chip are running (handy in bug reports).
func device_line() -> String:
	# not the project setting: that one stays at the installed version after an update
	if not show_fps:                     # the technical line is for bug reports: switch the frame counter on to see it
		return "v%s" % Updater.local_info().version
	return "v%s  ·  %s  ·  %s" % [Updater.local_info().version,
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()]

## What the phone controls are doing, for a screenshot of the pause menu.
func touch_line() -> String:
	var size := DisplayServer.window_get_size()
	return tr("أزرار اللمس: %d  ·  \u2066%dx%d\u2069") % [hud.touch.shown_count() if hud.touch.visible else 0, size.x, size.y]

## The mobile renderer has no ambient occlusion / fog glow, so it needs a little more light.
func _exposure() -> float:
	var boost := 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 1.25
	return EXPOSURE[brightness] * boost

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.01)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.38, 0.50)
	env.ambient_light_energy = 0.12
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = _exposure()
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 0.92
	env.ssao_radius = 0.65
	env.ssao_intensity = 2.6
	env.ssao_light_affect = 0.25
	env.ssil_intensity = 0.9
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	env.volumetric_fog_density = 0.022
	env.volumetric_fog_albedo = Color(0.75, 0.78, 0.8)
	env.volumetric_fog_length = 26.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_anisotropy = 0.35
	env.fog_light_color = Color(0.012, 0.016, 0.02)
	env.fog_density = 0.035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

## HIGH = every Forward+ effect ... PERF = smooth on weak phones.
func apply_quality() -> void:
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	var perf := quality == PERF
	var mobile := OS.has_feature("mobile")
	env.ssao_enabled = forward and quality >= MEDIUM
	env.ssil_enabled = forward and quality >= HIGH
	env.ssr_enabled = forward and quality >= HIGH
	env.volumetric_fog_enabled = forward and quality >= MEDIUM
	env.fog_enabled = not env.volumetric_fog_enabled
	env.glow_enabled = not perf
	env.adjustment_enabled = not perf
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if quality >= HIGH else Viewport.MSAA_DISABLED
	vp.scaling_3d_scale = [0.6, 0.75 if mobile else 0.67, 0.85 if mobile else 1.0, 1.0][quality]
	_base_scale = vp.scaling_3d_scale          # the sharpest picture the preset allows; it only drops when the phone struggles
	_scale_now = _base_scale
	_frame_acc = 0.0
	_frame_n = 0
	_calm = 0.0
	_apply_dust()
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_HARD,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][quality])
	vp.positional_shadow_atlas_size = [1024, 2048, 2048, 4096][quality]
	vp.use_occlusion_culling = true       # rooms behind walls are not drawn
	Engine.max_fps = fps_limit()
	if post:
		post.shader = _post_lite if perf else _post_full
	player.torch.shadow_enabled = not perf
	player.cam.far = 34.0 if perf else 60.0
	if monster:
		monster.model.set_low_detail(perf)
	level.set_cheap(perf)
	# lamp shadows are the most expensive part on phones
	for node in level.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if not light.has_meta("shadow"):
			light.set_meta("shadow", light.shadow_enabled)
		light.shadow_enabled = light.get_meta("shadow") and quality >= MEDIUM
		if mobile and light.distance_fade_enabled:
			light.distance_fade_begin = 13.0
			light.distance_fade_shadow = 8.0

## Dust floating in the air. It only shows where light falls on it, so the torch beam and the lamps
## come alive. Heavier presets get more of it.
func _apply_dust() -> void:
	var amount: int = [0, 18, 36, 64][quality]
	if _dust == null and amount > 0 and player and player.cam:
		_dust = CPUParticles3D.new()
		_dust.local_coords = false
		_dust.lifetime = 9.0
		_dust.preprocess = 9.0
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_dust.emission_box_extents = Vector3(3.2, 1.5, 3.2)
		_dust.position = Vector3(0, -0.2, -1.5)
		_dust.direction = Vector3.UP
		_dust.spread = 180.0
		_dust.initial_velocity_min = 0.01
		_dust.initial_velocity_max = 0.05
		_dust.gravity = Vector3(0.006, -0.012, 0.004)
		_dust.scale_amount_min = 0.5
		_dust.scale_amount_max = 1.3
		var quad := QuadMesh.new()
		quad.size = Vector2(0.012, 0.012)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.albedo_color = Color(1.0, 0.95, 0.82, 0.55)
		mat.roughness = 1.0
		quad.material = mat
		_dust.mesh = quad
		_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		player.cam.add_child(_dust)
	if _dust:
		_dust.amount = maxi(amount, 1)
		_dust.emitting = amount > 0
		_dust.visible = amount > 0

## Keeps the frame rate steady: when the phone cannot keep up the picture gets a little softer
## (the menus and the HUD stay sharp), and it sharpens again once things are calm.
func _adapt_scale(delta: float) -> void:
	if test_mode or not OS.has_feature("mobile") or state != "play":
		return
	_frame_acc += delta
	_frame_n += 1
	if _frame_acc < 1.0:
		return
	var fps := _frame_n / _frame_acc
	_frame_acc = 0.0
	_frame_n = 0
	var wanted := float(fps_limit() if fps_limit() > 0 else 60)
	var floor_scale := maxf(_base_scale * 0.72, 0.5)
	if fps < wanted * 0.84 and _scale_now > floor_scale + 0.001:
		_scale_now = maxf(_scale_now - 0.05, floor_scale)
		_calm = 0.0
		get_viewport().scaling_3d_scale = _scale_now
	elif fps >= wanted * 0.96:
		_calm += 1.0
		if _calm >= 5.0 and _scale_now < _base_scale - 0.001:
			_scale_now = minf(_scale_now + 0.05, _base_scale)
			_calm = 0.0
			get_viewport().scaling_3d_scale = _scale_now
	else:
		_calm = 0.0

## A steady rate keeps a phone cool: unlimited speed heats it up and then it stutters.
func fps_limit() -> int:
	if fps_cap > 0:
		return fps_cap
	if not OS.has_feature("mobile"):
		return 0
	return 30 if quality == PERF else 60

func fps_cap_name() -> String:
	return tr("تلقائي (%s)") % (str(fps_limit()) if fps_limit() > 0 else tr("بلا حد")) if fps_cap == 0 else str(fps_cap)

func _post_layer() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	_post_full = load("res://shaders/post.gdshader")
	_post_lite = load("res://shaders/post_lite.gdshader")
	post.shader = _post_full
	rect.material = post
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS) == OK:
		quality = clampi(c.get_value("game", "preset", quality), PERF, HIGH)
		show_fps = c.get_value("game", "fps", show_fps)
		fps_cap = int(c.get_value("game", "fps_cap", fps_cap)) if int(c.get_value("game", "fps_cap", 0)) in FPS_CAPS else 0
		vibrate = c.get_value("game", "vibrate", vibrate)
		language = str(c.get_value("game", "language", language))
		button_look = clampi(c.get_value("game", "buttons", button_look), 0, BUTTON_LOOKS.size() - 1)
		auto_update = c.get_value("game", "auto_update", auto_update)
		difficulty = clampi(c.get_value("game", "difficulty", difficulty), Rules.EASY, Rules.NIGHTMARE)
		for i in Rules.NAMES.size():
			if c.has_section_key("best", str(i)):
				best[i] = float(c.get_value("best", str(i)))
		sens = c.get_value("game", "sensitivity", sens)
		brightness = clampi(c.get_value("game", "brightness", brightness), 0, 2)

func _save_settings() -> void:
	if test_mode:
		return       # automated runs never touch the player's own settings
	var c := ConfigFile.new()
	c.set_value("game", "vibrate", vibrate)
	c.set_value("game", "language", language)
	c.set_value("game", "buttons", button_look)
	c.set_value("game", "auto_update", auto_update)
	c.set_value("game", "difficulty", difficulty)
	for i in best:
		c.set_value("best", str(i), best[i])
	c.set_value("game", "preset", quality)
	c.set_value("game", "fps", show_fps)
	c.set_value("game", "fps_cap", fps_cap)
	c.set_value("game", "sensitivity", sens)
	c.set_value("game", "brightness", brightness)
	c.save(SETTINGS)

func _set_level(index: int) -> void:
	round_level = index
	rules = Rules.level(index)

func cycle_difficulty() -> void:
	difficulty = (difficulty + 1) % Rules.NAMES.size()
	_set_level(difficulty)
	_save_settings()

static func clock(seconds: float) -> String:
	return "\u2066%02d:%02d\u2069" % [int(seconds) / 60, int(seconds) % 60]

## A short buzz on phones, if the player has not turned it off.
func buzz(ms: int) -> void:
	if not vibrate or not use_touch:
		return
	last_buzz = ms
	if not test_mode:
		Input.vibrate_handheld(ms)

func _settings_buttons(refresh: Callable) -> Array:
	var sens_name := tr("منخفضة") if sens < 0.8 else (tr("عالية") if sens > 1.2 else tr("عادية"))
	var list := [[tr("السطوع: ") + [tr("مظلم"), tr("عادي"), tr("ساطع")][brightness], func() -> void:
			brightness = (brightness + 1) % 3
			env.tonemap_exposure = _exposure()
			_save_settings()
			refresh.call()],
		[tr("جودة الرسوم: ") + tr(QUALITY_NAMES[quality]), func() -> void:
			quality = (quality + 1) % QUALITY_NAMES.size()
			apply_quality()
			_save_settings()
			refresh.call()],
		[tr("أقصى فريمات: ") + fps_cap_name(), func() -> void:
			fps_cap = FPS_CAPS[(FPS_CAPS.find(fps_cap) + 1) % FPS_CAPS.size()]
			Engine.max_fps = fps_limit()
			_save_settings()
			refresh.call()],
		[tr("عداد الإطارات: ") + (tr("ظاهر") if show_fps else tr("مخفي")), func() -> void:
			show_fps = not show_fps
			_save_settings()
			refresh.call()],
		[tr("حساسية النظر: ") + sens_name, func() -> void:
			sens = 1.0 if sens < 0.8 else (0.6 if sens > 1.2 else 1.5)
			player.sensitivity = sens
			_save_settings()
			refresh.call()]]
	if use_touch:
		list.append([tr("وضوح الأزرار: ") + tr(BUTTON_LOOKS[button_look][0]), func() -> void:
			button_look = (button_look + 1) % BUTTON_LOOKS.size()
			_save_settings()
			refresh.call()])
		list.append([tr("الاهتزاز: ") + (tr("يعمل") if vibrate else tr("متوقف")), func() -> void:
			vibrate = not vibrate
			_save_settings()
			buzz(60)
			refresh.call()])
	list.append([tr("اللغة: ") + Lang.NAMES.get(language, Lang.NAMES["ar"]), func() -> void:
		language = Lang.next(language)
		Lang.apply(language)
		_save_settings()
		refresh.call()])
	return list

## A phone always gets the on-screen controls, whatever it answers about its screen.
static func wants_touch(touchscreen: bool, mobile: bool, args: PackedStringArray) -> bool:
	return touchscreen or mobile or "--touch" in args

## Any finger on the glass proves there is a touch screen: switch the controls on at once.
func _input(event: InputEvent) -> void:
	if use_touch or not event is InputEventScreenTouch:
		return
	use_touch = true
	release_mouse()
	if hud and state == "play":
		hud.touch.visible = true

func show_menu() -> void:
	state = "menu"
	_lan_screen = ""
	player.viewmodel.visible = false
	hud.in_game.visible = false
	hud.touch.visible = false
	player.position = Vector3(0.25, 0.02, 1.1)
	player.yaw = 0.03
	player.pitch = -0.04
	player.rotation.y = player.yaw
	player.cam.rotation.x = player.pitch
	var buttons: Array = [[tr("ابدأ اللعب"), func() -> void:
		player.position = Vector3(0, 0.02, 6.6)
		player.yaw = 0.0
		player.pitch = -0.05
		start()],
		[tr("الصعوبة: ") + Rules.name_of(difficulty), func() -> void:
			cycle_difficulty()
			show_menu()],
		[tr("لعب جماعي LAN"), show_lan],
		[tr("الإعدادات"), func() -> void: show_settings(show_menu)]]
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		buttons.append([tr("خروج"), func() -> void: get_tree().quit()])
	if updater.status == Updater.AVAILABLE:
		buttons.insert(1, [tr("تحديث جديد متوفر"), show_updates.bind(show_menu)])
	elif updater.status == Updater.READY:
		buttons.insert(1, [tr("التحديث جاهز"), show_updates.bind(show_menu)])
	var subtitle := tr("مستشفى مهجور... وشيء ما زال فيه\nيُفضَّل استخدام سماعات الرأس")
	if crashed_at != "":
		subtitle = tr("توقفت اللعبة في المرة السابقة عند: %s\nشُغّلت الآن بأخف رسوم") % crashed_at
	elif best.has(difficulty):
		subtitle += tr("\nأفضل وقت للهروب (%s): %s") % [Rules.name_of(difficulty), clock(best[difficulty])]
	if Updater.BOOT.rolled_back:
		subtitle += tr("\nلم يعمل التحديث الأخير فرجعت اللعبة إلى النسخة السابقة")
	if notice != "":
		subtitle = notice
		notice = ""
	hud.show_screen(tr("المناوبة الأخيرة"), subtitle, buttons, 0.34)
	var ads_note := Ads.report()
	if ads_note != "":
		Ads.clear_report()      # shown once: it explains what the ad code did before the last crash
		var tail := ads_note.split("\n", false)
		hud.footer("Ads:\n" + "\n".join(tail.slice(maxi(tail.size() - 4, 0))))
	else:
		hud.footer(device_line())
	_menu_view = hud.screen

func show_settings(back: Callable) -> void:
	var buttons := _settings_buttons(show_settings.bind(back))
	buttons.append([tr("التحديثات") + (tr("  (يتوفر تحديث)") if updater.status == Updater.AVAILABLE else ""),
		func() -> void:
			show_updates(show_settings.bind(back))
			updater.check()])
	buttons.append([tr("رجوع"), back])
	hud.show_screen(tr("الإعدادات"), tr("اضغط على أي خيار لتغييره"), buttons, 0.72)

# ------------------------------------------------------------------ updates

func show_updates(back: Callable) -> void:
	_update_back = back
	var system := Updater.platform()
	var buttons: Array = []
	match updater.status:
		Updater.DOWNLOADING:      # nothing else to press while it downloads
			buttons.append([tr("إلغاء التنزيل"), updater.cancel])
		Updater.READY:
			if system != "ios":    # iPhones do not let an app close itself
				buttons.append([tr("أعد تشغيل اللعبة الآن"), restart_app])
			buttons.append([tr("لاحقاً"), back])
		_:
			if updater.status == Updater.AVAILABLE:
				if updater.can_patch(system):
					buttons.append([tr("حدّث الآن"), updater.download.bind(system)])
				else:
					buttons.append([tr("تنزيل التحديث"), func() -> void: OS.shell_open(Updater.download_url(system))])
			buttons.append([tr("تحقق الآن"), updater.check])
			buttons.append([tr("الفحص عند فتح اللعبة: ") + (tr("يعمل") if auto_update else tr("متوقف")), func() -> void:
				auto_update = not auto_update
				_save_settings()
				show_updates(back)])
			if Ads.available():
				buttons.append([tr("إعلانات تجريبية (للمطوّر): ") + (tr("يعمل") if Ads.test_mode() else tr("متوقف")), func() -> void:
					Ads.set_test_mode(not Ads.test_mode())
					show_updates(back)])
			buttons.append([tr("رجوع"), back])
	var bar: Control = null
	if updater.status == Updater.DOWNLOADING:
		bar = hud.loading_bar(updater.percent() / 100.0, "%d%%   ·   %s" % [updater.percent(), updater.progress_text()])
	elif updater.status == Updater.READY:
		bar = hud.loading_bar(1.0, tr("100%  ·  اكتمل"))
	hud.show_screen(tr("التحديثات"), updater.message(system), buttons, 0.8, Color(0.93, 0.8, 0.45), bar)
	_update_view = hud.screen

## Closes the game and, where the system allows it, opens it again.
func restart_app() -> void:
	_mark("ok")
	OS.set_restart_on_exit(true)
	if not test_mode:
		get_tree().quit()

func _on_update_changed() -> void:
	if not test_mode:
		print("update check: ", ["idle", "checking", "up to date", "newer build available", "failed"][updater.status])
	if updater.status in [Updater.CURRENT, Updater.AVAILABLE, Updater.FAILED, Updater.READY]:
		_known = {"status": updater.status, "latest": updater.latest}
	if not booted:
		return
	if _update_view != null and hud.screen == _update_view:
		show_updates(_update_back)
	elif updater.status == Updater.AVAILABLE and state == "menu" and _menu_view != null and hud.screen == _menu_view:
		show_menu()

# ------------------------------------------------------------------ LAN rooms

func show_lan(message := "") -> void:
	net.leave()
	_lan_screen = "choose"
	var text := tr("العبوا معاً (حتى 4 لاعبين) على شبكة Wi-Fi نفسها\nأو على نقطة اتصال أحد الهواتف")
	if message != "":
		text = message
	hud.show_screen(tr("لعب جماعي LAN"), text, [[tr("إنشاء غرفة"), _host_room], [tr("الانضمام إلى غرفة"), _search_rooms], [tr("رجوع"), show_menu]], 0.72)

func _host_room() -> void:
	_lan_screen = "host"
	if not net.host():
		show_lan(tr("تعذر إنشاء الغرفة. أغلق أي نسخة أخرى من اللعبة وحاول مجدداً"))
		return
	net.difficulty = difficulty
	_host_screen()

func _host_screen() -> void:
	var ips := Net.local_ips()
	var address := "\u2066" + "  ,  ".join(ips) + "\u2069" if not ips.is_empty() else tr("لا يوجد اتصال بشبكة محلية")
	hud.show_screen(tr("غرفتك جاهزة"), tr("عنوان الغرفة: %s\nاللاعبون: %d من %d") % [address, net.players.size(), Net.MAX_PLAYERS],
		[[tr("ابدأ مع الجميع") if net.players.size() > 1 else tr("ابدأ وحدك"), net.start_match],
		[tr("الصعوبة: ") + Rules.name_of(difficulty), func() -> void:
			cycle_difficulty()
			net.difficulty = difficulty
			_host_screen()],
		[tr("إلغاء الغرفة"), show_lan]], 0.72)

func _search_rooms() -> void:
	net.leave()
	_lan_screen = "search"
	_hosts = {}
	net.start_search()
	_search_screen()

func _search_screen() -> void:
	var buttons: Array = []
	for ip in _hosts.keys().slice(0, 3):
		buttons.append([tr("انضم: \u2066%s\u2069  (%d/4)") % [ip, _hosts[ip]], _join_room.bind(ip)])
	buttons.append([tr("كتابة العنوان يدوياً"), _ip_screen])
	buttons.append([tr("رجوع"), show_lan])
	var waiting := tr("جارٍ البحث على الشبكة...")
	if OS.has_feature("ios"):       # Apple blocks the broadcast search for sideloaded apps
		waiting += tr("\nعلى الأيفون قد لا تظهر الغرفة: اكتب العنوان يدوياً")
	hud.show_screen(tr("البحث عن غرفة"), waiting if _hosts.is_empty() else tr("اختر الغرفة"), buttons, 0.72)

func _ip_screen() -> void:
	_lan_screen = "ip"
	net.stop_search()
	var mine := Net.local_ips()
	var field := hud.ip_field(mine[0].substr(0, mine[0].rfind(".") + 1) if not mine.is_empty() else "192.168.")
	var connect_to := func() -> void: _join_room(field.text.strip_edges())
	field.text_submitted.connect(func(_t: String) -> void: connect_to.call())
	hud.show_screen(tr("عنوان الغرفة"), tr("اكتب العنوان الظاهر على جهاز صاحب الغرفة"), [[tr("اتصال"), connect_to], [tr("رجوع"), _search_rooms]], 0.82, Hud.GOLD, field)

func _join_room(ip: String) -> void:
	if not net.join(ip):
		show_lan(tr("العنوان غير صحيح"))
		return
	_lan_screen = "connecting"
	hud.show_screen(tr("جارٍ الاتصال..."), "\u2066%s\u2069" % ip, [[tr("إلغاء"), show_lan]], 0.72)
	later(8.0, func() -> void:
		if _lan_screen == "connecting" and net.players.is_empty():
			show_lan(tr("لم يتم العثور على غرفة في هذا العنوان")))

func _on_host_found(ip: String, count: int) -> void:
	if _lan_screen != "search" or ip == "127.0.0.1" and _hosts.size() > 0:
		return
	if ip != "127.0.0.1":
		_hosts.erase("127.0.0.1")
	if _hosts.get(ip, -1) != count:
		_hosts[ip] = count
		_search_screen()

func _on_lobby_changed() -> void:
	if state != "menu":
		return
	if _lan_screen == "host":
		_host_screen()
	elif _lan_screen in ["connecting", "joined"] and net.players.has(net.my_id()):
		_lan_screen = "joined"
		hud.show_screen(tr("تم الانضمام"), tr("أنت اللاعب %d  ·  اللاعبون: %d من 4\nبانتظار أن يبدأ صاحب الغرفة...") % [net.my_number(), net.players.size()],
			[[tr("مغادرة الغرفة"), show_lan]], 0.72)

func _on_match_starting() -> void:
	if coop:
		coop.running = false
	get_tree().paused = false
	skip_menu = false
	get_tree().reload_current_scene.call_deferred()

func _on_net_ended(reason: String) -> void:
	if coop:
		notice = reason
		leave_coop()
	elif state == "menu":
		show_lan(reason)

func leave_coop() -> void:
	if coop:
		coop.running = false
	net.leave()
	get_tree().paused = false
	skip_menu = false
	get_tree().reload_current_scene.call_deferred()

# ------------------------------------------------------------------ co-op match

## The level is built; wait here until every device has built its own.
func _start_wait() -> void:
	state = "wait"
	hud.in_game.visible = false
	hud.touch.visible = false
	hud.show_screen(tr("لحظة..."), tr("بانتظار بقية اللاعبين"), [[tr("مغادرة"), leave_coop]], 0.85)
	coop = Coop.new()
	add_child(coop)
	_set_level(net.difficulty)
	level.place_loot(net.round_seed, round_level)
	# everybody brings a torch, so there is none to find
	for id in level.pickups.keys():
		if level.pickups[id].kind == "flashlight":
			level.remove_pickup(id)
	if not net.is_host:
		monster.set_physics_process(false)    # the host drives the hunter
	coop.setup(self, net)

func start_coop(spawn: Vector3) -> void:
	player.position = spawn
	player.yaw = 0.0
	player.pitch = -0.05
	player.give_torch()
	start()
	hud.say(tr("تعاونوا: ابحثوا عن 3 فيوزات. من يسقط ينقذه زميله."), 7.0)

## Who the hunter can go after.
func targets() -> Array:
	return coop.prey() if coop else [player]

func tell_others(kind: String, args: Array) -> void:
	if coop:
		net.to_clients(kind, args)

func door_used(door: Door) -> void:
	if coop == null or net.is_host:
		monster.hear(door.center(), 6.0)
	if coop:
		net.to_host("door", [level.doors.find(door), door.is_open, false])

func report_hid(locker: Node3D) -> void:
	stats.hides += 1
	if not _hid_before:
		_hid_before = true
		hud.say(tr("إذا اقترب منك ") + (tr("اضغط مطولاً على «احبس نفسك»") if use_touch else tr("اضغط مطولاً على المسافة لتحبس نفسك")), 5.0)
	if coop:
		net.to_host("hid", [level.lockers.find(locker)])
	else:
		monster.player_hid(player, locker)

## Fell in co-op: lie on the floor until a friend helps.
func _go_down() -> void:
	player.downed = true
	player.frozen = false
	player.torch_enabled = false
	player.pitch = 0.25
	player.cam.fov = 72.0
	monster.model.staring = false
	state = "play"
	hud.in_game.visible = true
	hud.touch.visible = use_touch
	capture_mouse()
	hud.fade.color = Color(0, 0, 0, 1)
	create_tween().tween_property(hud.fade, "color:a", 0.0, 1.5)
	hud.say(tr("سقطت! انتظر حتى ينقذك أحد زملائك"), 600.0)
	net.to_host("down")

func revived() -> void:
	if not player.downed:
		return
	player.downed = false
	player.immune_time = 4.0
	player.torch_enabled = true
	player.battery = maxf(player.battery, 0.5)
	audio.play("pickup", -4.0)
	hud.say(tr("أنقذك زميلك. انهض!"), 3.0)

func coop_end(won_game: bool) -> void:
	if state in ["won", "over"]:
		return
	state = "won" if won_game else "over"
	coop.running = false
	monster.stop_hunting()
	player.frozen = true
	player.viewmodel.visible = false
	hud.drop_note()
	hud.touch.visible = false
	hud.in_game.visible = false
	release_mouse()
	_end_screen(won_game)

func _end_screen(won_game: bool) -> void:
	var buttons: Array = []
	var text := tr("خرج أحدكم إلى الليل ونجا الفريق.") if won_game else tr("سقط الجميع.")
	text += tr("\n\nالمستوى: %s   ·   مدة الجولة: %s   ·   الفيوزات: %d من 3\n%s") % [Rules.name_of(round_level), clock(run_time), found, _stats_line()]
	if net.is_host:
		buttons.append([tr("العب من جديد"), net.start_match])
	else:
		text += tr("\nصاحب الغرفة يستطيع بدء جولة جديدة")
	buttons.append([tr("مغادرة الغرفة"), leave_coop])
	hud.show_screen(tr("نجوتم") if won_game else tr("انتهت الجولة"), text, buttons, 0.86, Hud.GOLD if won_game else Color(0.75, 0.08, 0.05))

func start() -> void:
	if coop == null:
		_set_level(difficulty)
		level.place_loot(7 if test_mode else randi(), round_level)
	run_time = 0.0
	stats = {"chases": 0, "hides": 0, "thrown": 0}
	if scares == null and (coop == null or net.is_host):
		scares = Scares.new()
		add_child(scares)
		scares.setup(self)
	hud.close_screen()
	hud.in_game.visible = true
	hud.touch.visible = use_touch
	state = "play"
	capture_mouse()
	hud.fade.color = Color(0, 0, 0, 1)
	create_tween().tween_property(hud.fade, "color:a", 0.0, 2.5)
	hud.say(tr("استيقظتَ في الغرفة ١٣... المكان مظلم. ابحث حولك.  (%s)") % Rules.name_of(round_level), 6.0)
	if use_touch:
		later(7.0, func() -> void:
			if state == "play" and coop == null and not player.has_torch:
				hud.say(tr("ضع إبهامك يسار الشاشة لتمشي، وادفعه بعيداً لتجري"), 5.0))

## A delayed call that stops with the pause and disappears with the level, so a restart
## can never be reached by something left over from the last round.
func later(seconds: float, what: Callable) -> void:
	var t := Timer.new()
	t.one_shot = true
	t.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(t)
	t.timeout.connect(what)
	t.timeout.connect(t.queue_free)
	t.start(seconds)

func gasped() -> void:
	buzz(90)
	if coop and not net.is_host:
		net.to_host("gasp")
	elif monster:
		monster.hear_gasp(player)

## The phone's back button steps back one screen; only the main menu leaves the game.
func go_back() -> void:
	match state:
		"play":
			pause()
		"note":
			hud.close_note()
		"pause":
			if Time.get_ticks_msec() - _paused_at < 700:
				return        # a stray Back right after pausing must not close the menu again
			if _pause_view != null and hud.screen == _pause_view:
				resume()
			else:
				_pause_screen()
		"menu":
			if updater.status == Updater.DOWNLOADING:
				updater.cancel()
			elif _menu_view != null and hud.screen == _menu_view:
				# leaving needs two presses, so one stray Back never closes the game
				if Time.get_ticks_msec() - _back_at > 2500:
					_back_at = Time.get_ticks_msec()
					hud.say(tr("اضغط رجوع مرة أخرى للخروج"), 2.0)
					return
				_mark("ok")
				if not test_mode:
					get_tree().quit()
			else:
				show_menu()

func show_map() -> void:
	hud.show_map([[tr("رجوع"), _pause_screen]])

func capture_mouse() -> void:
	if not use_touch and not test_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

var _paused_at := -10000
var _back_at := -10000

func pause() -> void:
	if state != "play":
		return
	state = "pause"
	_paused_at = Time.get_ticks_msec()
	hud.touch.reset()
	get_tree().paused = coop == null    # a network game keeps running for the others
	release_mouse()
	_pause_screen()

func _pause_screen() -> void:
	var buttons: Array = [[tr("متابعة"), resume], [tr("خريطة المستشفى"), show_map], [tr("الإعدادات"), func() -> void: show_settings(_pause_screen)]]
	if coop == null:
		buttons.insert(1, [tr("تلميح (إعلان قصير)") if Ads.available() else tr("تلميح"), ask_hint])
		buttons.append([tr("إعادة من البداية"), restart])
		buttons.append([tr("القائمة الرئيسية"), to_menu])
	else:
		if net.is_host:
			buttons.append([tr("إعادة الجولة للجميع"), net.start_match])
		buttons.append([tr("مغادرة الغرفة"), leave_coop])
	var help := tr("الحركة: WASD   الجري: Shift   الانحناء: C   التفاعل: E   المصباح: F   الزجاجة: G   الخريطة: M") if not use_touch else tr("الإبهام الأيسر للحركة (ادفعه بعيداً للأمام لتجري)، والأيمن للنظر")
	help = hud.objective.text + "\n" + help
	if coop:
		help += tr("\nانتبه: اللعبة لا تتوقف في اللعب الجماعي")
	hud.show_screen(tr("استراحة"), help, buttons, 0.72)
	hud.footer(device_line() + ("  ·  " + touch_line() if use_touch else ""))
	_pause_view = hud.screen

func resume() -> void:
	get_tree().paused = false
	hud.close_screen()
	state = "play"
	capture_mouse()

func restart() -> void:
	get_tree().paused = false
	skip_menu = true
	get_tree().reload_current_scene()

func to_menu() -> void:
	get_tree().paused = false
	skip_menu = false
	get_tree().reload_current_scene()

func _unhandled_input(event: InputEvent) -> void:
	if not booted:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and state == "play":
		player.look_delta += event.relative * 0.0022
	elif event is InputEventMouseButton and event.pressed and state == "play" and not use_touch:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			capture_mouse()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			player.interact()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			player.throw_bottle()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E:
				if state == "play":
					player.interact()
				elif state == "note":
					hud.close_note()
			KEY_F:
				if state == "play" and not player.hidden:
					player.toggle_torch()
			KEY_G:
				player.throw_bottle()
			KEY_C, KEY_CTRL:
				if state == "play":
					player.toggle_crouch()
			KEY_M:
				if state == "play":
					pause()
					show_map()
			KEY_ESCAPE, KEY_P:
				if state == "play":
					pause()
				elif state == "pause":
					resume()
				elif state == "note":
					hud.close_note()

func _notification(what: int) -> void:
	if not booted:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_mark("ok")     # leaving the app on purpose is not a crash
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED and state == "play":
		pause()

func emit_noise(pos: Vector3, radius: float) -> void:
	if coop and not net.is_host:
		net.to_host("noise", [pos, radius])
	elif monster:
		monster.hear(pos, radius)

# ------------------------------------------------------------------ bottles and scares

func throw_bottle(from: Vector3, speed: Vector3) -> void:
	stats.thrown += 1
	audio.play("step1", -9.0, 2.1)
	Bottle.throw(self, from, speed)
	if coop:
		net.to_host("throw", [from, speed])

func bottle_smashed(at: Vector3, struck: Monster) -> void:
	audio.play_at("glass", at, 5.0, randf_range(0.92, 1.1), 36.0)
	if at.distance_to(player.global_position) < 3.5:
		buzz(40)
	if coop and not net.is_host:
		return
	if struck:
		struck.stagger(2.8)
	else:
		monster.lure(at)

## Runs on every device when the host (or the solo game) starts a scare.
func play_scare(kind: String, args: Array) -> void:
	match kind:
		"blackout":
			level.blackout(float(args[0]))
			audio.play("clang", -9.0, 0.45)
			audio.play("whisper", -11.0, 0.8)
			buzz(70)
		"whisper":
			audio.play_at("whisper", args[0], 4.0, randf_range(0.85, 1.1), 14.0)
		"knock":
			audio.play_at("knock", args[0], 7.0, randf_range(0.9, 1.05), 28.0)
		"slam":
			audio.play_at("clang", args[0], 5.0, 0.68, 30.0)
			if player.global_position.distance_to(args[0]) < 9.0:
				buzz(110)
				player.shake = maxf(player.shake, 0.35)

# ------------------------------------------------------------------ objectives

func take_pickup(id: int) -> void:
	if level.pickups.has(id) and level.pickups[id].kind == "bottle" and player.bottles >= Player.MAX_BOTTLES:
		hud.say(tr("لا تستطيع حمل أكثر من زجاجتين"), 2.5)
		return
	if coop:
		net.to_host("pickup", [id])      # the host decides who got it
	else:
		apply_pickup(id, 1, true)

func apply_pickup(id: int, by: int, mine: bool) -> void:
	var kind := level.remove_pickup(id, player.cam if mine else null)
	if kind == "":
		return
	if mine or kind == "fuse":
		audio.play("pickup", -5.0)
	var hunting := coop == null or net.is_host
	match kind:
		"bottle":
			if mine:
				player.bottles = mini(player.bottles + 1, Player.MAX_BOTTLES)
				hud.say(tr("زجاجة فارغة. ") + (tr("المس صورتها لترميها بعيداً وتشتّت انتباهه.") if use_touch else tr("اضغط G لترميها وتشتّت انتباهه.")), 4.5)
		"flashlight":
			player.give_torch()
			if mine:
				player.viewmodel.hold_back(0.45)
			hud.say(tr("المصباح اليدوي. ") + (tr("المس صورة المصباح لتشغيله وإطفائه.") if use_touch else tr("اضغط F لتشغيله وإطفائه.")), 5.0)
		"battery":
			if mine:
				player.battery = minf(player.battery + 0.45, 1.0)
				hud.say(tr("بطارية جديدة للمصباح"), 2.5)
		"fuse":
			carried += 1
			found += 1
			if not player.downed:
				hud.say((tr("فيوز (%d من 3)") if mine else tr("وجد زميلك فيوزاً (%d من 3)")) % found, 3.0)
			if found == 1:
				later(1.6, func() -> void:
					if hunting:
						monster.activate()
					if not player.downed:
						hud.say(tr("...لست وحدك هنا") if coop == null else tr("...لستم وحدكم هنا"), 4.0))
			elif hunting:
				var picker: Node3D = player if mine else coop.survivors.get(by)
				if picker:
					emit_noise(picker.global_position, 18.0)
	_update_objective()

func panel_prompt() -> String:
	if level.powered:
		return tr("الكهرباء تعمل")
	if carried > 0:
		return tr("تركيب الفيوز")
	return tr("لوحة الكهرباء — ينقصها %d فيوزات") % (3 - installed) if installed < 2 else tr("لوحة الكهرباء — ينقصها فيوز واحد")

func use_panel() -> void:
	if level.powered:
		return
	if carried == 0:
		audio.play("click", -4.0, 0.6)
		hud.say(tr("اللوحة فارغة. ابحث عن الفيوزات."), 3.0)
		return
	if coop:
		net.to_host("panel")
	else:
		apply_panel(installed + carried)

func apply_panel(total: int) -> void:
	total = mini(total, 3)
	if total <= installed:
		return
	while installed < total:
		level.panel_fuses[installed].visible = true
		level.panel_slots[installed].emission = Color(0.1, 1.0, 0.25)
		installed += 1
	carried = maxi(found - installed, 0)
	audio.play("clang", -6.0, 1.6)
	if installed >= 3 and not level.powered:
		level.set_powered()
		audio.play("power", -2.0)
		if coop == null or net.is_host:
			monster.enraged = true
			monster.activate()
			monster.hear(level.panel_fuses[0].global_position, 60.0)
		hud.say(tr("عادت الكهرباء! باب الخروج مفتوح الآن... اهربوا!") if coop else tr("عادت الكهرباء! باب الخروج مفتوح الآن... اهرب!"), 5.0)
	_update_objective()

func _update_objective() -> void:
	if hud == null or hud.objective == null:
		return
	var t := ""
	if player != null and not player.has_torch and coop == null and not level.powered:
		t = tr("خذ المصباح المضيء من الطاولة بجانب السرير")
	elif level.powered:
		t = tr("اهرب من باب الخروج")
	elif found == 0:
		t = tr("اعثر على 3 فيوزات (0/3)")
	elif found < 3:
		t = tr("اعثر على الفيوزات (%d/3)") % found
	else:
		t = tr("ركّب الفيوزات في لوحة الكهرباء آخر الممر")
	hud.objective.text = t

# ------------------------------------------------------------------ hints

var _lost_t := 0.0
var _lost_found := 0

## After a long time without progress, says roughly where the nearest fuse is.
func _hint(delta: float) -> void:
	if coop != null or level.powered:
		return
	var progress := found * 10 + (1 if player.has_torch else 0) + player.bottles
	if progress != _lost_found:
		_lost_found = progress
		_lost_t = 0.0
	_lost_t += delta
	if _lost_t < 150.0:
		return
	_lost_t = 0.0
	var line := hint_line()
	if line != "":
		hud.say(line, 7.0)

## Pause-menu hint. With an ad network present the player first watches one short ad of their own choice.
func ask_hint() -> void:
	if Ads.available() and not Ads.has_consent():
		hud.show_screen(tr("إعلان قصير مقابل التلميح"), tr("التلميح يظهر بعد مشاهدة إعلان قصير تختاره بنفسك.\nشبكة الإعلانات (Start.io) قد تستخدم بيانات جهازك لعرض الإعلان.\nيمكنك الرفض ومتابعة اللعب بدون أي إعلان."),
			[[tr("أوافق وأشاهد الإعلان"), func() -> void:
				Ads.set_consent(true)
				ask_hint()],
			[tr("لا أريد إعلانات"), _pause_screen]], 0.6)
		return
	hud.show_screen(tr("تلميح"), tr("جارٍ تجهيز الإعلان...") if Ads.available() else tr("جارٍ البحث عن أثر..."), [], 0.4)
	Ads.show_rewarded(self, func(ok: bool) -> void:
		if state != "pause":
			return
		if not ok:
			# no ad in stock (common for a new app or a small market): the player still gets the hint
			resume()
			hud.say(tr("لا يتوفر إعلان الآن، هذا التلميح مجاني") + "\n" + hint_line(), 7.0)
			return
		resume()
		hud.say(hint_line(), 7.0))

func _hint_toward(at: Vector3, what: String) -> String:
	var local := player.global_transform.affine_inverse() * at
	var way := tr("أمامك") if -local.z > absf(local.x) else (tr("خلفك") if local.z > absf(local.x) else (tr("على يمينك") if local.x > 0.0 else tr("على يسارك")))
	var floor_note := ""
	if absf(at.y - player.global_position.y) > 2.0:
		floor_note = tr(" في الطابق الآخر")
	return tr("تلميح: %s %s%s على بعد نحو %d متراً") % [what, way, floor_note, int(round(at.distance_to(player.global_position) / 2.0)) * 2]

func hint_line() -> String:
	if level.powered:
		return _hint_toward(level.exit_door.global_position, tr("باب الخروج"))
	if found >= 3:
		return _hint_toward(level.panel_fuses[0].global_position, tr("لوحة الكهرباء"))
	var best := Vector3.ZERO
	var d_best := INF
	for id in level.pickups:
		var e: Dictionary = level.pickups[id]
		if e.kind != "fuse":
			continue
		var at: Vector3 = (e.nodes[0] as Node3D).global_position
		var d := at.distance_to(player.global_position)
		if d < d_best:
			d_best = d
			best = at
	if d_best == INF:
		return ""
	return _hint_toward(best, tr("أقرب فيوز"))

# ------------------------------------------------------------------ tension, death, escape

func _process(delta: float) -> void:
	if not booted:
		return
	if _alive_frames <= 120:
		_alive_frames += 1
		if _alive_frames == 120:
			_mark("ok")
	if get_tree().paused:
		return
	_adapt_scale(delta)
	var danger := 0.0
	if monster.visible and (state == "play" or state == "note"):
		var d := monster.global_position.distance_to(player.global_position)
		danger = clampf(1.0 - (d - 1.5) / 10.0, 0.0, 1.0)
		if monster.state == Monster.State.CHASE:
			danger = maxf(danger, 0.65)
		else:
			danger *= 0.7
	_danger = move_toward(_danger, danger, delta * 0.8)
	if state in ["play", "note", "caught"] or (state == "pause" and coop):
		run_time += delta
	_chase_feel(delta)
	post.set_shader_parameter("danger", 0.85 if state == "caught" else _danger)
	if coop and coop.running and net.is_host:
		_script_events(delta)
		if scares and not test_mode:
			scares.update(delta)
	if state == "play":
		_hint(delta)
		if audio.heartbeat(_danger, delta) and _danger > 0.7:
			buzz(25)
		if coop == null:
			_script_events(delta)
			if scares and not test_mode:
				scares.update(delta)
		if player.global_position.z < -30.7 and not player.downed:
			if coop == null:
				win()
			elif not _escape_sent:
				_escape_sent = true
				net.to_host("escaped")
	elif state == "caught":
		_catch_scene(delta)

## Music and a jolt when the hunter charges somewhere close.
func _chase_feel(delta: float) -> void:
	var hot := state in ["play", "note", "pause"] and monster.visible and monster.state == Monster.State.CHASE \
		and not player.downed and monster.global_position.distance_to(player.global_position) < 17.0
	if hot and not chasing:
		if _quiet > 5.0:
			stats.chases += 1
			buzz(220)
	chasing = hot
	_quiet = 0.0 if hot else _quiet + delta
	audio.chase_music(hot, delta)

func _script_events(delta: float) -> void:
	var p := player.global_position
	if coop == null and not _glimpsed and found == 0 and player.has_torch and p.z < -5.0 and absf(p.x) < 1.6:
		_glimpsed = true
		monster.glimpse(Vector3(-4.0, 0, -16.5), Vector3(7.0, 0, -16.5))
		audio.play("sting", -13.0, 0.7)
	# if the player lingers after finding the torch, the hunt starts anyway
	if player.has_torch and monster.state == Monster.State.DORMANT and found == 0:
		_dormant_time += delta
		if _dormant_time > float(rules.dormant):
			monster.activate()

func caught() -> void:
	if state in ["caught", "over", "won"] or player.downed:
		return
	if coop:
		get_tree().paused = false
		hud.close_screen()
		hud.drop_note()
	state = "caught"
	_catch_t = 0.0
	player.frozen = true
	if player.hidden:
		player.leave_locker()
	player.velocity = Vector3.ZERO
	player.viewmodel.visible = false
	hud.touch.visible = false
	hud.in_game.visible = false
	audio.play("sting", 0.0, 1.15)
	buzz(650)
	var fwd := -player.cam.global_transform.basis.z
	fwd.y = 0
	var dir := (monster.global_position - player.global_position)
	dir.y = 0
	dir = dir.normalized() if dir.length() > 0.2 else fwd.normalized()
	monster.global_position = player.global_position + dir * 0.82
	monster.global_position.y = -0.24
	monster.rotation.y = atan2(-dir.x, -dir.z)
	player.torch_enabled = player.has_torch
	player.battery = maxf(player.battery, 0.6)

func _catch_scene(delta: float) -> void:
	_catch_t += delta
	var cam := player.cam
	# keep the face itself at a fixed, shrinking distance in front of the eyes
	var face := monster.model.face_position()
	var flat := monster.global_position - player.global_position
	flat.y = 0
	flat = flat.normalized()
	var wanted := cam.global_position + flat * lerpf(0.74, 0.56, clampf(_catch_t / 1.7, 0.0, 1.0)) + Vector3(0, 0.03, 0)
	monster.global_position += (wanted - face) * minf(delta * 14.0, 1.0)
	var d := monster.model.face_position() + Vector3(0, -0.05, 0) - cam.global_position
	var k := minf(delta * 11.0, 1.0)
	cam.global_rotation = Vector3(lerp_angle(cam.global_rotation.x, atan2(d.y, Vector2(d.x, d.z).length()), k),
		lerp_angle(cam.global_rotation.y, atan2(-d.x, -d.z), k), sin(_catch_t * 47.0) * 0.035)
	cam.fov = lerpf(cam.fov, 58.0, minf(delta * 3.0, 1.0))
	player.torch.visible = player.has_torch and fmod(_catch_t * 11.0, 1.0) > 0.18
	if _catch_t > 1.7 and coop:
		_go_down()
	elif _catch_t > 1.7:
		state = "over"
		hud.fade.color = Color(0, 0, 0, 1)
		release_mouse()
		hud.show_screen(tr("أمسك بك"), tr("انحنِ لتتسلل، واحبس نفسك في الخزانة، وشتّته بالزجاجات.\n\nالمستوى: %s   ·   صمدت: %s   ·   الفيوزات: %d من 3") % [Rules.name_of(round_level), clock(run_time), found],
			[[tr("حاول مجدداً"), restart], [tr("القائمة الرئيسية"), to_menu]], 1.0, Color(0.75, 0.08, 0.05))
		hud.fade.color = Color(0, 0, 0, 0)

func win() -> void:
	state = "won"
	monster.vanish()
	player.frozen = true
	player.viewmodel.visible = false
	hud.touch.visible = false
	hud.in_game.visible = false
	release_mouse()
	var record := record_time()
	var text := tr("خرجت إلى الليل... لكن باب الغرفة ١٣ ما زال مفتوحاً.\n\nالمستوى: %s   ·   وقتك: %s\n") % [Rules.name_of(round_level), clock(run_time)]
	text += tr("رقم قياسي جديد!") if record else tr("أفضل وقت لك: %s") % clock(best[round_level])
	text += "\n" + _stats_line()
	hud.show_screen(tr("نجوت"), text, [[tr("العب من جديد"), restart], [tr("القائمة الرئيسية"), to_menu]], 0.86)

func _stats_line() -> String:
	return tr("مرات المطاردة: %d   ·   مرات الاختباء: %d   ·   زجاجات رميتها: %d") % [stats.chases, stats.hides, stats.thrown]

## Keeps the fastest solo escape of each difficulty. True when this one beats it.
func record_time() -> bool:
	if best.has(round_level) and best[round_level] <= run_time:
		return false
	best[round_level] = run_time
	_save_settings()
	return true
