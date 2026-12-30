extends Control
## Puts a song on a playlist.

var song := {}

func open(s:Dictionary) -> void:
	song = s
	%title.text = s.title
	%artist.text = s.artist
	%OptionButton.clear()
	for n in Thicket.playlists():
		%OptionButton.add_item(n)
	%OptionButton.add_item("New play list…")
	%OptionButton.select(0)
	%TextureRect.texture = null
	get_node("/root/MainWindow/WindowContainer/Music").art_of(s.path, func(art): if art != null and song == s: %TextureRect.texture = art)
	show()

func _on_Cancel_pressed() -> void:
	hide()

func _input(event:InputEvent) -> void:  # 539
	if event.is_action_pressed("ui_cancel") and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		hide()

func _on_Button_pressed() -> void:
	hide()
	var b = %OptionButton
	if b.selected == b.item_count - 1:
		get_parent().get_node("NewPlaylist").open(song)
	else:
		add_to(b.get_item_text(b.selected), song)

static func add_to(playlist:String, s:Dictionary) -> void:
	var paths = Thicket.playlist(playlist)
	if !(s.path in paths):
		Thicket.set_playlist(playlist, paths + [s.path])
