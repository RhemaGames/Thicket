extends Node
## The arcade's own side of a console's changes (0.4.0, 284-286, 294-296). No interface: the scenes listen to its
## signals.[br]
## - From the service: [code]kiosk_message[/code] (see the SDK) and [code]system.kiosk[/code] at start.[br]
## - power: Thicket-OS's helper restarts or powers off (POWER). network: wired and Wi-Fi on or off
## (NETWORK_WIRED, NETWORK_WIRELESS). Off Thicket-OS neither can be done, and the log says so.[br]
## - lock, games, settings (the kiosk's look) and location (name, logo, banner, background, settings) are kept here
## and announced. benchmark runs Backend/benchmark.tscn and reports its scores; it also runs once on its own, when
## the arcade has none yet.[br]
## - Images and music come from the network by sha256 ([method fetch]), kept in [constant CACHE].

const ThicketOS = preload("res://Backend/thicket_os.gd")
const Benchmark = preload("res://Backend/benchmark.tscn")
const CACHE = "user://kiosk_cache"

signal lock_changed(on:bool, message:String)
signal games_changed(games:Dictionary)
signal only_game_changed(rdns:String)  # 536
signal look_changed(look:Dictionary)
signal location_changed(info:Dictionary)
signal benchmark_done(scores:Dictionary)

var lock_message := ""  # "" when not locked
var games_on:Dictionary = {}  # rdns -> on, as consoles set them
var only_game := ""  # the one game this arcade plays (536); "" is any
var look:Dictionary = {}  # kiosk_* settings
var location:Dictionary = {}
var benchmark:Dictionary = {}
var _fetching:Dictionary = {}  # sha256 -> [done callables]
var _bench = null
## Off for tests: no helper, no first-boot benchmark.
var auto_benchmark := true

func _ready() -> void:
	Service.kiosk_message.connect(take)
	Service.from_peer.connect(_on_from_peer)
	Service.connection_state.connect(func(st):
		if st.state == "connected":
			Service.request_kiosk_state())

func _on_from_peer(_id, type, data) -> void:
	if !(data is Dictionary):
		return
	match type:
		"kiosk_state":
			take_state(data)
		"file_data":
			var sha = str(data.get("sha256", ""))
			if _fetching.has(sha):
				var waiting = _fetching[sha]
				_fetching.erase(sha)
				for done in waiting:
					done.call(cache_path(sha))

## What system.kiosk says, at start and after a reconnect.
func take_state(s:Dictionary) -> void:
	_set_lock(str(s.get("lock", "")))
	games_on = s.get("games") if s.get("games") is Dictionary else {}
	games_changed.emit(games_on)
	_set_only(str(s.get("only_game", "")))
	var settings = s.get("settings") if s.get("settings") is Dictionary else {}
	take("settings", settings)
	location = s.get("location") if s.get("location") is Dictionary else {}
	location_changed.emit(location)
	benchmark = settings.get("benchmark") if settings.get("benchmark") is Dictionary else {}
	if auto_benchmark and benchmark.is_empty() and _bench == null:
		run_benchmark.call_deferred()  # 295: first boot

## One console change (Service.kiosk_message).
func take(kind:String, body:Dictionary) -> void:
	match kind:
		"power":
			_helper({"POWER": str(body.get("action", ""))}, "power")
		"network":
			var want = {}
			for k in ["network_wired", "network_wireless"]:
				if body.get(k) is bool:
					want[k.to_upper()] = "on" if body[k] else "off"
			if !want.is_empty():
				_helper(want, "network")
		"lock":
			_set_lock(str(body.get("message", "")) if body.get("on") == true else "")
		"games":
			games_on = body.get("games") if body.get("games") is Dictionary else {}
			games_changed.emit(games_on)
			Service.request_games()
		"only_game":
			_set_only(str(body.get("game", "")))
		"settings":
			var l = {}
			for k in body:
				if str(k).begins_with("kiosk_") and !(k in ["kiosk_lock", "kiosk_games", "kiosk_only_game"]):
					l[k] = body[k]
			look = l
			look_changed.emit(look)
		"location":
			location = body
			location_changed.emit(location)
		"benchmark":
			run_benchmark()

func _set_lock(message:String) -> void:
	if message == lock_message:
		return
	lock_message = message
	lock_changed.emit(message != "", message)

func _set_only(rdns:String) -> void:
	if rdns == only_game:
		return
	only_game = rdns
	only_game_changed.emit(rdns)

func locked() -> bool:
	return lock_message != ""

func _helper(values:Dictionary, what:String) -> void:
	if !auto_benchmark or !ThicketOS.available():
		push_warning("A console asked for %s %s, which only Thicket-OS can do here" % [what, values])
		return
	ThicketOS.ask(values, func(err:String):
		if err != "":
			push_warning("Thicket-OS couldn't do %s: %s" % [what, err]))

## Runs the benchmark (295) and reports it; benchmark_done follows.
func run_benchmark() -> void:
	if _bench != null:
		return
	_bench = Benchmark.instantiate()
	add_child(_bench)
	_bench.finished.connect(func(scores:Dictionary):
		_bench.queue_free()
		_bench = null
		benchmark = scores
		Service.report_benchmark(scores)
		benchmark_done.emit(scores), CONNECT_ONE_SHOT)
	_bench.run()

#### Images and music, by sha256

static func cache_path(sha:String) -> String:
	return CACHE.path_join(sha)

## Calls done(path) with the file whose sha256 is sha: from the cache, or downloaded once.
func fetch(sha:String, done:Callable) -> void:
	if sha.length() != 64:
		return
	var path = cache_path(sha)
	if FileAccess.file_exists(path):
		done.call(path)
		return
	if _fetching.has(sha):
		_fetching[sha].append(done)
		return
	_fetching[sha] = [done]
	DirAccess.make_dir_recursive_absolute(CACHE)
	Service.file_download({"sha256": sha}, path)

## An image file as a texture, whatever its format; null if it isn't one.
static func texture_of(path:String) -> Texture2D:
	var bytes = FileAccess.get_file_as_bytes(path)
	if bytes.size() < 4:
		return null
	var image = Image.new()
	var err = ERR_FILE_UNRECOGNIZED
	if bytes.slice(0, 4) == PackedByteArray([0x89, 0x50, 0x4e, 0x47]):
		err = image.load_png_from_buffer(bytes)
	elif bytes.slice(0, 2) == PackedByteArray([0xff, 0xd8]):
		err = image.load_jpg_from_buffer(bytes)
	elif bytes.slice(0, 4) == "RIFF".to_ascii_buffer():
		err = image.load_webp_from_buffer(bytes)
	return ImageTexture.create_from_image(image) if err == OK and !image.is_empty() else null

## A music file (Ogg Vorbis or MP3) as a stream; null if it's neither.
static func music_of(path:String) -> AudioStream:
	var bytes = FileAccess.get_file_as_bytes(path)
	if bytes.size() < 4:
		return null
	if bytes.slice(0, 4) == "OggS".to_ascii_buffer():
		var s = AudioStreamOggVorbis.load_from_buffer(bytes)
		if s:
			s.loop = true
		return s
	if bytes.slice(0, 3) == "ID3".to_ascii_buffer() or (bytes[0] == 0xff and (bytes[1] & 0xe0) == 0xe0):
		var m = AudioStreamMP3.new()
		m.data = bytes
		m.loop = true
		return m
	return null
