class_name Demo
extends RefCounted
## The free demo (#106): Prologue and Chapter 1 up to the podium at the festival,
## where the story closes the chapter, then a thank-you card. The Dock after it is
## hours of saving and belongs to the full game. The web
## export carries the feature tag "demo"; `-- --demo` tries it on desktop.

const FEATURE := "demo"
const LAST_QUEST := "ch1_03_festival_place"
## Empty until the page exists; its button stays away until then.
const STORE_URL := ""
const FEEDBACK_URL := ""

## Tests and screenshots switch the demo on here.
static var forced: bool = false


static func active() -> bool:
	return forced or OS.has_feature(FEATURE) or "--demo" in OS.get_cmdline_user_args()


static func is_over(sim: HarborSim) -> bool:
	return active() and sim.quests.is_quest_completed(LAST_QUEST)


## Hands the browser the fishing play log as a file, for playtests (#105). The
## game never sends it anywhere.
static func save_play_log() -> bool:
	if not OS.has_feature("web") or not FileAccess.file_exists(FishingPlayLog.LOG_PATH):
		return false
	JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(FishingPlayLog.LOG_PATH), "harbor-hook-play-log.jsonl", "application/json")
	return true
