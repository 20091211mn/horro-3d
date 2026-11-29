class_name Survivor
extends Node3D
## Another player as seen on this device. Also what the hunter "sees" of them.

const COLORS := [Color(0.55, 0.45, 0.3), Color(0.2, 0.32, 0.5), Color(0.45, 0.16, 0.12), Color(0.2, 0.38, 0.22)]

var game: Node
var peer := 0
var number := 2
var hidden := false
var downed := false
var immune := false
var torch_on := false
var pitch := 0.0
var yaw := 0.0
var _target := Vector3.ZERO
var _moving := 0.0
var _phase := 0.0
var _body: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _head: Node3D
var _torch: SpotLight3D
var _tag: Label3D
var revive: Interactable

func setup(game_ref: Node, peer_id: int, num: int) -> void:
	game = game_ref
	peer = peer_id
	number = num
	_body = Node3D.new()
	add_child(_body)
	var tint: Color = COLORS[(num - 1) % COLORS.size()]
	var jacket := Mats.local("fabric", 1.6, 0.0, tint)
	var trousers := Mats.local("fabric", 1.8, 0.0, Color(0.1, 0.11, 0.13))
	var boots := Mats.flat(Color(0.03, 0.025, 0.02), 0.6)
	var skin := Mats.flat(Color(0.42, 0.27, 0.19), 0.75)
	# torso and backpack (the survivor faces -Z, like the camera)
	Build.box(_body, Vector3(0.42, 0.56, 0.24), Vector3(0, 1.2, 0), jacket, Vector3.ZERO, 0.1)
	Build.box(_body, Vector3(0.34, 0.16, 0.22), Vector3(0, 0.9, 0), trousers, Vector3.ZERO, 0.06)
	Build.box(_body, Vector3(0.3, 0.4, 0.16), Vector3(0, 1.22, 0.19), Mats.local("fabric", 2.2, 0.0, tint.darkened(0.55)), Vector3.ZERO, 0.07)
	Build.cyl(_body, 0.055, 0.09, Vector3(0, 1.52, 0), skin)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.66, 0)
	_body.add_child(_head)
	Build.sphere(_head, 0.115, Vector3.ZERO, skin, Vector3(0.92, 1.08, 1.0))
	Build.sphere(_head, 0.122, Vector3(0, 0.035, 0.018), Mats.flat(Color(0.035, 0.022, 0.012), 0.9), Vector3(0.96, 0.95, 1.0))
	for s in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.1 * s, 0.9, 0)
		_body.add_child(leg)
		Build.cyl(leg, 0.065, 0.82, Vector3(0, -0.41, 0), trousers, Vector3.ZERO, 0.085)
		Build.box(leg, Vector3(0.13, 0.1, 0.26), Vector3(0, -0.85, -0.05), boots, Vector3.ZERO, 0.04)
		_legs.append(leg)
		var arm := Node3D.new()
		arm.position = Vector3(0.27 * s, 1.42, 0)
		_body.add_child(arm)
		Build.sphere(arm, 0.075, Vector3.ZERO, jacket)
		Build.cyl(arm, 0.042, 0.6, Vector3(0, -0.3, 0), jacket, Vector3.ZERO, 0.062)
		Build.sphere(arm, 0.045, Vector3(0, -0.64, 0), skin)
		_arms.append(arm)
	Build.cyl(_arms[1], 0.026, 0.18, Vector3(0, -0.68, 0), Mats.flat(Color(0.03, 0.03, 0.03), 0.35, 0.7))
	_torch = SpotLight3D.new()
	_torch.position = Vector3(0.2, 1.45, -0.35)
	_torch.light_color = Color(1.0, 0.94, 0.82)
	_torch.light_energy = 3.5
	_torch.spot_range = 13.0
	_torch.spot_angle = 30.0
	_torch.distance_fade_enabled = false
	_torch.visible = false
	add_child(_torch)
	_tag = Label3D.new()
	_tag.font = load("res://assets/fonts/DejaVuSans-Bold.ttf")
	_tag.font_size = 48
	_tag.pixel_size = 0.0023
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.modulate = Color(0.6, 1.0, 0.65)
	_tag.outline_size = 10
	_tag.position = Vector3(0, 2.05, 0)
	add_child(_tag)
	revive = Interactable.make(self, Vector3(0.9, 0.6, 1.2), Vector3(0, 0.3, 0),
		func() -> String: return "إنقاذ اللاعب %d" % number,
		func() -> void: game.coop.request_revive(peer))
	revive.set_meta("kind", "revive")
	revive.collision_layer = 0
	_refresh()

func eye_position() -> Vector3:
	return global_position + Vector3(0, 0.35 if downed else 1.6, 0)

func flashlight_on() -> bool:
	return torch_on

func apply_state(pos: Vector3, y: float, p: float, flags: int) -> void:
	if _target == Vector3.ZERO or _target.distance_to(pos) > 2.5:
		global_position = pos
	_target = pos
	yaw = y
	pitch = p
	torch_on = flags & 1 != 0
	hidden = flags & 2 != 0
	downed = flags & 4 != 0
	immune = flags & 8 != 0
	_refresh()

func _refresh() -> void:
	_body.visible = not hidden
	_torch.visible = torch_on and not hidden and not downed
	_tag.visible = not hidden
	_tag.text = "لاعب %d" % number + ("\nيحتاج إلى مساعدة!" if downed else "")
	_tag.modulate = Color(1.0, 0.35, 0.25) if downed else Color(0.6, 1.0, 0.65)
	_tag.no_depth_test = downed          # a fallen friend can be found through walls
	_tag.position.y = 0.95 if downed else 2.03
	revive.collision_layer = 4 if downed else 0

func _process(delta: float) -> void:
	var before := global_position
	global_position = global_position.lerp(_target, minf(delta * 14.0, 1.0)) if _target != Vector3.ZERO else global_position
	var speed := Vector2(global_position.x - before.x, global_position.z - before.z).length() / maxf(delta, 0.001)
	_moving = lerpf(_moving, clampf(speed / 2.2, 0.0, 1.6), minf(delta * 8.0, 1.0))
	var prev := sin(_phase)
	_phase += delta * speed * 3.1
	if speed > 0.6 and prev > -0.92 and sin(_phase) <= -0.92 and not hidden:
		game.audio.play_at("step%d" % (randi() % 4), global_position, -8.0, randf_range(0.9, 1.1), 14.0)
	rotation.y = lerp_angle(rotation.y, yaw, minf(delta * 14.0, 1.0))
	var swing := sin(_phase) * 0.5 * minf(_moving, 1.2)
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing
	_arms[0].rotation.x = -swing * 0.8
	_arms[1].rotation.x = lerpf(swing * 0.8, 1.25 + pitch, 0.85 if torch_on else 0.0)
	_head.rotation.x = pitch * 0.6
	_torch.rotation = Vector3(pitch, 0, 0)
	if downed:                           # lying on the back
		_body.rotation.x = PI * 0.5
		_body.position = Vector3(0, 0.14, -0.85)
	else:
		_body.rotation.x = 0.0
		_body.position = Vector3.ZERO
