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
	var skin_mat := Mats.local("metal_green" if metal else "wood", 0.8, 0.35 if metal else 0.0)
	var trim := Mats.local("metal_rust", 1.5, 0.6)
	Build.box(leaf, Vector3(w - 0.04, 2.3, 0.06), Vector3.ZERO, skin_mat)
	for side in [-1.0, 1.0]:
		# raised panels, kick plate, handle
		Build.box(leaf, Vector3(w - 0.34, 0.62, 0.014), Vector3(0, -0.45, side * 0.034), skin_mat)
		Build.box(leaf, Vector3(w - 0.14, 0.24, 0.008), Vector3(0, -0.98, side * 0.033), trim)
		Build.box(leaf, Vector3(0.07, 0.22, 0.012), Vector3(w * 0.5 - 0.17, -0.1, side * 0.036), trim)
		Build.cyl(leaf, 0.017, 0.15, Vector3(w * 0.5 - 0.22, -0.07, side * 0.085), trim, Vector3(0, 0, 90))
		Build.cyl(leaf, 0.013, 0.06, Vector3(w * 0.5 - 0.17, -0.07, side * 0.06), trim, Vector3(90, 0, 0))
		# small wired window
		Build.box(leaf, Vector3(0.42, 0.52, 0.01), Vector3(0, 0.55, side * 0.032), trim)
		Build.box(leaf, Vector3(0.34, 0.44, 0.012), Vector3(0, 0.55, side * 0.034), Mats.flat(Color(0.012, 0.016, 0.018), 0.08, 0.2))

func _prompt() -> String:
	if locked:
		return "الباب مقفل — لا توجد كهرباء"
	return "إغلاق الباب" if is_open else "فتح الباب"

func _use() -> void:
	if locked:
		game.audio.play_at("clang", global_position + Vector3.UP, -12.0, 1.5)
		return
	set_open(not is_open)
	game.emit_noise(global_position, 6.0)

## swing: which way the leaf rotates (+1 / -1).
var swing := 1.0
## Interior doors fold almost flat against the wall so they never block the way.
var open_angle := 158.0

func set_open(value: bool, fast := false) -> void:
	if value == is_open:
		return
	is_open = value
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_pose, _angle, swing * open_angle if value else 0.0, 0.45 if fast else 0.95) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	game.audio.play_at("clang" if fast else "door", global_position + Vector3.UP * 1.1, -4.0, randf_range(0.9, 1.1))

var _angle := 0.0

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
