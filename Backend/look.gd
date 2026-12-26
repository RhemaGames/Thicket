extends RefCounted
## The arcade's look: dark until someone picks another under This machine. The desktop keeps its own with its settings.

const ThemeMode = preload("res://addons/thicket_design/theme_mode.gd")
const FILE = "user://look.cfg"

static func saved() -> String:
	var c = ConfigFile.new()
	c.load(FILE)
	return str(c.get_value("Look", "MODE", ThemeMode.DARK))

static func save(mode:String) -> void:
	var c = ConfigFile.new()
	c.set_value("Look", "MODE", mode)
	c.save(FILE)

static func apply(window:Window) -> void:
	ThemeMode.apply(window, saved())
