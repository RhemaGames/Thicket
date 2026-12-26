extends Control
## The nav buttons at the bottom: the main ones, or those of the page that's open.

signal activeRelease(except)

const NavButton = preload("res://NavButton.tscn")

## Which buttons are up: "main", or a page in lower case.
var active_area := ""

const MAIN = [
	{"title": "Games", "icon": preload("res://addons/thicket_design/icons/games.svg"), "section": "Games"},
	{"title": "Music", "icon": preload("res://addons/thicket_design/icons/music.svg"), "section": "Music"},
	{"title": "Apps", "icon": preload("res://addons/thicket_design/icons/apps.svg"), "section": "Apps"},
	{"title": "Social", "icon": preload("res://addons/thicket_design/icons/groups.svg"), "section": "Social"}]
## Each page's buttons, in order: [title, icon].
const AREAS = {
	"music": [["Deck", preload("res://addons/thicket_design/icons/music.svg")], ["Recent", preload("res://addons/thicket_design/icons/clock.svg")], ["Favorites", preload("res://addons/thicket_design/icons/star.svg")],
		["Play Lists", preload("res://addons/thicket_design/icons/list.svg")], ["Library", preload("res://addons/thicket_design/icons/folder.svg")], ["Search", preload("res://addons/thicket_design/icons/search.svg")]],
	"games": [["Recent", preload("res://addons/thicket_design/icons/clock.svg")], ["Favorites", preload("res://addons/thicket_design/icons/star.svg")], ["Store", preload("res://addons/thicket_design/icons/store.svg")],
		["Library", preload("res://addons/thicket_design/icons/games.svg")], ["Search", preload("res://addons/thicket_design/icons/search.svg")]],
	"settings": [["Account", preload("res://addons/thicket_design/icons/account.svg")], ["System", preload("res://addons/thicket_design/icons/display.svg")], ["Network", preload("res://addons/thicket_design/icons/network.svg")],
		["Creator", preload("res://addons/thicket_design/icons/tools.svg")]],
	"apps": [], "social": []}

func _ready() -> void:
	Thicket.settings_changed.connect(func(): nav_buttons(active_area))
	nav_buttons("main")

## The buttons for area. Apps shows only while it's on in Settings, and Creator while creator mode is.
static func buttons_for(area:String, apps:bool, creator:bool) -> Array:
	if area == "main":
		return MAIN.filter(func(b): return b.title != "Apps" or apps)
	var out = []
	for b in AREAS.get(area, []):
		if b[0] != "Creator" or creator:
			out.append({"title": b[0], "icon": b[1], "section": area.capitalize()})
	return out

func nav_buttons(area:String) -> void:
	active_area = area
	for c in $Main.get_children():
		$Main.remove_child(c)
		c.queue_free()
	for b in buttons_for(area, Thicket.settings.Apps, Thicket.settings.creatorMode):
		var note = NavButton.instantiate()
		note.title = b.title
		note.section = b.section
		note.icon = b.icon
		$Main.add_child(note)
		note.activeSet.connect(open)
		activeRelease.connect(note._on_ActiveRelease)

## Opens a page (Games, Music, Social, Apps, Settings) or a part of the one that's open.
func open(title:String) -> void:
	var main = get_parent()
	if title in main.PAGES:
		main.show_page(title)
		nav_buttons(title.to_lower())
		main.get_node("WindowContainer").get_node("Applications" if title == "Apps" else title).open_part("")
		return
	activeRelease.emit(title)
	var node = {"music": "Music", "games": "Games", "settings": "Settings"}.get(active_area, "")
	if node == "":
		return
	main.get_node("WindowContainer/" + node).open_part(title)
	main.get_node("TopBar/HBoxContainer2/Nav").text = title if node == "Settings" else "%s - %s" % [node, title]
