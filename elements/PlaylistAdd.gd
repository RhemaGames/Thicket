extends Panel
## Puts a song on a playlist.

var song := {}

func open(s:Dictionary) -> void:
	song = s
	$title.text = s.title
	$artist.text = s.artist
	$Control/OptionButton.clear()
	for n in Thicket.playlists():
		$Control/OptionButton.add_item(n)
	$Control/OptionButton.add_item("New play list…")
	$Control/OptionButton.select(0)
	get_node("/root/MainWindow/WindowContainer/Music").art_of(s.path, func(art): if art != null and song == s: $TextureRect.texture = art)
	show()

func _on_Cancel_pressed() -> void:
	hide()

func _on_Button_pressed() -> void:
	hide()
	var b = $Control/OptionButton
	if b.selected == b.item_count - 1:
		get_parent().get_node("NewPlaylist").open(song)
	else:
		add_to(b.get_item_text(b.selected), song)

static func add_to(playlist:String, s:Dictionary) -> void:
	var paths = Thicket.playlist(playlist)
	if !(s.path in paths):
		Thicket.set_playlist(playlist, paths + [s.path])
