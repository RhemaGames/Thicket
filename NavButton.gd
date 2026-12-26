extends Control
## One nav button: its name rises above it, with a note, while the mouse or the keyboard is on it.

signal activeSet(title:String)

var active := false
## Which of the theme's section colours it has: Games, Music, Social, Apps or Settings.
var section := "Games"
var icon:Texture2D = null
var title := ""

func _ready() -> void:
	$background.theme_type_variation = section + "Tab"
	%Icon.theme_type_variation = section + "Icon"
	$background/Column/area.theme_type_variation = section + "Small"
	$background/Column/area.text = title
	tooltip_text = title
	if icon != null:
		%Icon.texture = icon

func _rise() -> void:
	if active:
		return
	$AnimationPlayer.play("focus")
	$AudioStreamPlayer2D.pitch_scale = 0.5 + 0.1 * (get_index() + 1)
	$AudioStreamPlayer2D.play()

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
