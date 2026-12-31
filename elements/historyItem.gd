extends PanelContainer
## A game in someone's history, and when it was last played.

const When = preload("res://elements/when.gd")

func show_item(title:String, at:int) -> void:
	%title.text = title
	%date.text = When.short(at) if at > 0 else ""
