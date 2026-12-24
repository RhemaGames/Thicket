extends Button
## One game in the kiosk's grid (0.4.0, 296): its box art (or the first image in its config until that's here), its
## name, and a star when it's a favourite. Pressing it plays the game; focusing it shows its details.

signal chosen(game:Dictionary)
signal focused(game:Dictionary)

var game:Dictionary

## avoid: the placeholder icon its neighbour of the same genre has, or -1 (placeholder_art.gd).
func load_game(g:Dictionary, art:Texture2D, favourite:bool, avoid := -1) -> void:
	game = g
	%Placeholder.show_game(g, avoid)
	%Title.text = title_of(g)
	tooltip_text = %Title.text
	%Test.visible = test_of(g) != ""
	%Test.text = test_of(g)
	set_art(art)
	set_favourite(favourite)

func set_art(art:Texture2D) -> void:
	%Art.texture = art
	%Placeholder.visible = art == null

func set_favourite(on:bool) -> void:
	%Star.visible = on

## "TEST BUILD 1.2" for a game its company is trying here before its review (379), else "".
static func test_of(g:Dictionary) -> String:
	return ("TEST BUILD " + str(g.test)).strip_edges() if g.has("test") else ""

## What a game is called: its store page's name, else its own.
static func title_of(g:Dictionary) -> String:
	var store = g.get("config", {}).get("store") if g.get("config") is Dictionary else null
	if store is Dictionary and str(store.get("display_name", "")) != "":
		return str(store.display_name)
	return str(g.get("name", ""))

func _on_pressed() -> void:
	chosen.emit(game)

func _on_focus_entered() -> void:
	focused.emit(game)
