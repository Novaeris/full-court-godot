class_name FcPortraitStyle
extends RefCounted
## The tunable numbers and colours of the illustrated portrait (data/ui/portrait_style.json). Read once and kept; a missing or broken file
## falls back to the built-in values below, so a portrait can always be drawn. Colours come back as Color, numbers as float.

const PATH := "res://data/ui/portrait_style.json"
const FALLBACK_COLORS := {"ink": "1C1626", "skin_shadow_tint": "6E2C3C", "cloth_shadow_tint": "141933", "hair_shadow_tint": "0E0C16", "eye_white": "F3EFE9",
	"pupil": "0B0B12", "catchlight": "FFFFFF", "lip_tint": "9C4450", "glasses_frame": "15161C", "glasses_lens": "B3D9FF", "chain": "DCC47C", "earring": "ECE8DC",
	"tattoo": "1F2B4C", "sock": "F3F4F8", "shoe_white": "F3F4F8", "shoe_black": "202228", "shoe_grey": "9EA2AD", "highlight": "FFFFFF"}
const FALLBACK_NUMBERS := {"outline_width": 1.25, "inner_line_width": 0.8, "shadow_offset": 0.17, "highlight_offset": 0.06, "rim_offset": 0.07,
	"rim_strength": 0.8, "skin_shadow": 0.26, "cloth_shadow": 0.3, "hair_shadow": 0.34, "highlight_amount": 0.22}

static var _cache: Dictionary = {}


## {colors: {name: Color}, and every number}. Loaded on first use.
static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = _load()
	return _cache


static func color(name: String) -> Color:
	return data()["colors"].get(name, Color.MAGENTA)


static func number(name: String) -> float:
	return float(data().get(name, FALLBACK_NUMBERS.get(name, 0.0)))


## Problems with the data file in plain words; empty when it is complete (tested).
static func problems() -> Array[String]:
	var out: Array[String] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if not (parsed is Dictionary):
		out.append("%s is missing or not a JSON object" % PATH)
		return out
	var colors: Variant = (parsed as Dictionary).get("colors", null)
	for name in FALLBACK_COLORS:
		if not (colors is Dictionary) or not (colors as Dictionary).has(name) or not Color.html_is_valid(str((colors as Dictionary)[name])):
			out.append("colour '%s' is missing or not a hex colour" % name)
	for name in FALLBACK_NUMBERS:
		if not (parsed as Dictionary).has(name) or not (typeof((parsed as Dictionary)[name]) in [TYPE_FLOAT, TYPE_INT]):
			out.append("number '%s' is missing" % name)
	return out


static func _load() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	var src: Dictionary = parsed if parsed is Dictionary else {}
	var colors := {}
	var src_colors: Dictionary = src.get("colors", {}) if src.get("colors", {}) is Dictionary else {}
	for name in FALLBACK_COLORS:
		var hex := str(src_colors.get(name, FALLBACK_COLORS[name]))
		colors[name] = Color.html(hex if Color.html_is_valid(hex) else str(FALLBACK_COLORS[name]))
	var out := {"colors": colors}
	for name in FALLBACK_NUMBERS:
		out[name] = float(src.get(name, FALLBACK_NUMBERS[name]))
	return out
