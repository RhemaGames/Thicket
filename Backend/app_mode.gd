extends RefCounted
## What this copy of Thicket is (0.4.5, 407): an arcade machine's screen (BG/loading.tscn) or someone's own computer
## (MainWindow.tscn). start.gd decides once, at start:
## - Thicket-OS is always an arcade.
## - "-- --mode=arcade" or "-- --mode=desktop" says so for this start only.
## - The choice saved in FILE: the person's answer, or an earlier start's.
## - An install from before there was a choice was an arcade, and stays one.
## - A machine whose own Thicket service is an arcade's is an arcade.
## - Otherwise the person is asked.

const ARCADE = "arcade"
const DESKTOP = "desktop"
## Saved while the question is on screen, so an install that was closed there doesn't look like an old one.
const ASKING = "asking"
const FILE = "user://app_mode.cfg"
const THICKET_OS = "/etc/thicket-os"
## The SDK makes this at an app's first start.
const DEVICE_KEY = "user://thicket_device.pem"

static func thicket_os() -> bool:
	return DirAccess.dir_exists_absolute(THICKET_OS)

static func saved(file := FILE) -> String:
	var cfg = ConfigFile.new()
	var mode = str(cfg.get_value("app", "mode", "")) if cfg.load(file) == OK else ""
	return mode if mode in [ARCADE, DESKTOP, ASKING] else ""

static func save(mode:String, file := FILE) -> void:
	var cfg = ConfigFile.new()
	cfg.set_value("app", "mode", mode)
	var err = cfg.save(file)
	if err != OK:
		push_warning("Can't save this machine's mode: %s" % error_string(err))

## The mode from the arguments after "--", or "".
static func from_args(args:PackedStringArray) -> String:
	for a in args:
		if a.begins_with("--mode=") and a.trim_prefix("--mode=") in [ARCADE, DESKTOP]:
			return a.trim_prefix("--mode=")
	return ""

## True if the app ran here before this start: its device key is older than this process.
static func ran_before(key := DEVICE_KEY) -> bool:
	if !FileAccess.file_exists(key):
		return false
	return FileAccess.get_modified_time(key) < Time.get_unix_time_from_system() - Time.get_ticks_msec() / 1000.0 - 2.0

## The mode if it's known without asking, else "".
static func decide(args:PackedStringArray, on_thicket_os:bool, was_saved:String, old_install:bool) -> String:
	if on_thicket_os:
		return ARCADE
	var asked = from_args(args)
	if asked != "":
		return asked
	if was_saved in [ARCADE, DESKTOP]:
		return was_saved
	if was_saved == "" and old_install:
		return ARCADE
	return ""
