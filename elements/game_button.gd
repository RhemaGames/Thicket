extends Button

## One installed game on the arcade's game list: its name and the first image in its catalog config.

signal chosen(game:Dictionary)

var game:Dictionary

func load_game(g:Dictionary, image:Texture2D) -> void:
	game = g
	text = str(g.get("name", ""))
	icon = image

func _on_pressed() -> void:
	chosen.emit(game)
