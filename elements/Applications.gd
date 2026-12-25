extends Control
## The Apps page: the programs on this computer, favourites first. Off until it's turned on in Settings (G10).

const Apps = preload("res://Backend/linux_apps.gd")
const Icon = preload("res://elements/App_Icon.tscn")
const PER_FRAME = 4

var _filling := 0

func open_part(_which:String) -> void:
	show_apps(Apps.list() if Apps.possible() else [])

func show_apps(list:Array) -> void:
	_filling += 1
	var mine = _filling
	var grid = $applicationList/ScrollContainer/GridContainer
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var liked = Thicket.list("favourite_apps")
	list = list.filter(func(a): return a.id in liked) + list.filter(func(a): return !(a.id in liked))
	for i in list.size():
		if i > 0 and i % PER_FRAME == 0:
			await get_tree().process_frame
			if mine != _filling or !is_inside_tree():
				return
		var icon = Icon.instantiate()
		grid.add_child(icon)
		icon.show_app(list[i], list[i].id in liked)
		icon.execute.connect(_on_execute)

func _on_execute(app:Dictionary) -> void:
	var loading = get_node("/root/MainWindow/Loading")
	var ok = OS.create_process(app.program, app.args) != -1
	loading.get_node("Label").text = ("Launching %s" if ok else "%s didn't start") % app.name
	loading.show()
	await get_tree().create_timer(2.0).timeout
	loading.hide()
