class_name TouchControls
extends Control
## Phone controls that stay out of the picture: the walking stick only shows under the thumb,
## a small hand marks what can be touched, and the torch is a picture of the torch itself.

var game: Node
var stick_id := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var look_id := -1
var running := false
var breath_id := -1           # the finger that is holding the breath
const R := 100.0
const RUN_AT := 1.55          # push the thumb this far past the ring to run
const TORCH_WIDTH := 150.0
const ART := "res://assets/ui/touch/"
const ART_SCALE := 2.0
const BAR := 96.0
var _strength := 1.0
var _layer: Control           # everything shown, hidden as one outside play
var _used := {}               # what refresh() has placed this frame
var pieces := {}              # name -> the picture of it
var _breath_text: Label
var _breath_back: ColorRect
var _breath_air: ColorRect
var _hand_at := Vector2.ZERO
var _hand_alpha := 0.0
var _tap := {}                # finger -> where and when it touched the hand

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

## How far the right-hand controls must move in to stay clear of a notch or camera island.
static func right_inset(safe: Rect2i, window: Vector2i, view_width: float) -> float:
	if window.x <= 0 or safe.size.x <= 0:
		return 0.0
	var lost := maxf(window.x - safe.end.x, 0.0)
	return clampf(lost * view_width / window.x - 12.0, 0.0, 140.0)

func _inset() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	return right_inset(DisplayServer.get_display_safe_area(), DisplayServer.window_get_size(), get_viewport_rect().size.x)

## Everything that can be tapped: name -> [centre, radius].
func _buttons() -> Dictionary:
	var s := get_viewport_rect().size
	var me: Player = game.player
	var edge := s.x - _inset()
	var d := {"pause": [Vector2(edge - 58, 52), 42.0]}
	if me.downed:
		return d
	if me.hidden:
		d["breath"] = [Vector2(edge - 150, s.y * 0.74), 82.0]
	else:
		d["crouch"] = [Vector2(edge - 250, s.y - 82), 48.0]
	if me.has_torch and not me.hidden:      # no light from inside a locker
		d["torch"] = [Vector2(edge - 112, s.y * 0.47), 74.0]
	if me.bottles > 0 and not me.hidden:
		d["bottle"] = [Vector2(edge - 96, s.y * 0.76), 58.0]
	if me.hidden or me.target:
		d["use"] = [_hand_spot(), 66.0]
	return d

## Where the hand sits: on the thing itself, kept near the middle of the screen.
func _hand_spot() -> Vector2:
	var s := get_viewport_rect().size
	var me: Player = game.player
	if me.hidden or me.target == null:
		return Vector2(s.x * 0.5, s.y * 0.72)
	var at := me.target.global_position
	if me.target.has_meta("door"):
		at = (me.target.get_meta("door") as Door).hand_point()
	var middle := s * 0.5
	if me.cam.is_position_behind(at):
		return middle
	var p := me.cam.unproject_position(at)
	return middle + Vector2(clampf(p.x - middle.x, -230.0, 230.0), clampf(p.y - middle.y, -150.0, 170.0))

func reset() -> void:
	stick_id = -1
	look_id = -1
	running = false
	_tap = {}
	breath_id = -1
	if game and game.player:
		game.player.touch_breath = false
		game.player.touch_move = Vector2.ZERO
		game.player.touch_run = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		reset()

func _input(event: InputEvent) -> void:
	if not visible or game.state != "play":
		if event is InputEventScreenTouch and not event.pressed:
			_release(event.index)
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			var buttons := _buttons()
			for key in ["pause", "torch", "crouch"]:
				if buttons.has(key) and p.distance_to(buttons[key][0]) < buttons[key][1]:
					match key:
						"torch": game.player.toggle_torch()
						"crouch": game.player.toggle_crouch()
						_: game.pause()
					return
			if buttons.has("breath") and p.distance_to(buttons["breath"][0]) < buttons["breath"][1]:
				breath_id = event.index      # held for as long as the finger stays down
				game.player.touch_breath = true
				return
			# a short tap on the hand uses it (or on the bottle throws it);
			# dragging from there still looks around
			var on_item := ""
			for key in ["use", "bottle"]:
				if on_item == "" and buttons.has(key) and p.distance_to(buttons[key][0]) < buttons[key][1]:
					on_item = key
			if on_item != "":
				_tap[event.index] = [p, Time.get_ticks_msec(), on_item]
			if on_item == "" and p.x < get_viewport_rect().size.x * 0.45 and stick_id < 0:
				stick_id = event.index
				stick_origin = p
				stick_pos = p
			elif look_id < 0:
				look_id = event.index
		else:
			if _tap.has(event.index):
				var start: Array = _tap[event.index]
				_tap.erase(event.index)
				if p.distance_to(start[0]) < 30.0 and Time.get_ticks_msec() - int(start[1]) < 700:
					if start[2] == "bottle":
						game.player.throw_bottle()
					else:
						game.player.interact()
			_release(event.index)
	elif event is InputEventScreenDrag:
		if event.index == stick_id:
			var raw: Vector2 = event.position - stick_origin
			stick_pos = stick_origin + raw.limit_length(R)
			var v := (stick_pos - stick_origin) / R
			game.player.touch_move = v if v.length() > 0.15 else Vector2.ZERO
			running = raw.length() > R * RUN_AT and raw.y < -absf(raw.x) * 0.5
			game.player.touch_run = running
		elif event.index == look_id:
			game.player.look_delta += event.relative * 0.0052

func _release(finger: int) -> void:
	_tap.erase(finger)
	if finger == stick_id:
		stick_id = -1
		running = false
		game.player.touch_move = Vector2.ZERO
		game.player.touch_run = false
	if finger == look_id:
		look_id = -1
	if finger == breath_id:
		breath_id = -1
		game.player.touch_breath = false

# The controls are ordinary pictures, one rectangle each, like the menus. Nothing here is
# drawn with circles, arcs or lines: on the player's phone none of that showed up.

## Makes every picture once; later ones lie on top.
func _build() -> void:
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for key in ["stick_base", "stick_knob", "run"]:
		_picture(key, ART + key + ".png")
	_picture("beam", ART + "beam.png")
	_picture("torch_disc", ART + "disc_torch.png")
	_picture("torch", "res://assets/ui/flashlight.png", Vector2(TORCH_WIDTH, 0))
	_picture("bottle", "res://assets/ui/bottle.png", Vector2(0, 96))
	for i in Player.MAX_BOTTLES:
		_picture("dot%d" % i, ART + "dot.png")
	_picture("crouch", ART + "crouch.png")
	_picture("breath", ART + "breath.png")
	_breath_back = _bar(Color(1, 1, 1, 0.16))
	_breath_air = _bar(Color.WHITE)
	_breath_text = Label.new()
	_breath_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breath_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_breath_text.size = Vector2(150, 24)
	_breath_text.add_theme_font_override("font", load("res://assets/fonts/DejaVuSans-Bold.ttf"))
	_breath_text.add_theme_font_size_override("font_size", 16)
	_layer.add_child(_breath_text)
	_picture("hand_disc", ART + "disc_hand.png")
	_picture("hand", "res://assets/ui/hand.png", Vector2(66, 0))
	_picture("pause", ART + "pause.png")
	_hide_all()

## `shown` is the size on screen; a zero side follows the picture's shape. Without it the
## file is one of the baked ones, made at twice its size on screen.
func _picture(key: String, path: String, shown := Vector2.ZERO) -> void:
	var art: Texture2D = load(path)
	if art == null:
		push_error("touch controls: missing picture " + path)
		return
	var full := Vector2(art.get_size())
	if shown == Vector2.ZERO:
		shown = full / ART_SCALE
	elif shown.x == 0.0:
		shown.x = shown.y * full.x / full.y
	elif shown.y == 0.0:
		shown.y = shown.x * full.y / full.x
	var r := TextureRect.new()
	r.texture = art
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = shown
	_layer.add_child(r)
	pieces[key] = r

func _bar(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(BAR, 5)
	_layer.add_child(r)
	return r

func _hide_all() -> void:
	for c in _layer.get_children():
		(c as CanvasItem).visible = false

## Shows one picture with its middle at `at`.
func _put(key: String, at: Vector2, alpha: float) -> void:
	var r: TextureRect = pieces.get(key)
	if r == null:
		return
	_used[r] = true
	r.position = at - r.size * 0.5
	r.modulate = Color(1, 1, 1, clampf(alpha, 0.0, 1.0))
	r.visible = true

## How many controls are on screen now (told in the pause menu, to help with bug reports).
func shown_count() -> int:
	var n := 0
	for key in ["pause", "torch", "bottle", "crouch", "breath", "hand"]:
		if pieces.has(key) and pieces[key].visible:
			n += 1
	return n

func _process(delta: float) -> void:
	if not visible:
		return
	if game.state == "play":
		var shown: bool = not game.player.downed and (game.player.hidden or game.player.target != null)
		if shown:
			var spot := _hand_spot()
			_hand_at = spot if _hand_alpha <= 0.0 else _hand_at.lerp(spot, minf(delta * 14.0, 1.0))
		_hand_alpha = move_toward(_hand_alpha, 1.0 if shown else 0.0, delta * 7.0)
	refresh()

## Puts every picture where it belongs for this moment.
func refresh() -> void:
	_layer.visible = game.state == "play"
	if not _layer.visible:
		return
	_used.clear()
	var buttons := _buttons()
	var me: Player = game.player
	_strength = float(game.BUTTON_LOOKS[game.button_look][1])
	if stick_id >= 0 and not me.downed:
		_put("stick_base", stick_origin, _strength)
		_put("stick_knob", stick_pos, _strength * (1.5 if running else 1.0))
		if running:
			_put("run", stick_origin + Vector2(0, -R - 24), _strength)
	if buttons.has("torch"):
		_show_torch(buttons["torch"][0])
	if buttons.has("bottle"):
		var at: Vector2 = buttons["bottle"][0]
		_put("bottle", at, _a(0.75 if me.can_throw() else 0.35))
		for i in me.bottles:
			_put("dot%d" % i, at + Vector2((i - (me.bottles - 1) * 0.5) * 13.0, 58), _a(0.65))
	if buttons.has("crouch"):
		_show_crouch(buttons["crouch"][0])
	if buttons.has("breath"):
		_show_breath(buttons["breath"][0])
	if _hand_alpha > 0.0:
		_put("hand_disc", _hand_at, _hand_alpha)      # so it reads against pale walls too
		_put("hand", _hand_at, _hand_alpha)
	_put("pause", buttons["pause"][0], _strength)
	for c in _layer.get_children():      # what was not placed this frame goes away
		if not _used.has(c) and c.visible:
			c.visible = false

## Two chevrons: down to duck, up to stand again.
func _show_crouch(at: Vector2) -> void:
	var art := ART + ("stand.png" if game.player.crouching else "crouch.png")
	var r: TextureRect = pieces.get("crouch")
	if r and r.texture.resource_path != art:
		r.texture = load(art)
	_put("crouch", at, _strength)

## Hold to hold your breath; the bar is the air that is left.
func _show_breath(at: Vector2) -> void:
	var me: Player = game.player
	var holding := me.holding_breath()
	_put("breath", at, _strength * (1.0 if holding else 0.85))
	var corner := at + Vector2(-BAR * 0.5, 22)
	_used[_breath_back] = true
	_used[_breath_air] = true
	_used[_breath_text] = true
	_breath_back.position = corner
	_breath_back.visible = true
	_breath_air.position = corner
	_breath_air.size.x = BAR * clampf(me.breath, 0.01, 1.0)
	_breath_air.color = Color(0.75, 0.88, 1.0, _a(0.8)) if me.breath > 0.3 else Color(1.0, 0.4, 0.3, _a(0.85))
	_breath_air.visible = true
	_breath_text.text = tr("التقط نفسك") if me.gasping else tr("احبس نفسك")
	_breath_text.position = at + Vector2(-75, -10)
	_breath_text.modulate = Color(1, 1, 1, _a(0.9 if holding else 0.7))
	_breath_text.visible = true

## The chosen button strength applied to an opacity.
func _a(alpha: float) -> float:
	return minf(alpha * _strength, 1.0)

func _show_torch(at: Vector2) -> void:
	var on: bool = game.player.torch_enabled and game.player.battery > 0.0
	var body: TextureRect = pieces.get("torch")
	if on and body:       # a faint beam leaving the lens
		_put("beam", at - body.size * 0.5 + body.size * Vector2(0.86, 0.2), 1.0)
	_put("torch_disc", at, _strength)
	_put("torch", at, _a(0.86 if on else 0.6))
