class_name ViewModel
extends Node3D
## The player's own hand holding the torch, seen in the lower right corner.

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

func setup(player_ref: Node) -> void:
	player = player_ref
	var holder := Node3D.new()
	add_child(holder)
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

func update(delta: float, bob: float, amount: float) -> void:
	visible = player.has_torch and not player.hidden and not player.downed and not player.frozen
	if not visible:
		_raise = 0.0
		return
	_raise = move_toward(_raise, 1.0, delta * 2.2)        # comes up into view when picked up
	var look := Vector2(player.yaw, player.pitch)
	var turn := look - _last
	_last = look
	if absf(turn.x) > 1.0:
		turn.x = 0.0
	_lag = _lag.lerp(Vector2.ZERO, minf(delta * 9.0, 1.0)) + turn * 0.12
	_lag = _lag.limit_length(0.05)
	var step := Vector3(cos(bob * 0.5) * 0.009, -absf(sin(bob * 0.5)) * 0.012, 0) * amount
	position = (REST + step + Vector3(_lag.x, -_lag.y, 0)) * SIZE + Vector3(0, -0.22 * (1.0 - _raise), 0)
	rotation = Vector3(0.06 + _lag.y * 0.8, 0.10 + _lag.x * 1.2, 0.05)
	var on: bool = player.flashlight_on()
	_lens.emission_energy_multiplier = 2.4 if on else 0.0
	# light bouncing back from the beam
	_bounce.light_energy = 0.22 if on else 0.05
	var glow := 0.06 if on else 0.035
	_hand_mat.set_shader_parameter("fill", glow)
	for m in _metals:
		m.emission_energy_multiplier = glow * 3.0
