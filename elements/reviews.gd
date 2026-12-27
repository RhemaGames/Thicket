extends HBoxContainer

## Build reviews on the desktop (465), as on the Dashboard: for reviewers (the review right in the network's primary company). The builds are at
## the left, the chosen one at the right. A narrow page shows one or the other.

const ReviewRow = preload("res://elements/review_row.tscn")
const ReviewBuild = preload("res://elements/review_build.tscn")
const ReviewBuildScript = preload("res://elements/review_build.gd")
const NARROW = 700

signal play(game:Dictionary)

var picked := ""  # the file uuid of the build at the right

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.network_info.connect(_on_network_info)

func refresh() -> void:
	%Status.show()
	%Status.text = "Loading…"
	Service.request_reviews(%ShowAll.button_pressed)

func show_reviews(list:Array) -> void:
	for c in %Rows.get_children():
		%Rows.remove_child(c)
		c.queue_free()
	for b in list:
		var row = ReviewRow.instantiate()
		%Rows.add_child(row)
		row.load_build(b)
		row.set_pressed_no_signal(str(b.file_uuid) == picked)
		row.pressed.connect(open.bind(b))
	%Status.text = "Nothing waits for review."
	%Status.visible = list.is_empty()

## Shows build b at the right.
func open(b:Dictionary) -> void:
	close()
	picked = str(b.file_uuid)
	for r in %Rows.get_children():
		r.set_pressed_no_signal(str(r.build.file_uuid) == picked)
	var view = ReviewBuild.instantiate()
	%BuildScroll.add_child(view)
	view.load_build(b)
	view.play.connect(func(g): play.emit(g))
	view.decide.connect(func(build, approve, note, checks): Service.review_build(build, approve, note, checks))
	_fit()

func close() -> void:
	picked = ""
	for c in %BuildScroll.get_children():
		%BuildScroll.remove_child(c)
		c.queue_free()
	_fit()

func opened() -> Node:
	return %BuildScroll.get_child(0) if %BuildScroll.get_child_count() > 0 else null

func _fit() -> void:
	if !is_node_ready():
		return
	var narrow = size.x < NARROW
	%BuildScroll.visible = picked != ""
	%PickCard.visible = picked == ""
	%Back.visible = narrow and picked != ""
	%List.visible = !narrow or picked == ""
	%List.size_flags_horizontal = SIZE_EXPAND_FILL if narrow else SIZE_FILL
	%Side.visible = !narrow or picked != ""

func _on_back_pressed() -> void:
	close()
	for r in %Rows.get_children():
		r.set_pressed_no_signal(false)

func _on_from_peer(_id, type, data) -> void:
	match type:
		"reviews":
			show_reviews(data.get("reviews", []))
		"review_saved":
			if str(data.file_uuid) == picked:
				opened().get_node("%Status").text = "Approved" if data.status == "approved" else "Rejected"
				opened().build.review = data.status
			if str(data.status) in ["approved", "rejected"]:
				_forget(str(data.file_uuid))
			refresh()

## A build that's decided doesn't stay on this computer.
func _forget(file_uuid:String) -> void:
	for r in %Rows.get_children():
		if str(r.build.file_uuid) == file_uuid and !Thicket.playing:
			ReviewBuildScript.Library.uninstall(str(r.build.rdns), ReviewBuildScript.ROOT)
	if opened():
		opened().show_play()

func _on_network_info(type, info) -> void:
	if type == "error" and info is Dictionary and str(info.get("kind", "")) in ["review.list", "review.decide"]:
		%Status.show()
		%Status.text = str(info.error)

func _on_show_all_toggled(_on:bool) -> void:
	refresh()
