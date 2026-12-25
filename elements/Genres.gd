extends GridContainer
## Genre buttons.

signal chosen(genre:String)

const GenreButton = preload("res://elements/GenreButton.tscn")

func show_genres(list:Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	for g in list:
		var b = GenreButton.instantiate()
		b.text = g
		add_child(b)
		b.pressed.connect(func(): chosen.emit(g))
