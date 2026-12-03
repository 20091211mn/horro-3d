class_name ViewModel
extends Node3D
## The player's own hands: the right one holds the torch, the left one reaches for things,
## carries a bottle and throws it.

const LAYER := 1 << 1             # its own render layer, so the beam does not burn out the hand
const SIZE := 0.72                    # drawn smaller and closer so walls never cut into it
const REST := Vector3(0.200, -0.168, -0.405)

var player: Node
var _hand_mat: ShaderMaterial
var _metals: Array[StandardMaterial3D] = []
var _lens: StandardMaterial3D
var _bounce: OmniLight3D
var _lag := Vector2.ZERO
var _last := Vector2.ZERO
var _raise := 0.0
var _delay := 0.0                   # the torch hand waits while the other one picks the torch up
var _t := 0.0
var _click := 0.0                   # a small dip when the torch is switched
var _run := 0.0                     # 0..1, the torch drops and tilts forward while running
var _right: Node3D
var _left: Node3D                   # kept beside this node, at the same scale
var _left_amt := 0.0
var _bottle: Node3D
var _reach_t := -1.0
var _reach_kind := ""
var _throw_t := -1.0

const REACH_TIME := 0.62
const THROW_TIME := 0.42
const LEFT_REST := Vector3(-0.205, -0.19, -0.40)
## where a grabbed thing meets the hand, in the camera's space
const GRAB_AT := Vector3(-0.07, -0.17, -0.42)

func setup(player_ref: Node) -> void:
	player = player_ref
	var holder := Node3D.new()
	add_child(holder)
	_right = holder
	var hand := MeshInstance3D.new()
	hand.mesh = Human.mesh("hand")
	_hand_mat = Human.material(Color(0.22, 0.2, 0.17), 0.05)
	hand.material_override = _hand_mat
	hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(hand)
	var torch := Node3D.new()
	torch.position.z = -0.024          # the head sticks out in front of the fist
	holder.add_child(torch)
	_lens = TorchModel.build(torch, 0.35)
	for n in torch.get_children():
		if n is MeshInstance3D and n.material_override is StandardMaterial3D and n.material_override != _lens:
			_metals.append(n.material_override)
	for n in holder.find_children("*", "MeshInstance3D", true, false):
		n.layers = LAYER
	# a small lamp that lights nothing but the hand and the torch
	_bounce = OmniLight3D.new()
	_bounce.position = Vector3(-0.16, 0.14, -0.12)
	_bounce.light_color = Color(1.0, 0.9, 0.78)
	_bounce.omni_range = 0.7
	_bounce.light_cull_mask = LAYER
	add_child(_bounce)
	scale = Vector3.ONE * SIZE
	visible = false
	_build_left()

func _process(_delta: float) -> void:
	if not visible and _left:          # the screens that hide the hands hide both
		_left.visible = false

func _build_left() -> void:
	_left = Node3D.new()
	var mirror := Node3D.new()
	mirror.scale.x = -1.0               # the same hand, as a left one
	_left.add_child(mirror)
	var hand := MeshInstance3D.new()
	hand.mesh = Human.mesh("hand")
	hand.material_override = _hand_mat
	hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mirror.add_child(hand)
	var pivot := Node3D.new()           # the bottle lies along the fist, neck forward and a little up
	pivot.rotation.x = deg_to_rad(-68.0)
	pivot.scale = Vector3.ONE * 0.8
	pivot.position = Vector3(0, -0.038, 0.082)
	mirror.add_child(pivot)
	_bottle = Node3D.new()
	pivot.add_child(_bottle)
	Bottle.model(_bottle)
	for n in _left.find_children("*", "MeshInstance3D", true, false):
		n.layers = LAYER
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_left.scale = Vector3.ONE * SIZE
	_left.visible = false
	get_parent().add_child(_left)

## The left hand reaches out, closes and comes back (used for every "use" and every pick up).
func reach(kind := "") -> void:
	if _reach_t < 0.0:
		_reach_t = 0.0
		_reach_kind = kind

func throw_motion() -> void:
	_throw_t = 0.0

func click() -> void:
	_click = 1.0

## The torch hand stays down for a moment (the first torch is picked up with the other hand).
func hold_back(seconds: float) -> void:
	_delay = seconds
	_raise = 0.0

func update(delta: float, bob: float, amount: float) -> void:
	_t += delta
	var hands_ok: bool = not player.hidden and not player.downed and not player.frozen
	if _reach_t >= 0.0:
		_reach_t += delta
		if _reach_t >= REACH_TIME:
			_reach_t = -1.0
	if _throw_t >= 0.0:
		_throw_t += delta
		if _throw_t >= THROW_TIME:
			_throw_t = -1.0
	var left_wanted: bool = hands_ok and (player.bottles > 0 or _reach_t >= 0.0 or _throw_t >= 0.0)
	_left_amt = move_toward(_left_amt, 1.0 if left_wanted else 0.0, delta * 4.0)
	_left.visible = _left_amt > 0.02 and hands_ok
	if _left.visible:
		_update_left(bob, amount)
	visible = hands_ok
	_right.visible = player.has_torch
	if not player.has_torch or not hands_ok:
		_raise = 0.0
		return
	_delay = maxf(_delay - delta, 0.0)
	if _delay <= 0.0:
		_raise = move_toward(_raise, 1.0, delta * 2.2)        # comes up into view when picked up
	_click = move_toward(_click, 0.0, delta * 7.0)
	_run = move_toward(_run, 1.0 if amount > 0.85 else 0.0, delta * 4.0)
	var look := Vector2(player.yaw, player.pitch)
	var turn := look - _last
	_last = look
	if absf(turn.x) > 1.0:
		turn.x = 0.0
	_lag = _lag.lerp(Vector2.ZERO, minf(delta * 9.0, 1.0)) + turn * 0.12
	_lag = _lag.limit_length(0.05)
	var step := Vector3(cos(bob * 0.5) * 0.009, -absf(sin(bob * 0.5)) * 0.012, 0) * amount
	var sway := Vector3(sin(_t * 1.1) * 0.0018, sin(_t * 1.6) * 0.0026, 0)       # a hand is never perfectly still
	var run_pose := Vector3(0.016, -0.026, 0.02) * _run
	var low := -0.012 if player.crouching else 0.0
	position = (REST + step + sway + run_pose + Vector3(_lag.x, -_lag.y + low - 0.02 * _click, 0)) * SIZE + Vector3(0, -0.22 * (1.0 - _raise), 0)
	rotation = Vector3(0.06 + _lag.y * 0.8 - 0.24 * _run + 0.14 * _click, 0.10 + _lag.x * 1.2 - 0.05 * _run, 0.05 + 0.08 * _run)
	var on: bool = player.flashlight_on()
	_lens.emission_energy_multiplier = 2.4 if on else 0.0
	# light bouncing back from the beam
	_bounce.light_energy = 0.22 if on else 0.05
	var glow := 0.06 if on else 0.035
	_hand_mat.set_shader_parameter("fill", glow)
	for m in _metals:
		m.emission_energy_multiplier = glow * 3.0

func _update_left(bob: float, amount: float) -> void:
	var step := Vector3(-cos(bob * 0.5) * 0.008, -absf(sin(bob * 0.5)) * 0.011, 0) * amount
	var pos := LEFT_REST + step + Vector3(sin(_t * 1.3) * 0.0015, sin(_t * 1.8) * 0.002, 0)
	var rot := Vector3(0.08, -0.12, -0.06)
	var closed := 1.0
	var show_bottle: bool = player.bottles > 0
	if _reach_t >= 0.0:
		var u := _reach_t / REACH_TIME
		var out := smoothstep(0.0, 0.45, u) * (1.0 - smoothstep(0.62, 1.0, u))   # out, a pause to close, back
		var target := GRAB_AT / SIZE
		pos = pos.lerp(target, out)
		rot = rot.lerp(Vector3(0.32, 0.0, 0.0), out)
		closed = 1.0 - 0.06 * smoothstep(0.4, 0.55, u) * (1.0 - smoothstep(0.55, 0.7, u))
		if _reach_kind == "bottle":
			show_bottle = player.bottles - 1 > 0 or u >= 0.5
	if _throw_t >= 0.0:
		var v := _throw_t / THROW_TIME
		# already released: the arm follows through and drops back
		var swing := 1.0 - smoothstep(0.0, 1.0, v)
		pos += Vector3(0.04, 0.06, -0.20) * swing + Vector3(0, -0.05, 0) * sin(v * PI)
		rot += Vector3(-0.55, 0.18, 0.1) * swing
		show_bottle = player.bottles > 0 and v > 0.7
	_bottle.visible = show_bottle
	_left.position = (pos + Vector3(0, -0.24 * (1.0 - _left_amt), 0)) * SIZE
	_left.rotation = rot
	_left.scale = Vector3.ONE * SIZE * closed
