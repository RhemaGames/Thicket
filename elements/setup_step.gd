@tool
extends PanelContainer
## The frame every setup step shares (406): the dark panel, the title in capitals over a line, the step's own controls
## in Content, and its buttons in the bar at the bottom: back on the Left, one alone in the Middle, onward on the Right.

@export var title := "":
	set(t):
		title = t
		if is_node_ready():
			%Title.text = t

func _ready() -> void:
	title = title
