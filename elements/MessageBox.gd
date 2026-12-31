extends PanelContainer
## A post in the chat panel. What people write is Markdown (568).

const Markdown = preload("res://addons/thicket_design/components/markdown.gd")
const When = preload("res://elements/when.gd")
const Media = preload("res://elements/review_media.gd")

func show_message(m:Dictionary) -> void:
	%Name.text = m.name
	%Date.text = When.short(m.at) if m.at > 0 else ""
	%Title.text = m.title
	%Title.visible = m.title != ""
	Markdown.show(%Text, m.text, Media.picture)
	%Text.visible = m.text != ""
	%Contact.show_user(m.user, m.name)
