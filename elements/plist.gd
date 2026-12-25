extends Control
## A playlist's name in the list of them. Its bin asks once: a second press removes it.

signal opened(list_name:String)
signal removed(list_name:String)

var list_name := ""
var _sure := false

func show_list(n:String, on:bool, can_delete:bool) -> void:
	list_name = n
	$Control/title.text = n
	$highlight.visible = on
	$Control/delete.visible = can_delete

func _on_plist_gui_input(event:InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		accept_event()
		opened.emit(list_name)

func _on_delete_pressed() -> void:
	if !_sure:
		_sure = true
		$Control/title.text = "Remove %s?" % list_name
		return
	removed.emit(list_name)
