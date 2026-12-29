extends "res://tests/desktop_base.gd"
## The desktop opened the way a person opens it, from start.tscn, on screens of other shapes than the 2020 app's (0.4.5,
## 407, 409): everything that belongs at the bottom is at the bottom, the login is in the middle, and pages come in.

func rect(path:String) -> Rect2:
	return main.get_node(path).get_global_rect()

func _init() -> void:
	await process_frame
	root.get_node("Thicket").settings.welcomed = true
	change_scene_to_file("res://start.tscn")
	await process_frame
	await process_frame
	current_scene._on_wait_timeout()
	current_scene._on_desktop_pressed()
	await wait(0.8)
	main = current_scene
	look()
	main.get_node("Loading").finish()
	await wait(1.0)
	log_in()
	for size in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1720, 720), Vector2i(1024, 768), Vector2i(720, 720)]:
		root.size = size
		main.show_page("")
		await wait(1.0)
		var name = "%dx%d" % [size.x, size.y]
		var all = root.get_visible_rect().size
		check(name + ": the window's layout fills it", main.size.is_equal_approx(all) and rect("background").size.is_equal_approx(all), [main.size, all])
		check(name + ": the music bar is at the bottom", absf(rect("Navi/MusicBar").end.y - all.y) < 40, [rect("Navi/MusicBar"), all])
		check(name + ": the nav buttons are too", rect("Navi/Main").end.y > all.y - 60 and rect("Navi/Main").position.y < all.y - 20, [rect("Navi/Main"), all])
		await shot("60-%s" % name)
		main.get_node("Navi").open("Store" if main.get_node("Navi").active_area == "games" else "Games")
		main.get_node("Navi").open("Store")
		take()
		await wait(1.2)
		var games = rect("WindowContainer/Games")
		check(name + ": a page comes in", games.position.y < 100 and games.end.y > all.y - 130, [games, all])
		await shot("61-%s-store" % name)
		main.get_node("Wizards/Login").open()
		await wait(0.3)
		var panel = rect("Wizards/Login/%Box")
		check(name + ": the login is in the middle", panel.get_center().distance_to(all / 2) < 80, [panel, all])
		await shot("62-%s-login" % name)
		main.get_node("Wizards/Login").hide()
		main.get_node("%Bell").pressed.emit()
		await wait(0.2)
		await shot("63-%s-notifications" % name)
		main.get_node("%Notifications").hide()
		main.get_node("Navi").nav_buttons("main")
	print("SUMMARY  desktop_sizes")
	quit()

func take() -> void:
	arrives("game_catalog", {"com.a.b": {"project": {"name": "Kart Cup", "type": "game", "genre": ["Racing"]}, "store": {"title": "Kart Cup"}}})
