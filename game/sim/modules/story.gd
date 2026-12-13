class_name SimStory
extends SimModule
## Main story: chapters, scenes and endings (content arrives in M13 / M15).
## For now it tracks the current chapter and owns the chapter-start
## autosave hook.

var chapter: String = ""


func module_id() -> String:
	return "story"


## Enters a chapter and writes the autosave slot (PLAN.md v4 section 15.4).
func start_chapter(chapter_id: String) -> void:
	chapter = chapter_id
	sim().autosave("chapter_start")


func to_dict() -> Dictionary:
	return {"chapter": chapter} if chapter != "" else {}


func from_dict(data: Dictionary) -> void:
	chapter = str(data.get("chapter", ""))
