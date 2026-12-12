class_name MainMenu
extends Control
## M5 Main Menu: player name, 3 looks (oilskin/knit/captain), New Harbor / Continue, and Audio toggle.

const LOOK_COAT_COLORS := {
	"oilskin": Color(0.95, 0.72, 0.18),
	"knit": Color(0.86, 0.82, 0.74),
	"captain": Color(0.16, 0.34, 0.46),
}

static var pending_launch: Dictionary = {}

var selected_look: String = "oilskin"
var _audio: HarborAudio

@onready var name_input: LineEdit = $Center/Card/VBox/NameInput
@onready var oilskin_btn: Button = $Center/Card/VBox/LooksRow/OilskinBtn
@onready var knit_btn: Button = $Center/Card/VBox/LooksRow/KnitBtn
@onready var captain_btn: Button = $Center/Card/VBox/LooksRow/CaptainBtn
@onready var new_btn: Button = $Center/Card/VBox/ActionsRow/NewBtn
@onready var continue_btn: Button = $Center/Card/VBox/ActionsRow/ContinueBtn
@onready var mute_btn: Button = $Center/Card/VBox/MuteBtn


func _ready() -> void:
	_audio = HarborAudio.new()
	add_child(_audio)

	oilskin_btn.pressed.connect(func() -> void: select_look("oilskin"))
	knit_btn.pressed.connect(func() -> void: select_look("knit"))
	captain_btn.pressed.connect(func() -> void: select_look("captain"))
	new_btn.pressed.connect(_on_new_harbor)
	continue_btn.pressed.connect(_on_continue_harbor)
	mute_btn.pressed.connect(_on_toggle_mute)

	continue_btn.disabled = not FileAccess.file_exists(HarborSim.DEFAULT_SAVE_PATH)
	select_look("oilskin")
	_refresh_mute_label()


func select_look(look_id: String) -> void:
	if not LOOK_COAT_COLORS.has(look_id):
		return
	selected_look = look_id
	oilskin_btn.button_pressed = (look_id == "oilskin")
	knit_btn.button_pressed = (look_id == "knit")
	captain_btn.button_pressed = (look_id == "captain")
	if _audio != null:
		_audio.play_sfx("click")


func _on_new_harbor() -> void:
	var pname := name_input.text.strip_edges()
	if pname == "":
		pname = "Skipper"
	pending_launch = {"load_save": false, "player_name": pname, "player_look": selected_look}
	get_tree().change_scene_to_file("res://scenes/harbor_spike.tscn")


func _on_continue_harbor() -> void:
	pending_launch = {"load_save": true}
	get_tree().change_scene_to_file("res://scenes/harbor_spike.tscn")


func _on_toggle_mute() -> void:
	_audio.set_muted(not _audio.muted)
	_refresh_mute_label()


func _refresh_mute_label() -> void:
	mute_btn.text = "Sound: MUTED" if _audio.muted else "Sound: ON"
