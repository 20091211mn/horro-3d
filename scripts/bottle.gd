class_name Bottle
extends Node3D
## An empty glass bottle: lying about to be picked up, or flying until it smashes.
## Every device flies its own copy; only the host's copy is heard by the hunter.

const GRAVITY := 9.8
const SPEED := 10.5

var game: Node
var velocity := Vector3.ZERO
var _life := 0.0

## The model, standing on its base at the parent's origin.
static func model(parent: Node3D) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.22, 0.42, 0.18, 0.86)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.06
	glass.metallic = 0.25
	glass.emission_enabled = true
	glass.emission = Color(0.06, 0.16, 0.05)
	# lathe profile: [radius, height]
	var profile := [[0.001, 0.004], [0.034, 0.0], [0.038, 0.012], [0.038, 0.145], [0.034, 0.165],
		[0.017, 0.2], [0.014, 0.215], [0.014, 0.258], [0.018, 0.262], [0.018, 0.274], [0.01, 0.274]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 18
	for j in profile.size():
		for i in sides + 1:
			var a := TAU * i / sides
			st.set_uv(Vector2(float(i) / sides, float(j) / profile.size()))
			st.add_vertex(Vector3(cos(a) * profile[j][0], profile[j][1], sin(a) * profile[j][0]))
	for j in profile.size() - 1:
		for i in sides:
			var a := j * (sides + 1) + i
			for k in [a, a + 1, a + sides + 1, a + 1, a + sides + 2, a + sides + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	Build.add(parent, st.commit(), glass)
	var label := Mats.flat(Color(0.5, 0.45, 0.3), 0.9)
	Build.cyl(parent, 0.0392, 0.062, Vector3(0, 0.082, 0), label)

static func throw(game_ref: Node, from: Vector3, speed: Vector3) -> Bottle:
	var b := Bottle.new()
	b.game = game_ref
	b.velocity = speed
	game_ref.level.get_parent().add_child(b)
	b.global_position = from
	var holder := Node3D.new()
	holder.position.y = -0.13      # spin about the middle
	b.add_child(holder)
	model(holder)
	return b

func _physics_process(delta: float) -> void:
	_life += delta
	velocity.y -= GRAVITY * delta
	var next := global_position + velocity * delta
	rotate_object_local(Vector3.RIGHT, -delta * 11.0)
	var m: Monster = game.monster
	if m.visible and _life > 0.05:
		var flat := next - m.global_position
		if Vector2(flat.x, flat.z).length() < 0.45 and flat.y > 0.0 and flat.y < 2.2:
			_smash(next, Vector3.UP, m)
			return
	var q := PhysicsRayQueryParameters3D.create(global_position, next, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_smash(hit.position + hit.normal * 0.03, hit.normal, null)
		return
	global_position = next
	if _life > 5.0 or next.y < -2.0:
		queue_free()

func _smash(at: Vector3, normal: Vector3, struck: Monster) -> void:
	set_physics_process(false)
	game.bottle_smashed(at, struck)
	_shards(at, normal)
	queue_free()

## A burst of glass, and a few pieces that stay on the floor.
func _shards(at: Vector3, normal: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.55, 0.28, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.metallic = 0.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var piece := PrismMesh.new()
	piece.size = Vector3(0.035, 0.028, 0.006)
	var burst := CPUParticles3D.new()
	burst.mesh = piece
	burst.material_override = mat
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.amount = 26
	burst.lifetime = 0.8
	burst.direction = normal
	burst.spread = 65.0
	burst.initial_velocity_min = 0.8
	burst.initial_velocity_max = 2.8
	burst.angular_velocity_min = -500.0
	burst.angular_velocity_max = 500.0
	burst.scale_amount_min = 0.4
	burst.scale_amount_max = 1.1
	get_parent().add_child(burst)
	burst.global_position = at
	burst.emitting = true
	get_tree().create_timer(1.6, false).timeout.connect(burst.queue_free)
	var down := PhysicsRayQueryParameters3D.create(at + normal * 0.12, at + normal * 0.12 + Vector3.DOWN * 3.5, 1)
	var ground := get_world_3d().direct_space_state.intersect_ray(down)
	if ground.is_empty():
		return
	var litter := Node3D.new()
	get_parent().add_child(litter)
	litter.global_position = ground.position
	for i in 12:
		var s := Build.add(litter, piece, mat, Vector3(randf_range(-0.22, 0.22), 0.006, randf_range(-0.22, 0.22)),
			Vector3(90, randf() * 360.0, 0))
		s.scale = Vector3.ONE * randf_range(0.5, 1.3)
	var old := get_tree().get_nodes_in_group("litter")
	if old.size() >= 6:                 # never let broken glass pile up
		old[0].queue_free()
	litter.add_to_group("litter")
