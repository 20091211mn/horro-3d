class_name TorchModel
extends RefCounted
## A machined aluminium hand torch, turned from a profile like on a lathe.
## It points down -Z; the origin is the middle of the grip.

const SIDES := 48

## Builds it under `parent` and returns the lens material (light it up with emission).
static func build(parent: Node3D, fill := 0.0) -> StandardMaterial3D:
	var body := _metal(Color(0.075, 0.078, 0.082), 0.8, 0.34, fill)
	var knurl := _metal(Color(0.055, 0.055, 0.058), 0.7, 0.52, fill)
	var steel := _metal(Color(0.55, 0.54, 0.52), 1.0, 0.28, fill)
	var rubber := _metal(Color(0.05, 0.045, 0.04), 0.0, 0.85, fill)
	# [z, radius] pairs along the barrel, tail (+Z) to lens (-Z)
	_lathe(parent, [[0.074, 0.0], [0.074, 0.0095], [0.0725, 0.0105]], rubber)
	_lathe(parent, [[0.0725, 0.0105], [0.0715, 0.0155], [0.070, 0.0172], [0.056, 0.0172], [0.0545, 0.0160], [0.0525, 0.0160], [0.051, 0.0170]], body)
	var grip := []
	var z := 0.051
	while z > -0.040:                          # knurled rings under the fingers
		grip.append_array([[z, 0.0158], [z - 0.0008, 0.0168], [z - 0.0034, 0.0168], [z - 0.0042, 0.0158]])
		z -= 0.0052
	_lathe(parent, grip, knurl)
	_lathe(parent, [[z, 0.0158], [-0.046, 0.0166], [-0.049, 0.0150], [-0.054, 0.0150], [-0.068, 0.0232], [-0.071, 0.0245]], body)
	_lathe(parent, [[-0.071, 0.0245], [-0.096, 0.0262], [-0.0985, 0.0255]], body, 8, 0.07)     # fluted cooling head
	_lathe(parent, [[-0.0985, 0.0255], [-0.1000, 0.0268], [-0.1075, 0.0268], [-0.1090, 0.0255], [-0.1090, 0.0222]], steel)
	_lathe(parent, [[-0.1090, 0.0222], [-0.1010, 0.0205], [-0.0980, 0.0070]], _metal(Color(0.8, 0.8, 0.78), 1.0, 0.12, fill))
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Color(0.28, 0.3, 0.32)
	lens.metallic = 0.4
	lens.roughness = 0.08
	lens.emission_enabled = true
	lens.emission = Color(1.0, 0.93, 0.78)
	lens.emission_energy_multiplier = 0.0
	_lathe(parent, [[-0.0980, 0.0070], [-0.0992, 0.0]], lens)
	Build.cyl(parent, 0.0058, 0.005, Vector3(0, 0.0166, -0.050), rubber)      # thumb switch
	return lens

static func _metal(color: Color, metallic: float, rough: float, fill: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	if fill > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = fill
	return m

static func _lathe(parent: Node3D, profile: Array, mat: Material, flutes := 0, depth := 0.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in profile.size() - 1:
		var a := Vector2(profile[s][0], profile[s][1])
		var b := Vector2(profile[s + 1][0], profile[s + 1][1])
		var d := (b - a).normalized()
		for i in SIDES:
			var quad := []
			for step in [0, 1]:
				var ang := TAU * float(i + step) / SIDES
				var radial := Vector3(cos(ang), sin(ang), 0)
				# normal of this band of the profile: sharp between bands, smooth around
				var n: Vector3 = (radial * -d.x + Vector3(0, 0, d.y)).normalized()
				var k := 1.0 - (depth if flutes > 0 and cos(ang * flutes) > 0.55 else 0.0)
				quad.append([radial * a.y * k + Vector3(0, 0, a.x), n])
				quad.append([radial * b.y * k + Vector3(0, 0, b.x), n])
			for v in [0, 2, 1, 1, 2, 3]:
				st.set_normal(quad[v][1])
				st.add_vertex(quad[v][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
