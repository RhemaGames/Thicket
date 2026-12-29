extends PanelContainer
## A post in the chat panel.

func show_message(m:Dictionary) -> void:
	%Name.text = m.name
	%Date.text = preload("res://elements/historyItem.gd").when(m.at)
	%Title.text = m.title
	%Title.visible = m.title != ""
	%Text.text = m.text
	%Text.visible = m.text != ""
	%Contact.show_user(m.user, m.name)
