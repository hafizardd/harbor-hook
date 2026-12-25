class_name Money
extends RefCounted
## Every amount of money the player sees. Loc.f() groups the number of a "$%d" or
## "$%.0f" by itself, so a sentence needs nothing from here.
##
## - What something costs or pays: Money.text(12400) is "$12,400".
## - What the company owns, where room is short: Money.short(12480) is "$12.4K",
##   and "$12,4 rb" in Indonesian. Always put Money.text() in its tooltip.

## Below this, a short amount is still written out.
const SHORT_FROM := 10000.0
## Cents only show on amounts smaller than this.
const CENTS_BELOW := 10.0


## "$1,400", "-$20", "$2.50".
static func text(amount: float) -> String:
	return ("-$" if amount <= -0.005 else "$") + digits(absf(amount))


## "$12.4K", "$1.25M", "$3B". Rounds down: it never shows money that is not there.
static func short(amount: float) -> String:
	var size := absf(amount)
	if size < SHORT_FROM:
		return text(floorf(amount))
	var unit := Loc.t("%sK")
	var part := size / 1e3
	if size >= 1e9:
		unit = Loc.t("%sB")
		part = size / 1e9
	elif size >= 1e6:
		unit = Loc.t("%sM")
		part = size / 1e6
	var places := 2 if part < 10.0 else 1
	var grain := pow(10.0, places)
	var shown := String.num(floorf(part * grain + 0.0001) / grain, places).trim_suffix(".0")
	return ("-$" if amount < 0.0 else "$") + unit % shown.replace(".", _marks()[1])


## The number of an amount, grouped: "1,400", and "1.400" in Indonesian.
static func digits(amount: float) -> String:
	var size := absf(amount)
	var whole := int(roundf(size))
	var out := ""
	if size < CENTS_BELOW and absf(size - float(whole)) >= 0.005:
		out = ("%.2f" % size).replace(".", _marks()[1])
	else:
		var plain := str(whole)
		for i in plain.length():
			if i > 0 and (plain.length() - i) % 3 == 0:
				out += _marks()[0]
			out += plain[i]
	return "-" + out if amount < 0.0 and out != "0" else out


## Between thousands, and before the cents.
static func _marks() -> PackedStringArray:
	return PackedStringArray([",", "."]) if Loc.is_source() else PackedStringArray([".", ","])
