class_name Build
## Small procedural modelling helpers.

static var _meshes := {}

## Box with bevelled/rounded edges: real objects never have razor sharp corners.
static func rounded_box(size: Vector3, r := 0.012, seg := 3) -> ArrayMesh:
	r = minf(r, minf(size.x, minf(size.y, size.z)) * 0.49)
	var key := "%s|%s|%s" % [size, r, seg]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := size * 0.5
	var core := half - Vector3.ONE * r
	var base := 0
	for axis in 3:
		for side in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var us := _steps(half[u], core[u], seg)
			var vs := _steps(half[v], core[v], seg)
			for j in vs.size():
				for i in us.size():
					var p := Vector3.ZERO
					p[axis] = half[axis] * side
					p[u] = us[i]
					p[v] = vs[j]
					var q := p.clamp(-core, core)
					var n := (p - q).normalized()
					st.set_normal(n)
					st.set_uv(Vector2(us[i], vs[j]))
					st.add_vertex(q + n * r)
			for j in vs.size() - 1:
				for i in us.size() - 1:
					var a := base + j * us.size() + i
					var b := a + 1
					var c := a + us.size()
					var d := c + 1
					var tri := [a, b, c, b, d, c] if side < 0.0 else [a, c, b, b, c, d]
					for k in tri:
						st.add_index(k)
			base += us.size() * vs.size()
	st.generate_tangents()
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh

static func _steps(half: float, core: float, seg: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in seg + 1:
		out.append(lerpf(-half, -core, float(i) / seg))
	for i in seg + 1:
		out.append(lerpf(core, half, float(i) / seg))
	return out

static func add(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi

static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, r := 0.012) -> MeshInstance3D:
	return add(parent, rounded_box(size, r, 1 if r < 0.03 else 3), mat, pos, rot)

static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, top := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = radius
	c.top_radius = radius if top < 0.0 else top
	c.height = height
	c.radial_segments = 8 if radius < 0.03 else 18
	c.rings = 1
	return add(parent, c, mat, pos, rot)

## Pipe from point a to point b.
static func tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := cyl(parent, radius, a.distance_to(b), (a + b) * 0.5, mat)
	var dir := (b - a).normalized()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		mi.quaternion = Quaternion(Vector3.UP, dir)
	return mi

static func torus(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 28
	t.ring_segments = 8
	return add(parent, t, mat, pos, rot)

static func sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material, squash := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 16
	s.rings = 8
	var mi := add(parent, s, mat, pos)
	mi.scale = squash
	return mi

static func collider(parent: Node3D, size: Vector3, pos: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)
	return body
