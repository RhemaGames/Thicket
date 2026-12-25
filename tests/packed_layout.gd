extends SceneTree
## Writes every scene's layout (anchors, offsets, size flags of each Control) to OUT, for tests/packed_layout.sh to
## compare the project with its export: an export drops the anchors of a Control whose scene doesn't say its layout_mode.

func _init() -> void:
	await process_frame
	var out = FileAccess.open(OS.get_environment("OUT"), FileAccess.WRITE)
	for path in OS.get_environment("SCENES").split("\n", false):
		var scene = load(path)
		if !(scene is PackedScene) or !scene.can_instantiate():
			out.store_line(path + " doesn't load")
			continue
		var top = scene.instantiate()
		_write(out, path, top, top)
		top.free()
	print("SUMMARY  packed_layout")
	quit()

func _write(out:FileAccess, path:String, top:Node, n:Node) -> void:
	if n is Control:
		var in_container = n.get_parent() is Container
		out.store_line("%s %s %s" % [path, top.get_path_to(n), [n.size_flags_horizontal, n.size_flags_vertical, n.custom_minimum_size] if in_container else
			["%.3f" % n.anchor_left, "%.3f" % n.anchor_top, "%.3f" % n.anchor_right, "%.3f" % n.anchor_bottom,
			roundi(n.offset_left), roundi(n.offset_top), roundi(n.offset_right), roundi(n.offset_bottom), n.grow_horizontal, n.grow_vertical]])
	for c in n.get_children():
		_write(out, path, top, c)
