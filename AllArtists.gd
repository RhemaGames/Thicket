extends Control
## Every artist in the music folder.

const Artist = preload("res://elements/MusicBoxLarge.tscn")

@onready var music = get_node("/root/MainWindow/WindowContainer/Music")

func refresh() -> void:
	var grid = $ScrollContainer/GridContainer
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var first = {}
	for s in music.songs:
		if !first.has(s.artist):
			first[s.artist] = s.path
	for a in music.Library.artists(music.songs):
		var box = Artist.instantiate()
		grid.add_child(box)
		box.show_artist(a, first[a])
		box.search.connect(music.show_artist)
