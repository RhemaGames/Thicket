extends Control
## One nav button: its name rises above it, with a note, while the mouse or the keyboard is on it. Pressing it opens its
## part and lets it back down (463). A small bar marks the one that's open.

signal activeSet(title:String)

var active := false:
	set(on):
		active = on
		%Marker.visible = on
## Which of the theme's section colours it has: Games, Music, Social, Apps or Settings.
var section := "Games"
var icon:Texture2D = null
var title := ""
var _up := false

func _ready() -> void:
	$background.theme_type_variation = section + "Tab"
	%Marker.theme_type_variation = section + "Marker"
	%Icon.theme_type_variation = section + "Icon"
	$background/Column/area.theme_type_variation = section + "Small"
	$background/Column/area.text = title
	tooltip_text = title
	if icon != null:
		%Icon.texture = icon

func _rise() -> void:
	if _up:
		return
	_up = true
	$AnimationPlayer.play("focus")
	$AudioStreamPlayer2D.pitch_scale = 0.5 + 0.1 * (get_index() + 1)
	$AudioStreamPlayer2D.play()

func _sink() -> void:
	if _up:
		_up = false
		$AnimationPlayer.play_backwards("focus")

func _on_underlay_mouse_entered() -> void:
	_rise()

func _on_underlay_mouse_exited() -> void:
	if !has_focus():
		_sink()

func _on_underlay_gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_sink()
		activeSet.emit(title)

func _gui_input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		accept_event()
		activeSet.emit(title)  # it stays up, so the keyboard's place is seen

func _on_focus_entered() -> void:
	_rise()

func _on_focus_exited() -> void:
	_sink()

## which is the part that's open now.
func _on_ActiveRelease(which:String) -> void:
	active = title == which
