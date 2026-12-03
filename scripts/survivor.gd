class_name Survivor
extends Node3D
## Another player as seen on this device. Also what the hunter "sees" of them.

# jackets: khaki, navy, rust, forest
const COLORS := [Color(0.34, 0.28, 0.18), Color(0.16, 0.22, 0.32), Color(0.32, 0.13, 0.09), Color(0.17, 0.26, 0.17)]

var game: Node
var peer := 0
var number := 2
var hidden := false
var crouching := false
var breathless := false      # holding their breath in a locker
var _low := 0.0
var downed := false
var immune := false
var torch_on := false
var pitch := 0.0
var yaw := 0.0
var _target := Vector3.ZERO
var _moving := 0.0
var _phase := 0.0
var _t := 0.0
var _body: Node3D
var skel: Skeleton3D
var _ids := {}
var _torch: SpotLight3D
var _tag: Label3D
var revive: Interactable
var _flags := -1

func setup(game_ref: Node, peer_id: int, num: int) -> void:
	game = game_ref
	peer = peer_id
	number = num
	_body = Node3D.new()
	add_child(_body)
	_build_body(COLORS[(num - 1) % COLORS.size()])
	_torch = SpotLight3D.new()
	_torch.position = Vector3(0.22, 1.25, -0.5)
	_torch.light_color = Color(1.0, 0.94, 0.82)
	_torch.light_energy = 3.5
	_torch.spot_range = 13.0
	_torch.spot_angle = 30.0
	_torch.visible = false
	add_child(_torch)
	_tag = Label3D.new()
	_tag.font = load("res://assets/fonts/DejaVuSans-Bold.ttf")
	_tag.font_size = 48
	_tag.pixel_size = 0.0021
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.modulate = Color(0.85, 0.9, 0.82, 0.75)
	_tag.outline_size = 10
	_tag.position = Vector3(0, 2.0, 0)
	add_child(_tag)
	revive = Interactable.make(self, Vector3(0.9, 0.6, 1.2), Vector3(0, 0.3, 0),
		func() -> String: return tr("إنقاذ اللاعب %d") % number,
		func() -> void: game.coop.request_revive(peer))
	revive.set_meta("kind", "revive")
	revive.collision_layer = 0
	_refresh()

## A skinned adult in jacket, trousers and boots (see tools/gen_human.py).
func _build_body(tint: Color) -> void:
	var bones: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/survivor.json"))
	skel = Skeleton3D.new()
	_body.add_child(skel)
	for i in bones.size():
		var b: Dictionary = bones[i]
		skel.add_bone(b.name.replace(".", "_"))
		_ids[b.name] = i
		var pos := Vector3(b.pos[0], b.pos[1], b.pos[2])
		var parent := int(b.parent)
		if parent >= 0:
			skel.set_bone_parent(i, parent)
			var pp: Array = bones[parent].pos
			pos -= Vector3(pp[0], pp[1], pp[2])
		skel.set_bone_rest(i, Transform3D(Basis(), pos))
	skel.reset_bone_poses()
	var mi := MeshInstance3D.new()
	mi.mesh = Human.mesh("survivor")
	mi.material_override = Human.material(tint, 0.012)
	skel.add_child(mi)
	mi.skin = skel.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	mi.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 2.4, 2.4))
	# the torch in the right hand
	var hand := BoneAttachment3D.new()
	skel.add_child(hand)
	hand.bone_name = "hand_R"
	var grip := Node3D.new()
	grip.position = Vector3(-0.022, -0.082, -0.012)
	grip.rotation.x = -PI * 0.5
	hand.add_child(grip)
	TorchModel.build(grip)

func _pose(bone: String, x: float, y := 0.0, z := 0.0) -> void:
	skel.set_bone_pose_rotation(_ids[bone], Quaternion.from_euler(Vector3(x, y, z)))

func eye_position() -> Vector3:
	return global_position + Vector3(0, 0.35 if downed else (1.02 if crouching else 1.6), 0)

func holding_breath() -> bool:
	return breathless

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
	crouching = flags & 16 != 0
	breathless = flags & 32 != 0
	if flags != _flags:       # the label and light only change when something about the player does
		_flags = flags
		_refresh()

func _refresh() -> void:
	_body.visible = not hidden
	_torch.visible = torch_on and not hidden and not downed
	_tag.visible = not hidden
	_tag.text = tr("لاعب %d") % number + (tr("\nيحتاج إلى مساعدة!") if downed else "")
	_tag.modulate = Color(1.0, 0.35, 0.25) if downed else Color(0.85, 0.9, 0.82, 0.75)
	_tag.no_depth_test = downed          # a fallen friend can be found through walls
	_tag.position.y = 0.95 if downed else (1.5 if crouching else 2.03)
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
	_t += delta
	if hidden:               # inside a locker nobody sees the body, so nothing needs posing
		return
	var m := minf(_moving, 1.3)
	var swing := sin(_phase)
	var hold := 1.0 if torch_on and not downed else 0.0
	var breathe := sin(_t * 1.7) * 0.012
	_low = move_toward(_low, 1.0 if crouching and not downed else 0.0, delta * 4.0)
	_pose("spine", -0.07 * m - 0.45 * _low + breathe)
	_pose("chest", breathe, swing * 0.07 * m)
	_pose("neck", pitch * 0.25 + 0.04 * m)
	_pose("head", pitch * 0.4, -swing * 0.05 * m)
	for side in [[".L", 1.0], [".R", -1.0]]:
		var leg: float = swing * side[1]
		_pose("thigh" + side[0], leg * 0.48 * m * (1.0 - 0.45 * _low) + 1.05 * _low)
		# the knee folds while the leg swings forward, and only ever backwards
		_pose("shin" + side[0], -maxf(cos(_phase) * side[1], 0.0) * 0.95 * m * (1.0 - 0.5 * _low) - 0.05 - 1.75 * _low)
		_pose("foot" + side[0], maxf(-leg, 0.0) * 0.2 * m + 0.7 * _low)
	_pose("upperarm.L", -swing * 0.34 * m, 0.0, breathe)
	_pose("forearm.L", 0.16 + maxf(-swing, 0.0) * 0.35 * m)
	_pose("upperarm.R", lerpf(swing * 0.34 * m, 0.28 + pitch * 0.55, hold))
	_pose("forearm.R", lerpf(0.16 + maxf(swing, 0.0) * 0.35 * m, 1.22 + pitch * 0.4, hold))
	_pose("hand.R", lerpf(0.0, PI * 0.5 - 1.5, hold))
	_pose("hips", 0.0, -swing * 0.06 * m)
	_torch.rotation = Vector3(pitch, 0, 0)
	if downed:                           # lying on the back
		_body.rotation.x = PI * 0.5
		_body.position = Vector3(0, 0.16, -0.85)
	else:
		_body.rotation.x = 0.0
		_body.position = Vector3(0, -0.025 * m * absf(cos(_phase)) - 0.43 * _low, 0)
	_torch.position.y = 1.25 - 0.45 * _low
