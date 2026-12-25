extends PanelContainer
## The game the kiosk's grid has focused (0.4.0, 296): its banner, name, what it is (genres, how it's played, how
## many players, its rating), its store page's about text, how often it was played here, and Play and Favourite.

signal play(game:Dictionary)
signal favourite(game:Dictionary, on:bool)

var game:Dictionary = {}
var _quiet := false

## Shows g. plays: how many times it was started here; banner: its banner (or box art) once
## it's here; until then, or without one, its placeholder.
func show_game(g:Dictionary, banner:Texture2D, is_favourite:bool, plays:int, avoid := -1) -> void:
	game = g
	%Placeholder.show_game(g, avoid)
	%Title.text = preload("res://elements/game_tile.gd").title_of(g)
	var test = preload("res://elements/game_tile.gd").test_of(g)
	%Test.visible = test != ""
	%Test.text = test + ". Not reviewed yet; purchases are off."
	%Facts.text = facts_of(g, plays)
	%About.text = about_of(g)
	set_banner(banner)
	_quiet = true
	%Favourite.button_pressed = is_favourite
	%Favourite.text = "★ Favourite" if is_favourite else "☆ Favourite"
	_quiet = false
	%Play.disabled = false
	%Favourite.disabled = false

func set_banner(t:Texture2D) -> void:
	%Banner.texture = t
	%Placeholder.visible = t == null

## The line under the name: genres, inputs, players, rating, and plays here.
static func facts_of(g:Dictionary, plays:int) -> String:
	var cfg = g.get("config") if g.get("config") is Dictionary else {}
	var project = cfg.get("project") if cfg.get("project") is Dictionary else {}
	var parts = []
	var genres = project.get("genre", [])
	if genres is Array and !genres.is_empty():
		parts.append(", ".join(genres.map(func(x): return str(x))))
	var input = cfg.get("input") if cfg.get("input") is Dictionary else {}
	if input.get("available") is Array and !input.available.is_empty():
		parts.append("Plays with " + ", ".join(input.available.map(func(x): return str(x).to_lower())))
	for k in ["players", "max_players"]:
		if project.has(k) and int(project[k]) > 0:
			parts.append("%d player%s" % [int(project[k]), "" if int(project[k]) == 1 else "s"])
			break
	var store = cfg.get("store") if cfg.get("store") is Dictionary else {}
	if str(project.get("version", "")) != "":
		parts.append("Version " + str(project.version))
	if plays > 0:
		parts.append("Played here %d time%s" % [plays, "" if plays == 1 else "s"])
	elif store.is_empty():
		parts.append("New here")
	return "  ·  ".join(parts)

static func about_of(g:Dictionary) -> String:
	var cfg = g.get("config") if g.get("config") is Dictionary else {}
	var store = cfg.get("store") if cfg.get("store") is Dictionary else {}
	var about = str(store.get("about", "")).strip_edges()
	return about if about != "" else "No description yet."

func _on_play_pressed() -> void:
	if !game.is_empty():
		play.emit(game)

func _on_favourite_toggled(on:bool) -> void:
	%Favourite.text = "★ Favourite" if on else "☆ Favourite"
	if !_quiet and !game.is_empty():
		favourite.emit(game, on)
