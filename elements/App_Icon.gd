extends Control
## A program on the Apps page. A click starts it; a right click offers Favorite.

signal execute(app:Dictionary)

var app := {}
var options := false

func show_app(a:Dictionary, favourite:bool) -> void:
	app = a
	$Label.text = ("★ " if favourite else "") + a.name
	$Options/VBoxContainer/Label.text = a.name
	$Options/VBoxContainer/add.text = "Not a Favorite" if favourite else "Favorite"
	var img = preload("res://Backend/linux_apps.gd").icon(a.icon)
	if img != null:
		$TextureRect.texture = ImageTexture.create_from_image(img)

func _show_options(on:bool) -> void:
	if on == options:
		return
	options = on
	if on:
		$AnimationPlayer.play("OptionView")
	else:
		$AnimationPlayer.play_backwards("OptionView")

func _on_App_Icon_mouse_entered() -> void:
	$highlight.show()

func _on_App_Icon_mouse_exited() -> void:
	if !get_global_rect().has_point(get_global_mouse_position()):  # not just onto its own buttons
		$highlight.hide()
		_show_options(false)

func _on_App_Icon_gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and !options:
			execute.emit(app)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_show_options(true)
	elif event.is_action_pressed("ui_accept"):
		accept_event()
		execute.emit(app)

func _on_add_pressed() -> void:
	Thicket.set_in_list("favourite_apps", app.id, !Thicket.in_list("favourite_apps", app.id))
	get_node("/root/MainWindow/WindowContainer/Applications").open_part("")

func _on_cancel_pressed() -> void:
	_show_options(false)
