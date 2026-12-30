extends Control
## The Music page (412): the player and its views, for the music in this computer's own folder (G5). Playlists, favourites
## and what was played stay on this computer (G6). Backend/music_library.gd reads the files.

const Library = preload("res://Backend/music_library.gd")
const VIEWS = ["AllMusic", "AllArtists", "ArtistView", "OptionView", "libraryView", "Search", "PlayLists"]

## The folder was read, or the song that plays has changed.
signal library_changed()
signal song_changed(song:Dictionary)

var songs:Array = []          # every song, newest first
var by_path := {}
var playlist:Array = []       # what plays, in order
var at := -1                  # which of playlist
var playing := false
var _paused_at := 0.0
var _folder := ""
var _thread:Thread = null
var _stop := {}
var _again := false
var _art := {}                # path -> Texture2D or null, once looked for
var _art_wanted := {}         # path -> the callables waiting
var _art_tasks := {}          # path -> its task; each must be waited for, or Godot corrupts its memory at exit

@onready var bar = get_node("/root/MainWindow/Navi/MusicBar")

func _ready() -> void:
	bar.play_pressed.connect(_on_play_pressed)
	bar.next_track.connect(_on_next)
	bar.previous_track.connect(_on_previous)
	bar.volume_changed.connect(_on_volume)
	_on_volume(bar.loudness())
	Thicket.settings_changed.connect(func(): if Thicket.music_folder() != _folder: rescan())
	Thicket.list_changed.connect(_on_list_changed)
	rescan()
	open_part("")

func _exit_tree() -> void:
	_stop.on = true
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	for path in _art_tasks:
		WorkerThreadPool.wait_for_task_completion(_art_tasks[path])
	_art_tasks.clear()

#### The folder

func rescan() -> void:
	_folder = Thicket.music_folder()
	if _thread != null:
		_again = true
		_stop.on = true
		return
	_stop = {}
	_thread = Thread.new()
	var folder = _folder
	var stop = _stop
	_thread.start(func():
		var found = Library.scan(folder, stop)
		_scanned.call_deferred(found))

func _scanned(found:Array) -> void:
	if _thread == null:
		return
	_thread.wait_to_finish()
	_thread = null
	if _again:
		_again = false
		rescan()
		return
	songs = found
	by_path = {}
	for s in songs:
		by_path[s.path] = s
	library_changed.emit()
	open_part(_part)

func scanning() -> bool:
	return _thread != null

## The songs of paths that are still there, in that order.
func songs_of(paths:Array) -> Array:
	return paths.filter(func(p): return by_path.has(p)).map(func(p): return by_path[p])

## Calls then(texture) with a song's picture, null without one. It's read on a thread, once.
func art_of(path:String, then:Callable) -> void:
	if _art.has(path):
		then.call(_art[path])
		return
	if _art_wanted.has(path):
		_art_wanted[path].append(then)
		return
	_art_wanted[path] = [then]
	_art_tasks[path] = WorkerThreadPool.add_task(func(): _art_read.call_deferred(path, Library.art(path)))

func _art_read(path:String, img:Image) -> void:
	if _art_tasks.has(path):
		WorkerThreadPool.wait_for_task_completion(_art_tasks[path])
		_art_tasks.erase(path)
	_art[path] = ImageTexture.create_from_image(img) if img != null else null
	for then in _art_wanted.get(path, []):
		if then.is_valid():
			then.call(_art[path])
	_art_wanted.erase(path)

#### Views

var _part := ""

func open_part(which:String) -> void:
	_part = which
	match which:
		"Recent":
			_show("OptionView")
			%OptionView.show_songs(songs_of(Thicket.list("recent_songs")), "Songs you play show here.")
		"Favorites":
			_show("OptionView")
			%OptionView.show_songs(songs_of(Thicket.list("favourite_songs")), "No favorites yet: choose a song and press Favorite.")
		"Play Lists":
			_show("PlayLists")
			%PlayLists.refresh()
		"Library":
			_show("libraryView")
			%libraryView.refresh()
		"Search":
			_show("Search")
			%Search.open()
		_:
			_show("AllMusic")
			%AllMusic.refresh()

func _show(view:String) -> void:
	for v in VIEWS:
		get_node("%" + v).visible = v == view

func show_artists() -> void:
	_show("AllArtists")
	%AllArtists.refresh()

func show_artist(artist:String) -> void:
	_show("ArtistView")
	var theirs = songs.filter(func(s): return s.artist == artist)
	%ArtistView/Banner.show_artist(artist, theirs.size())
	if !theirs.is_empty():
		art_of(theirs[0].path, %ArtistView/Banner.set_picture)
	%ArtistView/doublePaneView.show_songs(theirs)

func _on_list_changed(list_name:String) -> void:
	if (list_name == "favourite_songs" and _part == "Favorites") or (list_name == "recent_songs" and _part == "Recent"):
		if is_visible_in_tree():
			open_part(_part)

## The "+" of a song: which playlist does it go on?
func add_to_playlist(song:Dictionary) -> void:
	$PlaylistAdd.open(song)

#### The player

func current() -> Dictionary:
	return playlist[at] if at >= 0 and at < playlist.size() else {}

## Plays the num-th of list, and then the rest of it.
func play_from(list:Array, num:int) -> void:
	playlist = list
	at = num
	_start()

func _start(tries := 0) -> void:
	var s = current()
	if s.is_empty() or tries > 20:
		_ended()
		return
	var stream = Library.stream(s.path)
	if stream == null:  # gone, or not what its name says: the next one
		at += 1
		_start(tries + 1)
		return
	$AudioStreamPlayer.stream = stream
	$AudioStreamPlayer.play()
	_paused_at = 0.0
	playing = true
	bar.show_track(s.title, s.artist, null, stream.get_length())
	bar.set_playing(true)
	var path = s.path
	art_of(path, func(art): if art != null and str(current().get("path", "")) == path: bar.show_track(s.title, s.artist, art, stream.get_length()))
	get_window().title = "Thicket - Playing: %s -by- %s" % [s.title, s.artist]
	song_changed.emit(s)
	Thicket.used("recent_songs", s.path)

func _ended() -> void:
	playing = false
	_paused_at = 0.0
	$AudioStreamPlayer.stop()
	bar.set_playing(false)
	get_window().title = "Thicket"

func pause() -> void:
	if playing:
		_paused_at = $AudioStreamPlayer.get_playback_position()
		$AudioStreamPlayer.stop()
		playing = false
		bar.set_playing(false)

func _on_play_pressed(on:bool) -> void:
	if !on:
		pause()
	elif current().is_empty():
		if !songs.is_empty():
			play_from(songs, 0)
	elif $AudioStreamPlayer.stream != null:
		$AudioStreamPlayer.play(_paused_at)
		playing = true
		bar.set_playing(true)

## Squared, since that's how ears hear it: half way along the slider is about half as loud.
func _on_volume(volume:float) -> void:
	$AudioStreamPlayer.volume_db = linear_to_db(maxf(volume * volume, 0.00001))

func _on_next() -> void:
	if at + 1 < playlist.size():
		at += 1
		_start()

func _on_previous() -> void:
	if at > 0:
		at -= 1
		_start()

func _on_AudioStreamPlayer_finished() -> void:
	if !playing:
		return
	if at + 1 < playlist.size():
		_on_next()
	else:
		_ended()

func _process(_delta:float) -> void:
	if playing:
		bar.show_position($AudioStreamPlayer.get_playback_position())
