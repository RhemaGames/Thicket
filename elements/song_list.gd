extends VBoxContainer
## A list of songs as the original's rows. Each row it makes belongs to the list it was given: playing one goes on with
## the rest. Long lists are filled a few rows a frame, up to MAX_ROWS.

signal chosen(song:Dictionary)

const Row = preload("res://elements/songListing.tscn")
const MAX_ROWS = 500
const PER_FRAME = 25

var songs:Array = []
var _filling := 0

@onready var music = get_node("/root/MainWindow/WindowContainer/Music")

func _ready() -> void:
	music.song_changed.connect(func(s): mark(s.path))

## empty: what it says when there are none.
func show_songs(list:Array, empty := "No songs here.") -> void:
	songs = list
	_filling += 1
	var mine = _filling
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if list.is_empty():
		_say("Reading your music folder…" if music.scanning() else empty)
		return
	for i in mini(list.size(), MAX_ROWS):
		if i > 0 and i % PER_FRAME == 0:
			await get_tree().process_frame
			if mine != _filling or !is_inside_tree():
				return
		var row = Row.instantiate()
		add_child(row)
		row.show_song(list[i], i)
		row.mark(music.playing and str(music.current().get("path", "")) == list[i].path)
		row.chosen.connect(_on_chosen)
		row.play_now.connect(func(num): music.play_from(songs, num))
		row.search.connect(music.show_artist)
		row.add.connect(music.add_to_playlist)
	if list.size() > MAX_ROWS:
		_say("%d more: search to find them." % (list.size() - MAX_ROWS))

func _say(text:String) -> void:
	var l = preload("res://elements/list_note.tscn").instantiate()
	l.text = text
	add_child(l)

func _on_chosen(num:int) -> void:
	mark(songs[num].path)
	chosen.emit(songs[num])

func mark(path:String) -> void:
	for c in get_children():
		if c.has_method("mark"):
			c.mark(c.song.path == path)
