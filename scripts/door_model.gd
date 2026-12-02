class_name DoorModel
## How a hospital door looks: a painted leaf with raised mouldings, a wired frosted window you
## can dimly see through, a lever handle with its lock, hinges and a screwed-on kick plate.
## Local space: centred on the leaf, X along its width, Z through it.

const HEIGHT := 2.3
const THICK := 0.05
const WINDOW := Rect2(-0.17, 0.29, 0.34, 0.5)      # x, y, width, height

static var _faces := {}

static func face_material(metal: bool) -> StandardMaterial3D:
	var name := "door_metal" if metal else "door_wood"
	if not _faces.has(name):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/%s_a.jpg" % name)
		m.normal_enabled = true
		m.normal_texture = load("res://assets/textures/%s_n.png" % name)
		m.roughness_texture = load("res://assets/textures/%s_r.jpg" % name)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.metallic = 0.3 if metal else 0.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_faces[name] = m
	return _faces[name]

## Old painted woodwork: lighter than the shadows around it, so a doorway reads at a glance.
static func trim_material() -> StandardMaterial3D:
	if not _faces.has("trim"):
		var m: StandardMaterial3D = Mats.pbr("metal_paint", 1.4, 0.0, Color(0.34, 0.31, 0.24), 0.5).duplicate()
		m.albedo_texture = null       # one coat of old paint; the grain comes from the normals
		m.metallic_specular = 0.2
		_faces["trim"] = m
	return _faces["trim"]

static func build(leaf: Node3D, width: float, metal: bool) -> void:
	var skin := face_material(metal)
	var steel := Mats.flat(Color(0.42, 0.4, 0.36), 0.38, 0.85)
	var brass := Mats.flat(Color(0.34, 0.27, 0.15), 0.42, 0.85)
	var dark := Mats.flat(Color(0.015, 0.012, 0.01), 0.6)
	var half := Vector2(width * 0.5, HEIGHT * 0.5)

	# the slab in four pieces around the window opening
	var pieces := [
		Rect2(-half.x, -half.y, width, WINDOW.position.y + half.y),
		Rect2(-half.x, WINDOW.end.y, width, half.y - WINDOW.end.y),
		Rect2(-half.x, WINDOW.position.y, WINDOW.position.x + half.x, WINDOW.size.y),
		Rect2(WINDOW.end.x, WINDOW.position.y, half.x - WINDOW.end.x, WINDOW.size.y)]
	for r in pieces:
		Build.add(leaf, _slab(r, half), skin)

	for side in [-1.0, 1.0]:
		var z: float = side * THICK * 0.5
		# raised mouldings framing two panels below the window
		_moulding(leaf, Rect2(-0.45, -0.84, 0.9, 0.56), z, side, skin)
		_moulding(leaf, Rect2(-0.45, -0.17, 0.9, 0.31), z, side, skin)
		_moulding(leaf, WINDOW.grow(0.025), z, side, skin)
		# kick plate and its screws
		Build.box(leaf, Vector3(width - 0.1, 0.2, 0.004), Vector3(0, -1.025, z + side * 0.002), Mats.local("metal_rust", 2.2, 0.7), Vector3.ZERO, 0.001)
		for x in [-half.x + 0.09, 0.0, half.x - 0.09]:
			for y in [-0.95, -1.1]:
				Build.cyl(leaf, 0.008, 0.004, Vector3(x, y, z + side * 0.006), steel, Vector3(90, 0, 0))
		# lock plate, round rose, lever and keyhole
		var hx := half.x - 0.1
		Build.box(leaf, Vector3(0.056, 0.24, 0.008), Vector3(hx, -0.12, z + side * 0.004), brass, Vector3.ZERO, 0.004)
		Build.cyl(leaf, 0.03, 0.012, Vector3(hx, -0.07, z + side * 0.012), steel, Vector3(90, 0, 0))
		Build.cyl(leaf, 0.011, 0.05, Vector3(hx, -0.07, z + side * 0.038), steel, Vector3(90, 0, 0))
		Build.cyl(leaf, 0.012, 0.13, Vector3(hx - 0.057, -0.07, z + side * 0.062), steel, Vector3(0, 0, 90), 0.0095)
		Build.sphere(leaf, 0.0125, Vector3(hx, -0.07, z + side * 0.062), steel)
		Build.cyl(leaf, 0.008, 0.003, Vector3(hx, -0.17, z + side * 0.009), dark, Vector3(90, 0, 0))
		Build.box(leaf, Vector3(0.006, 0.022, 0.003), Vector3(hx, -0.185, z + side * 0.009), dark, Vector3.ZERO, 0.0)

	# wired, dirty, frosted glass: shapes behind it are only just visible
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.2, 0.25, 0.23, 0.62)
	glass.albedo_texture = load("res://assets/textures/metal_paint_a.jpg")
	glass.roughness = 0.14
	glass.metallic = 0.2
	var middle := WINDOW.get_center()
	Build.box(leaf, Vector3(WINDOW.size.x, WINDOW.size.y, 0.008), Vector3(middle.x, middle.y, 0), glass, Vector3.ZERO, 0.001)
	var wire := Mats.flat(Color(0.05, 0.05, 0.045), 0.5, 0.6)
	for i in range(1, 5):
		var x := WINDOW.position.x + WINDOW.size.x * i / 5.0
		Build.box(leaf, Vector3(0.0025, WINDOW.size.y, 0.01), Vector3(x, middle.y, 0), wire, Vector3.ZERO, 0.0)
	for i in range(1, 7):
		var y := WINDOW.position.y + WINDOW.size.y * i / 7.0
		Build.box(leaf, Vector3(WINDOW.size.x, 0.0025, 0.01), Vector3(middle.x, y, 0), wire, Vector3.ZERO, 0.0)

	for y in [-0.88, 0.05, 0.9]:       # hinge knuckles
		Build.cyl(leaf, 0.014, 0.12, Vector3(-half.x + 0.004, y, 0), steel)
		for cap in [-0.065, 0.065]:
			Build.sphere(leaf, 0.012, Vector3(-half.x + 0.004, y + cap, 0), steel)
	merge(leaf)

## The leaf's loose parts become one mesh per material. It looks exactly the same but costs a
## handful of draw calls instead of about twenty, and a hospital has dozens of doors.
static func merge(leaf: Node3D) -> void:
	var groups := {}
	for c in leaf.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.material_override == null or mi.get_child_count() > 0:
			continue
		# parts with different vertex data (with or without tangents) cannot share one mesh
		var kind := "primitive"
		if mi.mesh is ArrayMesh:
			kind = str(mi.mesh.surface_get_format(0))
		var key := [mi.material_override, kind]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	for key in groups:
		var st := SurfaceTool.new()
		for mi in groups[key]:
			st.append_from(mi.mesh, 0, mi.transform)
		var one := MeshInstance3D.new()
		one.mesh = st.commit()
		one.material_override = key[0]
		leaf.add_child(one)
		for mi in groups[key]:
			leaf.remove_child(mi)
			mi.queue_free()

## Four narrow rounded strips around a rectangle, standing proud of the face.
static func _moulding(leaf: Node3D, r: Rect2, z: float, side: float, mat: Material) -> void:
	var w := 0.032
	var c := r.get_center()
	for y in [r.position.y, r.end.y]:
		Build.box(leaf, Vector3(r.size.x + w, w, 0.02), Vector3(c.x, y, z + side * 0.006), mat, Vector3.ZERO, 0.009)
	for x in [r.position.x, r.end.x]:
		Build.box(leaf, Vector3(w, r.size.y - w, 0.019), Vector3(x, c.y, z + side * 0.006), mat, Vector3.ZERO, 0.009)

## A flat box whose two faces are cut from one picture of the whole door.
static func _slab(r: Rect2, half: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := THICK * 0.5
	var x0 := r.position.x
	var x1 := r.end.x
	var y0 := r.position.y
	var y1 := r.end.y
	var uv := func(x: float, y: float, mirror: bool) -> Vector2:
		var u := (x + half.x) / (half.x * 2.0)
		return Vector2(1.0 - u if mirror else u, (half.y - y) / (half.y * 2.0))
	# each face: four corners, clockwise as seen from outside
	var quads := [
		[[Vector3(x0, y1, t), Vector3(x1, y1, t), Vector3(x1, y0, t), Vector3(x0, y0, t)], Vector3(0, 0, 1), false],
		[[Vector3(x1, y1, -t), Vector3(x0, y1, -t), Vector3(x0, y0, -t), Vector3(x1, y0, -t)], Vector3(0, 0, -1), false],
		[[Vector3(x1, y1, t), Vector3(x1, y1, -t), Vector3(x1, y0, -t), Vector3(x1, y0, t)], Vector3(1, 0, 0), true],
		[[Vector3(x0, y1, -t), Vector3(x0, y1, t), Vector3(x0, y0, t), Vector3(x0, y0, -t)], Vector3(-1, 0, 0), true],
		[[Vector3(x0, y1, -t), Vector3(x1, y1, -t), Vector3(x1, y1, t), Vector3(x0, y1, t)], Vector3(0, 1, 0), true],
		[[Vector3(x0, y0, t), Vector3(x1, y0, t), Vector3(x1, y0, -t), Vector3(x0, y0, -t)], Vector3(0, -1, 0), true]]
	for q in quads:
		var corners: Array = q[0]
		for i in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = corners[i]
			st.set_normal(q[1])
			if q[2]:       # the thin edges sample a narrow strip of the picture
				st.set_uv(Vector2((p.z + t) * 0.5 + 0.01, (half.y - p.y) / (half.y * 2.0)))
			else:
				st.set_uv(uv.call(p.x, p.y, q[1].z < 0.0))
			st.add_vertex(p)
	st.generate_tangents()
	return st.commit()
