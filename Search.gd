extends Control
## Finds music by title, artist or album, as it's typed.

const Artist = preload("res://elements/GenreButton.tscn")

var _up := false  # the field has moved to the top

@onready var music = get_node("/root/MainWindow/WindowContainer/Music")

func open() -> void:
	$search.text = ""
	_find()
	$search.grab_focus()

func _on_search_text_changed(_text:String) -> void:
	$Typed.start()

func _on_search_text_entered(_text:String) -> void:
	_find()

func _find() -> void:
	$Typed.stop()
	var text = $search.text.strip_edges()
	if (text != "") != _up:
		_up = text != ""
		if _up:
			$AnimationPlayer.play("searching")
		else:
			$AnimationPlayer.play_backwards("searching")
	$listView.visible = _up
	%Artists.visible = _up
	for c in %ArtistRow.get_children():
		%ArtistRow.remove_child(c)
		c.queue_free()
	if !_up:
		return
	var artists = music.Library.artists(music.songs).filter(func(a): return text.to_lower() in a.to_lower())
	%Artists.visible = !artists.is_empty()
	for a in artists.slice(0, 20):
		var b = Artist.instantiate()
		b.text = a
		%ArtistRow.add_child(b)
		b.pressed.connect(music.show_artist.bind(a))
	$listView/list.show_songs(music.Library.find(music.songs, text), "Nothing found.")
