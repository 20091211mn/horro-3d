class_name CreatureModel
extends Node3D
## Loads the sculpted mesh, builds its skeleton and animates it procedurally.

var skel: Skeleton3D
var body: MeshInstance3D
var _low := false
var _meshes := {}
var ids := {}
var _phase := 0.0
var _t := 0.0
var _twitch := 0.0
var _twitch_to := Vector3.ZERO
var gait := 0.0    # 0 idle .. 1 walk .. 2 sprint
var reach := 0.0   # arms stretched towards the prey
var _gait_s := 0.0
var _reach_s := 0.0
## During the jumpscare the head must keep facing the player.
var staring := false
signal footfall

func _ready() -> void:
	var bones: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/creature.json"))
	skel = Skeleton3D.new()
	add_child(skel)
	for i in bones.size():
		var b: Dictionary = bones[i]
		skel.add_bone(b.name)
		ids[b.name] = i
		var pos := Vector3(b.pos[0], b.pos[1], b.pos[2])
		var parent := int(b.parent)
		if parent >= 0:
			skel.set_bone_parent(i, parent)
			var pp: Array = bones[parent].pos
			pos -= Vector3(pp[0], pp[1], pp[2])
		skel.set_bone_rest(i, Transform3D(Basis(), pos))
	skel.reset_bone_poses()

	var mi := MeshInstance3D.new()
	mi.mesh = _load_mesh("creature")
	_meshes[false] = mi.mesh
	body = mi
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/creature.gdshader")
	mat.set_shader_parameter("albedo_tex", load("res://assets/textures/skin_a.jpg"))
	mat.set_shader_parameter("rough_tex", load("res://assets/textures/skin_r.jpg"))
	mi.material_override = mat
	skel.add_child(mi)
	mi.skin = skel.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	mi.custom_aabb = AABB(Vector3(-1.3, -0.2, -1.2), Vector3(2.6, 2.7, 2.4))

	# faint eyes deep inside the sockets
	var head := _attach("head")
	var eye := Mats.glow(Color(0.95, 0.8, 0.55), 2.2)
	for x in [-0.040, 0.040]:
		var e := Build.sphere(head, 0.0055, Vector3(x, 2.043, 0.176) - Vector3(0, 1.93, 0.08), eye)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# broken teeth
	var tooth := Mats.flat(Color(0.34, 0.28, 0.16), 0.35)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 8:
		var x := -0.021 + i * 0.006
		for row in [1.0, -1.0]:
			var h := rng.randf_range(0.009, 0.021)
			Build.cyl(head, 0.0028, h, Vector3(x, 1.919 + row * (0.023 - h * 0.5) - absf(x) * row * 0.25, 0.174 - absf(x) * 0.35) - Vector3(0, 1.93, 0.08),
				tooth, Vector3(0, 0, 180 if row > 0 else 0), 0.0004)
	# rotten rags of a hospital gown
	var cloth: StandardMaterial3D = Mats.local("fabric", 2.4, 0.0, Color(0.27, 0.25, 0.2)).duplicate()
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hips := _attach("hips")
	for i in 11:
		var a := i * TAU / 11.0 + 0.2
		_rag(hips, cloth, a, rng.randf_range(0.22, 0.58), rng)

func _attach(bone: String) -> Node3D:
	var at := BoneAttachment3D.new()
	skel.add_child(at)
	at.bone_name = bone
	return at

func _rag(parent: Node3D, mat: Material, angle: float, length: float, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	for j in n + 1:
		var v := float(j) / n
		for i in 5:
			var u := i / 4.0 - 0.5
			var a := angle + u * 0.62 * (1.0 - v * 0.55)
			var rad := 0.125 + v * 0.055 + sin(u * 17.0 + v * 9.0) * 0.012
			var y := 0.06 - v * length * (1.0 - (0.28 * rng.randf() if j == n else 0.0))
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(sin(a) * rad * 1.25, y, cos(a) * rad * 0.8 - 0.015))
	for j in n:
		for i in 4:
			var a := j * 5 + i
			for k in [a, a + 1, a + 5, a + 1, a + 6, a + 5]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	Build.add(parent, st.commit(), mat)

## Swaps between the detailed and the light version of the body.
func set_low_detail(low: bool) -> void:
	if low == _low:
		return
	_low = low
	if not _meshes.has(low):
		_meshes[low] = _load_mesh("creature_low" if low else "creature")
	body.mesh = _meshes[low]

func _load_mesh(file: String) -> ArrayMesh:
	var f := FileAccess.open("res://assets/models/%s.bin" % file, FileAccess.READ)
	var nv := f.get_32()
	var ni := f.get_32()
	var verts := _vec3s(f.get_buffer(nv * 12).to_float32_array())
	var nrm_f := f.get_buffer(nv * 12).to_float32_array()
	var cols_f := f.get_buffer(nv * 16).to_float32_array()
	var bones := f.get_buffer(nv * 16).to_int32_array()
	var weights := f.get_buffer(nv * 16).to_float32_array()
	var indices := f.get_buffer(ni * 4).to_int32_array()
	var cols := PackedColorArray()
	cols.resize(nv)
	for i in nv:
		cols[i] = Color(cols_f[i * 4], cols_f[i * 4 + 1], cols_f[i * 4 + 2], 1.0)
	var rest := PackedFloat32Array()
	for v in verts:
		rest.append(v.x)
		rest.append(v.y)
		rest.append(v.z)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = _vec3s(nrm_f)
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_CUSTOM0] = rest
	arr[Mesh.ARRAY_CUSTOM1] = nrm_f
	arr[Mesh.ARRAY_INDEX] = indices
	var flags: int = (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	return mesh

func _vec3s(a: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(a.size() / 3)
	for i in out.size():
		out[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	return out

## World position of the middle of the face, following the animation.
func face_position() -> Vector3:
	return skel.global_transform * (skel.get_bone_global_pose(ids["head"]) * Vector3(0.0, 0.045, 0.09))

func _pose(bone: String, euler: Vector3) -> void:
	skel.set_bone_pose_rotation(ids[bone], Quaternion.from_euler(euler))

func _process(delta: float) -> void:
	animate(delta)

func animate(delta: float) -> void:
	_t += delta
	_gait_s = move_toward(_gait_s, gait, delta * 3.0)
	_reach_s = move_toward(_reach_s, reach, delta * 2.2)
	var g := _gait_s
	var walk := clampf(g, 0.0, 1.0)
	var run := clampf(g - 1.0, 0.0, 1.0)
	var before := sin(_phase)
	_phase += delta * (walk * 4.6 + run * 5.4)
	if g > 0.2 and signf(before) != signf(sin(_phase)):
		footfall.emit()
	var s := sin(_phase)
	var c := cos(_phase)
	# sudden, unnatural head jerks
	_twitch -= delta
	if _twitch <= 0.0:
		_twitch = randf_range(0.12, 2.4)
		_twitch_to = Vector3(randf_range(-0.2, 0.2), randf_range(-0.4, 0.4), randf_range(-0.55, 0.55)) if randf() < 0.6 else Vector3.ZERO
	var breathe := sin(_t * 2.1)
	var lean := 0.07 + 0.1 * walk + 0.28 * run
	_pose("hips", Vector3(0.0, s * 0.09 * walk, c * 0.045 * walk))
	_pose("spine", Vector3(lean + breathe * 0.025, -s * 0.07 * walk, 0.0))
	_pose("chest", Vector3(lean * 0.5 + breathe * 0.035, -s * 0.08 * walk, sin(_t * 0.7) * 0.03))
	_pose("neck", Vector3(-lean * 0.7, 0.0, 0.0))
	if staring:
		_twitch_to = Vector3(0.0, sin(_t * 31.0) * 0.05, sin(_t * 23.0) * 0.09)
	var hq := skel.get_bone_pose_rotation(ids["head"])
	skel.set_bone_pose_rotation(ids["head"], hq.slerp(Quaternion.from_euler(_twitch_to + Vector3(-lean * 0.6, 0, 0.12)), minf(delta * 22.0, 1.0)))
	for side in [["l", 1.0], ["r", -1.0]]:
		var k: String = side[0]
		var m: float = side[1]
		var sw := s * m
		var amp := 0.42 * walk + 0.3 * run
		_pose("thigh_" + k, Vector3(-sw * amp - 0.12 * walk - 0.1 * run, 0.0, 0.0))
		_pose("shin_" + k, Vector3(maxf(0.0, c * m) * (0.8 * walk + 0.65 * run) + 0.14, 0.0, 0.0))
		_pose("foot_" + k, Vector3(sw * amp * 0.35, 0.0, 0.0))
		var r := _reach_s * (1.0 if k == "l" else 0.82)
		_pose("uparm_" + k, Vector3(sw * 0.24 * walk * (1.0 - r) - r * (1.25 + 0.1 * s * m) + 0.05, 0.0, m * (0.05 + breathe * 0.02 + 0.14 * r)))
		_pose("forearm_" + k, Vector3(-0.22 - 0.15 * walk - r * 0.28, 0.0, -m * 0.05))
		_pose("hand_" + k, Vector3(sin(_t * 3.1 + m) * 0.12 - r * 0.1, m * r * 0.5, 0.0))
	skel.position.y = absf(c) * (0.035 * walk + 0.04 * run) - 0.02 * walk
