extends Node
## A child's limits on this computer (510), for the desktop and an arcade. The server refuses a child whatever an app does, but a game
## that never logs in, or one played with no connection, is only stopped here. It counts the time a game runs, warns, and says when it's
## over; what it knew last is kept, so it holds offline too. For anyone who isn't a child it does nothing.

## So many minutes are left, and a game runs.
signal warned(minutes:int)
## The time is over while a game runs: close it.
signal over()
## What a child may do, or whether this is one, changed. Pages listen to this and not to Service.family.
signal changed()

const FILE = "user://family.dat"
const WARN = [10, 5]  # minutes before
const TICK = 5.0
const Rules = preload("res://addons/thicket_sdk/network/family_rules.gd")
const Store = preload("res://elements/Thicket.gd")

var _kept := {}    # {user, settings, allowed, day, left, server}: left counts what ran here, server is what the server said last
var _game := false
var _warned := 0
var _last := 0     # ms

func _ready() -> void:
	var got = Store._read(FILE)
	if got is Dictionary and got.has_all(["user", "settings", "allowed", "day", "left", "server"]) and Rules.settings_ok(got.settings) and got.allowed is Array:
		_kept = got
	Service.family.watch()
	Service.family.changed.connect(_on_family)
	Service.family.time.connect(func(_left, _why, _again): _on_family())
	Service.auth.connect(func(type, _data): if type == "login" and str(_kept.get("user", "")) != _user(): _forget())
	var timer = Timer.new()
	timer.wait_time = TICK
	timer.timeout.connect(tick)
	add_child(timer)
	timer.start()
	_on_family()

func _user() -> String:
	return str(Service.network_data.get("id", ""))

func _forget() -> void:
	_kept = {}
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	changed.emit()

func _on_family() -> void:
	var f = Service.family
	if !f.is_known():
		return
	var me = f.me()
	if me.is_empty():
		_forget()
		return
	var said = float(me.get("left", -1))
	var today = Rules.day_start(_now(), me.settings)
	var left = said
	if str(_kept.get("user", "")) == me.uuid and int(_kept.day) == today and said >= 0 and _kept.server >= 0 and _kept.left >= 0:
		var more = said - _kept.server  # a parent gave some, or the server counted a game too
		left = _kept.left + more if more > 0 else minf(_kept.left, said)
	_kept = {"user": me.uuid, "settings": me.settings, "allowed": f.allowed, "day": today, "left": left, "server": said}
	_keep()
	changed.emit()

func _keep() -> void:
	Store._write(FILE, _kept)

static func _now() -> int:
	return int(Time.get_unix_time_from_system())

## Whether this computer's account, logged in or remembered, is a child's.
func is_child() -> bool:
	return !_kept.is_empty() and (_user() == _kept.user or (_user() == "" and Service.session_token != ""))

## Seconds they may still play today, -1 for no limit.
func left() -> int:
	if !is_child():
		return -1
	var s = _kept.settings
	var n = _kept.left
	if int(_kept.day) != Rules.day_start(_now(), s):  # a new day began since
		n = -1.0 if int(s.minutes) == 0 else float(s.minutes) * 60
	if Service.family.is_known():  # the server also knows of more time given past bedtime
		return maxi(0, int(n)) if n >= 0 else -1
	var clock = Rules.time_left([], 0, 0, _now(), s.merged({"minutes": 0}, true)).left
	return int(maxf(n, 0)) if clock < 0 and n >= 0 else clock if n < 0 else mini(clock, int(maxf(n, 0)))

## "rating" or "time" if a child may not open the game rdns now, else "".
func refuses(rdns:String, config) -> String:
	if !is_child():
		return ""
	if !may_open(rdns, config):
		return "rating"
	return "time" if left() == 0 else ""

func may_open(rdns:String, config) -> bool:
	return !is_child() or Rules.rating_fits(Rules.rating_of(config), _kept.settings) or _kept.allowed.any(func(a): return a.kind in ["app", "get"] and a.ref == rdns)

## {why: "time" or "bed", again: unix time they may play again}, once left() is 0.
func reason() -> Dictionary:
	var me = Service.family.me()
	if int(me.get("again", 0)) > _now():
		return {"why": str(me.why), "again": int(me.again)}
	var s = _kept.settings
	var bed = Rules.bedtime(_now(), s)
	if bed.in_bed:
		return {"why": "bed", "again": bed.until}
	var next = Rules.day_start(_now(), s) + 86400
	var then = Rules.bedtime(next, s)
	return {"why": "time", "again": then.until if then.in_bed else next}

## A game started here, or ended.
func playing(on:bool) -> void:
	if on == _game:
		return
	if !on:
		tick()
	_game = on
	_warned = 0
	_last = Time.get_ticks_msec()
	if on:
		Service.family.refresh()
	elif is_child():
		_keep()

func tick() -> void:
	var now = Time.get_ticks_msec()
	var secs = (now - _last) / 1000.0
	_last = now
	if !_game or !is_child():
		return
	if int(_kept.day) != Rules.day_start(_now(), _kept.settings):
		_kept.left = left()
		_kept.server = _kept.left
		_kept.day = Rules.day_start(_now(), _kept.settings)
	if _kept.left > 0:
		_kept.left = maxf(0, _kept.left - secs)
		_keep()
	var n = left()
	if n == 0:
		_game = false
		over.emit()
		changed.emit()
	elif n > 0:
		var due = WARN.filter(func(m): return n <= m * 60)
		if due.is_empty():
			_warned = 0
		elif _warned == 0 or due.back() < _warned:
			_warned = due.back()
			warned.emit(ceili(n / 60.0))

## Ends the program pid and all it started: a game is often started by a script of its own. Asks first, then makes it.
static func close(pid:int, tree:SceneTree) -> void:
	_signal("TERM", pid)
	tree.create_timer(5.0).timeout.connect(func():
		if OS.is_process_running(pid):
			_signal("KILL", pid))

static func _signal(which:String, pid:int) -> void:
	OS.execute("sh", ["-c", "kill -%s -%d" % [which, pid]])  # -pid: the whole group OS.create_process made
