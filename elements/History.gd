extends PanelContainer
## The games someone played, the last one first (G4).

const Item = preload("res://elements/historyItem.tscn")

## list: [{app, name, last}]. empty: what it says when there are none.
func show_games(list:Array, empty:String) -> void:
	var into = $VBoxContainer/ScrollContainer/VBoxContainer
	for c in into.get_children():
		into.remove_child(c)
		c.queue_free()
	if list.is_empty() and empty != "":
		var note = preload("res://elements/list_note.tscn").instantiate()
		note.text = empty
		into.add_child(note)
	for g in list:
		var h = Item.instantiate()
		into.add_child(h)
		h.show_item(str(g.get("name", g.get("app", ""))), int(g.get("last", 0)))
