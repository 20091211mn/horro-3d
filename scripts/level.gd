class_name Level
extends Node3D
## Builds the abandoned hospital: architecture, furniture, lights, decals and navigation grid.

const H := 3.2
const T := 0.2
const CELL := 0.25
const GRID_MIN := Vector2(-12.5, -31.0)
const GRID_SIZE := Vector2i(100, 158)
const UP_Y := H + 0.2                 # the walking surface of the first floor
## the staircase in the old storage room: 17 steps climbing towards +Z, and the hole it leaves in the floor above
const STAIR_X := Vector2(6.5, 7.9)
const STAIR_Z := Vector2(-5.6, 0.86)
const STEPS := 17

var game: Node
var rng := RandomNumberGenerator.new()
var astar := AStarGrid2D.new()
var blockers: Array[Rect2] = []
var blockers_up: Array[Rect2] = []
var astar_up := AStarGrid2D.new()
var plan_up: Array = []      # the same, for the first floor
var _y0 := 0.0               # height of the floor that walls are being built on
var doors: Array[Door] = []
var exit_door: Door
var pickups := {}            # id -> {kind, nodes}
var _next_pickup := 0
var loot := {}               # this round's fuse and bottle spots
var _dark_left := 0.0        # a scare has put the lamps out
var _dark_total := 0.0
var lights: Array[Dictionary] = []
var lockers: Array[Node3D] = []
var plan: Array = []         # wall pieces [from, to] seen from above, for the map
var panel_slots: Array[StandardMaterial3D] = []
var panel_fuses: Array[Node3D] = []
var exit_sign_mat: StandardMaterial3D
var powered := false
var rubble: MultiMeshInstance3D
var _cheap := false
var _cull_t := 0.0
var _floor_chunks: Array = []      # [mesh, 0 = ground only, 1 = first floor only]
var _floor_shown := -1
var _time := 0.0

const PATROL := [Vector3(0, 0, -3), Vector3(0, 0, -10), Vector3(0, 0, -16.5), Vector3(-9.5, 0, -16.5),
	Vector3(9.5, 0, -16.5), Vector3(0, 0, -25), Vector3(-3.6, 0, -1.5), Vector3(-4.2, 0, -9.2),
	Vector3(2.8, 0, -1.5), Vector3(3.2, 0, -10.5), Vector3(3.0, 0, -20.5), Vector3(-3.2, 0, -21),
	Vector3(0, UP_Y, -2.0), Vector3(0, UP_Y, -14.0), Vector3(-5.0, UP_Y, -16.5), Vector3(0.0, UP_Y, -24.0)]

func build(game_ref: Node) -> void:
	game = game_ref
	rng.seed = 1307
	_architecture()
	_doors()
	UpperFloor.architecture(self)
	_windows()
	_furnish()
	UpperFloor.furnish(self)
	_ceiling_details()
	_lighting()
	UpperFloor.lighting(self)
	_story_objects()
	UpperFloor.story(self)
	_decals_and_debris()
	_build_nav()
	_bake_static()

# ------------------------------------------------------------------ architecture

func solid(size: Vector3, pos: Vector3, yaw: float, nav := true) -> StaticBody3D:
	var b := Build.collider(self, size, pos)
	b.rotation_degrees.y = yaw
	var base := UP_Y if pos.y - size.y * 0.5 > UP_Y - 0.05 else 0.0       # which floor it stands on
	if nav and pos.y - base - size.y * 0.5 < 1.0:
		var a := deg_to_rad(yaw)
		var ex := absf(cos(a)) * size.x + absf(sin(a)) * size.z
		var ez := absf(sin(a)) * size.x + absf(cos(a)) * size.z
		(blockers_up if base > 0.0 else blockers).append(Rect2(pos.x - ex * 0.5, pos.z - ez * 0.5, ex, ez))
	return b

## A wall along X (z = at) or along Z (x = at). "openings" are door centres.
## mat_neg faces -axis, mat_pos faces +axis.
func _wall(along_x: bool, at: float, from: float, to: float, openings: Array, mat_neg: String, mat_pos: String) -> void:
	var cuts: Array = []
	var start := from - T * 0.5
	for o in openings:
		cuts.append([start, o - 0.65, 0.0, H])
		cuts.append([o - 0.65, o + 0.65, 2.36, H])
		start = o + 0.65
	cuts.append([start, to + T * 0.5, 0.0, H])
	for c in cuts:
		var length: float = c[1] - c[0]
		var height: float = c[3] - c[2]
		if length <= 0.01:
			continue
		var mid: float = (c[0] + c[1]) * 0.5
		var y: float = (c[2] + c[3]) * 0.5 + _y0
		for side in [-1.0, 1.0]:
			var m := _wall_mat(mat_neg if side < 0 else mat_pos)
			var off: float = at + side * T * 0.25
			# the tiny offset on one axis avoids z-fighting where walls cross
			var size := Vector3(length, height, T * 0.5) if along_x else Vector3(T * 0.5, height, length - 0.003)
			var pos := Vector3(mid, y, off) if along_x else Vector3(off, y, mid)
			Build.box(self, size, pos, m, Vector3.ZERO, 0.004)
		var full := Vector3(length, height, T) if along_x else Vector3(T, height, length)
		var wall_at := Vector3(mid, y, at) if along_x else Vector3(at, y, mid)
		solid(full, wall_at, 0)
		if height >= 2.0 and length >= 1.0:       # a wall hides what is behind it from the renderer
			var occ := OccluderInstance3D.new()
			var box := BoxOccluder3D.new()
			box.size = full - Vector3(0.04, 0.04, 0.04)
			occ.occluder = box
			occ.position = wall_at
			add_child(occ)
	var edge := from
	for o in openings + [to + 0.65]:
		var stop: float = minf(o - 0.65, to)
		if stop > edge:
			(plan_up if _y0 > 0.0 else plan).append([Vector2(edge, at), Vector2(stop, at)] if along_x else [Vector2(at, edge), Vector2(at, stop)])
		edge = o + 0.65
	for o in openings:
		_door_frame(along_x, at, o)

## Jambs, a head piece that closes the gap above the door, and moulded casing on both faces.
func _door_frame(along_x: bool, at: float, o: float) -> void:
	var jamb := DoorModel.trim_material()
	var place := func(along: float, y: float, across: float) -> Vector3:
		return Vector3(o + along, y + _y0, at + across) if along_x else Vector3(at + across, y + _y0, o + along)
	var shaped := func(along: float, height: float, depth: float) -> Vector3:
		return Vector3(along, height, depth) if along_x else Vector3(depth, height, along)
	for s in [-0.655, 0.655]:
		Build.box(self, shaped.call(0.055, 2.36, T + 0.012), place.call(s, 1.18, 0.0), jamb, Vector3.ZERO, 0.006)
	Build.box(self, shaped.call(1.31, 0.052, T + 0.012), place.call(0.0, 2.336, 0.0), jamb, Vector3.ZERO, 0.006)
	for face in [-1.0, 1.0]:
		var out: float = face * (T * 0.5 + 0.012)
		for s in [-0.715, 0.715]:
			Build.box(self, shaped.call(0.09, 2.4, 0.024), place.call(s, 1.2, out), jamb, Vector3.ZERO, 0.009)
			Build.box(self, shaped.call(0.03, 2.4, 0.014), place.call(s, 1.2, out + face * 0.016), jamb, Vector3.ZERO, 0.006)
		Build.box(self, shaped.call(1.54, 0.1, 0.028), place.call(0.0, 2.41, out), jamb, Vector3.ZERO, 0.009)

## Floor / ceiling split in pieces: the mobile renderer only allows a few lights per mesh.
func _slab(area: Rect2, y: float, mat: Material) -> void:
	var nx := int(ceil(area.size.x / 4.1))
	var nz := int(ceil(area.size.y / 4.1))
	var s := Vector2(area.size.x / nx, area.size.y / nz)
	for i in nx:
		for j in nz:
			Build.box(self, Vector3(s.x, 0.2, s.y), Vector3(area.position.x + s.x * (i + 0.5), y, area.position.y + s.y * (j + 0.5)), mat, Vector3.ZERO, 0.001)

## The slab between the two floors. It has a hole where the stairs come up, and it can be walked on.
func _first_floor_slab() -> void:
	var hx := STAIR_X
	var hz := STAIR_Z
	var parts := [Rect2(-12.3, -30.1, 12.3 + hx.x, 38.4), Rect2(hx.y, -30.1, 12.3 - hx.y, 38.4),
		Rect2(hx.x, -30.1, hx.y - hx.x, hz.x + 30.1), Rect2(hx.x, hz.y, hx.y - hx.x, 8.3 - hz.y)]
	var ceiling := Mats.pbr("ceiling", 0.42)
	var floor_mat := Mats.pbr("floor", 0.42, 0.0, Color(0.78, 0.76, 0.7))
	for r in parts:
		_slab(r, H + 0.1, ceiling)
		var c: Vector2 = r.get_center()
		Build.collider(self, Vector3(r.size.x, 0.2, r.size.y), Vector3(c.x, H + 0.1, c.y))
		var occ := OccluderInstance3D.new()          # the floor hides the other storey from the renderer
		var box := BoxOccluder3D.new()
		box.size = Vector3(r.size.x, 0.16, r.size.y)
		occ.occluder = box
		occ.position = Vector3(c.x, H + 0.1, c.y)
		add_child(occ)
		_floor_layer(r, UP_Y, floor_mat)
	_slab(Rect2(-12.3, -30.1, 24.6, 38.4), UP_Y + H + 0.1, ceiling)     # the first floor's own ceiling

## A thin layer of floor covering, split like the slabs.
func _floor_layer(area: Rect2, y: float, mat: Material) -> void:
	var nx := int(ceil(area.size.x / 4.1))
	var nz := int(ceil(area.size.y / 4.1))
	var s := Vector2(area.size.x / nx, area.size.y / nz)
	for i in nx:
		for j in nz:
			Build.box(self, Vector3(s.x, 0.012, s.y), Vector3(area.position.x + s.x * (i + 0.5), y + 0.006, area.position.y + s.y * (j + 0.5)), mat, Vector3.ZERO, 0.002)

func _wall_mat(kind: String) -> Material:
	match kind:
		"blue": return Mats.pbr("wall_blue", 1.0 / H)
		"tile": return Mats.pbr("tiles_white", 0.62, 0.0, Color(0.88, 0.9, 0.86))
		"concrete": return Mats.pbr("concrete", 0.45)
		_: return Mats.pbr("wall", 1.0 / H)

func _architecture() -> void:
	# floor and ceiling
	_slab(Rect2(-12.3, -30.7, 24.6, 39.0), -0.1, Mats.pbr("floor", 0.42))
	solid(Vector3(26, 0.2, 42), Vector3(0, -0.1, -11.5), 0, false)
	_first_floor_slab()
	for r in [Rect2(1.6, -15, 6.4, 8), Rect2(-9, -28, 7.4, 10), Rect2(1.6, -28, 7.4, 10)]:
		Build.box(self, Vector3(r.size.x, 0.012, r.size.y), Vector3(r.get_center().x, 0.0, r.get_center().y), Mats.pbr("tiles_white", 0.6, 0.0, Color(0.55, 0.57, 0.52)), Vector3.ZERO, 0.002)
	# walls: along X
	_wall(true, 8.0, -3, 3, [], "blue", "blue")
	_wall(true, 2.0, -8, -3, [], "blue", "concrete")
	_wall(true, 2.0, -3, 3, [0.0], "wall", "blue")
	_wall(true, 2.0, 3, 8, [], "concrete", "concrete")
	_wall(true, -7.0, -8, -1.6, [], "wall", "blue")
	_wall(true, -7.0, 1.6, 8, [], "tile", "concrete")
	_wall(true, -15.0, -12, -1.6, [], "wall", "wall")
	_wall(true, -15.0, 1.6, 12, [], "wall", "tile")
	_wall(true, -18.0, -12, -1.6, [-5.0], "tile", "wall")
	_wall(true, -18.0, 1.6, 12, [5.0], "tile", "wall")
	_wall(true, -28.0, -9, -1.6, [], "concrete", "tile")
	_wall(true, -28.0, 1.6, 9, [], "concrete", "tile")
	_wall(true, -30.0, -1.6, 1.6, [0.0], "concrete", "wall")
	# walls: along Z
	_wall(false, -3.0, 2, 8, [], "concrete", "blue")
	_wall(false, 3.0, 2, 8, [], "blue", "concrete")
	_wall(false, -8.0, -7, 2, [], "concrete", "blue")
	_wall(false, -8.0, -15, -7, [], "concrete", "wall")
	_wall(false, 8.0, -7, 2, [], "concrete", "concrete")
	_wall(false, 8.0, -15, -7, [], "tile", "concrete")
	_wall(false, -1.6, -7, 2, [-2.5], "blue", "wall")
	_wall(false, -1.6, -15, -7, [-11.0], "wall", "wall")
	_wall(false, 1.6, -7, 2, [-4.0], "wall", "concrete")
	_wall(false, 1.6, -15, -7, [-12.0], "wall", "tile")
	_wall(false, -12.0, -18, -15, [], "wall", "wall")
	_wall(false, 12.0, -18, -15, [], "wall", "wall")
	_wall(false, -1.6, -28, -18, [], "tile", "wall")
	_wall(false, 1.6, -28, -18, [], "wall", "tile")
	_wall(false, -1.6, -30, -28, [], "concrete", "wall")
	_wall(false, 1.6, -30, -28, [], "wall", "concrete")
	_wall(false, -9.0, -28, -18, [], "concrete", "tile")
	_wall(false, 9.0, -28, -18, [], "tile", "concrete")
	# outside the exit: night
	Build.box(self, Vector3(6, 4, 0.1), Vector3(0, 1.6, -33.0), Mats.glow(Color(0.25, 0.35, 0.55), 0.9))

func _door(pos: Vector3, yaw: float, swing: float, metal := false) -> Door:
	var d := Door.new()
	d.position = pos
	d.rotation_degrees.y = yaw
	add_child(d)
	d.setup(game, 1.3, metal)
	d.swing = swing
	d.force_ajar(0.0)
	doors.append(d)
	return d

func _doors() -> void:
	_door(Vector3(-0.65, 0, 2.0), 0, 1)                     # patient room
	_door(Vector3(-1.6, 0, -3.15), -90, -1)                 # ward
	_door(Vector3(1.6, 0, -3.35), 90, -1)                   # storage
	_door(Vector3(-1.6, 0, -11.65), -90, -1)                # office
	_door(Vector3(1.6, 0, -12.65), -90, 1)                  # bathroom
	_door(Vector3(-5.65, 0, -18.0), 0, 1, true)             # morgue
	_door(Vector3(4.35, 0, -18.0), 0, 1, true)              # surgery
	exit_door = _door(Vector3(-0.65, 0, -30.0), 0, 1, true)
	exit_door.locked = true
	exit_door.open_angle = 105.0
	doors[1].force_ajar(-24.0)
	doors[4].force_ajar(47.0)

## Barred window with moonlight. "pos" sits on the wall surface, yaw 0 faces +Z.
func _window(pos: Vector3, yaw: float, light_energy := 5.0) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = yaw
	add_child(n)
	var sky := Mats.glow(Color(0.16, 0.25, 0.42), 0.55)
	Build.box(n, Vector3(1.15, 1.2, 0.01), Vector3(0, 0, 0.006), sky, Vector3.ZERO, 0.002)
	var frame := Mats.pbr("wood", 1.5, 0.0, Color(0.4, 0.38, 0.35))
	for x in [-0.6, 0.0, 0.6]:
		Build.box(n, Vector3(0.06 if x != 0.0 else 0.035, 1.28, 0.07), Vector3(x, 0, 0.04), frame)
	for y in [-0.62, 0.08, 0.62]:
		Build.box(n, Vector3(1.26, 0.06 if y != 0.08 else 0.035, 0.07), Vector3(0, y, 0.04), frame)
	Build.box(n, Vector3(1.4, 0.05, 0.17), Vector3(0, -0.68, 0.085), frame)
	for i in 6:
		Build.cyl(n, 0.013, 1.3, Vector3(-0.47 + i * 0.188, 0, 0.13), Mats.pbr("metal_rust", 2.0, 0.6))
	var s := SpotLight3D.new()
	s.position = Vector3(0, 0.35, 0.088)
	s.rotation_degrees = Vector3(-32, 180, 0)
	s.light_color = Color(0.48, 0.64, 1.0)
	s.light_energy = light_energy
	s.light_volumetric_fog_energy = 4.0
	s.spot_range = 8.0
	s.spot_angle = 42.0
	s.shadow_enabled = true
	s.shadow_bias = 0.03
	s.distance_fade_enabled = true
	s.distance_fade_begin = 20.0
	s.distance_fade_shadow = 16.0
	n.add_child(s)

func _windows() -> void:
	_window(Vector3(2.9, 1.85, 5.2), -90)
	_window(Vector3(-7.9, 1.85, -4.3), 90)
	_window(Vector3(-7.9, 1.85, -0.9), 90, 4.0)
	_window(Vector3(-11.9, 1.85, -16.5), 90, 7.0)
	_window(Vector3(11.9, 1.85, -16.5), -90, 7.0)
	_window(Vector3(-7.9, 1.85, -9.2), 90, 3.0)

# ------------------------------------------------------------------ furniture

func _furnish() -> void:
	# patient room 13
	Props.bed(self, Vector3(-2.35, 0, 6.2), 0)
	Props.iv_stand(self, Vector3(-1.55, 0, 7.45))
	Props.table(self, Vector3(-2.5, 0, 4.45), 90, Vector3(0.8, 0.7, 0.55), false)
	Props.cabinet(self, Vector3(2.6, 0, 7.5), -90, 3)
	Props.chair(self, Vector3(1.9, 0, 3.4), 215, true)
	# main corridor
	Props.gurney(self, Vector3(1.0, 0, -8.0), 3, true)
	Props.wheelchair(self, Vector3(-1.0, 0, -6.1), 35)
	_locker(Vector3(1.22, 0, -0.35), -90)
	_locker(Vector3(-1.22, 0, -13.7), 90)
	Props.cabinet(self, Vector3(-1.22, 0, 0.9), 90, 4)
	# ward
	for z in [-5.55, -2.75, 0.2]:
		Props.bed(self, Vector3(-6.85, 0, z), 90, z < -1.0)
	Props.bed(self, Vector3(-3.7, 0, 0.35), 78)
	for z in [-4.15, -1.3]:
		Props.iv_stand(self, Vector3(-7.4, 0, z))
	_curtain(Vector3(-6.25, 0, -4.15), 1.5)
	_locker(Vector3(-2.7, 0, -6.58), 0)
	Props.wheelchair(self, Vector3(-4.3, 0, -3.9), 130)
	Props.chair(self, Vector3(-4.8, 0, -1.4), 40, true)
	# storage
	for z in [-5.6, -3.9, -2.2]:
		Props.shelf(self, Vector3(4.3, 0, z), 90, rng)
	Props.shelf(self, Vector3(4.0, 0, 1.55), 180, rng)
	Props.barrel(self, Vector3(2.8, 0, 0.4))
	Props.barrel(self, Vector3(3.5, 0, 0.75))
	Props.crate(self, Vector3(2.35, 0, -6.35), 0.7, 12)
	Props.crate(self, Vector3(2.3, 0.7, -6.4), 0.48, 38)
	Props.crate(self, Vector3(7.2, 0, 1.45), 0.8, -20)
	# office
	Props.table(self, Vector3(-5.9, 0, -11.2), 90, Vector3(1.6, 0.76, 0.8))
	Props.chair(self, Vector3(-6.75, 0, -11.1), 80)
	Props.chair(self, Vector3(-4.3, 0, -13.4), 200, true)
	for i in 4:
		Props.cabinet(self, Vector3(-6.9 + i * 0.66, 0, -14.6), 0, 4)
	Props.shelf(self, Vector3(-4.6, 0, -7.4), 180, rng)
	# bathroom
	for i in 3:
		Props.toilet_stall(self, Vector3(3.4 + i * 1.34, 0, -14.9), 0, [-8.0, -75.0, 4.0][i])
	for i in 4:
		Props.sink(self, Vector3(7.9, 0, -12.4 + i * 1.15), -90)
	Props.crate(self, Vector3(2.15, 0, -7.55), 0.5, 22)
	# cross corridor
	_locker(Vector3(-8.2, 0, -15.38), 180)
	_locker(Vector3(8.0, 0, -15.38), 180)
	Props.wheelchair(self, Vector3(7.2, 0, -17.35), -60)
	Props.gurney(self, Vector3(-9.8, 0, -17.35), 90, false)
	Props.crate(self, Vector3(2.4, 0, -15.5), 0.62, 30)
	Props.barrel(self, Vector3(-2.35, 0, -15.5))
	# morgue
	Props.morgue_wall(self, Vector3(-8.9, 0, -23.2), 90)
	Props.gurney(self, Vector3(-5.9, 0, -22.2), 90, true)
	Props.gurney(self, Vector3(-5.8, 0, -24.8), 84, true)
	Props.gurney(self, Vector3(-3.0, 0, -26.6), 0, false)
	Props.tool_tray(self, Vector3(-7.5, 0, -26.9), 0)
	Props.cabinet(self, Vector3(-2.05, 0, -22.4), -90, 3)
	_locker(Vector3(-2.02, 0, -19.2), -90)
	# surgery
	Props.operating_table(self, Vector3(5.3, 0, -23.3))
	Props.tool_tray(self, Vector3(6.35, 0, -23.1), 15)
	Props.tool_tray(self, Vector3(4.15, 0, -24.5), -25)
	for i in 3:
		Props.cabinet(self, Vector3(3.2 + i * 0.68, 0, -27.55), 0, 3)
	Props.iv_stand(self, Vector3(4.35, 0, -22.4))
	Props.gurney(self, Vector3(8.0, 0, -25.8), 8, true)
	_locker(Vector3(8.6, 0, -20.0), -90)

## Tall steel locker the player can hide in.
func _locker(pos: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = yaw
	add_child(n)
	var m := Props.green()
	for x in [-0.36, 0.36]:
		Build.box(n, Vector3(0.03, 2.05, 0.56), Vector3(x, 1.025, 0), m)
	Build.box(n, Vector3(0.75, 0.04, 0.58), Vector3(0, 2.06, 0), m)
	Build.box(n, Vector3(0.72, 0.08, 0.54), Vector3(0, 0.04, 0), m)
	Build.box(n, Vector3(0.72, 2.0, 0.025), Vector3(0, 1.03, -0.265), m)
	var door := Node3D.new()
	door.name = "door"
	n.add_child(door)
	# louvred door: real gaps so you can peek out while hiding
	Build.box(door, Vector3(0.7, 1.43, 0.022), Vector3(0, 0.74, 0.28), m)
	for x in [-0.31, 0.31]:
		Build.box(door, Vector3(0.08, 0.58, 0.022), Vector3(x, 1.745, 0.28), m)
	for i in 7:
		Build.box(door, Vector3(0.56, 0.022, 0.016), Vector3(0, 1.49 + i * 0.082, 0.28), m, Vector3(18, 0, 0), 0.004)
	Build.box(door, Vector3(0.7, 0.08, 0.022), Vector3(0, 2.0, 0.28), m)
	Build.box(door, Vector3(0.035, 0.16, 0.04), Vector3(0.24, 1.05, 0.3), Props.rust())
	var a := deg_to_rad(yaw)
	var ext := Vector2(absf(cos(a)) * 0.78 + absf(sin(a)) * 0.6, absf(sin(a)) * 0.78 + absf(cos(a)) * 0.6)
	(blockers_up if pos.y > UP_Y * 0.5 else blockers).append(Rect2(pos.x - ext.x * 0.5, pos.z - ext.y * 0.5, ext.x, ext.y))
	var it := Interactable.make(self, Vector3(0.76, 2.05, 0.58), pos + Vector3(0, 1.03, 0),
		func() -> String: return tr("الاختباء في الخزانة"),
		func() -> void: game.player.enter_locker(n), true)
	it.rotation_degrees.y = yaw
	n.set_meta("body", it)
	lockers.append(n)

func _curtain(pos: Vector3, width: float) -> void:
	var m: StandardMaterial3D = Mats.pbr("fabric", 0.9, 0.0, Color(0.42, 0.5, 0.45)).duplicate()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 60
	var ny := 12
	for j in ny + 1:
		var v := float(j) / ny
		for i in nx + 1:
			var u := float(i) / nx
			var low := 0.3 + (sin(u * 37.0) * sin(u * 91.0) * 0.12 if u > 0.55 else 0.0) + maxf(u - 0.8, 0.0) * 2.2
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3((u - 0.5) * width, lerpf(low, 2.15, v), sin(u * 42.0) * 0.055 * (1.1 - v * 0.5)))
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			for k in [a, a + nx + 1, a + 1, a + 1, a + nx + 1, a + nx + 2]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	Build.add(self, st.commit(), m, pos)
	Build.tube(self, pos + Vector3(-width * 0.55, 2.18, 0), pos + Vector3(width * 0.55, 2.18, 0), 0.014, Props.steel())
	for s in [-0.55, 0.55]:
		Build.tube(self, pos + Vector3(width * s, 2.18, 0), pos + Vector3(width * s, H, 0), 0.01, Props.steel())

func _ceiling_details() -> void:
	var pipe := Mats.pbr("metal_rust", 1.5, 0.55)
	var pipe2 := Mats.pbr("metal_paint", 1.5, 0.35, Color(0.6, 0.62, 0.55))
	for run in [[Vector3(-1.3, 2.98, 1.9), Vector3(-1.3, 2.98, -14.9), 0.075], [Vector3(-1.05, 3.06, 1.9), Vector3(-1.05, 3.06, -14.9), 0.04],
			[Vector3(1.32, 3.02, 1.9), Vector3(1.32, 3.02, -14.9), 0.05], [Vector3(-11.9, 2.95, -17.6), Vector3(11.9, 2.95, -17.6), 0.07],
			[Vector3(-11.9, 3.07, -17.35), Vector3(11.9, 3.07, -17.35), 0.035], [Vector3(1.28, 2.97, -18.1), Vector3(1.28, 2.97, -29.9), 0.07]]:
		var a: Vector3 = run[0]
		var b: Vector3 = run[1]
		var r: float = run[2]
		Build.tube(self, a, b, r, pipe if r > 0.06 else pipe2)
		var count := int(a.distance_to(b) / 1.9)
		for i in count:
			var p := a.lerp(b, (i + 0.5) / count)
			var c := Build.torus(self, r * 0.9, r * 1.28, p, pipe)
			c.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
			Build.box(self, Vector3(0.018, H - p.y, 0.018), Vector3(p.x, (H + p.y) * 0.5, p.z), pipe)
	# sagging cables
	var black := Mats.flat(Color(0.012, 0.012, 0.012), 0.55)
	for c in [[Vector3(-1.2, 3.15, -2.0), Vector3(0.9, 3.15, -3.6), 0.55], [Vector3(1.4, 3.1, -9.5), Vector3(0.2, 3.18, -12.0), 0.8],
			[Vector3(-4.0, 3.18, -15.2), Vector3(-2.2, 3.18, -17.6), 0.65], [Vector3(-0.8, 3.18, -21.0), Vector3(1.1, 3.1, -23.5), 0.5],
			[Vector3(-3.0, 3.18, -2.0), Vector3(-5.5, 3.18, -3.0), 0.7]]:
		var prev: Vector3 = c[0]
		for i in range(1, 15):
			var t := i / 14.0
			var p: Vector3 = (c[0] as Vector3).lerp(c[1], t) - Vector3(0, sin(t * PI) * float(c[2]), 0)
			Build.tube(self, prev, p, 0.011, black)
			prev = p
	# one cable hanging loose
	Build.tube(self, Vector3(0.9, 3.15, -3.6), Vector3(0.86, 2.25, -3.57), 0.011, black)

# ------------------------------------------------------------------ light

## mode: "steady", "flicker", "dying", "dead", "pulse"
func _lamp(pos: Vector3, color: Color, energy: float, rangev: float, mode: String, shadow := true) -> void:
	var mat := Mats.glow(color, 3.5)
	Build.box(self, Vector3(0.34, 0.07, 1.25), pos + Vector3(0, 0.0, 0), Props.paint())
	for x in [-0.075, 0.075]:
		Build.cyl(self, 0.028, 1.12, pos + Vector3(x, -0.05, 0), mat if mode != "dead" else Mats.flat(Color(0.2, 0.21, 0.2), 0.2), Vector3(90, 0, 0))
	if mode == "dead":
		return
	var l := OmniLight3D.new()
	l.position = pos + Vector3(0, -0.28, 0)
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rangev
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadow
	l.light_volumetric_fog_energy = 1.4
	l.distance_fade_enabled = true
	l.distance_fade_begin = 22.0
	l.distance_fade_shadow = 15.0
	add_child(l)
	lights.append({"light": l, "mat": mat, "energy": energy, "mode": mode, "seed": rng.randf() * 100.0})

func _lighting() -> void:
	var fluo := Color(0.75, 0.87, 0.78)
	_lamp(Vector3(0, 3.13, -0.6), fluo, 0.85, 5.5, "flicker")
	_lamp(Vector3(0, 3.13, -5.5), fluo, 0.8, 5.0, "dead")
	_lamp(Vector3(0, 3.13, -10.0), fluo, 1.0, 5.5, "dying")
	_lamp(Vector3(0, 3.13, -21.5), fluo, 0.7, 5.0, "flicker")
	_lamp(Vector3(4.8, 3.13, -10.8), Color(0.65, 0.82, 1.0), 0.7, 5.5, "dying")
	_lamp(Vector3(-5.2, 3.13, -23.5), Color(0.5, 0.78, 0.82), 0.75, 6.0, "steady")
	_lamp(Vector3(-4.8, 3.13, -2.5), fluo, 0.6, 4.5, "dead")
	# bare warm bulb in the patient room
	var bulb := Mats.glow(Color(1.0, 0.65, 0.3), 6.0)
	Build.tube(self, Vector3(0.1, H, 5.0), Vector3(0.1, 2.72, 5.0), 0.006, Mats.flat(Color.BLACK, 0.5))
	Build.cyl(self, 0.035, 0.06, Vector3(0.1, 2.7, 5.0), Props.rust())
	var bm := Build.sphere(self, 0.045, Vector3(0.1, 2.63, 5.0), bulb, Vector3(1, 1.25, 1))
	bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var warm := OmniLight3D.new()
	warm.position = Vector3(0.1, 2.5, 5.0)
	warm.light_color = Color(1.0, 0.68, 0.38)
	warm.light_energy = 1.25
	warm.omni_range = 6.0
	warm.shadow_enabled = true
	add_child(warm)
	lights.append({"light": warm, "mat": bulb, "energy": 1.25, "mode": "flicker", "seed": 3.0})
	# red emergency lamps in the cross corridor
	for x in [-6.5, 6.5, 0.0]:
		var z := -17.82 if x != 0.0 else -15.2
		if x == 0.0:
			continue
		var red := Mats.glow(Color(1.0, 0.06, 0.02), 4.0)
		Build.box(self, Vector3(0.3, 0.14, 0.1), Vector3(x, 2.65, z - 0.02), Props.rust())
		Build.sphere(self, 0.07, Vector3(x, 2.65, z + 0.04), red, Vector3(1.4, 0.8, 0.8))
		var l := OmniLight3D.new()
		l.position = Vector3(x, 2.55, z + 0.35)
		l.light_color = Color(1.0, 0.09, 0.04)
		l.light_energy = 0.9
		l.omni_range = 6.5
		l.shadow_enabled = true
		l.light_volumetric_fog_energy = 2.0
		add_child(l)
		lights.append({"light": l, "mat": red, "energy": 0.9, "mode": "pulse", "seed": x})
	# surgical lamp, still running on its battery
	var head := Vector3(5.3, 2.35, -23.3)
	Build.tube(self, Vector3(5.3, H, -23.3), Vector3(5.3, 2.5, -23.3), 0.035, Props.steel())
	Build.cyl(self, 0.42, 0.14, head + Vector3(0, 0.06, 0), Props.paint(), Vector3.ZERO, 0.18)
	var sm := Mats.glow(Color(0.9, 0.95, 0.85), 3.0)
	Build.cyl(self, 0.09, 0.02, head + Vector3(0, -0.02, 0), sm)
	for i in 6:
		Build.cyl(self, 0.07, 0.02, head + Vector3(cos(i * PI / 3.0) * 0.24, -0.02, sin(i * PI / 3.0) * 0.24), sm)
	var s := SpotLight3D.new()
	s.position = head + Vector3(0, -0.08, 0)
	s.rotation_degrees.x = -90
	s.light_color = Color(0.88, 0.95, 0.85)
	s.light_energy = 3.2
	s.spot_range = 4.5
	s.spot_angle = 48.0
	s.shadow_enabled = true
	s.light_volumetric_fog_energy = 3.0
	add_child(s)
	lights.append({"light": s, "mat": sm, "energy": 3.2, "mode": "dying", "seed": 51.0})
	# desk lamp in the office
	var dm := Mats.glow(Color(1.0, 0.72, 0.4), 3.0)
	Build.cyl(self, 0.09, 0.025, Vector3(-6.0, 0.8, -11.8), Props.rust())
	Build.tube(self, Vector3(-6.0, 0.8, -11.8), Vector3(-5.97, 1.12, -11.72), 0.012, Props.rust())
	Build.cyl(self, 0.11, 0.1, Vector3(-5.95, 1.13, -11.66), Props.green(), Vector3(32, 0, 0), 0.045)
	Build.sphere(self, 0.028, Vector3(-5.95, 1.09, -11.64), dm)
	var d := OmniLight3D.new()
	d.position = Vector3(-5.9, 1.03, -11.55)
	d.light_color = Color(1.0, 0.7, 0.38)
	d.light_energy = 0.7
	d.omni_range = 4.0
	d.shadow_enabled = true
	add_child(d)
	lights.append({"light": d, "mat": dm, "energy": 0.7, "mode": "steady", "seed": 9.0})
	# exit sign
	exit_sign_mat = Mats.glow(Color(0.9, 0.08, 0.03), 1.6)
	Build.box(self, Vector3(0.74, 0.26, 0.06), Vector3(0, 2.74, -29.86), exit_sign_mat)
	_label(tr("مَخْرَج"), Vector3(0, 2.74, -29.82), 0, 0.0034, Color(1, 0.95, 0.9), true)
	var el := OmniLight3D.new()
	el.position = Vector3(0, 2.55, -29.3)
	el.light_color = Color(1.0, 0.15, 0.08)
	el.light_energy = 0.5
	el.omni_range = 3.5
	el.name = "exit_light"
	add_child(el)

func set_powered() -> void:
	powered = true
	exit_sign_mat.emission = Color(0.1, 1.0, 0.35)
	exit_sign_mat.albedo_color = Color(0.02, 0.2, 0.07)
	exit_sign_mat.emission_energy_multiplier = 0.55
	var el: OmniLight3D = get_node("exit_light")
	el.light_color = Color(0.15, 1.0, 0.4)
	el.light_energy = 0.6
	exit_door.locked = false
	for d in lights:
		if d.mode == "dying":
			d.mode = "flicker"

## Performance mode: only lamps close to the player are lit, and there is less rubble.
func set_cheap(cheap: bool) -> void:
	_cheap = cheap
	_cull_t = 0.0
	rubble.multimesh.visible_instance_count = int(rubble.multimesh.instance_count * 0.3) if cheap else -1
	if not cheap:
		for node in find_children("*", "Light3D", true, false):
			(node as Light3D).visible = true

func _cull_other_floor_lights() -> void:
	var from: Vector3 = game.player.global_position
	for node in find_children("*", "Light3D", true, false):
		var light := node as Light3D
		var d := light.global_position - from
		var other := absf(d.y) > 2.2 and not light.is_in_group("glint")
		d.y = 0
		light.visible = not (other and d.length() > 3.5)

func _cull_lights() -> void:
	var from: Vector3 = game.player.global_position
	for node in find_children("*", "Light3D", true, false):
		var light := node as Light3D
		var flat := light.global_position - from
		var other_floor := absf(flat.y) > 2.2 and not light.is_in_group("glint")
		flat.y = 0
		var reach := 2.5 if light.is_in_group("glint") else (13.0 if light is SpotLight3D else 8.5)
		light.visible = flat.length() < reach and not (other_floor and flat.length() > 3.5)

## Every lamp dies for a few seconds.
func blackout(seconds: float) -> void:
	_dark_total = seconds
	_dark_left = seconds

func dark() -> bool:
	return _dark_left > 0.0

## Nobody sees the other floor except through the stairwell, so its walls are not drawn at all.
## Phones have no occlusion culling, so this is what keeps the second floor from costing frames.
func _cull_floors(force := false) -> void:
	var from: Vector3 = game.player.global_position
	var near_stairs := Rect2(STAIR_X.x - 3.5, STAIR_Z.x - 4.0, STAIR_X.y - STAIR_X.x + 7.0, STAIR_Z.y - STAIR_Z.x + 8.0).has_point(Vector2(from.x, from.z))
	var now := (1 if from.y > UP_Y - 0.5 else 0) + (2 if near_stairs else 0)
	if now == _floor_shown and not force:
		return
	_floor_shown = now
	var on := now & 1
	for entry in _floor_chunks:
		(entry[0] as MeshInstance3D).visible = near_stairs or entry[1] == on

func _process(delta: float) -> void:
	_time += delta
	_dark_left = maxf(_dark_left - delta, 0.0)
	_cull_t -= delta
	if _cull_t <= 0.0:
		_cull_t = 0.25
		_cull_floors()
		if _cheap:
			_cull_lights()
		else:
			_cull_other_floor_lights()
	for d in lights:
		var k := 1.0
		var s: float = d.seed
		match d.mode:
			"flicker":
				var v := sin(_time * 11.0 + s) * sin(_time * 4.3 + s * 2.0) * sin(_time * 1.7 + s)
				k = 0.12 if v > 0.42 and fmod(_time * 23.0, 1.0) > 0.4 else 1.0 - 0.05 * sin(_time * 60.0)
			"dying":
				var v := sin(_time * 0.9 + s) + sin(_time * 2.3 + s * 3.0)
				k = (1.0 if fmod(_time * 13.0 + sin(_time * 31.0), 1.0) > 0.35 else 0.05) if v > 0.7 else (0.06 if v < -0.9 else 0.75)
			"pulse":
				k = 0.65 + 0.35 * sin(_time * 2.1 + s)
		if _dark_left > 0.0:
			# out at once, then they stutter back to life
			var since := _dark_total - _dark_left
			if _dark_left > 0.8 or since < 0.1:
				k = 0.0
			else:
				k *= 1.0 if fmod(_dark_left * 17.0 + s, 1.0) > 0.55 else 0.0
		if absf(float(d.get("shown", -1.0)) - k) > 0.002:      # steady lamps need no new values every frame
			d["shown"] = k
			d.light.light_energy = d.energy * k
			d.mat.emission_energy_multiplier = 0.1 + 3.4 * k

# ------------------------------------------------------------------ story objects

func _label(text: String, pos: Vector3, yaw: float, px: float, color: Color, unshaded := false) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Face.bold()
	l.font_size = 64
	l.pixel_size = px
	l.modulate = color
	l.outline_size = 0
	l.shaded = not unshaded
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	l.position = pos
	l.rotation_degrees.y = yaw
	add_child(l)
	return l

func _story_objects() -> void:
	var blood := Color(0.36, 0.015, 0.008, 0.95)
	_label(tr("لا تنظر خلفك"), Vector3(-4.35, 1.75, -6.885), 0, 0.0056, blood)
	_label(tr("هو يسمع خطواتك"), Vector3(-11.0, 1.7, -17.885), 0, 0.0045, blood)
	_label(tr("١٣"), Vector3(0.0, 2.72, 1.885), 180, 0.004, Color(0.05, 0.05, 0.04))
	var signs := [[tr("المشرحة"), Vector3(-5.0, 2.74, -17.88), 0.0], [tr("غرفة العمليات"), Vector3(5.0, 2.74, -17.88), 0.0],
		[tr("← المشرحة      العمليات →"), Vector3(0, 2.62, -17.88), 0.0]]
	for s in signs:
		if str(s[0]).begins_with("←"):
			continue
		Build.box(self, Vector3(1.15, 0.27, 0.025), (s[1] as Vector3) + Vector3(0, 0, -0.01), Mats.flat(Color(0.55, 0.53, 0.43), 0.6))
		_label(s[0], (s[1] as Vector3) + Vector3(0, 0, 0.008), s[2], 0.0027, Color(0.06, 0.05, 0.04))
	# fuse panel
	var px := -1.5
	Build.box(self, Vector3(0.14, 0.9, 0.78), Vector3(px + 0.07, 1.35, -28.6), Props.paint())
	Build.box(self, Vector3(0.02, 0.72, 0.62), Vector3(px + 0.145, 1.33, -28.6), Props.rust())
	Build.box(self, Vector3(0.03, 0.9, 0.7), Vector3(px + 0.4, 1.35, -27.93), Props.paint(), Vector3(0, 55, 0))
	for i in 3:
		var z := -28.8 + i * 0.2
		var led := Mats.glow(Color(1.0, 0.07, 0.02), 2.5)
		panel_slots.append(led)
		Build.sphere(self, 0.022, Vector3(px + 0.17, 1.6, z), led)
		for y in [1.18, 1.42]:
			Build.box(self, Vector3(0.05, 0.035, 0.085), Vector3(px + 0.175, y, z), Props.steel())
		var f := _fuse_model(Vector3(px + 0.19, 1.3, z))
		f.visible = false
		panel_fuses.append(f)
		f.set_meta("dynamic", true)
	_label(tr("لوحة الكهرباء"), Vector3(px + 0.13, 2.14, -28.6), 90, 0.0026, Color(0.85, 0.75, 0.2))
	Interactable.make(self, Vector3(0.3, 0.95, 0.8), Vector3(px + 0.15, 1.35, -28.6),
		func() -> String: return game.panel_prompt(), func() -> void: game.use_panel())
	Build.tube(self, Vector3(px + 0.06, 1.8, -28.6), Vector3(px + 0.06, 3.2, -28.6), 0.03, Props.rust())

	_pickup("flashlight", Vector3(-2.45, 0.78, 4.3), tr("التقاط المصباح اليدوي"))
	for p in [Vector3(-3.75, 0.66, 0.4), Vector3(2.35, 1.23, -6.4), Vector3(7.7, 0.945, -10.1), Vector3(-9.8, 0.91, -17.35), Vector3(4.2, 0.93, -24.5)]:
		_pickup("battery", p, tr("التقاط بطارية"))
	_note(Vector3(-2.47, 0.73, 4.7), tr("ملاحظة بجانب السرير"),
		tr("إلى من يستيقظ هنا...\n\nقطعوا الكهرباء وأقفلوا باب الخروج في آخر الممر.\nتحتاج إلى ثلاثة فيوزات لتشغيل اللوحة.\n\nخذ المصباح. وإذا سمعت أنفاساً... اختبئ في خزانة."))
	_note(Vector3(-5.9, 0.795, -10.55), tr("سجل الطبيب المناوب"),
		tr("الليلة السابعة.\n\nالمريض في الغرفة ١٣ لم يعد يشبه البشر. يسمع وقع الأقدام من آخر الممر، فلا تركض إلا إذا رآك.\n\nوزّعت الفيوزات: واحد هنا في مكتبي، وواحد في المشرحة، والأخير في غرفة العمليات."))
	_note(Vector3(2.35, 1.19, -6.2), tr("ورقة ممزقة"),
		tr("...ضوء المصباح يجذبه من بعيد.\nأطفئه حين يقترب.\n\nلا يستطيع رؤيتك داخل الخزانة، ما لم يرَك وأنت تدخلها.\n\nارمِ زجاجة بعيداً وسيذهب نحو صوت تحطمها."))

func _fuse_model(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	Build.cyl(n, 0.034, 0.15, Vector3.ZERO, Mats.flat(Color(0.72, 0.62, 0.42), 0.25))
	var brass := Mats.flat(Color(0.85, 0.6, 0.22), 0.28, 1.0)
	for y in [-0.09, 0.09]:
		Build.cyl(n, 0.04, 0.045, Vector3(0, y, 0), brass)
	Build.cyl(n, 0.0355, 0.04, Vector3.ZERO, Mats.flat(Color(0.5, 0.05, 0.02), 0.5))
	return n

## Puts this round's fuses and bottles in the building (once, when the round begins).
func place_loot(seed_value: int, difficulty: int) -> void:
	if not loot.is_empty():
		return
	loot = Rules.layout(seed_value, difficulty)
	for spot in loot.fuses:
		_pickup("fuse", spot[0], tr("التقاط الفيوز"))
	for spot in loot.bottles:
		_pickup("bottle", spot[0], tr("التقاط الزجاجة"))
	if _cheap:
		_cull_lights()

func _pickup(kind: String, pos: Vector3, text: String) -> void:
	var n: Node3D
	match kind:
		"bottle":
			n = Node3D.new()
			n.position = pos
			add_child(n)
			Bottle.model(n)
		"fuse":
			n = _fuse_model(pos + Vector3(0, 0.0, 0))
			n.rotation_degrees = Vector3(0, rng.randf() * 360.0, 90)
		"battery":
			n = Node3D.new()
			n.position = pos
			add_child(n)
			for x in [-0.025, 0.025]:
				Build.cyl(n, 0.021, 0.11, Vector3(x, 0, 0), Mats.flat(Color(0.75, 0.55, 0.05), 0.3, 0.5), Vector3(90, 0, 0))
				Build.cyl(n, 0.022, 0.035, Vector3(x, 0, 0.025), Mats.flat(Color(0.03, 0.03, 0.03), 0.4), Vector3(90, 0, 0))
				Build.cyl(n, 0.008, 0.012, Vector3(x, 0, 0.061), Props.steel(), Vector3(90, 0, 0))
		"flashlight":
			n = Node3D.new()
			n.position = pos
			n.rotation_degrees.y = 25
			add_child(n)
			var black := Mats.flat(Color(0.03, 0.03, 0.032), 0.35, 0.7)
			var steel := Mats.flat(Color(0.62, 0.64, 0.66), 0.3, 0.9)
			Build.cyl(n, 0.027, 0.19, Vector3.ZERO, black, Vector3(90, 0, 0))
			Build.cyl(n, 0.042, 0.07, Vector3(0, 0, -0.12), black, Vector3(90, 0, 0), 0.03)
			Build.cyl(n, 0.0285, 0.012, Vector3(0, 0, -0.04), steel, Vector3(90, 0, 0))
			Build.cyl(n, 0.0285, 0.012, Vector3(0, 0, 0.05), steel, Vector3(90, 0, 0))
			Build.cyl(n, 0.043, 0.01, Vector3(0, 0, -0.158), steel, Vector3(90, 0, 0))
			Build.cyl(n, 0.035, 0.008, Vector3(0, 0, -0.164), Mats.glow(Color(1.0, 0.95, 0.75), 2.2), Vector3(90, 0, 0))
	n.set_meta("dynamic", true)
	var glint := OmniLight3D.new()       # faint glint so objectives can be spotted
	glint.light_color = Color(1.0, 0.78, 0.4)
	var special := kind == "flashlight" or kind == "bottle"
	glint.light_energy = 0.55 if special else 0.09
	glint.omni_range = 1.4 if special else 0.7
	glint.position = pos + Vector3(0, 0.34 if kind == "bottle" else 0.22, 0)
	glint.add_to_group("glint")
	add_child(glint)
	var halo := _halo(pos + Vector3(0, 0.1 if kind == "bottle" else 0.04, 0), 0.5 if special else 0.3, kind)
	var id := _next_pickup
	_next_pickup += 1
	var box := Vector3(0.24, 0.32, 0.24) if kind == "bottle" else Vector3(0.34, 0.24, 0.34)
	var it := Interactable.make(self, box, pos + Vector3(0, 0.14 if kind == "bottle" else 0.0, 0),
		func() -> String: return text,
		func() -> void: game.take_pickup(id))
	it.set_meta("kind", kind)
	pickups[id] = {"kind": kind, "nodes": [n, glint, it, halo]}

## A soft pulsing glow, always facing you, so small things can be found in the dark.
func _halo(pos: Vector3, size: float, kind: String) -> MeshInstance3D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = {"flashlight": Color(1.0, 0.93, 0.7), "bottle": Color(0.6, 1.0, 0.65), "fuse": Color(1.0, 0.7, 0.3)}.get(kind, Color(1.0, 0.85, 0.5)) * Color(1, 1, 1, 0.5)
	m.no_depth_test = false
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("dynamic", true)
	add_child(mi)
	var tw := mi.create_tween().set_loops()
	tw.tween_property(m, "albedo_color:a", 0.18, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(m, "albedo_color:a", 0.55, 1.1).set_trans(Tween.TRANS_SINE)
	return mi

## Removes a pickup and returns its kind ("" if someone already took it).
## With "to" (the camera of whoever took it) the thing flies into their hand instead of vanishing.
func remove_pickup(id: int, to: Node3D = null) -> String:
	if not pickups.has(id):
		return ""
	var entry: Dictionary = pickups[id]
	pickups.erase(id)
	for i in entry.nodes.size():
		var node: Node = entry.nodes[i]
		if i == 0 and to != null and node is Node3D:
			_fly(node as Node3D, to)
		else:
			node.queue_free()
	return entry.kind

func _fly(node: Node3D, to: Node3D) -> void:
	var end := to.global_position + to.global_transform.basis * ViewModel.GRAB_AT
	var tw := node.create_tween().set_parallel(true)
	tw.tween_property(node, "global_position", end, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(node, "scale", Vector3.ONE * 0.4, 0.3)
	tw.chain().tween_callback(node.queue_free)

func _note(pos: Vector3, title: String, body: String) -> void:
	var paper := Mats.flat(Color(0.58, 0.53, 0.38), 0.95)
	var yaw := rng.randf_range(-25, 25)
	Build.box(self, Vector3(0.2, 0.004, 0.27), pos, paper, Vector3(0, yaw, 0), 0.001)
	for i in 8:
		Build.box(self, Vector3(0.14 - (i % 3) * 0.02, 0.001, 0.006), pos + Vector3(0, 0.003, -0.09 + i * 0.025).rotated(Vector3.ZERO.direction_to(Vector3.UP), 0.0), Mats.flat(Color(0.07, 0.06, 0.05), 0.9), Vector3(0, yaw, 0), 0.0004)
	var it := Interactable.make(self, Vector3(0.3, 0.12, 0.34), pos,
		func() -> String: return tr("قراءة: ") + title,
		func() -> void: game.hud.show_note(title, body))
	it.set_meta("kind", "note")

# ------------------------------------------------------------------ decals & debris

func _decal(tex: String, pos: Vector3, size: float, rot_deg: Vector3, alpha := 1.0) -> void:
	if Gfx.is_compat():
		_flat_decal(tex, pos, size, rot_deg, alpha)
		return
	var d := Decal.new()
	d.texture_albedo = load("res://assets/textures/%s.png" % tex)
	d.size = Vector3(size, 0.16, size)
	d.position = pos
	d.rotation_degrees = rot_deg
	d.albedo_mix = 0.96
	d.modulate = Color(1, 1, 1, alpha)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.distance_fade_enabled = true
	d.distance_fade_begin = 18.0
	add_child(d)

func _flat_decal(tex: String, pos: Vector3, size: float, rot_deg: Vector3, alpha: float) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/%s.png" % tex)
	m.albedo_color = Color(1, 1, 1, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.45 if tex == "decal_blood" else 0.95
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var q := Build.add(self, plane, m, pos, rot_deg)
	# lift off the surface; a random extra hair stops overlapping stains from flickering
	q.position += q.basis.y * (0.009 + rng.randf() * 0.002)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.set_meta("dynamic", true)

func _decals_and_debris() -> void:
	for p in [Vector3(0.2, 0, -7.0), Vector3(-0.5, 0, -17.0), Vector3(4.9, 0, -22.5), Vector3(5.9, 0, -24.2), Vector3(-5.2, 0, -3.4), Vector3(0.3, 0, -26.0)]:
		_decal("decal_blood", p, rng.randf_range(0.7, 1.5), Vector3(0, rng.randf() * 360.0, 0))
	for i in 9:   # drag trail leading to the morgue
		_decal("decal_blood", Vector3(-0.4 - i * 0.52, 0, -16.2 - sin(i * 0.7) * 0.3 - maxf(i - 5, 0) * 0.35), 0.55, Vector3(0, i * 71.0, 0), 0.75)
	_decal("decal_blood", Vector3(1.5, 1.45, -14.2), 0.85, Vector3(0, 0, 90), 0.9)
	_decal("decal_blood", Vector3(-3.9, 1.2, -17.9), 0.7, Vector3(90, 0, 0), 0.85)
	for i in 46:
		var p: Vector3 = PATROL[rng.randi() % PATROL.size()]
		p += Vector3(rng.randf_range(-1.8, 1.8), 0, rng.randf_range(-1.8, 1.8))
		_decal("decal_dirt", p, rng.randf_range(0.8, 2.2), Vector3(0, rng.randf() * 360.0, 0), 0.85)
	# rubble, flakes and paper litter
	var chunk := Build.rounded_box(Vector3(1, 0.55, 0.8), 0.12, 1)
	var rubble_t: Array[Transform3D] = []
	var paper_t: Array[Transform3D] = []
	var zones := [Rect2(-1.5, -15, 3.0, 16.8), Rect2(-11.8, -17.9, 23.6, 2.8), Rect2(-7.8, -6.8, 6.0, 8.6),
		Rect2(1.8, -6.8, 6.0, 8.6), Rect2(-7.8, -14.8, 6.0, 7.6), Rect2(-8.8, -27.8, 7.0, 9.6), Rect2(1.8, -27.8, 7.0, 9.6),
		Rect2(-1.5, -29.8, 3.0, 11.6), Rect2(-2.8, 2.2, 5.6, 5.6)]
	for z in zones:
		var area: float = z.size.x * z.size.y
		for i in int(area * 3.2):
			var x := rng.randf_range(z.position.x, z.end.x)
			var zz := rng.randf_range(z.position.y, z.end.y)
			if rng.randf() < 0.7:     # most rubble gathers along the walls
				if z.size.x < z.size.y:
					x = (z.position.x if rng.randf() < 0.5 else z.end.x) + rng.randf_range(-0.16, 0.16)
					x = clampf(x, z.position.x, z.end.x)
				else:
					zz = (z.position.y if rng.randf() < 0.5 else z.end.y) + rng.randf_range(-0.16, 0.16)
					zz = clampf(zz, z.position.y, z.end.y)
			var s := pow(rng.randf(), 3.0) * 0.085 + 0.012
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(Vector3(s, s * rng.randf_range(0.35, 1.0), s))
			rubble_t.append(Transform3D(b, Vector3(x, s * 0.18, zz)))
		for i in int(area * 0.22):
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.04, 0.04), rng.randf() * TAU, rng.randf_range(-0.04, 0.04)))
			paper_t.append(Transform3D(b, Vector3(rng.randf_range(z.position.x + 0.2, z.end.x - 0.2), 0.012 + rng.randf() * 0.004, rng.randf_range(z.position.y + 0.2, z.end.y - 0.2))))
	rubble = _multi(chunk, Mats.pbr("concrete", 2.5, 0.0, Color(0.9, 0.85, 0.75)), rubble_t)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(0.21, 0.29)
	_multi(sheet, Mats.local("fabric", 0.6, 0.0, Color(0.8, 0.76, 0.62)), paper_t)

func _multi(mesh: Mesh, mat: Material, xforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	return mi

# ------------------------------------------------------------------ navigation

func _build_nav() -> void:
	_nav_grid(astar, blockers)
	_nav_grid(astar_up, blockers_up)

func _nav_grid(grid: AStarGrid2D, rects: Array[Rect2]) -> void:
	grid.region = Rect2i(Vector2i.ZERO, GRID_SIZE)
	grid.cell_size = Vector2(CELL, CELL)
	grid.offset = GRID_MIN
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for r in rects:
		var g := r.grow(0.24)
		var a := to_cell(Vector3(g.position.x, 0, g.position.y))
		var b := to_cell(Vector3(g.end.x, 0, g.end.y))
		for x in range(a.x, b.x + 1):
			for y in range(a.y, b.y + 1):
				var c := Vector2i(x, y)
				if grid.is_in_boundsv(c) and g.has_point(grid.get_point_position(c)):
					grid.set_point_solid(c, true)

func to_cell(p: Vector3) -> Vector2i:
	var c := Vector2i(((Vector2(p.x, p.z) - GRID_MIN) / CELL).round())
	return c.clamp(Vector2i.ZERO, GRID_SIZE - Vector2i.ONE)

## 0 for the ground floor, 1 for the first floor.
func floor_of(p: Vector3) -> int:
	return 1 if p.y > UP_Y * 0.5 else 0

func _grid(floor_index: int) -> AStarGrid2D:
	return astar_up if floor_index == 1 else astar

func free_cell(p: Vector3, floor_index := -1) -> Vector2i:
	var grid := _grid(floor_of(p) if floor_index < 0 else floor_index)
	var c := to_cell(p)
	if not grid.is_point_solid(c):
		return c
	for r in range(1, 10):
		var best := Vector2i(-1, -1)
		var bd := INF
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var q := c + Vector2i(x, y)
				if grid.is_in_boundsv(q) and not grid.is_point_solid(q):
					var d := grid.get_point_position(q).distance_to(Vector2(p.x, p.z))
					if d < bd:
						bd = d
						best = q
		if best.x >= 0:
			return best
	return c

func _path_on(floor_index: int, from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var grid := _grid(floor_index)
	var y := UP_Y if floor_index == 1 else 0.0
	for p in grid.get_point_path(free_cell(from, floor_index), free_cell(to, floor_index), true):
		out.append(Vector3(p.x, y, p.y))
	return out

## The steps, as points to walk through from the foot of the stairs to the top.
func _climb() -> PackedVector3Array:
	var out := PackedVector3Array()
	var z0 := STAIR_Z.x - (STAIR_Z.y - STAIR_Z.x) / STEPS
	var z1 := STAIR_Z.y - (STAIR_Z.y - STAIR_Z.x) / STEPS
	for i in range(0, 9):
		var t := i / 8.0
		out.append(Vector3(UpperFloor.FOOT.x, UP_Y * t, lerpf(z0, z1, t)))
	return out

func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := floor_of(from)
	var b := floor_of(to)
	if a == b:
		return _path_on(a, from, to)
	var out := PackedVector3Array()
	var steps := _climb()
	if a == 0:
		out.append_array(_path_on(0, from, UpperFloor.FOOT))
		out.append_array(steps)
		out.append_array(_path_on(1, UpperFloor.TOP, to))
	else:
		steps.reverse()
		out.append_array(_path_on(1, from, UpperFloor.TOP))
		out.append_array(steps)
		out.append_array(_path_on(0, UpperFloor.FOOT, to))
	return out

# ------------------------------------------------------------------ optimisation

const CHUNK := 8.0      # metres: the size of the areas the building is merged into

## Merges the thousands of small static parts into one mesh per material and area.
func _bake_static() -> void:
	var found: Array[MeshInstance3D] = []
	_gather(self, found)
	var groups := {}
	for mi in found:
		var xf := global_transform.affine_inverse() * mi.global_transform
		var c := xf * mi.mesh.get_aabb().get_center()
		var key := [mi.material_override, Vector2i(floori(c.x / CHUNK), floori(c.z / CHUNK)), mi.cast_shadow, floori(c.y / (UP_Y - 0.4))]
		if not groups.has(key):
			groups[key] = []
		groups[key].append([mi, xf])
	for key in groups:
		var st := SurfaceTool.new()
		for pair in groups[key]:
			var mi: MeshInstance3D = pair[0]
			st.append_from(mi.mesh, 0, pair[1])
		var out := MeshInstance3D.new()
		out.mesh = st.commit()
		out.material_override = key[0]
		out.cast_shadow = key[2]
		add_child(out)
		var box := out.get_aabb()          # the level sits at the origin, so this is in level space
		if box.end.y <= UP_Y + 0.01:
			_floor_chunks.append([out, 0])
		elif box.position.y >= UP_Y - 0.01:
			_floor_chunks.append([out, 1])
		for pair in groups[key]:
			(pair[0] as Node).queue_free()

func _gather(node: Node, out: Array[MeshInstance3D]) -> void:
	for c in node.get_children():
		if c is Door or c.has_meta("dynamic") or c.is_queued_for_deletion():
			continue
		if c is MeshInstance3D and c.material_override != null and c.get_child_count() == 0:
			out.append(c)
		else:
			_gather(c, out)
