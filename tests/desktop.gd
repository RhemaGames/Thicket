extends "res://tests/desktop_base.gd"
## The desktop's shell and its pages, empty, as pictures (0.4.5, 409).

func _init() -> void:
	await process_frame
	await open_main()
	await shot("01-welcome")
	main.get_node("Wizards/Welcome").hide()
	await wait(3.0)
	await shot("02-main")
	var navi = main.get_node("Navi")
	for p in ["Games", "Music", "Social", "Settings"]:
		navi.open(p)
		await wait(1.2)
		await shot("10-" + p.to_lower())
		var up = navi.get_node("Main").get_children()
		check("%s: one button has the bar, the open part's" % p, up.is_empty() or up.filter(func(b): return b.active).map(func(b): return b.title) == [navi.active_part])
		main._on_Home_pressed()
		await wait(0.5)
	check("home puts every page away", main.page == "")
	var tab = navi.get_node("Main").get_child(0)
	tab._on_underlay_mouse_entered()
	await wait(0.4)
	check("463: the mouse raises a button", tab.get_node("background").position.y < -30)
	await shot("11-button-up")
	navi.open("Games")
	await wait(1.2)
	tab = navi.get_node("Main").get_children().filter(func(b): return b.title == "Store")[0]
	tab._on_underlay_mouse_entered()
	await wait(0.4)
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	tab._on_underlay_gui_input(click)
	await wait(0.5)
	check("463: a click opens its part, and it slides back down with the bar on it", navi.active_part == "Store" and tab.active and tab.get_node("%Marker").visible
		and tab.get_node("background").position.y > -10, [navi.active_part, tab.get_node("background").position])
	await shot("12-button-open")
	tab._on_underlay_mouse_exited()
	tab._on_underlay_mouse_entered()
	await wait(0.4)
	check("463: it rises again when the mouse comes back", tab.get_node("background").position.y < -30)
	tab._on_underlay_mouse_exited()
	root.get_node("Thicket").set_setting("start_page", "Music")
	main.show_page("")
	await wait(0.6)
	main._loaded = false
	main._on_Loading_alldone()
	await wait(1.0)
	check("464: Thicket opens with the start page", main.page == "Music", main.page)
	print("SUMMARY  desktop")
	quit()
