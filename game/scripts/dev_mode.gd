class_name DevMode
extends RefCounted
## Opt-in Developer Mode (#220): enabled only via `-- --dev` on the command line
## (or `DevMode.forced = true` in headless tests), and always disabled in `--demo`
## builds. When off, zero dev UI nodes are created.

const FLAG := "--dev"

## Tests switch dev mode on here without touching CLI args.
static var forced: bool = false


static func active() -> bool:
	if Demo.active():
		return false
	return forced or FLAG in OS.get_cmdline_user_args()
