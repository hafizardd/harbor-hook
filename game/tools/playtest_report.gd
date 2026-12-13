extends SceneTree
## Prints the M8 playtest gate numbers from a fishing play log (#31, #23).
## Usage: godot --headless --path game -s res://tools/playtest_report.gd -- [log.jsonl]
## With no path it reads this machine's log (user://playtest/fishing_log.jsonl).
## For a web tester: paste `copy(window.harborPlayLog)` from the browser
## console into a .jsonl file and pass its path.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else FishingPlayLog.LOG_PATH
	var days := FishingPlayLog.read(path)
	if days.is_empty():
		printerr("No play log at %s" % path)
		quit(1)
		return
	var s := FishingPlayLog.summarize(days)
	print("Fishing play log: %s" % path)
	print("  days fished:              %d (%.1f min of fishing)" % [s["days"], float(s["played_s"]) / 60.0])
	print("  fish landed:              %d" % s["landed"])
	print("  time to first catch:      %s" % ("none" if float(s["first_catch_s"]) < 0.0 else "%.0f s" % float(s["first_catch_s"])))
	print("  landed in first 5 min:    %d   (gate: 5)" % s["landed_in_window"])
	print("  casts toward a clue:      %d%% of %d casts" % [int(round(float(s["clue_cast_share"]) * 100.0)), s["casts"]])
	print("  first cast of a day at a clue: %d%%   (#23: most players)" % int(round(float(s["first_cast_clue_share"]) * 100.0)))
	var gate := int(s["landed_in_window"]) >= 5
	print("  GATE %s: %s" % ["MET" if gate else "NOT MET", "5 fish in 5 minutes" if gate else "fewer than 5 fish in the first 5 minutes"])
	quit(0)
