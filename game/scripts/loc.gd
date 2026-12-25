class_name Loc
extends RefCounted
## Everything the player reads goes through here or through Godot's own
## auto-translation (#114). The English text is the key, so English needs no file
## and a missing translation shows the English line.
##
## - A plain text on a Label, Button, tooltip or Label3D: just set it. The node
##   translates it and follows a language switch by itself.
## - A sentence with values in it: Loc.f("Sold %d of %s", [n, fish]). The sentence
##   and every text among the values are translated.
## - Text you draw, measure, join or change yourself: Loc.t("Wind").
##
## A translation may leave values out or change their order with %1$s, %2$d.
## Never save or compare what these return: keep the id, or the English text.

const SOURCE := "en"
const LANGUAGES: Dictionary = {"en": "English", "id": "Bahasa Indonesia"}

static var _spec: RegEx
static var _any_spec: RegEx


## App.quit() calls this.
static func clear_caches() -> void:
	_spec = null
	_any_spec = null


static func is_source() -> bool:
	return TranslationServer.get_locale().begins_with(SOURCE)


static func t(text: String) -> String:
	if is_source() or text == "":
		return text
	return str(TranslationServer.translate(text))


## `values` is what stands right of % in GDScript: an array, or one value.
static func f(format: String, values: Variant) -> String:
	if not is_source():
		format = t(format)
	elif not format.contains("$%"):
		return format % values
	var list: Array = (values as Array).duplicate() if values is Array else [values]
	if format.contains("$%"):
		format = _group_money(format, list)
	if is_source():
		return fill(format, list)
	var shown: Array = []
	for v: Variant in list:
		shown.append(word(str(v)) if v is String or v is StringName else v)
	return fill(format, shown)


## "$%d" and "$%.0f" become "$%s" with a grouped number, like "$1,400".
static func _group_money(format: String, list: Array) -> String:
	var out := ""
	var from := 0
	var turn := 0
	for m in _any_spec_regex().search_all(format):
		var place := m.get_string(1)
		var at := int(place) - 1 if place != "" else turn
		turn += 1
		out += format.substr(from, m.get_start() - from)
		from = m.get_end()
		if out.ends_with("$") and not m.get_string().ends_with("s"):
			list[at] = Money.digits(float(list[at]))
			out += "%" + place + "s"
		else:
			out += m.get_string()
	return out + format.substr(from)


## Fills %s, %d, %.1f in order, or %2$s by place.
static func fill(format: String, values: Array) -> String:
	if not format.contains("$") or not _spec_regex().search(format):
		return format % values
	var out := ""
	var from := 0
	for m in _spec_regex().search_all(format):
		out += format.substr(from, m.get_start() - from).replace("%%", "%")
		out += ("%" + m.get_string(2)) % [values[int(m.get_string(1)) - 1]]
		from = m.get_end()
	return out + format.substr(from).replace("%%", "%")


static func _any_spec_regex() -> RegEx:
	if _any_spec == null:
		_any_spec = RegEx.create_from_string("%(\\d+\\$)?[-+0-9.]*[sdfx]")
	return _any_spec


static func _spec_regex() -> RegEx:
	if _spec == null:
		_spec = RegEx.create_from_string("%(\\d+)\\$([-+0-9.]*[sdfx])")
	return _spec


## A value inside a sentence: a name, the same name in small letters, or a list.
static func word(text: String) -> String:
	var found := t(text)
	if found != text or text.length() < 2:
		return found
	var big := text.left(1).to_upper() + text.substr(1)
	if big != text and t(big) != big:
		return t(big).to_lower()
	if text.contains(", "):
		var parts := PackedStringArray()
		for part in text.split(", "):
			parts.append(word(part))
		return ", ".join(parts)
	return text


## Texts next to each other: a list, or the lines of a tooltip.
static func join(between: String, parts: Array) -> String:
	var shown := PackedStringArray()
	for part: Variant in parts:
		shown.append(word(str(part)))
	return t(between).join(shown)


## True when `line` was made with Loc.f(format, …) in the language of now.
static func made_from(line: String, format: String) -> bool:
	var pattern := ""
	var from := 0
	var shown := t(format)
	for m in _any_spec_regex().search_all(shown):
		pattern += _plain(shown.substr(from, m.get_start() - from)) + ".*"
		from = m.get_end()
	return RegEx.create_from_string("(?s)^" + pattern + _plain(shown.substr(from)) + "$").search(line) != null


static func _plain(text: String) -> String:
	var out := ""
	for c in text.replace("%%", "%"):
		out += "\\" + c if "\\^$.|?*+()[]{}".contains(c) else c
	return out
