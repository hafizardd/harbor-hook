class_name Mood
extends RefCounted
## What somebody feels while they say a line. Written lines name it ("mood" in the
## dialogue data); lines put together at run time get it from data/talk.json or
## from their own words. The face and the body follow in CharacterActing.

const ALL: Array[String] = ["calm", "happy", "laugh", "sad", "worried", "angry", "surprised", "thinking", "smug", "tender", "determined"]
## How somebody who listens takes it.
const ANSWERS := {
	"calm": "calm", "happy": "happy", "laugh": "happy", "sad": "tender", "worried": "worried", "angry": "worried",
	"surprised": "surprised", "thinking": "thinking", "smug": "smug", "tender": "tender", "determined": "determined",
}
## Words that give a feeling away, looked up in this order.
const SIGNS := {
	"laugh": ["ha!", "haha", "laugh", "joke"],
	"sad": ["miss ", "sorry", "alone", "lost", "cried", "crying", "never came back", "nobody left"],
	"angry": ["annoying", "stole", "how dare", "hmph", "not fair"],
	"worried": ["storm", "careful", "afraid", "worried", "please", "hurry"],
	"surprised": ["what?", "really?", "you remembered", "look at that", "no!"],
	"tender": ["thank you", "thanks", "love", "remember", "kind of you"],
	"happy": ["great", "good", "best", "fine", "well done", "happy", "wonderful"],
}

static var _written: Dictionary = {}


static func clear_caches() -> void:
	_written.clear()


static func of_line(line: Dictionary) -> String:
	var mood := str(line.get("mood", ""))
	return mood if mood in ALL else of_text(str(line.get("text", "")))


static func answer(mood: String) -> String:
	return str(ANSWERS.get(mood, "calm"))


## `text` is the English line.
static func of_text(text: String) -> String:
	if _written.is_empty():
		_read(JSON.parse_string(FileAccess.get_file_as_string("res://data/talk.json")))
	if _written.has(text):
		return _written[text]
	var low := text.to_lower()
	for mood: String in SIGNS:
		for word: String in SIGNS[mood]:
			if low.contains(word):
				return mood
	return "happy" if low.contains("!") else ("thinking" if low.contains("?") else "calm")


static func _read(part: Variant) -> void:
	if part is Array:
		for entry: Variant in part as Array:
			_read(entry)
	elif part is Dictionary:
		var d := part as Dictionary
		if d.has("mood") and d.has("text"):
			_written[str(d["text"])] = str(d["mood"])
		for key: Variant in d:
			_read(d[key])
