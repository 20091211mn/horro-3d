class_name Door
extends Node3D
## Hinged door. Local X runs along the doorway, the hinge sits on the node origin.

var is_open := false
var locked := false
var width := 1.3
var leaf: Interactable
var game: Node
var _tween: Tween

func setup(game_ref: Node, w: float, metal: bool) -> void:
	game = game_ref
	width = w
	leaf = Interactable.make(self, Vector3(w - 0.04, 2.3, 0.07), Vector3(w * 0.5, 1.16, 0), _prompt, _use, true)
	leaf.set_meta("door", self)
	DoorModel.build(leaf, w - 0.04, metal)

func _prompt() -> String:
	if locked:
		return "الباب مقفل — لا توجد كهرباء"
	return "إغلاق الباب" if is_open else "فتح الباب"

func _use() -> void:
	if locked:
		game.audio.play_at("clang", global_position + Vector3.UP, -12.0, 1.5)
		return
	set_open(not is_open)
	game.door_used(self)

## swing: which way the leaf rotates (+1 / -1).
var swing := 1.0
## Interior doors fold almost flat against the wall so they never block the way.
var open_angle := 158.0

func set_open(value: bool, fast := false) -> void:
	if value == is_open:
		return
	is_open = value
	leaf.collision_layer = 4      # a swinging door never shoves or traps anybody
	_settling = true
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_pose, _angle, swing * open_angle if value else 0.0, 0.45 if fast else 0.95) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	game.audio.play_at("clang" if fast else "door", global_position + Vector3.UP * 1.1, -4.0, randf_range(0.9, 1.1))

var _angle := 0.0
var _settling := false

## Turns solid again once it has stopped and nobody is standing where it is.
func _physics_process(_delta: float) -> void:
	if not _settling or (_tween and _tween.is_running()):
		return
	if game.player and blocks(game.player.global_position):
		return
	leaf.collision_layer = 5
	_settling = false

## Would a person standing here overlap the leaf?
func blocks(at: Vector3) -> bool:
	var p := leaf.to_local(Vector3(at.x, leaf.global_position.y, at.z))
	return absf(p.x) < width * 0.5 + 0.3 and absf(p.z) < 0.36

## Where the on-screen hand belongs: on the handle, or in the doorway once it is open.
func hand_point() -> Vector3:
	if is_open:
		return center() + Vector3.UP * 1.15
	return leaf.global_transform * Vector3(width * 0.5 - 0.24, -0.1, 0)

## Rotates the leaf around the hinge (the body is a child so physics follows it).
func _pose(a: float) -> void:
	_angle = a
	var basis_y := Basis(Vector3.UP, deg_to_rad(a))
	leaf.transform = Transform3D(basis_y, basis_y * Vector3(width * 0.5, 0, 0) + Vector3(0, 1.16, 0))

func force_ajar(deg: float) -> void:
	_pose(deg)
	is_open = absf(deg) > 60.0

func center() -> Vector3:
	return global_transform * Vector3(width * 0.5, 0, 0)
