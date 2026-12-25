extends Control
## A game's card: its box art, or its name on the green sleeve with its genre's icon until there is any.

signal chosen(game:Dictionary)

var game:Dictionary = {}

func show_game(g:Dictionary, avoid := -1) -> void:
	game = g
	$Label.text = preload("res://elements/game_tile.gd").title_of(g)
	if has_node("Company"):
		$Company.text = company_of(g)
	if has_node("Placeholder"):
		$Placeholder.show_game(g, avoid)
	tooltip_text = $Label.text

func set_cover(art:Texture2D) -> void:
	$Cover.texture = art
	$Cover.visible = art != null

func show_state(text:String) -> void:
	$State.text = text
	$State.visible = text != ""

static func company_of(g:Dictionary) -> String:
	var cfg = g.get("config") if g.get("config") is Dictionary else {}
	var project = cfg.get("project") if cfg.get("project") is Dictionary else {}
	return str(project.get("company", ""))

func _gui_input(event:InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		accept_event()
		chosen.emit(game)

func _on_GameBig_mouse_entered() -> void:
	$AnimationPlayer.play("mouseover", -1, 4)

func _on_GameBig_mouse_exited() -> void:
	$AnimationPlayer.play("mouseover", -1, -4, true)
