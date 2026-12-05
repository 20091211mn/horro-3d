class_name UpperFloor
## The hospital's first floor: eight numbered rooms, a corridor that dead-ends at a barred window,
## and the staircase that comes up from the old storage room. Everything is placed in world
## coordinates (the floor is Level.UP_Y above the ground).

const Y := Level.UP_Y

## Names written on the first-floor evacuation plan: [text, where]
const ROOMS := [
	["٢٠١", Vector2(0.0, 5.0)], ["٢٠٢", Vector2(-4.8, -0.3)], ["٢٠٣", Vector2(-4.8, -4.8)],
	["٢٠٤", Vector2(-4.8, -11.0)], ["٢٠٥", Vector2(4.8, -11.0)], ["٢٠٦", Vector2(-5.3, -20.5)],
	["٢٠٧", Vector2(-5.3, -25.5)], ["٢٠٨", Vector2(5.3, -23.0)]]

## Where the hunter climbs: the foot of the stairs, then the top.
const FOOT := Vector3(7.2, 0.0, -6.45)
const TOP := Vector3(7.2, Y, 1.35)

static func _door_on(lv: Level, along_x: bool, at: float, o: float, swing: float) -> void:
	if along_x:
		lv._door(Vector3(o - 0.65, Y, at), 0, swing)
	else:
		lv._door(Vector3(at, Y, o - 0.65), -90, swing)

static func _sign(lv: Level, text: String, along_x: bool, at: float, o: float, side: float) -> void:
	# a number above the door, on the corridor side of the wall
	var off := side * 0.115
	if along_x:
		lv._label(text, Vector3(o, Y + 2.72, at + off), 0.0 if side > 0.0 else 180.0, 0.004, Color(0.05, 0.05, 0.04))
	else:
		lv._label(text, Vector3(at + off, Y + 2.72, o), 90.0 if side > 0.0 else -90.0, 0.004, Color(0.05, 0.05, 0.04))

# ------------------------------------------------------------------ walls, doors and stairs

static func architecture(lv: Level) -> void:
	lv._y0 = Y
	# walls along X
	lv._wall(true, 8.0, -3, 3, [], "wall", "wall")
	lv._wall(true, 2.0, -8, -3, [], "wall", "blue")
	lv._wall(true, 2.0, -3, 3, [0.0], "wall", "blue")
	lv._wall(true, 2.0, 3, 8, [], "concrete", "wall")
	lv._wall(true, -2.5, -8, -1.6, [], "blue", "wall")
	lv._wall(true, -7.0, -8, -1.6, [], "wall", "blue")
	lv._wall(true, -7.0, 1.6, 8, [], "tile", "concrete")
	lv._wall(true, -15.0, -12, -1.6, [], "wall", "wall")
	lv._wall(true, -15.0, 1.6, 12, [], "wall", "tile")
	lv._wall(true, -18.0, -12, -1.6, [-5.0], "tile", "wall")
	lv._wall(true, -18.0, 1.6, 12, [5.0], "tile", "wall")
	lv._wall(true, -23.0, -9, -1.6, [], "concrete", "wall")
	lv._wall(true, -28.0, -9, -1.6, [], "concrete", "tile")
	lv._wall(true, -28.0, 1.6, 9, [], "concrete", "tile")
	lv._wall(true, -30.0, -1.6, 1.6, [], "concrete", "wall")
	# walls along Z
	lv._wall(false, -3.0, 2, 8, [], "concrete", "blue")
	lv._wall(false, 3.0, 2, 8, [], "blue", "concrete")
	lv._wall(false, -8.0, -7, 2, [], "concrete", "blue")
	lv._wall(false, -8.0, -15, -7, [], "concrete", "wall")
	lv._wall(false, 8.0, -7, 2, [], "concrete", "concrete")
	lv._wall(false, 8.0, -15, -7, [], "tile", "concrete")
	lv._wall(false, -1.6, -7, 2, [-4.8, -0.4], "blue", "wall")
	lv._wall(false, -1.6, -15, -7, [-11.0], "wall", "wall")
	lv._wall(false, 1.6, -7, 2, [-2.5], "wall", "concrete")
	lv._wall(false, 1.6, -15, -7, [-12.0], "wall", "tile")
	lv._wall(false, -12.0, -18, -15, [], "wall", "wall")
	lv._wall(false, 12.0, -18, -15, [], "wall", "wall")
	lv._wall(false, -1.6, -28, -18, [-25.5], "tile", "wall")
	lv._wall(false, 1.6, -28, -18, [], "wall", "tile")
	lv._wall(false, -1.6, -30, -28, [], "concrete", "wall")
	lv._wall(false, 1.6, -30, -28, [], "wall", "concrete")
	lv._wall(false, -9.0, -28, -18, [], "concrete", "tile")
	lv._wall(false, 9.0, -28, -18, [], "tile", "concrete")
	lv._y0 = 0.0
	# doors (they open into the rooms or against the corridor wall)
	_door_on(lv, true, 2.0, 0.0, 1)                  # 201
	_door_on(lv, false, -1.6, -0.4, -1)              # 202
	_door_on(lv, false, -1.6, -4.8, -1)              # 203
	_door_on(lv, false, -1.6, -11.0, -1)             # 204
	_door_on(lv, false, 1.6, -2.5, 1)                # the stair hall
	_door_on(lv, false, 1.6, -12.0, 1)               # 205
	_door_on(lv, true, -18.0, -5.0, 1)               # 206
	_door_on(lv, false, -1.6, -25.5, -1)             # 207
	_door_on(lv, true, -18.0, 5.0, 1)                # 208
	_sign(lv, "٢٠١", true, 2.0, 0.0, -1.0)
	_sign(lv, "٢٠٢", false, -1.6, -0.4, 1.0)
	_sign(lv, "٢٠٣", false, -1.6, -4.8, 1.0)
	_sign(lv, "٢٠٤", false, -1.6, -11.0, 1.0)
	_sign(lv, "٢٠٥", false, 1.6, -12.0, -1.0)
	_sign(lv, "٢٠٦", true, -18.0, -5.0, 1.0)
	_sign(lv, "٢٠٧", false, -1.6, -25.5, 1.0)
	_sign(lv, "٢٠٨", true, -18.0, 5.0, 1.0)
	stairs(lv)

## 17 concrete steps, a solid ramp for the feet, and rails so nobody falls through the hole.
static func stairs(lv: Level) -> void:
	var x0 := Level.STAIR_X.x
	var x1 := Level.STAIR_X.y
	var z0 := Level.STAIR_Z.x
	var z1 := Level.STAIR_Z.y
	var n := Level.STEPS
	var tread := (z1 - z0) / n
	var riser := Level.UP_Y / n
	var concrete := Mats.pbr("concrete", 0.6, 0.0, Color(0.72, 0.7, 0.66))
	for k in n:
		var top := (k + 1) * riser
		Build.box(lv, Vector3(x1 - x0, top, tread), Vector3((x0 + x1) * 0.5, top * 0.5, z0 + (k + 0.5) * tread), concrete, Vector3.ZERO, 0.006)
	# the ramp the player really walks on: through the front edge of every step, starting on the floor
	var start := Vector2(z0 - tread, 0.0)
	var end := Vector2(z1 - tread, Level.UP_Y)
	var length := start.distance_to(end)
	var ang := atan2(end.y - start.y, end.x - start.x)
	var mid := (start + end) * 0.5 - Vector2(-sin(ang), cos(ang)) * 0.1
	var ramp := Build.collider(lv, Vector3(x1 - x0, 0.2, length), Vector3((x0 + x1) * 0.5, mid.y, mid.x))
	ramp.rotation.x = -ang
	Build.collider(lv, Vector3(x1 - x0, 0.2, tread), Vector3((x0 + x1) * 0.5, Level.UP_Y - 0.1, z1 - tread * 0.5))   # flush with the top of the ramp: no lip to catch on
	# the west side: a solid guard from the floor to a railing's height
	Build.collider(lv, Vector3(0.1, Level.UP_Y + 1.2, z1 - z0 + tread), Vector3(x0 - 0.05, (Level.UP_Y + 1.2) * 0.5, (z0 + z1) * 0.5 - tread * 0.5))
	Build.collider(lv, Vector3(x1 - x0, 1.2, 0.1), Vector3((x0 + x1) * 0.5, Level.UP_Y + 0.6, z0 - 0.05))
	var steel := Props.steel()
	var rail_x := x0 + 0.06
	Build.tube(lv, Vector3(rail_x, 0.96 + riser, z0), Vector3(rail_x, Level.UP_Y + 0.96, z1 - tread), 0.02, steel)
	Build.tube(lv, Vector3(rail_x, 0.5 + riser, z0), Vector3(rail_x, Level.UP_Y + 0.5, z1 - tread), 0.012, steel)
	for i in 6:
		var z := lerpf(z0, z1 - tread, i / 5.0)
		var h := riser + (z - z0) / (z1 - tread - z0) * (Level.UP_Y - riser)
		Build.tube(lv, Vector3(rail_x, h, z), Vector3(rail_x, h + 0.96, z), 0.014, steel)
	# the same rail on the floor above, round the hole
	for pt in [[Vector3(x0, Y + 0.95, z0), Vector3(x1, Y + 0.95, z0)], [Vector3(x0, Y + 0.5, z0), Vector3(x1, Y + 0.5, z0)]]:
		Build.tube(lv, pt[0], pt[1], 0.02, steel)
	for x in [x0, (x0 + x1) * 0.5, x1]:
		Build.tube(lv, Vector3(x, Y, z0), Vector3(x, Y + 0.95, z0), 0.016, steel)
	Build.tube(lv, Vector3(x0, Y + 0.95, z0), Vector3(x0, Y + 0.95, z1 - tread), 0.02, steel)
	# the stairs must not be a hiding place for the hunter's route finding
	lv.blockers.append(Rect2(x0 - 0.2, z0 - tread - 0.1, x1 - x0 + 0.2, z1 - z0 + tread + 0.1))      # a little wider than the stairs so nobody scrapes the corner
	lv.blockers_up.append(Rect2(x0 - 0.1, z0 - 0.1, x1 - x0 + 0.1, z1 - z0 + 0.1))     # the hole in the first floor

# ------------------------------------------------------------------ furniture

static func furnish(lv: Level) -> void:
	var rng := lv.rng
	# 201: a nurse's resting room
	Props.bed(lv, Vector3(-2.2, Y, 6.3), 0)
	Props.bed(lv, Vector3(2.2, Y, 6.3), 0, false)
	Props.iv_stand(lv, Vector3(-1.45, Y, 7.35))
	Props.table(lv, Vector3(0.0, Y, 7.5), 0, Vector3(1.2, 0.76, 0.6), false)
	Props.wheelchair(lv, Vector3(1.3, Y, 3.7), 150)
	Props.chair(lv, Vector3(-1.2, Y, 3.6), 30, true)
	# 202 and 203: two wards
	Props.bed(lv, Vector3(-6.85, Y, 1.0), 90)
	Props.bed(lv, Vector3(-6.85, Y, -1.3), 90, false)
	Props.iv_stand(lv, Vector3(-7.45, Y, -0.1))
	Props.cabinet(lv, Vector3(-2.3, Y, 1.55), 90, 3)
	Props.gurney(lv, Vector3(-4.2, Y, -0.9), 80, true)
	Props.shelf(lv, Vector3(-7.6, Y, -5.7), 90, rng)
	Props.shelf(lv, Vector3(-7.6, Y, -3.75), 90, rng)
	Props.table(lv, Vector3(-4.6, Y, -6.2), 0, Vector3(1.5, 0.76, 0.7))
	Props.crate(lv, Vector3(-3.0, Y, -3.4), 0.6, 18)
	lv._locker(Vector3(-2.7, Y, -6.58), 0)
	# 204: the nurses' station
	Props.table(lv, Vector3(-5.2, Y, -11.0), 90, Vector3(1.6, 0.76, 0.8))
	Props.chair(lv, Vector3(-6.1, Y, -11.0), 90)
	Props.chair(lv, Vector3(-4.3, Y, -10.4), 250, true)
	for i in 4:
		Props.cabinet(lv, Vector3(-6.9 + i * 0.66, Y, -14.6), 0, 4)
	Props.wheelchair(lv, Vector3(-3.0, Y, -8.0), -20)
	# 205: the imaging room
	Props.operating_table(lv, Vector3(5.0, Y, -11.0))
	Props.tool_tray(lv, Vector3(6.2, Y, -10.4), 20)
	for i in 3:
		Props.cabinet(lv, Vector3(2.5 + i * 0.68, Y, -14.6), 0, 3)
	Props.gurney(lv, Vector3(7.2, Y, -13.0), 0, false)
	lv._locker(Vector3(7.7, Y, -8.4), -90)
	# 206: the isolation room
	Props.bed(lv, Vector3(-6.0, Y, -20.5), 0)
	Props.chair(lv, Vector3(-3.3, Y, -20.0), 100, true)
	Props.iv_stand(lv, Vector3(-4.8, Y, -19.3))
	Props.tool_tray(lv, Vector3(-8.2, Y, -22.2), 0)
	# 207: the records room
	for i in 3:
		Props.shelf(lv, Vector3(-7.8 + i * 1.95, Y, -27.55), 0, rng)
	Props.table(lv, Vector3(-5.4, Y, -24.8), 0, Vector3(1.4, 0.76, 0.7))
	Props.crate(lv, Vector3(-8.2, Y, -23.9), 0.7, 25)
	Props.chair(lv, Vector3(-5.4, Y, -25.6), 175)
	# 208: the monitoring room
	Props.table(lv, Vector3(5.5, Y, -26.5), 0, Vector3(3.2, 0.76, 0.8))
	Props.chair(lv, Vector3(4.6, Y, -25.6), 20, true)
	Props.crate(lv, Vector3(7.9, Y, -24.2), 0.5, 10)
	Props.cabinet(lv, Vector3(2.3, Y, -22.0), 90, 4)
	lv._locker(Vector3(8.55, Y, -20.0), -90)
	for i in 4:                       # screens that show nothing but snow
		var glow := Mats.glow(Color(0.35 + 0.1 * (i % 2), 0.75, 0.55), 0.9)
		Build.box(lv, Vector3(0.5, 0.34, 0.04), Vector3(4.05 + i * 0.56, Y + 1.0, -26.9), glow)
		Build.box(lv, Vector3(0.56, 0.4, 0.03), Vector3(4.05 + i * 0.56, Y + 1.0, -26.93), Props.paint())
	# the stair hall and the corridors
	Props.chair(lv, Vector3(3.4, Y, -5.0), 60, true)
	Props.chair(lv, Vector3(4.4, Y, -5.4), 130)
	Props.gurney(lv, Vector3(3.6, Y, 0.9), 90, true)
	Props.barrel(lv, Vector3(2.4, Y, -6.2))
	Props.gurney(lv, Vector3(0.6, Y, -9.0), 4, true)
	Props.wheelchair(lv, Vector3(-0.9, Y, -4.0), 95)
	Props.iv_stand(lv, Vector3(0.9, Y, -16.1))
	Props.crate(lv, Vector3(-10.4, Y, -16.9), 0.6, 33)
	Props.wheelchair(lv, Vector3(10.0, Y, -16.9), -70)
	lv._locker(Vector3(-0.95, Y, -22.2), 90)
	# the stairs lead down to a sign
	lv._label(lv.tr("الدرج ↓"), Vector3(6.5, Y + 2.45, -6.885), 0.0, 0.0034, Color(0.07, 0.06, 0.05))
	lv._label(lv.tr("الطابق الأول ↑"), Vector3(5.4, 1.9, -6.885), 0.0, 0.0034, Color(0.07, 0.06, 0.05))

# ------------------------------------------------------------------ light

static func lighting(lv: Level) -> void:
	var fluo := Color(0.75, 0.87, 0.78)
	var z := Y + 3.13
	lv._lamp(Vector3(0, z, -1.0), fluo, 0.8, 5.5, "flicker")
	lv._lamp(Vector3(0, z, -7.5), fluo, 0.7, 5.0, "dead")
	lv._lamp(Vector3(0, z, -12.5), fluo, 0.95, 5.5, "dying")
	lv._lamp(Vector3(0, z, -22.5), fluo, 0.7, 5.0, "flicker")
	lv._lamp(Vector3(-6.5, z, -16.5), Color(1.0, 0.1, 0.05), 0.9, 6.0, "pulse")
	lv._lamp(Vector3(6.5, z, -16.5), Color(1.0, 0.1, 0.05), 0.9, 6.0, "pulse")
	lv._lamp(Vector3(0.0, z, 5.0), Color(1.0, 0.72, 0.4), 0.8, 5.0, "dying")           # 201
	lv._lamp(Vector3(-5.0, z, -11.0), Color(0.65, 0.82, 1.0), 0.75, 5.0, "flicker")    # 204
	lv._lamp(Vector3(5.2, z, -23.0), Color(0.5, 0.82, 0.7), 0.7, 6.0, "steady")        # 208
	lv._lamp(Vector3(4.8, z, -2.5), fluo, 0.65, 5.0, "dying")                          # the stair hall
	lv._window(Vector3(2.9, Y + 1.85, 5.2), -90)
	lv._window(Vector3(-7.9, Y + 1.85, -0.2), 90, 4.0)
	lv._window(Vector3(-7.9, Y + 1.85, -11.0), 90, 5.0)
	lv._window(Vector3(7.9, Y + 1.85, -3.0), -90, 6.0)
	lv._window(Vector3(-11.9, Y + 1.85, -16.5), 90, 7.0)
	lv._window(Vector3(11.9, Y + 1.85, -16.5), -90, 7.0)
	lv._window(Vector3(0.0, Y + 1.85, -29.9), 0.0, 8.0)

# ------------------------------------------------------------------ things to find

static func story(lv: Level) -> void:
	for p in [Vector3(-6.85, Y + 0.66, -1.3), Vector3(-5.9, Y + 0.82, -10.6), Vector3(-5.4, Y + 0.815, -24.9)]:
		lv._pickup("battery", p, lv.tr("التقاط بطارية"))
	lv._note(Vector3(0.45, Y + 0.795, 7.55), lv.tr("مفكرة الممرضة"),
		lv.tr("اليوم الثالث دون كهرباء.\n\nسمعته يمشي تحت الأرضية الليلة الماضية. لا يمشي على الأرض مثلنا... يصعد الدرج في الظلام ويقف أمام الأبواب.\n\nأغلقت بابي. لا فائدة."))
	lv._note(Vector3(-5.2, Y + 0.795, -10.4), lv.tr("سجل غرفة التمريض"),
		lv.tr("المريض ١٣ لا ينام.\n\nمن الغرفة ٢٠٦ نسمع الكتابة على الجدران كل ليلة. أمرونا ألا نفتحها.\n\nإذا ركضت يسمعك حتى وأنت في الطابق الآخر. تحرّك ببطء ولا تضيء مصباحك أمام الدرج."))
	lv._note(Vector3(-5.9, Y + 0.795, -24.5), lv.tr("ملف الأرشيف"),
		lv.tr("المريض ١٣: ظهر عليه التغيّر بعد أسبوع من العزل.\n\nيطيل الوقوف عند الدرج ويستمع. إذا رمى أحدكم زجاجة في الطابق العلوي فسيصعد إليها.\n\nالفيوزات الثلاثة ما زالت في الأسفل."))
	lv._note(Vector3(5.2, Y + 0.795, -26.2), lv.tr("شاشات المراقبة"),
		lv.tr("كاميرا ٣: الممر الأيمن.\nكاميرا ٤: الدرج.\n\nكل الشاشات تُظهر الثلج منذ الانقطاع، إلا واحدة. في تلك الشاشة يقف أحدهم عند أسفل الدرج ويحدّق إلى الكاميرا."))
