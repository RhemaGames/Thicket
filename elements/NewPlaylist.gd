extends Control
## Names a new playlist, and puts a song on it if it was opened for one.

var song := {}

func open(s := {}) -> void:
	song = s
	%LineEdit.text = ""
	%Note.text = ""
	show()
	%LineEdit.grab_focus()

func _on_Cancel_pressed() -> void:
	hide()

func _input(event:InputEvent) -> void:  # 539
	if event.is_action_pressed("ui_cancel") and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		hide()

func _on_Create_pressed() -> void:
	var n = %LineEdit.text.strip_edges()
	if n == "":
		return
	if n in Thicket.playlists():
		%Note.text = "There is one with that name."
		return
	Thicket.set_playlist(n, [song.path] if !song.is_empty() else [])
	hide()

func _on_name_submitted(_text:String) -> void:
	_on_Create_pressed()
