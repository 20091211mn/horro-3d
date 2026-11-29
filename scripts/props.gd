class_name Props
## Furniture and clutter, modelled in code. Every function returns the prop's root node.
## The root origin is on the floor; "front" of a prop is +Z.

static func _root(level: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = yaw
	level.add_child(n)
	return n

static func steel() -> Material: return Mats.pbr("steel", 1.6, 0.75)
static func rust() -> Material: return Mats.pbr("metal_rust", 1.4, 0.55)
static func paint() -> Material: return Mats.pbr("metal_paint", 1.1, 0.3)
static func green() -> Material: return Mats.pbr("metal_green", 0.9, 0.35)
static func wood() -> Material: return Mats.pbr("wood", 0.9)
static func cloth() -> Material: return Mats.pbr("fabric", 1.1, 0.0, Color(0.85, 0.84, 0.8))
static func rubber() -> Material: return Mats.flat(Color(0.025, 0.024, 0.022), 0.65)

## Hospital bed: tubular frame, sagging mattress, pillow, blanket. Head is at -Z.
static func bed(level: Node3D, pos: Vector3, yaw: float, messy := true) -> Node3D:
	var n := _root(level, pos, yaw)
	var m := rust()
	for x in [-0.44, 0.44]:
		for z in [-0.98, 0.98]:
			var h := 1.05 if z < 0 else 0.82
			Build.cyl(n, 0.022, h, Vector3(x, h * 0.5, z), m)
			Build.sphere(n, 0.03, Vector3(x, h, z), m)
			Build.torus(n, 0.02, 0.05, Vector3(x, 0.05, z), rubber(), Vector3(0, 0, 90))
		Build.tube(n, Vector3(x, 0.42, -0.98), Vector3(x, 0.42, 0.98), 0.024, m)
	for z in [-0.98, 0.98]:
		var h := 1.02 if z < 0 else 0.79
		for y in [h, h - 0.28, 0.42]:
			Build.tube(n, Vector3(-0.44, y, z), Vector3(0.44, y, z), 0.018, m)
		for i in range(1, 6):
			var x := -0.44 + i * 0.147
			Build.tube(n, Vector3(x, 0.42, z), Vector3(x, h, z), 0.009, m)
	for i in 9:
		Build.box(n, Vector3(0.86, 0.01, 0.05), Vector3(0, 0.43, -0.88 + i * 0.22), m)
	Build.box(n, Vector3(0.84, 0.15, 1.86), Vector3(0, 0.52, 0), cloth(), Vector3.ZERO, 0.06)
	Build.add(n, drape(0.92, 1.1, 0.05, 0.2, 11 + int(pos.x * 7 + pos.z * 3), 0.028), Mats.pbr("fabric", 1.7, 0.0, Color(0.42, 0.45, 0.42)),
		Vector3(0.02 if messy else 0.0, 0.6, 0.35), Vector3(0, 4 if messy else 0, 0))
	Build.box(n, Vector3(0.58, 0.11, 0.34), Vector3(-0.05 if messy else 0.0, 0.645, -0.68), cloth(), Vector3(0, 11 if messy else 0, 2), 0.055)
	level.solid(Vector3(0.95, 0.85, 2.05), pos + Vector3(0, 0.425, 0), yaw)
	return n

## Cloth lying over a flat surface and hanging down its sides.
static func drape(w: float, l: float, top: float, hang: float, seed_v: int, wrinkle := 0.02, body := false) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 3.2
	var nx := 56
	var nz := 90
	var pts: Array[Vector3] = []
	var blobs := [[0.0, -0.40, 0.11, 0.12, 0.19], [0.0, -0.17, 0.23, 0.17, 0.17], [0.0, 0.03, 0.19, 0.2, 0.13],
		[-0.09, 0.22, 0.09, 0.22, 0.13], [0.09, 0.22, 0.09, 0.22, 0.13], [-0.08, 0.40, 0.065, 0.17, 0.095],
		[0.08, 0.40, 0.065, 0.17, 0.095], [-0.085, 0.50, 0.05, 0.05, 0.15], [0.085, 0.50, 0.05, 0.05, 0.15],
		[-0.21, -0.07, 0.06, 0.26, 0.09], [0.21, -0.07, 0.06, 0.26, 0.09]]
	for j in nz + 1:
		var z := (float(j) / nz - 0.5) * (l + hang * 0.6)
		for i in nx + 1:
			var s := (float(i) / nx - 0.5) * (w + hang * 2.0)
			var over := maxf(absf(s) - w * 0.5, 0.0)
			var x := clampf(s, -w * 0.5, w * 0.5) + signf(s) * sin(minf(over / 0.1, 1.0) * PI * 0.5) * 0.035
			var y := top - maxf(over - 0.03, 0.0)
			var zover := maxf(absf(z) - l * 0.5, 0.0)
			y -= zover
			var zz := clampf(z, -l * 0.5 - 0.03, l * 0.5 + 0.03)
			if body and over < 0.05:
				var h := 0.0
				for b in blobs:
					var dx: float = (x - b[0]) / b[2]
					var dz: float = (zz - b[1] * l) / b[3]
					var q := 1.0 - dx * dx * 0.62 - dz * dz * 0.62
					if q > 0.0:
						h = maxf(h, pow(q, 0.62) * float(b[4]))
					h = maxf(h, float(b[4]) * 0.45 * exp(-(dx * dx + dz * dz) * 0.5))
				y += h
			var fold := noise.get_noise_2d(s, zz * 0.55)
			y += fold * wrinkle
			x += signf(s) * sin(zz * 15.0 + fold * 4.0) * minf(over, 0.12) * 0.11
			pts.append(Vector3(x, y, zz))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			st.set_uv(Vector2(float(i) / nx, float(j) / nz))
			st.add_vertex(pts[j * (nx + 1) + i])
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			for k in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

## Steel trolley, optionally with a body under a sheet.
static func gurney(level: Node3D, pos: Vector3, yaw: float, with_body: bool) -> Node3D:
	var n := _root(level, pos, yaw)
	var m := steel()
	for x in [-0.32, 0.32]:
		for z in [-0.85, 0.85]:
			Build.tube(n, Vector3(x, 0.13, z), Vector3(x, 0.78, z), 0.018, m)
			Build.torus(n, 0.025, 0.07, Vector3(x, 0.07, z), rubber(), Vector3(0, 0, 90))
		Build.tube(n, Vector3(x, 0.3, -0.85), Vector3(x, 0.3, 0.85), 0.014, m)
	for z in [-0.85, 0.85]:
		Build.tube(n, Vector3(-0.32, 0.3, z), Vector3(0.32, 0.3, z), 0.014, m)
	Build.box(n, Vector3(0.72, 0.04, 1.9), Vector3(0, 0.8, 0), m)
	Build.box(n, Vector3(0.66, 0.06, 1.84), Vector3(0, 0.85, 0), rubber(), Vector3.ZERO, 0.03)
	if with_body:
		var sheet := Mats.pbr("concrete", 1.1, 0.0, Color(1.7, 1.68, 1.55), 0.3).duplicate()
		sheet.cull_mode = BaseMaterial3D.CULL_DISABLED
		Build.add(n, drape(0.68, 1.82, 0.9, 0.34, int(pos.z * 13), 0.016, true), sheet)
	level.solid(Vector3(0.75, 0.95, 1.95), pos + Vector3(0, 0.475, 0), yaw)
	return n

static func iv_stand(level: Node3D, pos: Vector3) -> void:
	var n := _root(level, pos, randf() * 360.0)
	var m := steel()
	Build.cyl(n, 0.014, 1.75, Vector3(0, 0.9, 0), m)
	for i in 5:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 5.0) * 0.26
		Build.tube(n, Vector3(0, 0.09, 0), d + Vector3(0, 0.05, 0), 0.013, m)
		Build.sphere(n, 0.028, d + Vector3(0, 0.028, 0), rubber())
	Build.tube(n, Vector3(-0.15, 1.76, 0), Vector3(0.15, 1.76, 0), 0.01, m)
	Build.box(n, Vector3(0.11, 0.2, 0.035), Vector3(0.13, 1.6, 0), Mats.flat(Color(0.55, 0.5, 0.3, 0.55), 0.12), Vector3.ZERO, 0.017)
	Build.tube(n, Vector3(0.13, 1.5, 0), Vector3(0.2, 0.75, 0.08), 0.004, Mats.flat(Color(0.6, 0.58, 0.45, 0.6), 0.2))

static func wheelchair(level: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var n := _root(level, pos, yaw)
	var m := steel()
	var r := rust()
	for x in [-0.31, 0.31]:
		Build.torus(n, 0.275, 0.31, Vector3(x, 0.31, -0.08), rubber(), Vector3(0, 0, 90))
		Build.torus(n, 0.235, 0.253, Vector3(x * 1.13, 0.31, -0.08), m, Vector3(0, 0, 90))
		for i in 12:
			var d := Vector3(0, cos(i * TAU / 12.0), sin(i * TAU / 12.0)) * 0.28
			Build.tube(n, Vector3(x, 0.31, -0.08), Vector3(x, 0.31, -0.08) + d, 0.003, m)
		Build.torus(n, 0.05, 0.085, Vector3(x * 0.82, 0.085, 0.36), rubber(), Vector3(0, 0, 90))
		var sx: float = x * 0.78
		Build.tube(n, Vector3(sx, 0.31, -0.2), Vector3(sx, 1.02, -0.3), 0.016, r)
		Build.tube(n, Vector3(sx, 1.02, -0.3), Vector3(sx, 1.03, -0.43), 0.019, rubber())
		Build.tube(n, Vector3(sx, 0.48, -0.24), Vector3(sx, 0.48, 0.24), 0.015, r)
		Build.tube(n, Vector3(sx, 0.68, -0.25), Vector3(sx, 0.68, 0.2), 0.018, rubber())
		Build.tube(n, Vector3(sx, 0.48, 0.18), Vector3(sx, 0.68, 0.18), 0.012, r)
		Build.tube(n, Vector3(sx, 0.48, 0.24), Vector3(x * 0.6, 0.15, 0.44), 0.015, r)
		Build.box(n, Vector3(0.14, 0.015, 0.12), Vector3(x * 0.45, 0.14, 0.48), r, Vector3(8, 0, 0))
	Build.tube(n, Vector3(-0.31, 0.31, -0.08), Vector3(0.31, 0.31, -0.08), 0.012, r)
	var leather := Mats.pbr("fabric", 2.0, 0.0, Color(0.13, 0.1, 0.09))
	Build.box(n, Vector3(0.46, 0.04, 0.44), Vector3(0, 0.5, 0.0), leather, Vector3.ZERO, 0.018)
	Build.box(n, Vector3(0.46, 0.4, 0.03), Vector3(0, 0.79, -0.265), leather, Vector3(-8, 0, 0), 0.014)
	level.solid(Vector3(0.68, 1.0, 0.85), pos + Vector3(0, 0.5, 0), yaw)
	return n

static func table(level: Node3D, pos: Vector3, yaw: float, size := Vector3(1.4, 0.76, 0.72), drawers := true) -> Node3D:
	var n := _root(level, pos, yaw)
	var w := wood()
	Build.box(n, Vector3(size.x, 0.05, size.z), Vector3(0, size.y, 0), w)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			Build.box(n, Vector3(0.06, size.y, 0.06), Vector3(x * (size.x * 0.5 - 0.06), size.y * 0.5, z * (size.z * 0.5 - 0.06)), w)
	if drawers:
		Build.box(n, Vector3(0.42, 0.5, size.z - 0.1), Vector3(size.x * 0.5 - 0.27, size.y - 0.28, 0), w)
		for i in 3:
			var y := size.y - 0.11 - i * 0.165
			Build.box(n, Vector3(0.37, 0.14, 0.02), Vector3(size.x * 0.5 - 0.27, y, size.z * 0.5 - 0.04 + (0.12 if i == 1 else 0.0)), w)
			Build.tube(n, Vector3(size.x * 0.5 - 0.33, y, size.z * 0.5 - 0.01 + (0.12 if i == 1 else 0.0)), Vector3(size.x * 0.5 - 0.21, y, size.z * 0.5 - 0.01 + (0.12 if i == 1 else 0.0)), 0.007, rust())
	level.solid(Vector3(size.x, size.y + 0.04, size.z), pos + Vector3(0, size.y * 0.5, 0), yaw)
	return n

static func chair(level: Node3D, pos: Vector3, yaw: float, tipped := false) -> void:
	var n := _root(level, pos, yaw)
	var inner := Node3D.new()
	n.add_child(inner)
	var w := wood()
	for x in [-0.19, 0.19]:
		Build.tube(inner, Vector3(x, 0, 0.19), Vector3(x, 0.45, 0.19), 0.019, w)
		Build.tube(inner, Vector3(x, 0, -0.19), Vector3(x, 0.95, -0.22), 0.021, w)
		Build.tube(inner, Vector3(x, 0.2, -0.19), Vector3(x, 0.2, 0.19), 0.012, w)
	Build.box(inner, Vector3(0.44, 0.04, 0.44), Vector3(0, 0.46, 0), w)
	for y in [0.74, 0.9]:
		Build.box(inner, Vector3(0.4, 0.09, 0.025), Vector3(0, y, -0.215), w)
	if tipped:
		inner.rotation_degrees.x = -90
		inner.position = Vector3(0, 0.23, 0)

## Filing cabinet / medicine cupboard.
static func cabinet(level: Node3D, pos: Vector3, yaw: float, drawers := 4) -> Node3D:
	var n := _root(level, pos, yaw)
	var m := paint()
	Build.box(n, Vector3(0.62, 1.35, 0.5), Vector3(0, 0.675, 0), m)
	for i in drawers:
		var h := 1.26 / drawers
		var out := 0.16 if (i + int(absf(pos.x * 3.0))) % 5 == 0 else 0.0
		var y := 0.06 + h * (i + 0.5)
		Build.box(n, Vector3(0.56, h - 0.025, 0.03), Vector3(0, y, 0.255 + out), m)
		if out > 0.0:
			Build.box(n, Vector3(0.52, 0.02, 0.2), Vector3(0, y - h * 0.4, 0.17), rust())
		Build.box(n, Vector3(0.16, 0.024, 0.024), Vector3(0, y + h * 0.18, 0.285 + out), rust())
		Build.box(n, Vector3(0.1, 0.045, 0.006), Vector3(0, y - h * 0.08, 0.274 + out), Mats.flat(Color(0.4, 0.37, 0.27), 0.9))
	level.solid(Vector3(0.62, 1.35, 0.55), pos + Vector3(0, 0.675, 0), yaw)
	return n

static func shelf(level: Node3D, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var n := _root(level, pos, yaw)
	var m := rust()
	for x in [-0.8, 0.8]:
		for z in [-0.24, 0.24]:
			Build.box(n, Vector3(0.04, 2.15, 0.04), Vector3(x, 1.075, z), m)
	var cardboard := Mats.pbr("fabric", 2.2, 0.0, Color(0.42, 0.3, 0.17), 0.3)
	for y in [0.12, 0.72, 1.32, 1.92]:
		Build.box(n, Vector3(1.66, 0.03, 0.54), Vector3(0, y, 0), m)
		var x := -0.72
		while x < 0.6:
			var kind := rng.randi() % 4
			if kind == 0:
				var s := Vector3(rng.randf_range(0.22, 0.42), rng.randf_range(0.16, 0.34), rng.randf_range(0.25, 0.42))
				Build.box(n, s, Vector3(x + s.x * 0.5, y + s.y * 0.5 + 0.015, rng.randf_range(-0.04, 0.04)), cardboard, Vector3(0, rng.randf_range(-12, 12), 0))
				Build.box(n, Vector3(0.05, 0.004, s.z + 0.006), Vector3(x + s.x * 0.5, y + s.y + 0.017, 0), Mats.flat(Color(0.28, 0.2, 0.1), 0.35))
				x += s.x + 0.04
			elif kind == 1:
				for i in rng.randi_range(2, 5):
					bottle(n, Vector3(x + 0.05, y + 0.015, rng.randf_range(-0.15, 0.15)), rng)
					x += 0.085
			else:
				x += rng.randf_range(0.1, 0.3)
	level.solid(Vector3(1.7, 2.15, 0.56), pos + Vector3(0, 1.075, 0), yaw)

static func bottle(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var colors := [Color(0.25, 0.11, 0.02, 0.8), Color(0.1, 0.22, 0.1, 0.7), Color(0.5, 0.55, 0.55, 0.35)]
	var g := Mats.flat(colors[rng.randi() % 3], 0.07, 0.1)
	var h := rng.randf_range(0.11, 0.22)
	Build.cyl(parent, 0.035, h, pos + Vector3(0, h * 0.5, 0), g)
	Build.cyl(parent, 0.014, 0.04, pos + Vector3(0, h + 0.02, 0), g)
	Build.cyl(parent, 0.017, 0.015, pos + Vector3(0, h + 0.045, 0), rust())

static func barrel(level: Node3D, pos: Vector3) -> void:
	var n := _root(level, pos, randf() * 360.0)
	Build.cyl(n, 0.31, 0.92, Vector3(0, 0.46, 0), rust())
	for y in [0.02, 0.31, 0.62, 0.9]:
		Build.torus(n, 0.3, 0.33, Vector3(0, y, 0), rust())
	level.solid(Vector3(0.64, 0.95, 0.64), pos + Vector3(0, 0.475, 0), 0)

static func crate(level: Node3D, pos: Vector3, s: float, yaw: float) -> void:
	var n := _root(level, pos, yaw)
	var w := wood()
	Build.box(n, Vector3.ONE * (s - 0.04), Vector3(0, s * 0.5, 0), w)
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			var e := s * 0.5 - 0.025
			Build.box(n, Vector3(0.05, s, 0.05), Vector3(a * e, s * 0.5, b * e), w)
			Build.box(n, Vector3(s, 0.05, 0.05), Vector3(0, s * 0.5 + a * e, b * e), w)
			Build.box(n, Vector3(0.05, 0.05, s), Vector3(a * e, s * 0.5 + b * e, 0), w)
	level.solid(Vector3.ONE * s, pos + Vector3(0, s * 0.5, 0), yaw)

static func sink(level: Node3D, pos: Vector3, yaw: float) -> void:
	var n := _root(level, pos, yaw)
	var porcelain := Mats.pbr("tiles_white", 0.35, 0.0, Color(1.1, 1.1, 1.05), 0.1)
	Build.box(n, Vector3(0.62, 0.14, 0.44), Vector3(0, 0.84, 0.22), porcelain, Vector3.ZERO, 0.06)
	Build.box(n, Vector3(0.46, 0.008, 0.28), Vector3(0, 0.913, 0.25), Mats.flat(Color(0.075, 0.055, 0.035), 0.15), Vector3.ZERO, 0.003)
	Build.cyl(n, 0.06, 0.78, Vector3(0, 0.39, 0.16), porcelain, Vector3.ZERO, 0.1)
	Build.tube(n, Vector3(0, 0.91, 0.05), Vector3(0, 1.03, 0.05), 0.014, steel())
	Build.tube(n, Vector3(0, 1.03, 0.05), Vector3(0, 1.02, 0.17), 0.012, steel())
	# tarnished mirror
	Build.box(n, Vector3(0.6, 0.8, 0.02), Vector3(0, 1.58, 0.015), rust())
	Build.box(n, Vector3(0.54, 0.74, 0.008), Vector3(0, 1.58, 0.03), Mats.flat(Color(0.35, 0.39, 0.4), 0.06, 1.0))
	level.solid(Vector3(0.65, 0.95, 0.46), n.transform * Vector3(0, 0.475, 0.23), yaw)

## Wall of mortuary refrigerator drawers; one hangs open.
static func morgue_wall(level: Node3D, pos: Vector3, yaw: float) -> void:
	var n := _root(level, pos, yaw)
	var m := steel()
	Build.box(n, Vector3(4.9, 2.25, 0.5), Vector3(0, 1.125, 0.25), m)
	for i in 5:
		for j in 3:
			var c := Vector3(-1.92 + i * 0.96, 0.43 + j * 0.69, 0.51)
			if i == 3 and j == 1:
				Build.box(n, Vector3(0.82, 0.55, 0.01), c, Mats.flat(Color(0.004, 0.004, 0.005), 1.0))
				Build.box(n, Vector3(0.62, 0.05, 0.9), c + Vector3(0, -0.2, 0.38), m)
				Build.box(n, Vector3(0.82, 0.58, 0.04), c + Vector3(0.5, 0, 0.36), m, Vector3(0, 95, 0))
				continue
			Build.box(n, Vector3(0.88, 0.61, 0.04), c, m, Vector3.ZERO, 0.018)
			Build.box(n, Vector3(0.07, 0.19, 0.05), c + Vector3(0.31, 0, 0.035), rust())
			Build.box(n, Vector3(0.15, 0.08, 0.008), c + Vector3(-0.2, 0.13, 0.025), Mats.flat(Color(0.35, 0.32, 0.22), 0.9))
	level.solid(Vector3(4.9, 2.25, 0.55), n.transform * Vector3(0, 1.125, 0.27), yaw)

static func tool_tray(level: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var n := _root(level, pos, yaw)
	var m := steel()
	Build.box(n, Vector3(0.62, 0.025, 0.44), Vector3(0, 0.86, 0), m)
	for x in [-0.3, 0.3]:
		Build.box(n, Vector3(0.015, 0.045, 0.44), Vector3(x, 0.885, 0), m)
	for x in [-0.26, 0.26]:
		for z in [-0.17, 0.17]:
			Build.tube(n, Vector3(x, 0.05, z), Vector3(x, 0.85, z), 0.012, m)
			Build.sphere(n, 0.03, Vector3(x, 0.03, z), rubber())
	for i in 6:
		var x := -0.24 + i * 0.036
		Build.tube(n, Vector3(x, 0.882, -0.14), Vector3(x + 0.012, 0.882, 0.03 + (i % 3) * 0.03), 0.005, m)
		if i % 2 == 0:
			Build.torus(n, 0.012, 0.02, Vector3(x, 0.882, -0.15), m)
	level.solid(Vector3(0.64, 0.9, 0.46), pos + Vector3(0, 0.45, 0), yaw)
	return n

static func operating_table(level: Node3D, pos: Vector3) -> void:
	var n := _root(level, pos, 0)
	var m := steel()
	Build.box(n, Vector3(0.55, 0.07, 0.75), Vector3(0, 0.035, 0), rust())
	Build.cyl(n, 0.14, 0.75, Vector3(0, 0.42, 0), m, Vector3.ZERO, 0.09)
	var leather := Mats.pbr("fabric", 2.0, 0.0, Color(0.09, 0.13, 0.12))
	Build.box(n, Vector3(0.68, 0.11, 1.35), Vector3(0, 0.86, 0.15), leather, Vector3.ZERO, 0.045)
	Build.box(n, Vector3(0.68, 0.1, 0.55), Vector3(0, 0.91, -0.8), leather, Vector3(12, 0, 0), 0.045)
	for z in [-0.1, 0.55]:
		Build.box(n, Vector3(0.74, 0.018, 0.075), Vector3(0, 0.922, z), Mats.flat(Color(0.09, 0.045, 0.02), 0.6))
		Build.box(n, Vector3(0.06, 0.022, 0.09), Vector3(0.22, 0.928, z), rust())
	level.solid(Vector3(0.75, 0.95, 2.0), pos + Vector3(0, 0.475, -0.15), 0)

static func toilet_stall(level: Node3D, pos: Vector3, yaw: float, door_angle: float) -> void:
	var n := _root(level, pos, yaw)
	var m := green()
	for x in [-0.65, 0.65]:
		Build.box(n, Vector3(0.045, 1.85, 1.3), Vector3(x, 1.12, 0.65), m)
		Build.cyl(n, 0.025, 0.2, Vector3(x, 0.1, 1.28), rust())
		Build.box(n, Vector3(0.2, 2.05, 0.05), Vector3(x - signf(x) * 0.1, 1.02, 1.3), m)
	var hinge := Node3D.new()
	hinge.position = Vector3(-0.45, 0, 1.3)
	hinge.rotation_degrees.y = door_angle
	n.add_child(hinge)
	Build.box(hinge, Vector3(0.9, 1.75, 0.04), Vector3(0.45, 1.15, 0), m)
	var porcelain := Mats.pbr("tiles_white", 0.35, 0.0, Color(0.9, 0.88, 0.75), 0.1)
	Build.cyl(n, 0.13, 0.38, Vector3(0, 0.19, 0.38), porcelain, Vector3.ZERO, 0.21)
	Build.torus(n, 0.13, 0.22, Vector3(0, 0.39, 0.38), porcelain)
	Build.cyl(n, 0.14, 0.01, Vector3(0, 0.37, 0.38), Mats.flat(Color(0.05, 0.035, 0.015), 0.04))
	Build.box(n, Vector3(0.44, 0.38, 0.18), Vector3(0, 0.68, 0.11), porcelain, Vector3.ZERO, 0.04)
	for x in [-0.65, 0.65]:
		level.solid(Vector3(0.06, 2.0, 1.3), n.transform * Vector3(x, 1.0, 0.65), yaw)
	level.solid(Vector3(0.45, 0.85, 0.65), n.transform * Vector3(0, 0.42, 0.33), yaw)
