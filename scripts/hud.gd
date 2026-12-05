class_name Hud
extends CanvasLayer
## All 2D interface (Arabic).

const GOLD := Color(0.86, 0.76, 0.56)
const INK := Color(0.86, 0.85, 0.8)

var game: Node
var root: Control
var in_game: Control
var objective: Label
var prompt: Label
var message: Label
var dot: ColorRect
var fps: Label
var battery_bar: ProgressBar
var stamina_bar: ProgressBar
var battery_box: Control
var noise_bar: ProgressBar
var screen: Control
var note: Control
var fade: ColorRect
var touch: TouchControls
var bold: Font
var _msg_t := 0.0
var _obj_t := 0.0
var _obj_text := ""

func setup(game_ref: Node) -> void:
	game = game_ref
	bold = Face.bold()
	root = _full(Control.new(), self)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	in_game = _full(Control.new(), root)
	in_game.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective = _label(in_game, 21, INK, Control.PRESET_TOP_WIDE, Vector4(30, 24, -135, 90))
	objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prompt = _label(in_game, 27, Color(1.0, 0.88, 0.62), Control.PRESET_CENTER, Vector4(-450, 55, 450, 100))
	message = _label(in_game, 24, INK, Control.PRESET_CENTER_BOTTOM, Vector4(-500, -190, 500, -110))
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fps = _label(root, 17, Color(0.55, 0.95, 0.55), Control.PRESET_TOP_LEFT, Vector4(30, 78, 260, 104))
	fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	fps.text_direction = Control.TEXT_DIRECTION_LTR
	bold = Face.bold()
	prompt.add_theme_font_override("font", bold)
	prompt.add_theme_constant_override("outline_size", 8)
	dot = ColorRect.new()
	dot.color = Color(1, 1, 1, 0.3)
	in_game.add_child(dot)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dot.offset_left = -2
	dot.offset_top = -2
	dot.offset_right = 2
	dot.offset_bottom = 2
	battery_box = Control.new()
	in_game.add_child(battery_box)
	battery_box.position = Vector2(30, 28)
	var bl := _label(battery_box, 15, INK, Control.PRESET_TOP_LEFT, Vector4(0, -4, 200, 20))
	bl.text = tr("البطارية")
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	battery_bar = _bar(battery_box, Vector2(0, 24), GOLD)
	stamina_bar = _bar(in_game, Vector2.ZERO, Color(0.8, 0.82, 0.82, 0.5))
	stamina_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	stamina_bar.offset_left = -90
	stamina_bar.offset_right = 90
	stamina_bar.offset_top = -26
	stamina_bar.offset_bottom = -23
	noise_bar = _bar(in_game, Vector2(30, 66), Color(1.0, 0.55, 0.25, 0.8))
	noise_bar.size = Vector2(120, 5)
	noise_bar.visible = false
	touch = TouchControls.new()
	touch.game = game
	root.add_child(touch)
	touch.visible = false
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(fade, root)

func _full(c: Control, parent: Node) -> Control:
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

func _label(parent: Node, size: int, color: Color, preset: int, off: Vector4) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.set_anchors_preset(preset)
	l.offset_left = off.x
	l.offset_top = off.y
	l.offset_right = off.z
	l.offset_bottom = off.w
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	return l

func _bar(parent: Control, pos: Vector2, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.001
	parent.add_child(b)
	b.position = pos
	b.size = Vector2(190, 7)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color * Color(1, 1, 1, 0.85)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b

func say(text: String, seconds := 4.0) -> void:
	message.text = text
	_msg_t = seconds

func _process(delta: float) -> void:
	_msg_t -= delta
	fps.visible = game.show_fps
	if fps.visible:
		fps.text = "%d FPS" % Engine.get_frames_per_second()
	message.modulate.a = clampf(_msg_t, 0.0, 1.0)
	if objective.text != _obj_text:
		_obj_text = objective.text
		_obj_t = 7.0
	if game.state == "play":
		_obj_t -= delta
	objective.modulate.a = clampf(_obj_t, 0.0, 1.0) * 0.85
	var p: Player = game.player
	if p == null:
		return
	battery_box.visible = p.has_torch and p.battery < 0.3
	battery_bar.value = p.battery
	stamina_bar.value = p.stamina
	stamina_bar.visible = p.stamina < 0.995
	noise_bar.value = p.noise
	noise_bar.visible = p.noise > 0.12 and game.state == "play"
	var t := ""
	if game.state == "play":
		if p.hidden:
			t = tr("[E] الخروج من الخزانة     [مسافة] حبس النفس  %d%%") % roundi(p.breath * 100.0)
		elif p.target:
			t = "[E]  " + p.target.get_prompt()
	prompt.text = "" if touch.visible else t      # on phones the hand says it
	dot.scale = Vector2.ONE * (2.0 if p.target else 1.0)
	dot.visible = not p.hidden and not (touch.visible and p.target != null)

## A soft dark band that fades out at both ends, no frames.
func _band(color: Color) -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	g.colors = PackedColorArray([Color(color, 0.0), color, color, Color(color, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 4
	var box := StyleBoxTexture.new()
	box.texture = t
	box.set_content_margin_all(8)
	return box

func _button(parent: Node, text: String, cb: Callable, primary := false, row := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(520, 60)
	b.add_theme_font_size_override("font_size", 28 if primary else 26)
	b.add_theme_color_override("font_color", Color(1.0, 0.97, 0.92) if primary else Color(0.86, 0.85, 0.82))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color(0.9, 0.89, 0.86))
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_stylebox_override("normal", _band(Color(0.2, 0.015, 0.01, 0.75) if primary else Color(0, 0, 0, 0.5)))
	b.add_theme_stylebox_override("hover", _band(Color(0.34, 0.03, 0.02, 0.8)))
	b.add_theme_stylebox_override("pressed", _band(Color(0.55, 0.05, 0.03, 0.92)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if row and text.contains(":"):
		_setting_row(b, text)
		b.add_theme_stylebox_override("normal", _row_style(Color(0, 0, 0, 0.38)))
		b.add_theme_stylebox_override("hover", _row_style(Color(0.3, 0.03, 0.02, 0.6)))
		b.add_theme_stylebox_override("pressed", _row_style(Color(0.5, 0.05, 0.03, 0.8)))
	b.pressed.connect(func() -> void:
		game.audio.play("click", -8.0)
		cb.call())
	parent.add_child(b)
	return b

## "Name: value" becomes a row: the name on one side, the value in gold on the other.
func _setting_row(b: Button, text: String) -> void:
	var at := text.find(":")
	var arabic := TranslationServer.get_locale() == "ar"
	var name := Label.new()
	name.text = text.substr(0, at).strip_edges()
	var value := Label.new()
	value.text = text.substr(at + 1).strip_edges()
	for l in [name, value]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 25)
	name.add_theme_color_override("font_color", Color(0.82, 0.81, 0.78))
	value.add_theme_color_override("font_color", Color(0.93, 0.78, 0.5))
	value.add_theme_font_override("font", Face.bold())
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if arabic else HORIZONTAL_ALIGNMENT_LEFT
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if arabic else HORIZONTAL_ALIGNMENT_RIGHT
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 24)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 22          # sideways margin only: a top margin pushed the text below its own button
	box.offset_right = -22
	box.offset_top = 0
	box.offset_bottom = 0
	if arabic:
		box.add_child(value)
		box.add_child(name)
	else:
		box.add_child(name)
		box.add_child(value)
	b.text = ""
	b.custom_minimum_size = Vector2(660, 62)
	b.add_child(box)

func _row_style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_width_bottom = 1
	s.border_color = Color(1, 1, 1, 0.09)
	s.content_margin_left = 22
	s.content_margin_right = 22
	return s

## Text box for typing a room address.
func ip_field(start: String) -> LineEdit:
	var f := LineEdit.new()
	f.text = start
	f.caret_column = start.length()
	f.custom_minimum_size = Vector2(440, 60)
	f.max_length = 15
	f.alignment = HORIZONTAL_ALIGNMENT_CENTER
	f.text_direction = Control.TEXT_DIRECTION_LTR
	f.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	f.add_theme_font_size_override("font_size", 30)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.6)
	box.border_color = Color(0.85, 0.82, 0.74, 0.8)
	box.border_width_bottom = 2
	f.add_theme_stylebox_override("normal", box)
	f.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	return f

## A wide loading bar with a line of text under it, for the screen's `extra` slot.
func loading_bar(fraction: float, text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var b := ProgressBar.new()
	b.show_percentage = false
	b.max_value = 1.0
	b.value = clampf(fraction, 0.0, 1.0)
	b.custom_minimum_size = Vector2(440, 18)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.set_corner_radius_all(9)
	bg.set_border_width_all(1)
	bg.border_color = Color(1, 1, 1, 0.25)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.9, 0.72, 0.35)
	fg.set_corner_radius_all(9)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	box.add_child(b)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 19)
	l.add_theme_color_override("font_color", INK)
	box.add_child(l)
	return box

func close_screen() -> void:
	if screen:
		screen.queue_free()
		screen = null

## Darkens the corners of a menu so the text sits in a pool of light.
func _vignette() -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.85)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## A thin line that fades out at both ends, under a title.
func _rule(color: Color) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(color, 0.0), Color(0.62, 0.08, 0.05, 0.95), Color(color, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 320
	tex.height = 2
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(320, 3)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Full screen menu. buttons: Array of [text, callable]
func show_screen(title: String, subtitle: String, buttons: Array, dim := 0.55, title_color := GOLD, extra: Control = null) -> void:
	close_screen()
	screen = _full(Control.new(), root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, dim)
	_full(bg, screen)
	_full(_vignette(), screen)
	var center := CenterContainer.new()
	_full(center, screen)
	if extra:
		center.anchor_bottom = 0.62     # stay above the phone keyboard
	var v := VBoxContainer.new()
	var crowded := buttons.size() > 5
	var packed := buttons.size() > 7
	v.add_theme_constant_override("separation", 2 if packed else (5 if crowded else 10))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", bold)
	t.add_theme_font_size_override("font_size", 40 if packed else 56)
	t.add_theme_color_override("font_color", title_color)
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	t.add_theme_constant_override("outline_size", 12)
	v.add_child(t)
	v.add_child(_rule(title_color))
	var s := Label.new()
	s.text = subtitle
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_font_size_override("font_size", 21)
	s.add_theme_color_override("font_color", INK)
	s.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	s.add_theme_constant_override("outline_size", 6)
	v.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	if extra:
		extra.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(extra)
	for i in buttons.size():
		var b := _button(v, buttons[i][0], buttons[i][1], i == 0 and title != tr("الإعدادات"), title == tr("الإعدادات"))
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if packed:
			b.custom_minimum_size.y = 44 if buttons[i][0].contains(":") else 50     # the list must fit a short phone screen
		elif crowded:
			b.custom_minimum_size.y = 52
	root.move_child(fade, -1)

## The evacuation plan from the corridor wall, with "you are here".
func show_map(buttons: Array) -> void:
	close_screen()
	screen = _full(Control.new(), root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.82)
	_full(bg, screen)
	var view := MapView.new()
	view.game = game
	_full(view, screen)
	for entry in buttons:
		var b := _button(screen, entry[0], entry[1])
		b.custom_minimum_size = Vector2(300, 52)
		b.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		b.offset_left = -150
		b.offset_right = 150
		b.offset_top = -62
		b.offset_bottom = -10
	root.move_child(fade, -1)

## Small grey line at the bottom of the current screen.
func footer(text: String) -> void:
	var l := _label(screen, 14, Color(0.6, 0.6, 0.58), Control.PRESET_BOTTOM_WIDE, Vector4(10, -30 - 17 * text.count("\n"), -10, -8))
	l.text = text

func show_note(title: String, body: String) -> void:
	game.state = "note"
	touch.reset()
	note = _full(Control.new(), root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.7)
	_full(bg, note)
	var center := CenterContainer.new()
	_full(center, note)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.74, 0.68, 0.52)
	style.set_content_margin_all(34)
	style.shadow_size = 24
	style.shadow_color = Color(0, 0, 0, 0.7)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	panel.add_child(v)
	for pair in [[title, 28], [body, 21]]:
		var l := Label.new()
		l.text = pair[0]
		l.custom_minimum_size.x = 600
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var arabic := TranslationServer.get_locale() == "ar"
		l.text_direction = Control.TEXT_DIRECTION_RTL if arabic else Control.TEXT_DIRECTION_LTR
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if arabic else HORIZONTAL_ALIGNMENT_LEFT
		l.add_theme_font_size_override("font_size", pair[1])
		l.add_theme_color_override("font_color", Color(0.09, 0.06, 0.04))
		v.add_child(l)
	var b := _button(v, tr("إغلاق"), close_note, true)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	game.release_mouse()

## Removes an open note without touching the game state.
func drop_note() -> void:
	if note:
		note.queue_free()
		note = null

func close_note() -> void:
	if note:
		note.queue_free()
		note = null
		game.resume()
