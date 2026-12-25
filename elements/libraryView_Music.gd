extends Control
## All the music, by genre or by what's typed.

var genre := ""

@onready var music = get_node("/root/MainWindow/WindowContainer/Music")
@onready var genres = $Menu/GenreBox/ScrollContainer/Genres

func _ready() -> void:
	genres.chosen.connect(_on_genre_chosen)

func refresh() -> void:
	genre = ""
	$Menu/LineEdit.text = ""
	genres.show_genres(["All"] + music.Library.genres(music.songs) if !music.songs.is_empty() else [])
	_fill()

func _fill() -> void:
	var list = music.songs if genre == "" else music.songs.filter(func(s): return s.genre == genre)
	if $Menu/LineEdit.text.strip_edges() != "":
		list = music.Library.find(list, $Menu/LineEdit.text)
	$Panel/listView/list.show_songs(list)

func _on_genre_chosen(g:String) -> void:
	genre = "" if g == "All" else g
	_fill()

func _on_LineEdit_text_changed(_text:String) -> void:
	$Typed.start()

func _on_typed_timeout() -> void:
	_fill()

## The chosen song slides in at the right.
func _on_list_chosen(song:Dictionary) -> void:
	if $MusicInfo.song.is_empty():
		$AnimationPlayer.play("show_info")
	$MusicInfo.show_song(song)
