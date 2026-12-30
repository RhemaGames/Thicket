extends Control
## A game's card: its box art, or its genre's icon until there is any.

signal chosen(game:Dictionary)
## A child wants a game above their limit (510).
signal ask_parent(game:Dictionary)

var game:Dictionary = {}

func show_game(g:Dictionary, avoid := -1) -> void:
	game = g
	%Label.text = preload("res://elements/game_tile.gd").title_of(g)
	%Company.text = company_of(g)
	%Placeholder.show_game(g, avoid)
	tooltip_text = %Label.text

func set_cover(art:Texture2D) -> void:
	%Cover.texture = art
	%Cover.visible = art != null

func show_state(text:String) -> void:
	%State.text = text
	%State.visible = text != ""

## Only its company and reviewers have it: a chip on its picture.
func show_review(on:bool) -> void:
	%Tag.visible = on

func show_locked(rated:String, asked:bool) -> void:
	show_state(rated)
	%Ask.show()
	%Ask.disabled = asked
	%Ask.text = "Asked a parent" if asked else "Ask a parent"

func _on_ask_pressed() -> void:
	ask_parent.emit(game)

static func company_of(g:Dictionary) -> String:
	var cfg = g.get("config") if g.get("config") is Dictionary else {}
	var project = cfg.get("project") if cfg.get("project") is Dictionary else {}
	return str(project.get("company", ""))

func _gui_input(event:InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		accept_event()
		chosen.emit(game)

func _on_GameBig_mouse_entered() -> void:
	%Ring.show()

func _on_GameBig_mouse_exited() -> void:
	%Ring.visible = has_focus()
