extends Control
## The nav buttons at the bottom: the main ones, or those of the page that's open.

signal activeRelease(which)

const NavButton = preload("res://NavButton.tscn")
const LinuxApps = preload("res://Backend/linux_apps.gd")

## Which buttons are up: "main", or a page in lower case.
var active_area := ""
## The part of the page that's open: its button has the bar.
var active_part := ""
## The Creator button, once creator mode is on. Hidden for now (488): the Dashboard has all of it.
const CREATOR := false
## The pages that need an account: the rest of Thicket works without one.
const NEED_LOGIN = ["Games", "Music", "Social", "Apps"]
## The part each page opens with.
const FIRST = {"music": "Deck", "games": "Library", "settings": "Account"}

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
		["Library", preload("res://addons/thicket_design/icons/games.svg")], ["Reviews", preload("res://addons/thicket_design/icons/reviews.svg")]],
	"settings": [["Account", preload("res://addons/thicket_design/icons/account.svg")], ["Thicket", preload("res://addons/thicket_design/icons/home.svg")], ["System", preload("res://addons/thicket_design/icons/display.svg")], ["Network", preload("res://addons/thicket_design/icons/network.svg")],
		["Tools", preload("res://addons/thicket_design/icons/tools.svg")], ["Creator", preload("res://addons/thicket_design/icons/open.svg")]],
	"apps": [], "social": []}

func _ready() -> void:
	Thicket.settings_changed.connect(func(): nav_buttons(active_area, active_part))
	Thicket.access_changed.connect(func(): nav_buttons(active_area, active_part))
	resized.connect(_fit)
	$Main.minimum_size_changed.connect(_fit)
	nav_buttons("main")

## The buttons are in the middle, or in a small window as far left of it as the music's controls need.
func _fit() -> void:
	var wide = $Main.get_combined_minimum_size().x
	var over = maxf(wide / 2 + $MusicBar.controls_width() + 8 - size.x / 2, 0.0)
	$Main.offset_right = -2 * over
	$MusicBar.leave_room(size.x / 2 - over - wide / 2)

## The buttons for area. Apps shows only while it's on in Settings, and Creator while creator mode is; Reviews for
## reviewers, and Tools for them and for members of a company.
static func buttons_for(area:String, apps:bool, creator:bool, reviewer := false, member := false) -> Array:
	if area == "main":
		return MAIN.filter(func(b): return b.title != "Apps" or apps)
	var out = []
	for b in AREAS.get(area, []):
		if {"Creator": creator, "Reviews": reviewer, "Tools": reviewer or member}.get(b[0], true):
			out.append({"title": b[0], "icon": b[1], "section": area.capitalize()})
	return out

func nav_buttons(area:String, part := "") -> void:
	active_area = area
	active_part = part if part != "" else FIRST.get(area, "")
	for c in $Main.get_children():
		$Main.remove_child(c)
		c.queue_free()
	for b in buttons_for(area, Thicket.settings.Apps and LinuxApps.possible(), CREATOR and Thicket.settings.creatorMode, Thicket.reviewer, !Thicket.companies.is_empty()):
		var note = NavButton.instantiate()
		note.title = b.title
		note.section = b.section
		note.icon = b.icon
		$Main.add_child(note)
		note.activeSet.connect(open)
		activeRelease.connect(note._on_ActiveRelease)
		note._on_ActiveRelease(active_part)

## Opens a page (Games, Music, Social, Apps, Settings) or a part of the one that's open.
func open(title:String) -> void:
	var main = get_parent()
	if title in NEED_LOGIN and !Thicket.has_account():
		main.log_in_for(title)
		return
	if title in main.PAGES:
		main.show_page(title)
		nav_buttons(title.to_lower())
		main.get_node("WindowContainer").get_node("Applications" if title == "Apps" else title).open_part("")
		return
	if title != "Creator":  # that opens the browser: the part here stays
		active_part = title
		activeRelease.emit(title)
	var node = {"music": "Music", "games": "Games", "settings": "Settings"}.get(active_area, "")
	if node == "":
		return
	main.get_node("WindowContainer/" + node).open_part(title)
	if title != "Creator":
		main.show_where(node, title)
