extends Node
## Game flow: menu, objectives, win / lose, graphics settings.

const SETTINGS := "user://settings.cfg"
## 0 is tuned for Snapdragon 680 class phones (Adreno 610).
enum { PERF, LOW, MEDIUM, HIGH }
const QUALITY_NAMES := ["أداء (سناب 680)", "منخفضة", "متوسطة", "عالية"]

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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	test_mode = not args.is_empty()
	use_touch = DisplayServer.is_touchscreen_available() or "--touch" in args
	quality = default_quality(RenderingServer.get_video_adapter_name(), OS.has_feature("mobile"))
	show_fps = quality == PERF
	_load_settings()
	if not test_mode:
		var previous := FileAccess.get_file_as_string(BOOT_MARK)
		if previous != "" and previous != "ok":
			crashed_at = previous
			quality = PERF
	var loading := _loading_screen()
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
	if skip_menu:
		skip_menu = false
		start()
	else:
		show_menu()
	for a in args:
		if a.begins_with("--run="):
			var script: GDScript = load("res://tests/%s.gd" % a.trim_prefix("--run="))
			var node: Node = script.new()
			node.set("game", self)
			add_child(node)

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
	l.text = "جارٍ التحميل..."
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(0.86, 0.76, 0.56))
	layer.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer

## One line that tells which build and graphics chip are running (handy in bug reports).
func device_line() -> String:
	return "v%s  ·  %s  ·  %s" % [ProjectSettings.get_setting("application/config/version", "?"),
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()]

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
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_HARD,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][quality])
	vp.positional_shadow_atlas_size = [1024, 2048, 2048, 4096][quality]
	# a steady 30 fps feels better than an unsteady higher rate, and keeps the phone cool
	Engine.max_fps = 30 if perf and mobile else 0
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
		sens = c.get_value("game", "sensitivity", sens)
		brightness = clampi(c.get_value("game", "brightness", brightness), 0, 2)

func _save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("game", "preset", quality)
	c.set_value("game", "fps", show_fps)
	c.set_value("game", "sensitivity", sens)
	c.set_value("game", "brightness", brightness)
	c.save(SETTINGS)

func _settings_buttons(refresh: Callable) -> Array:
	var sens_name := "منخفضة" if sens < 0.8 else ("عالية" if sens > 1.2 else "عادية")
	return [["السطوع: " + ["مظلم", "عادي", "ساطع"][brightness], func() -> void:
			brightness = (brightness + 1) % 3
			env.tonemap_exposure = _exposure()
			_save_settings()
			refresh.call()],
		["جودة الرسوم: " + QUALITY_NAMES[quality], func() -> void:
			quality = (quality + 1) % QUALITY_NAMES.size()
			apply_quality()
			_save_settings()
			refresh.call()],
		["عداد الإطارات: " + ("ظاهر" if show_fps else "مخفي"), func() -> void:
			show_fps = not show_fps
			_save_settings()
			refresh.call()],
		["حساسية النظر: " + sens_name, func() -> void:
			sens = 1.0 if sens < 0.8 else (0.6 if sens > 1.2 else 1.5)
			player.sensitivity = sens
			_save_settings()
			refresh.call()]]

func show_menu() -> void:
	state = "menu"
	hud.in_game.visible = false
	hud.touch.visible = false
	player.position = Vector3(0.25, 0.02, 1.1)
	player.yaw = 0.03
	player.pitch = -0.04
	player.rotation.y = player.yaw
	player.cam.rotation.x = player.pitch
	var buttons: Array = [["ابدأ اللعب", func() -> void:
		player.position = Vector3(0, 0.02, 6.6)
		player.yaw = 0.0
		player.pitch = -0.05
		start()]]
	buttons.append_array(_settings_buttons(show_menu))
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		buttons.append(["خروج", func() -> void: get_tree().quit()])
	var subtitle := "مستشفى مهجور... وشيء ما زال فيه\nيُفضَّل استخدام سماعات الرأس"
	if crashed_at != "":
		subtitle = "توقفت اللعبة في المرة السابقة عند: %s\nشُغّلت الآن بأخف رسوم" % crashed_at
	hud.show_screen("المناوبة الأخيرة", subtitle, buttons, 0.34)
	hud.footer(device_line())

func start() -> void:
	hud.close_screen()
	hud.in_game.visible = true
	hud.touch.visible = use_touch
	state = "play"
	capture_mouse()
	hud.fade.color = Color(0, 0, 0, 1)
	create_tween().tween_property(hud.fade, "color:a", 0.0, 2.5)
	hud.say("استيقظتَ في الغرفة ١٣... المكان مظلم. ابحث حولك.", 6.0)

func capture_mouse() -> void:
	if not use_touch and not test_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func pause() -> void:
	if state != "play":
		return
	state = "pause"
	hud.touch.reset()
	get_tree().paused = true
	release_mouse()
	_pause_screen()

func _pause_screen() -> void:
	var buttons: Array = [["متابعة", resume]]
	buttons.append_array(_settings_buttons(_pause_screen))
	buttons.append(["إعادة من البداية", restart])
	hud.show_screen("استراحة", "الحركة: WASD    الجري: Shift    التفاعل: E    المصباح: F" if not use_touch else "الإبهام الأيسر للحركة، والأيمن للنظر", buttons, 0.72)

func resume() -> void:
	get_tree().paused = false
	hud.close_screen()
	state = "play"
	capture_mouse()

func restart() -> void:
	get_tree().paused = false
	skip_menu = true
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
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or (what == NOTIFICATION_APPLICATION_PAUSED):
		if state == "play":
			pause()

func emit_noise(pos: Vector3, radius: float) -> void:
	if monster:
		monster.hear(pos, radius)

# ------------------------------------------------------------------ objectives

func collect(kind: String) -> void:
	audio.play("pickup", -5.0)
	match kind:
		"flashlight":
			player.give_torch()
			hud.say("المصباح اليدوي. " + ("زر «ضوء» لتشغيله وإطفائه." if use_touch else "اضغط F لتشغيله وإطفائه."), 5.0)
		"battery":
			player.battery = minf(player.battery + 0.45, 1.0)
			hud.say("بطارية جديدة للمصباح", 2.5)
		"fuse":
			carried += 1
			found += 1
			hud.say("فيوز (%d من 3)" % found, 3.0)
			if found == 1:
				get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
					monster.activate()
					hud.say("...لست وحدك هنا", 4.0))
			else:
				emit_noise(player.global_position, 18.0)
	_update_objective()

func panel_prompt() -> String:
	if level.powered:
		return "الكهرباء تعمل"
	if carried > 0:
		return "تركيب الفيوز"
	return "لوحة الكهرباء — ينقصها %d فيوزات" % (3 - installed) if installed < 2 else "لوحة الكهرباء — ينقصها فيوز واحد"

func use_panel() -> void:
	if level.powered:
		return
	if carried == 0:
		audio.play("click", -4.0, 0.6)
		hud.say("اللوحة فارغة. ابحث عن الفيوزات.", 3.0)
		return
	while carried > 0:
		level.panel_fuses[installed].visible = true
		level.panel_slots[installed].emission = Color(0.1, 1.0, 0.25)
		installed += 1
		carried -= 1
	audio.play("clang", -6.0, 1.6)
	if installed >= 3:
		level.set_powered()
		audio.play("power", -2.0)
		monster.enraged = true
		monster.activate()
		emit_noise(player.global_position, 60.0)
		hud.say("عادت الكهرباء! باب الخروج مفتوح الآن... اهرب!", 5.0)
	_update_objective()

func _update_objective() -> void:
	if hud == null or hud.objective == null:
		return
	var t := ""
	if level.powered:
		t = "اهرب من باب الخروج"
	elif found == 0:
		t = "اعثر على 3 فيوزات (0/3)"
	elif found < 3:
		t = "اعثر على الفيوزات (%d/3)" % found
	else:
		t = "ركّب الفيوزات في لوحة الكهرباء آخر الممر"
	hud.objective.text = t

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
	var danger := 0.0
	if monster.visible and (state == "play" or state == "note"):
		var d := monster.global_position.distance_to(player.global_position)
		danger = clampf(1.0 - (d - 1.5) / 10.0, 0.0, 1.0)
		if monster.state == Monster.State.CHASE:
			danger = maxf(danger, 0.65)
		else:
			danger *= 0.7
	_danger = move_toward(_danger, danger, delta * 0.8)
	post.set_shader_parameter("danger", 0.85 if state == "caught" else _danger)
	if state == "play":
		audio.heartbeat(_danger, delta)
		_script_events(delta)
		if player.global_position.z < -30.7:
			win()
	elif state == "caught":
		_catch_scene(delta)

func _script_events(delta: float) -> void:
	var p := player.global_position
	if not _glimpsed and found == 0 and player.has_torch and p.z < -5.0 and absf(p.x) < 1.6:
		_glimpsed = true
		monster.glimpse(Vector3(-4.0, 0, -16.5), Vector3(7.0, 0, -16.5))
		audio.play("sting", -13.0, 0.7)
	# if the player lingers after finding the torch, the hunt starts anyway
	if player.has_torch and monster.state == Monster.State.DORMANT and found == 0:
		_dormant_time += delta
		if _dormant_time > 150.0:
			monster.activate()

func caught() -> void:
	state = "caught"
	_catch_t = 0.0
	player.frozen = true
	if player.hidden:
		player.leave_locker()
	player.velocity = Vector3.ZERO
	hud.touch.visible = false
	hud.in_game.visible = false
	audio.play("sting", 0.0, 1.15)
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
	if _catch_t > 1.7:
		state = "over"
		hud.fade.color = Color(0, 0, 0, 1)
		release_mouse()
		hud.show_screen("أمسك بك", "حاول مرة أخرى. استمع إلى أنفاسه، واستخدم الخزائن.",
			[["حاول مجدداً", restart]], 1.0, Color(0.75, 0.08, 0.05))
		hud.fade.color = Color(0, 0, 0, 0)

func win() -> void:
	state = "won"
	monster.vanish()
	player.frozen = true
	hud.touch.visible = false
	hud.in_game.visible = false
	release_mouse()
	hud.show_screen("نجوت", "خرجت إلى الليل... لكن باب الغرفة ١٣ ما زال مفتوحاً.",
		[["العب من جديد", restart]], 0.86)
