extends Control
## One nav button: its name rises above it, with a note, while the mouse or the keyboard is on it.

signal activeSet(title:String)

var active := false
var bgColor := Color(0.1, 1, 0.5)
var icon := ""
## The name, and the name as it's written down the button.
var title := ""
var text := ""

func _ready() -> void:
	for n in [$background, $underlay, $Icon, $background/area]:
		n.self_modulate = bgColor
	$background/area.text = text
	if icon != "":
		$Icon.texture = load(icon)

func _rise() -> void:
	if active:
		return
	$AnimationPlayer.play("focus")
	$AudioStreamPlayer2D.pitch_scale = 0.5 + 0.1 * (get_index() + 1)
	$AudioStreamPlayer2D.play()
	Thicket.selected_color = bgColor

func _sink() -> void:
	if !active and !has_focus():
		$AnimationPlayer.play_backwards("focus")

func _on_underlay_mouse_entered() -> void:
	_rise()

func _on_underlay_mouse_exited() -> void:
	_sink()

func _on_underlay_gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		activeSet.emit(title)

func _gui_input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		accept_event()
		activeSet.emit(title)

func _on_focus_entered() -> void:
	_rise()

func _on_focus_exited() -> void:
	_sink()

## Another part was opened: only its button stays up.
func _on_ActiveRelease(except:String) -> void:
	var was = active
	active = title == except
	if was and !active:
		$AnimationPlayer.play_backwards("focus")
