extends SceneTree
## What the desktop's tests share (0.4.5): run them with tests/desktop.sh, never on their own. It gives them no
## network and a home folder of their own.

const LayoutCheck = preload("res://addons/thicket_design/layout_check.gd")

var main:Node

func wait(secs:float) -> void:
	await create_timer(secs).timeout

func check(what:String, ok:bool, more = "") -> void:
	print("PASS  " if ok else "FAIL  ", what, "" if ok else "  %s" % [more])

## Saves what's on screen as OUT/name.png.
func shot(name:String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT").path_join(name + ".png"))
	print("PASS  picture ", name)
	var page = main.get_node_or_null("WindowContainer/" + ("Applications" if main.page == "Apps" else main.page)) if main and main.page != "" else null
	for part in [main.get_node("TopBar"), main.get_node("Navi"), page] + main.get_node("Wizards").get_children() if main else []:
		if part != null and part.is_visible_in_tree():
			var wrong = LayoutCheck.problems(part)
			check("%s: nothing is cut off or overlaps in %s" % [name, part.name], wrong.is_empty(), "\n    ".join([""] + wrong.slice(0, 6)))

## Opens the desktop, past its loading screen.
func open_main() -> void:
	load("res://start.gd").desktop_window(root)
	main = load("res://MainWindow.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	look()
	await wait(0.6)
	main.get_node("Loading").finish()
	await wait(1.0)

## Light or dark, as MODE says.
func look() -> void:
	var thicket = root.get_node("Thicket")
	thicket.settings.look = OS.get_environment("MODE") if OS.get_environment("MODE") != "" else "light"
	thicket.apply_look()

func service() -> Node:
	return root.get_node("Service")

## As if someone logged in, on a connection that's up. Requests go nowhere.
func log_in(uuid := "u1", username := "sample") -> void:
	service().network_data.id = uuid
	service().network_data.username = username
	service().auth.emit("login", {"uuid": uuid, "type": "user"})

## An answer from the server.
func arrives(type:String, data) -> void:
	service().from_peer.emit(1, type, data)
