extends Control
## The chosen song: its picture, what its tags say, and Like and Favorite, which stay on this computer (G6).

const LOGO = preload("res://Img/Music.png")

var song := {}

@onready var music = get_node("/root/MainWindow/WindowContainer/Music")

func _ready() -> void:
	show_song({})

func show_song(s:Dictionary) -> void:
	song = s
	$trackImage.texture = LOGO
	$buttons.visible = !s.is_empty()
	$trackpost.text = ""
	if s.is_empty():
		return
	var plays = int(Thicket.list("plays").get(s.path, 0))
	var lines = [s.title, s.artist, s.album, s.genre, preload("res://Backend/music_library.gd").time(s.length)]
	if plays > 0:
		lines.append("Played %d time%s" % [plays, "" if plays == 1 else "s"])
	$trackpost.text = "\n".join(lines.filter(func(l): return l != ""))
	$buttons/Like.set_pressed_no_signal(Thicket.in_list("liked_songs", s.path))
	$buttons/Favorite.set_pressed_no_signal(Thicket.in_list("favourite_songs", s.path))
	music.art_of(s.path, func(art): if art != null and song.get("path") == s.path: $trackImage.texture = art)

func _on_Like_toggled(on:bool) -> void:
	Thicket.set_in_list("liked_songs", song.path, on)

func _on_Favorite_toggled(on:bool) -> void:
	Thicket.set_in_list("favourite_songs", song.path, on)
