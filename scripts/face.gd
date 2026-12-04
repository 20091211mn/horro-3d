class_name Face
## The game's two typefaces: Cairo (regular and bold weights of one variable font, Arabic and Latin),
## with DejaVu behind it for the scripts Cairo does not have (Cyrillic and others).

static var _regular: Font
static var _bold: Font

static func regular() -> Font:
	if _regular == null:
		_regular = _make(400, "res://assets/fonts/DejaVuSans.ttf")
	return _regular

static func bold() -> Font:
	if _bold == null:
		_bold = _make(700, "res://assets/fonts/DejaVuSans-Bold.ttf")
	return _bold

static func _make(weight: int, backup: String) -> Font:
	var file: Font = load("res://assets/fonts/Cairo.ttf")
	if file == null:
		return load(backup)
	var f := FontVariation.new()
	f.base_font = file
	var tag := TextServerManager.get_primary_interface().name_to_tag("wght")
	f.variation_opentype = {tag: weight}
	f.fallbacks = [load(backup)]
	return f

## Makes Cairo the font of every label and button that does not choose one.
static func install() -> void:
	ThemeDB.fallback_font = regular()
	ThemeDB.get_default_theme().default_font = regular()
