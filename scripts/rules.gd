class_name Rules
## Difficulty levels and the places where things can turn up. Everything random about a round
## comes from one seed, so every device in a network game builds the same round.

enum { EASY, NORMAL, NIGHTMARE }
const NAMES := ["سهل", "عادي", "كابوس"]

static func name_of(level: int) -> String:
	return TranslationServer.translate(NAMES[level])

## sight / hearing multipliers, hunter speeds, seconds of eye contact before it charges,
## seconds a battery lasts, seconds before it wakes on its own, bottles in the building,
## seconds between scares, seconds a held breath lasts, seconds of breathing it needs to hear
## someone in a locker, chance that a search includes the nearest locker
const LEVELS := [
	{"sight": 0.75, "hear": 0.75, "walk": 0.92, "hunt": 1.5, "sprint": 2.9, "notice": 0.95,
		"battery": 480.0, "breath": 9.0, "ear": 2.4, "check": 0.35, "dormant": 210.0, "bottles": 7, "scare": Vector2(55, 95)},
	{"sight": 1.0, "hear": 1.0, "walk": 1.05, "hunt": 1.7, "sprint": 3.25, "notice": 0.55,
		"battery": 330.0, "breath": 7.5, "ear": 1.6, "check": 0.55, "dormant": 150.0, "bottles": 5, "scare": Vector2(40, 75)},
	{"sight": 1.2, "hear": 1.3, "walk": 1.2, "hunt": 1.95, "sprint": 3.55, "notice": 0.38,
		"battery": 240.0, "breath": 6.0, "ear": 1.1, "check": 0.75, "dormant": 90.0, "bottles": 3, "scare": Vector2(28, 55)},
]

## One fuse per room, as the doctor's note says: his office, the morgue, the operating room.
## Each spot is [where the fuse lies, where one stands to take it].
const FUSE_SPOTS := [
	[[Vector3(-5.8, 0.845, -10.8), Vector3(-4.65, 0, -10.8)],
		[Vector3(-5.75, 0.845, -11.75), Vector3(-4.65, 0, -11.75)],
		[Vector3(-5.58, 1.39, -14.45), Vector3(-5.6, 0, -13.55)]],
	[[Vector3(-7.45, 0.93, -26.85), Vector3(-6.6, 0, -26.7)],
		[Vector3(-3.0, 0.925, -26.1), Vector3(-3.95, 0, -26.1)],
		[Vector3(-2.15, 1.39, -22.4), Vector3(-3.1, 0, -22.4)]],
	[[Vector3(6.4, 0.93, -23.05), Vector3(7.25, 0, -23.0)],
		[Vector3(5.3, 0.97, -23.0), Vector3(4.45, 0, -23.1)],
		[Vector3(3.88, 1.39, -27.5), Vector3(3.9, 0, -26.65)]],
]

## Glass bottles that can be thrown; the position is the bottom of the bottle.
const BOTTLE_SPOTS := [
	[Vector3(2.45, 1.355, 7.5), Vector3(1.45, 0, 7.3)],
	[Vector3(-1.2, 1.355, 0.9), Vector3(-0.3, 0, 0.9)],
	[Vector3(7.2, 0.805, 1.45), Vector3(6.0, 0, 1.45)],
	[Vector3(2.15, 0.505, -7.55), Vector3(2.65, 0, -8.25)],
	[Vector3(2.4, 0.625, -15.5), Vector3(2.4, 0, -16.4)],
	[Vector3(-6.9, 1.355, -14.5), Vector3(-6.9, 0, -13.6)],
	[Vector3(3.2, 1.355, -27.5), Vector3(3.2, 0, -26.6)],
	# the first floor
	[Vector3(0.2, 4.185, 7.5), Vector3(0.2, 3.4, 6.4)],
	[Vector3(-6.9, 4.755, -14.5), Vector3(-6.9, 3.4, -13.6)],
	[Vector3(7.9, 3.905, -24.2), Vector3(6.9, 3.4, -24.2)],
]

static func level(index: int) -> Dictionary:
	return LEVELS[clampi(index, EASY, NIGHTMARE)]

## Which spots this round uses: {"fuses": [spot...], "bottles": [spot...]}
static func layout(seed_value: int, difficulty: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var fuses: Array = []
	for zone in FUSE_SPOTS:
		fuses.append(zone[rng.randi() % zone.size()])
	var bottles: Array = BOTTLE_SPOTS.duplicate()
	for i in range(bottles.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var keep: Array = bottles[i]
		bottles[i] = bottles[j]
		bottles[j] = keep
	return {"fuses": fuses, "bottles": bottles.slice(0, level(difficulty).bottles)}
