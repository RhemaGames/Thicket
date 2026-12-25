extends Control
## The Music Deck: the artists in the music folder, and its newest songs.

const Artist = preload("res://elements/MusicBoxLarge.tscn")
const Track = preload("res://elements/MusicBoxMedium.tscn")
const ARTISTS = 5
const TRACKS = 20

@onready var music = get_node("/root/MainWindow/WindowContainer/Music")

func refresh() -> void:
	for list in [%NewArtists, %NewTracks]:
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
	%Empty.visible = music.songs.is_empty()
	%Empty.text = "Reading your music folder…" if music.scanning() \
		else "No music yet. Thicket plays the OGG, MP3 and WAV files in your music folder; choose the folder in Settings, under System."
	var seen = {}
	for s in music.songs:  # the newest songs' artists
		if !seen.has(s.artist) and seen.size() < ARTISTS:
			seen[s.artist] = true
			var box = Artist.instantiate()
			%NewArtists.add_child(box)
			box.show_artist(s.artist, s.path)
			box.search.connect(music.show_artist)
	var newest = music.songs.slice(0, TRACKS)
	for i in newest.size():
		var box = Track.instantiate()
		%NewTracks.add_child(box)
		box.show_song(newest[i])
		box.play.connect(func(): music.play_from(newest, i))

func _on_artists_pressed() -> void:
	music.show_artists()

func _on_newMusic_pressed() -> void:
	get_node("/root/MainWindow/Navi").open("Library")
