class_name MapView
extends Control
## The hospital's evacuation plan on yellowed paper. It is drawn from the level's real walls
## and doors, turned so the exit is on the left of a wide screen. Fuses are not marked.

var game: Node

const ROOMS := [
	["الغرفة ١٣", Vector2(0.0, 5.0)], ["العنبر", Vector2(-4.8, -2.5)], ["المخزن", Vector2(4.8, -2.5)],
	["المكتب", Vector2(-4.8, -11.0)], ["الحمامات", Vector2(4.8, -11.0)], ["المشرحة", Vector2(-5.3, -23.0)],
	["العمليات", Vector2(5.3, -23.0)]]
const PANEL := Vector2(-1.45, -28.6)
const EXIT := Vector2(0.0, -30.0)
## the part of the world the sheet shows: x across, z along
const ACROSS := Vector2(-12.0, 12.0)
const ALONG := Vector2(-30.0, 8.0)
const INK := Color(0.16, 0.12, 0.08)
const RED := Color(0.62, 0.07, 0.04)

var _font: Font
var _sheet := Rect2()
var _scale := 1.0
var _t := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = Face.bold()

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

## A spot in the world (x, z) as a point on the screen.
func to_screen(at: Vector2) -> Vector2:
	return _sheet.position + Vector2(at.y - ALONG.x, ACROSS.y - at.x) * _scale

func _fit() -> void:
	var room := Vector2(size.x - 80.0, size.y - 150.0)
	var world := Vector2(ALONG.y - ALONG.x, ACROSS.y - ACROSS.x)
	_scale = minf(room.x / world.x, room.y / world.y)
	_sheet = Rect2(Vector2((size.x - world.x * _scale) * 0.5, 66.0), world * _scale)

func _write(at: Vector2, text: String, px: int, color: Color) -> void:
	draw_string(_font, at + Vector2(-100, px * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, 200, px, color)

func _draw() -> void:
	if game == null or game.level == null:
		return
	_fit()
	var paper := _sheet.grow(20.0)
	draw_rect(Rect2(paper.position + Vector2(8, 10), paper.size), Color(0, 0, 0, 0.5))
	draw_rect(paper, Color(0.72, 0.66, 0.5))
	draw_rect(paper.grow(-7.0), Color(INK, 0.45), false, 1.5)
	var upstairs: bool = game.level.floor_of(game.player.global_position) == 1
	draw_string(_font, Vector2(size.x * 0.5 - 250, 36), tr("مخطط الإخلاء — الطابق الأول") if upstairs else tr("مخطط الإخلاء — الطابق الأرضي"), HORIZONTAL_ALIGNMENT_CENTER, 500, 24, Color(0.9, 0.84, 0.66))
	for wall in (game.level.plan_up if upstairs else game.level.plan):
		draw_line(to_screen(wall[0]), to_screen(wall[1]), INK, maxf(0.2 * _scale, 3.0))
	for door in game.level.doors:
		if game.level.floor_of(door.global_position) != (1 if upstairs else 0):
			continue
		var hinge := Vector2(door.global_position.x, door.global_position.z)
		var middle3: Vector3 = door.center()
		var shut_end := Vector2(middle3.x, middle3.z) * 2.0 - hinge
		var end := shut_end
		if door.is_open:
			end = hinge + (shut_end - hinge).rotated(0.9 * door.swing)
		draw_line(to_screen(hinge), to_screen(end), RED if door.locked else Color(0.38, 0.24, 0.1), 3.0)
	for locker in game.level.lockers:
		if game.level.floor_of(locker.global_position) != (1 if upstairs else 0):
			continue
		var at := to_screen(Vector2(locker.global_position.x, locker.global_position.z))
		draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), Color(0.12, 0.28, 0.2))
	for room in (UpperFloor.ROOMS if upstairs else ROOMS):
		_write(to_screen(room[1]), tr(room[0]), 19, Color(INK, 0.85))
	var stair := to_screen(Vector2(7.2, -2.4))
	draw_rect(Rect2(stair - Vector2(9, 22), Vector2(18, 44)), Color(0.4, 0.3, 0.16, 0.55), false, 2.0)
	for i in 4:
		draw_line(stair + Vector2(-9, -13 + i * 9), stair + Vector2(9, -13 + i * 9), Color(0.4, 0.3, 0.16, 0.7), 1.5)
	_write(stair + Vector2(0, 38), tr("الدرج"), 14, INK)
	if not upstairs:
		var panel := to_screen(PANEL)
		draw_rect(Rect2(panel - Vector2(7, 7), Vector2(14, 14)), Color(0.75, 0.45, 0.02))
		_write(panel + Vector2(74, 14), tr("لوحة الكهرباء"), 15, INK)
		_write(to_screen(EXIT) + Vector2(48, 0), tr("مخرج"), 19, RED)
	# you are here, pointing the way you face
	var me: Player = game.player
	var here := to_screen(Vector2(me.global_position.x, me.global_position.z))
	var forward := -me.global_basis.z
	var way := Vector2(forward.z, -forward.x).normalized()
	var side := way.orthogonal()
	draw_arc(here, 17.0 + sin(_t * 4.0) * 3.0, 0, TAU, 40, Color(RED, 0.55), 2.0, true)
	draw_colored_polygon(PackedVector2Array([here + way * 14.0, here - way * 9.0 + side * 9.0, here - way * 4.0, here - way * 9.0 - side * 9.0]), RED)
	draw_rect(Rect2(paper.position.x + 18, paper.end.y - 30, 12, 12), Color(0.12, 0.28, 0.2))
	_write(Vector2(paper.position.x + 96, paper.end.y - 24), tr("خزانة للاختباء"), 15, INK)
