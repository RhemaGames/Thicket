extends PanelContainer
## A song on the Music Deck: a click plays it.

signal play()

func show_song(s:Dictionary) -> void:
	%title.text = s.title
	%artist.text = s.artist
	get_node("/root/MainWindow/WindowContainer/Music").art_of(s.path, _set_art)

func _set_art(art:Texture2D) -> void:
	if art != null:
		%TextureRect.texture = art

func _on_MusicBoxMedium_gui_input(event:InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		accept_event()
		play.emit()
