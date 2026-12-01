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
var _font: Font
const R := 100.0
const RUN_AT := 1.55          # push the thumb this far past the ring to run
const TORCH_WIDTH := 150.0
var _torch_icon: Texture2D
var _hand_icon: Texture2D
var _bottle_icon: Texture2D
var _strength := 1.0
var _hand_at := Vector2.ZERO
var _hand_alpha := 0.0
var _tap := {}                # finger -> where and when it touched the hand

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_torch_icon = load("res://assets/ui/flashlight.png")
	_hand_icon = load("res://assets/ui/hand.png")
	_bottle_icon = load("res://assets/ui/bottle.png")
	_font = load("res://assets/fonts/DejaVuSans-Bold.ttf")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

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

func _process(delta: float) -> void:
	if not visible:
		return
	if game.state == "play":
		var shown: bool = not game.player.downed and (game.player.hidden or game.player.target != null)
		if shown:
			var spot := _hand_spot()
			_hand_at = spot if _hand_alpha <= 0.0 else _hand_at.lerp(spot, minf(delta * 14.0, 1.0))
		_hand_alpha = move_toward(_hand_alpha, 1.0 if shown else 0.0, delta * 7.0)
	queue_redraw()

func _draw() -> void:
	if not game or game.state != "play":
		return
	var buttons := _buttons()
	if stick_id >= 0 and not game.player.downed:
		_draw_stick()
	_strength = float(game.BUTTON_LOOKS[game.button_look][1])
	if buttons.has("torch"):
		_draw_torch(buttons["torch"][0])
	if buttons.has("bottle"):
		_draw_bottle(buttons["bottle"][0])
	if buttons.has("crouch"):
		_draw_crouch(buttons["crouch"][0])
	if buttons.has("breath"):
		_draw_breath(buttons["breath"][0])
	if _hand_alpha > 0.0:
		var size := Vector2(66, 66.0 * _hand_icon.get_height() / _hand_icon.get_width())
		_soft_disc(_hand_at, 54.0, 0.42 * _hand_alpha)      # so it reads against pale walls too
		draw_texture_rect(_hand_icon, Rect2(_hand_at - size * 0.5, size), false, Color(1, 1, 1, _hand_alpha))
	var at: Vector2 = buttons["pause"][0]
	_soft_disc(at, 38.0, _a(0.4))
	draw_arc(at, 30.0, 0, TAU, 48, Color(1, 1, 1, _a(0.24)), 1.5, true)
	for x in [-9.0, 3.0]:
		draw_rect(Rect2(at + Vector2(x - 1, -14), Vector2(8, 28)), Color(0, 0, 0, _a(0.35)))
		draw_rect(Rect2(at + Vector2(x, -13), Vector2(6, 26)), Color(1, 1, 1, _a(0.72)))

## Two chevrons: down to duck, up to stand again.
func _draw_crouch(at: Vector2) -> void:
	var low: bool = game.player.crouching
	_soft_disc(at, 42.0, _a(0.3))
	draw_arc(at, 33.0, 0, TAU, 48, Color(1, 1, 1, _a(0.4 if low else 0.18)), 2.0 if low else 1.5, true)
	var way := -1.0 if low else 1.0
	for y in [-9.0, 5.0]:
		draw_polyline(PackedVector2Array([at + Vector2(-13, (y - 3.0) * way), at + Vector2(0, (y + 7.0) * way), at + Vector2(13, (y - 3.0) * way)]),
			Color(1, 1, 1, _a(0.85 if low else 0.55)), 3.5, true)

## Hold to hold your breath; the ring is the air that is left.
func _draw_breath(at: Vector2) -> void:
	var me: Player = game.player
	var holding := me.holding_breath()
	_soft_disc(at, 74.0, _a(0.55))
	draw_arc(at, 56.0, 0, TAU, 64, Color(1, 1, 1, _a(0.16)), 5.0, true)
	draw_arc(at, 56.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(me.breath, 0.01), 64,
		Color(0.75, 0.88, 1.0, _a(0.8)) if me.breath > 0.3 else Color(1.0, 0.4, 0.3, _a(0.85)), 5.0, true)
	if holding:
		draw_circle(at, 48.0, Color(1, 1, 1, _a(0.1)), true, -1.0, true)
	var text := "التقط نفسك" if me.gasping else "احبس نفسك"
	draw_string(_font, at + Vector2(-70, 7), text, HORIZONTAL_ALIGNMENT_CENTER, 140, 16, Color(1, 1, 1, _a(0.9 if holding else 0.7)))

## The chosen button strength applied to an opacity.
func _a(alpha: float) -> float:
	return minf(alpha * _strength, 1.0)

## A faint dark pool with soft edges, never a hard circle.
func _soft_disc(at: Vector2, radius: float, alpha: float) -> void:
	for i in 5:
		draw_circle(at, radius * (1.0 - i * 0.13), Color(0, 0, 0, alpha * 0.28), true, -1.0, true)

func _draw_stick() -> void:
	draw_circle(stick_origin, R, Color(1, 1, 1, _a(0.03)))
	draw_arc(stick_origin, R, 0, TAU, 72, Color(1, 1, 1, _a(0.14)), 2.0, true)
	draw_circle(stick_pos, 36, Color(1, 1, 1, _a(0.22 if running else 0.14)))
	draw_arc(stick_pos, 36, 0, TAU, 48, Color(1, 1, 1, _a(0.24)), 1.5, true)
	if running:
		var top := stick_origin + Vector2(0, -R - 18)
		for y in [0.0, -13.0]:
			draw_polyline(PackedVector2Array([top + Vector2(-16, y + 9), top + Vector2(0, y - 3), top + Vector2(16, y + 9)]),
				Color(1, 1, 1, 0.35), 3.0, true)

## The bottle in the pocket: only there while one is carried, with a dot for each.
func _draw_bottle(at: Vector2) -> void:
	var size := Vector2(96.0 * _bottle_icon.get_width() / _bottle_icon.get_height(), 96.0)
	draw_texture_rect(_bottle_icon, Rect2(at - size * 0.5, size), false, Color(1, 1, 1, _a(0.75 if game.player.can_throw() else 0.35)))
	var count: int = game.player.bottles
	for i in count:
		draw_circle(at + Vector2((i - (count - 1) * 0.5) * 13.0, 58), 3.2, Color(1, 1, 1, _a(0.65)))

func _draw_torch(at: Vector2) -> void:
	var on: bool = game.player.torch_enabled and game.player.battery > 0.0
	var size := Vector2(TORCH_WIDTH, TORCH_WIDTH * _torch_icon.get_height() / _torch_icon.get_width())
	var rect := Rect2(at - size * 0.5, size)
	if on:       # a faint beam leaving the lens
		var lens := rect.position + size * Vector2(0.86, 0.2)
		var dir := Vector2(0.86, -0.5).normalized()
		var side := dir.orthogonal()
		for spread in [18.0, 32.0, 46.0]:
			draw_polygon(PackedVector2Array([lens + side * 13, lens + dir * 78 + side * spread, lens + dir * 78 - side * spread, lens - side * 13]),
				PackedColorArray([Color(1, 0.95, 0.75, 0.13), Color(1, 0.95, 0.75, 0), Color(1, 0.95, 0.75, 0), Color(1, 0.95, 0.75, 0.13)]))
	_soft_disc(at, 66.0, _a(0.3))
	draw_texture_rect(_torch_icon, rect, false, Color(1, 1, 1, _a(0.86 if on else 0.6)))
