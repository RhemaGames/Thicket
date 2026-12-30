extends Node
## The desktop's shared state (the Thicket autoload of the 2020 app, brought back in 0.4.5, 409): its
## settings, and what this computer keeps: favourites, recent games, playlists and song plays. It does nothing on an
## arcade until begin() is called, which only MainWindow does.

## Where people publish games and look after their company (G12).
const DASHBOARD = "https://app.rhemagames.com"
const SETTINGS = "user://settings.dat"
const DATABASE = "user://database"
const FOLDERS = ["user://cache", "user://cache/Img", "user://database", "user://games", "user://playlists"]
const SETTINGS_DEFAULTS = {"creatorMode": false, "privacy_before": {}, "MusicFolder": "", "Apps": false, "look": "system", "welcomed": false,
	"full_screen": false, "start_page": "", "benchmark": {},
	"volume": 100.0, "muted": false}  # benchmark: the last scores, and at
const RECENT_MAX = 50

signal settings_changed()
## A list under user://database changed: "favourites", "recent_games", "favourite_songs",
## "liked_songs", "recent_songs", "favourite_apps", "plays" or "playlists".
signal list_changed(list_name:String)

## The account's companies, or whether it reviews builds and which wait, changed.
signal access_changed()
## A game was started from here, or ended.
signal playing_changed()

const NO_REVIEWER = ["Not allowed", "No reviewers on this network", "Login required", "Unknown message review.list"]  # a "no" that stands
const ASK_AGAIN = 10.0  # s, after a question that failed any other way

var companies:Array = []  # those the account owns or has a role in
var reviewer := false     # it may review builds (465)
var reviews:Array = []    # and these are the builds, as Service.request_reviews gives them
var downloading := ""      # sha256 of the build being downloaded: one at a time
var playing := false:
	set(on):
		playing = on
		playing_changed.emit()
var settings:Dictionary = SETTINGS_DEFAULTS.duplicate()
var _lists := {}

## Makes the folders, loads the settings and connects to the server.
func begin() -> void:
	for f in FOLDERS:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(f))
	settings_load()
	Service.auth.connect(_on_auth)
	Service.from_peer.connect(_on_from_peer)
	Service.network_info.connect(_on_network_info)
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

## Someone is logged in, or was and is remembered: without a connection their installed games still open (486).
func has_account() -> bool:
	return logged_in() or Service.session_token != ""

## The builds that wait for review.
func waiting() -> Array:
	return reviews.filter(func(b): return !(str(b.get("review", "")) in ["approved", "rejected"]))

func ask_reviews() -> void:
	if logged_in():
		Service.request_reviews()

func _on_auth(type, data) -> void:
	if Service.is_drop(type, data):
		return  # 525: a short drop, and the login comes back by itself
	if type == "login":
		Service.request_companies()
		ask_reviews()
	elif type == "logout":
		companies = []
		reviewer = false
		reviews = []
		access_changed.emit()

func _on_from_peer(_id, type, data) -> void:
	match type:
		"companies":
			companies = data if data is Array else []
			access_changed.emit()
		"reviews":
			reviewer = true
			reviews = data.get("reviews", [])
			access_changed.emit()
		"review_saved":
			ask_reviews()

func _on_network_info(type, info) -> void:
	if type != "error" or !(info is Dictionary) or !logged_in():
		return
	if str(info.get("kind", "")) == "review.list":
		if str(info.get("error", "")) in NO_REVIEWER:
			if reviewer:
				reviewer = false
				reviews = []
				access_changed.emit()
		else:
			get_tree().create_timer(ASK_AGAIN).timeout.connect(ask_reviews)
	elif str(info.get("kind", "")) == "company.list":
		get_tree().create_timer(ASK_AGAIN).timeout.connect(func(): if logged_in(): Service.request_companies())

#### Settings

## Full screen (464a), now and at the next start.
func set_full_screen(on:bool) -> void:
	set_setting("full_screen", on)
	apply_full_screen()

func apply_full_screen() -> void:
	var w = get_tree().root
	if settings.full_screen == (w.mode >= Window.MODE_FULLSCREEN):
		return
	w.mode = Window.MODE_FULLSCREEN if settings.full_screen else Window.MODE_WINDOWED
	if !settings.full_screen:
		w.size = Vector2i(1280, 720)  # the project's own window is the arcade's square

## System, Light or Dark, for every window.
func apply_look() -> void:
	preload("res://addons/thicket_design/theme_mode.gd").apply(get_tree().root, settings.look)

func settings_load() -> void:
	settings = SETTINGS_DEFAULTS.duplicate()
	var got = _read(SETTINGS)
	if got is Dictionary:
		for k in settings:
			if typeof(got.get(k)) == typeof(settings[k]):
				settings[k] = got[k]
	settings_changed.emit()

func set_setting(key:String, value) -> void:
	keep_setting(key, value)
	settings_changed.emit()

## The same for one only its own control shows, such as the volume: nobody else has to hear of it.
func keep_setting(key:String, value) -> void:
	settings[key] = value
	_write(SETTINGS, settings)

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
