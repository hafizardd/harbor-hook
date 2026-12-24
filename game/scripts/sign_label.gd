class_name SignLabel
extends Label3D
## Words painted on a board. They follow the language and shrink when a
## translation is wider than the board (#114).

const FONT := preload("res://ui/fonts/Nunito-800.ttf")

var _size: int = 40
var _room: float = 1.0 # metres


static func make(words: String, letter_size: int, pixel: float, board_width: float) -> SignLabel:
	var l := SignLabel.new()
	l.name = "Sign"
	l.text = words
	l.font = FONT
	l.pixel_size = pixel
	l.outline_size = 0
	l.modulate = HarborArt.TIMBER_DARK
	l._size = letter_size
	l._room = board_width - 0.12
	l._fit()
	return l


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_fit()


func _fit() -> void:
	var wide := FONT.get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, _size).x * pixel_size
	font_size = _size if wide <= _room else floori(_size * _room / wide)
