extends Panel
## An artist, with the picture of one of their songs.

signal search(artist:String)

var artist := ""
var _shown := false

## song: the path of one of their songs, for its picture.
func show_artist(name_:String, song:String) -> void:
	artist = name_
	$title.text = name_
	$Timer.wait_time = clampf(0.05 * get_index(), 0.01, 1.0)
	$Timer.start()
	get_node("/root/MainWindow/WindowContainer/Music").art_of(song, _set_art)

func _set_art(art:Texture2D) -> void:
	if art != null:
		$TextureRect.texture = art

func _on_MusicBoxLarge_gui_input(event:InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		accept_event()
		search.emit(artist)

func _on_highlight() -> void:
	if _shown:
		$AnimationPlayer.play("highlight")

func _on_highlight_end() -> void:
	if _shown:
		$AnimationPlayer.play_backwards("highlight")

func _on_Timer_timeout() -> void:
	$Timer.stop()
	$AnimationPlayer.play("active")

func _on_AnimationPlayer_animation_finished(_anim_name) -> void:
	_shown = true
