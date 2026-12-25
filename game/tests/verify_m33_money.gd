extends SceneTree
## Money reads the same everywhere (#184): grouped, with K and M where the
## company's cash has little room, and with the marks of the language.

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _is(got: String, want: String) -> void:
	_checks += 1
	if got != want:
		_failures += 1
		printerr("FAIL: got %s, want %s" % [got, want])


func _run() -> void:
	TranslationServer.set_locale("en") # the player may have picked another language
	for pair: Array in [[0, "$0"], [7, "$7"], [7.5, "$7.50"], [-20, "-$20"], [12.35, "$12"], [1400, "$1,400"], [-1234567, "-$1,234,567"], [-0.001, "$0"]]:
		_is(Money.text(float(pair[0])), str(pair[1]))
	for pair: Array in [[139.6, "$139"], [9999, "$9,999"], [10000, "$10K"], [12480, "$12.4K"], [35000, "$35K"], [999999, "$999.9K"],
			[1000000, "$1M"], [1259000, "$1.25M"], [25060000, "$25M"], [3100000000.0, "$3.1B"], [-12480, "-$12.4K"], [-500.5, "-$501"]]:
		_is(Money.short(float(pair[0])), str(pair[1]))
	_is(Loc.f("Need $%d for the %s (have $%d).", [3000, "Dock", 220]), "Need $3,000 for the Dock (have $220).")
	_is(Loc.f("Sold %d crates for $%.2f", [3, 1234.5]), "Sold 3 crates for $1,235")
	_is(Loc.f("%d%% off", 20), "20% off")
	TranslationServer.set_locale("id")
	_is(Money.text(1400.0), "$1.400")
	_is(Money.text(7.5), "$7,50")
	_is(Money.short(12480.0), "$12,4 rb")
	_is(Money.short(1259000.0), "$1,25 jt")
	_is(Money.short(3100000000.0), "$3,1 M")
	var line := Loc.f("Need $%d for the %s (have $%d).", [3000, "Dock", 220])
	_checks += 1
	if not line.contains("$3.000") or not line.contains("$220"):
		_failures += 1
		printerr("FAIL: ", line)
	TranslationServer.set_locale("en")
	print("verify_m33_money: %d checks, %d failures" % [_checks, _failures])
	root.get_node("App").call("quit", 1 if _failures > 0 else 0)
