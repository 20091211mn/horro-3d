class_name Interactable
extends StaticBody3D
## Anything the player can aim at and use.

var prompt := Callable()
var action := Callable()

static func make(parent: Node3D, size: Vector3, pos: Vector3, prompt_cb: Callable, action_cb: Callable, solid := false) -> Interactable:
	var it := Interactable.new()
	it.collision_layer = 4 | (1 if solid else 0)
	it.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	it.add_child(cs)
	it.position = pos
	it.prompt = prompt_cb
	it.action = action_cb
	parent.add_child(it)
	return it

func get_prompt() -> String:
	return prompt.call() if prompt.is_valid() else ""

func use() -> void:
	if action.is_valid():
		action.call()
