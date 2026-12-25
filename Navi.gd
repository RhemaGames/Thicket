extends Control
## The nav buttons at the bottom: the main ones, or those of the page that's open.

signal activeRelease(except)

const NavButton = preload("res://NavButton.tscn")

## Which buttons are up: "main", or a page in lower case.
var active_area := ""

const MAIN = [
	{"title": "Games", "icon": "res://Img/applications-games-symbolic.svg", "color": Thicket.games_color},
	{"title": "Music", "icon": "res://Img/folder-music-symbolic.svg", "color": Thicket.music_color},
	{"title": "Apps", "icon": "res://Img/view-grid-symbolic.svg", "color": Thicket.app_color},
	{"title": "Social", "icon": "res://Img/avatar-default-symbolic.svg", "color": Thicket.social_color}]
## Each page's buttons, in order: [title, icon].
const AREAS = {
	"music": [["Deck", "view-list"], ["Recent", "folder-recent"], ["Favorites", "user-bookmarks"], ["Play Lists", "playlist"],
		["Library", "network-server"], ["Search", "edit-find"]],
	"games": [["Recent", "folder-recent"], ["Favorites", "user-bookmarks"], ["Store", "gnome-software"], ["Library", "network-server"],
		["Search", "edit-find"]],
	"settings": [["Account", "avatar-default"], ["System", "folder"], ["Network", "network-workgroup"], ["Creator", "applications-engineering"]],
	"apps": [], "social": []}
const AREA_COLORS = {"music": Thicket.music_color, "games": Thicket.games_color, "settings": Thicket.settings_color}

func _ready() -> void:
	Thicket.settings_changed.connect(func(): nav_buttons(active_area))
	nav_buttons("main")

## The buttons for area. Apps shows only while it's on in Settings, and Creator while creator mode is.
static func buttons_for(area:String, apps:bool, creator:bool) -> Array:
	if area == "main":
		return MAIN.filter(func(b): return b.title != "Apps" or apps)
	var out = []
	var n = 0
	for b in AREAS.get(area, []):
		n += 1
		if b[0] != "Creator" or creator:
			out.append({"title": b[0], "icon": "res://Img/%s-symbolic.svg" % b[1], "color": color_phase(AREA_COLORS[area], n)})
	return out

func nav_buttons(area:String) -> void:
	active_area = area
	for c in $Main.get_children():
		$Main.remove_child(c)
		c.queue_free()
	for b in buttons_for(area, Thicket.settings.Apps, Thicket.settings.creatorMode):
		var note = NavButton.instantiate()
		note.title = b.title
		note.text = vert_words(b.title)
		note.bgColor = b.color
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

static func vert_words(word:String) -> String:
	return "\n".join(word.split(""))

## The page's colour, brighter for each button.
static func color_phase(color:Color, shift:int) -> Color:
	color.b *= shift
	if shift % 2 == 0:
		color.g *= shift
	if shift % 3 == 0:
		color.r *= shift
	return color
