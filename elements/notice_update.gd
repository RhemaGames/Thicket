extends HBoxContainer

## One thing that happened: a build's review or an order, in the notifications dialog.

signal dismissed(update:Dictionary)

const When = preload("res://elements/when.gd")

var update := {}

## u: an entry of Service.notices.updates.
func load_update(u:Dictionary) -> void:
	update = u
	%Good.visible = u.good and u.kind != "order"
	%Order.visible = u.good and u.kind == "order"
	%Bad.visible = !u.good
	%Title.text = str(u.title)
	%Title.theme_type_variation = &"" if u.read else &"Strong"
	%About.text = str(u.about)
	%When.text = When.short(int(u.at))

func _on_dismiss_pressed() -> void:
	dismissed.emit(update)
