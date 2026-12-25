extends Panel
## Names a new playlist, and puts a song on it if it was opened for one.

var song := {}

func open(s := {}) -> void:
	song = s
	$LineEdit.text = ""
	$VBoxContainer/Label.text = "New Playlist"
	show()
	$LineEdit.grab_focus()

func _on_Cancel_pressed() -> void:
	hide()

func _on_Create_pressed() -> void:
	var n = $LineEdit.text.strip_edges()
	if n == "":
		return
	if n in Thicket.playlists():
		$VBoxContainer/Label.text = "There is one with that name"
		return
	Thicket.set_playlist(n, [song.path] if !song.is_empty() else [])
	hide()

func _on_name_submitted(_text:String) -> void:
	_on_Create_pressed()
