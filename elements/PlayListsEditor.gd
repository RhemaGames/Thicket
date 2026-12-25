extends Control
## The Play Lists page: what was liked and played most, and the playlists made here, all kept on this computer (G6).

const Entry = preload("res://elements/plist.tscn")
const LIKED = "Liked"
const MOST = "Most Played"
const MOST_MAX = 50

var chosen := LIKED

@onready var music = get_node("/root/MainWindow/WindowContainer/Music")

func _ready() -> void:
	Thicket.list_changed.connect(func(n): if n == "playlists" and is_visible_in_tree(): refresh())

func refresh() -> void:
	var names = [LIKED, MOST] + Thicket.playlists()
	if !(chosen in names):
		chosen = LIKED
	for c in %PlayListList.get_children():
		%PlayListList.remove_child(c)
		c.queue_free()
	for n in names:
		var e = Entry.instantiate()
		%PlayListList.add_child(e)
		e.show_list(n, n == chosen, !(n in [LIKED, MOST]))
		e.opened.connect(_open)
		e.removed.connect(Thicket.remove_playlist)
	%Tracks.show_songs(songs_in(chosen), "Nothing on this list yet.")

func songs_in(which:String) -> Array:
	match which:
		LIKED:
			return music.songs_of(Thicket.list("liked_songs"))
		MOST:
			var plays = Thicket.list("plays")
			var paths = plays.keys().filter(func(p): return music.by_path.has(p))
			paths.sort_custom(func(a, b): return plays[a] > plays[b])
			return music.songs_of(paths.slice(0, MOST_MAX))
	return music.songs_of(Thicket.playlist(which))

func _open(which:String) -> void:
	chosen = which
	refresh()

func _on_new_list_pressed() -> void:
	get_parent().get_node("NewPlaylist").open()
