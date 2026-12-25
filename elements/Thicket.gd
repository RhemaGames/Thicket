extends Node
## The desktop's shared state (the Thicket autoload of the 2020 app, brought back in 0.4.5, 409): its colours,
## settings, and what this computer keeps: favourites, recent games, playlists and song plays. It does nothing on an
## arcade until begin() is called, which only MainWindow does.

const music_color = Color("#6A1B5D")
const app_color = Color("#1B6A28")
const social_color = Color("#6A501B")
const games_color = Color("#1B356A")
const settings_color = Color("#7C356B")

## Where people publish games and look after their company (G12).
const DASHBOARD = "https://app.rhemagames.com"
const SETTINGS = "user://settings.dat"
const DATABASE = "user://database"
const FOLDERS = ["user://cache", "user://cache/Img", "user://database", "user://games", "user://playlists"]
const SETTINGS_DEFAULTS = {"creatorMode": false, "privacy_before": {}, "MusicFolder": "", "Apps": false, "welcomed": false}
const RECENT_MAX = 50

signal settings_changed()
## A list under user://database changed: "favourites", "recent_games", "favourite_songs",
## "liked_songs", "recent_songs", "favourite_apps", "plays" or "playlists".
signal list_changed(list_name:String)

## The colour of the nav button the mouse is on.
var selected_color = Color(0.8, 0.8, 0.8)
var settings:Dictionary = SETTINGS_DEFAULTS.duplicate()
var _lists := {}

## Makes the folders, loads the settings and connects to the server.
func begin() -> void:
	for f in FOLDERS:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(f))
	settings_load()
	Config.ensure_loaded()
	Config.data["project"]["type"] = "app"  # an arcade's is "ui"
	connect_service()

## The server the app was built with, after this machine's own service and the LAN's. Without one, only this machine's.
func connect_service() -> void:
	if Config.network_ready():
		Service.connect_to_network()
	else:
		Service.connection_up = true

func username() -> String:
	return str(Service.network_data.get("username", "")) if logged_in() else ""

func user_id() -> String:
	return str(Service.network_data.get("id", ""))

func logged_in() -> bool:
	return user_id() != ""

#### Settings

func settings_load() -> void:
	settings = SETTINGS_DEFAULTS.duplicate()
	var got = _read(SETTINGS)
	if got is Dictionary:
		for k in settings:
			if typeof(got.get(k)) == typeof(settings[k]):
				settings[k] = got[k]
	settings_changed.emit()

func set_setting(key:String, value) -> void:
	settings[key] = value
	_write(SETTINGS, settings)
	settings_changed.emit()

## The folder chosen in Settings, or the computer's own for music.
func music_folder() -> String:
	return settings.MusicFolder if settings.MusicFolder != "" else OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)

#### What this computer keeps

## A list kept in user://database (an Array, or a Dictionary for "plays").
func list(list_name:String):
	if !_lists.has(list_name):
		var empty = {} if list_name == "plays" else []
		var got = _read(DATABASE.path_join(list_name + ".dat"))
		_lists[list_name] = got if typeof(got) == typeof(empty) else empty
	return _lists[list_name]

func _keep(list_name:String, value) -> void:
	_lists[list_name] = value
	_write(DATABASE.path_join(list_name + ".dat"), value)
	list_changed.emit(list_name)

func in_list(list_name:String, key:String) -> bool:
	return key in list(list_name)

func set_in_list(list_name:String, key:String, on:bool) -> void:
	var l = list(list_name).filter(func(k): return k != key)
	if on:
		l.append(key)
	_keep(list_name, l)

## key was just used: it goes first in list_name ("recent_games", "recent_songs"), and its plays go up.
func used(list_name:String, key:String) -> void:
	var l = list(list_name).filter(func(k): return k != key)
	l.push_front(key)
	_keep(list_name, l.slice(0, RECENT_MAX))
	var p = list("plays")
	p[key] = int(p.get(key, 0)) + 1
	_keep("plays", p)

## The playlists made here, by name. Each is a file of song paths under user://playlists.
func playlists() -> Array:
	var out = []
	for f in DirAccess.get_files_at("user://playlists"):
		if f.get_extension() == "json":
			out.append(f.get_basename().uri_decode())
	out.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return out

func playlist(list_name:String) -> Array:
	var got = _read(_playlist_file(list_name))
	return got if got is Array else []

func set_playlist(list_name:String, paths:Array) -> void:
	_write(_playlist_file(list_name), paths)
	list_changed.emit("playlists")

func remove_playlist(list_name:String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_playlist_file(list_name)))
	list_changed.emit("playlists")

static func _playlist_file(list_name:String) -> String:
	return "user://playlists/%s.json" % list_name.left(60).uri_encode()

static func _read(path:String):
	if !FileAccess.file_exists(path):
		return null
	var j = JSON.new()
	return j.data if j.parse(FileAccess.get_file_as_string(path)) == OK else null

## Written beside it first, so a crash doesn't leave half a file.
static func _write(path:String, value) -> void:
	var f = FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		push_warning("Can't write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify(value))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".new"), ProjectSettings.globalize_path(path))
