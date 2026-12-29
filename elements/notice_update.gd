extends HBoxContainer

## One thing that happened: a build's review or an order, in the notifications dialog.

const When = preload("res://elements/when.gd")

## u: an entry of Service.notices.updates.
func load_update(u:Dictionary) -> void:
	%Good.visible = u.good and u.kind != "order"
	%Order.visible = u.good and u.kind == "order"
	%Bad.visible = !u.good
	%Title.text = str(u.title)
	%Title.theme_type_variation = &"" if u.read else &"Strong"
	%About.text = str(u.about)
	%When.text = When.short(int(u.at))
