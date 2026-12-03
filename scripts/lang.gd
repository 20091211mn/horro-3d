class_name Lang
## Languages of the game. The Arabic text in the code is the key; scripts/lang_table.gd
## (built by tools/gen_lang.py) holds the other languages. A missing cell shows English.

const ORDER := ["ar", "en", "tr", "es", "pt", "ru", "fr", "id"]
const NAMES := {"ar": "العربية", "en": "English", "tr": "Türkçe", "es": "Español", "pt": "Português",
	"ru": "Русский", "fr": "Français", "id": "Bahasa Indonesia"}

static var installed := false

static func install() -> void:
	if installed:
		return
	installed = true
	for c in LangTable.CODES.size():
		var t := Translation.new()
		t.locale = LangTable.CODES[c]
		for row in LangTable.ROWS:
			var text: String = row[c + 1]
			if text == "":
				text = row[2]        # English
			t.add_message(row[0], text)
		TranslationServer.add_translation(t)
	var arabic := Translation.new()      # without it the engine would fall back to English for Arabic
	arabic.locale = "ar"
	for row in LangTable.ROWS:
		arabic.add_message(row[0], row[0])
	TranslationServer.add_translation(arabic)

## The language of the device if the game has it, otherwise English.
static func detect() -> String:
	var code := OS.get_locale_language()
	return code if code in ORDER else "en"

static func apply(code: String) -> void:
	if not code in ORDER:
		code = "en"
	TranslationServer.set_locale(code)

static func next(code: String) -> String:
	return ORDER[(ORDER.find(code) + 1) % ORDER.size()]
