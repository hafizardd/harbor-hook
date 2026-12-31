class_name DevMode
extends RefCounted
## Opt-in Developer Mode (#220): enabled only via `-- --dev` on the command line
## (or `DevMode.forced = true` in headless tests), and always disabled in `--demo`
## builds. When off, zero dev UI nodes are created. Dev mode saves to a folder of its
## own, so testing never writes over a real game.

const FLAG := "--dev"
const ENV_VAR := "HARBOR_DEV"
const SAVE_DIR := "user://saves_dev"

## Tests switch dev mode on here without touching CLI args.
static var forced: bool = false


static func active() -> bool:
	if Demo.active():
		return false
	if forced or OS.get_environment(ENV_VAR) == "1":
		return true
	return FLAG in OS.get_cmdline_user_args() or FLAG in OS.get_cmdline_args()


## The first time, dev mode starts with a copy of the real saves.
static func use_own_saves(dir: String = SAVE_DIR) -> void:
	var first := not DirAccess.dir_exists_absolute(dir)
	if first and DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_warning("DevMode: could not make %s, so dev mode cannot save." % dir)
	if first:
		for slot in SaveGame.all_slots():
			var from := SaveGame.slot_path(slot)
			if FileAccess.file_exists(from):
				DirAccess.copy_absolute(from, dir.path_join(slot + ".json"))
	SaveGame.save_dir = dir
	SaveGame.legacy_v1_path = dir.path_join("harbor_save_v1.json")
