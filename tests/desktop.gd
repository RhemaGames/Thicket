extends "res://tests/desktop_base.gd"
## The desktop's shell and its pages, empty, as pictures (0.4.5, 409).

const Confirm = preload("res://addons/thicket_design/components/confirm.gd")

func _click() -> InputEventMouseButton:
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click

func _init() -> void:
	await process_frame
	await open_main()
	await shot("01-welcome")
	main.get_node("Wizards/Welcome").hide()
	await wait(3.0)
	await shot("02-main")
	var navi = main.get_node("Navi")
	var login = main.get_node("Wizards/Login")
	var home = main.get_node("TopBar/Controls/Home")
	# 486: with nobody logged in, the pages ask for a login; Settings doesn't
	navi.open("Games")
	check("486: Games with nobody logged in opens the login, not the page", login.visible and main.page == "", main.page)
	log_in()
	await wait(1.2)
	check("...and the page once they're in", !login.visible and main.page == "Games", main.page)
	check("487: the word by the icon names the open page", home.text.begins_with("Games"), home.text)
	main.get_node("TopBar/Controls/icon").gui_input.emit(_click())
	await wait(0.6)
	check("487: the icon goes Home", main.page == "" and home.text == "Thicket", [main.page, home.text])
	service().network_data.id = ""
	navi.open("Music")
	login.hide()
	log_in()
	await wait(0.6)
	check("486: a login put away forgets the page", main.page == "", main.page)
	service().network_data.id = ""
	navi.open("Settings")
	await wait(0.6)
	check("486: Settings opens with nobody logged in", main.page == "Settings" and !login.visible, main.page)
	main._on_Home_pressed()
	log_in()
	# 485: both ways to close ask first
	var asked = func(): return Confirm.open_in(main)
	main._on_Power_pressed()
	check("485: the power button asks", asked.call() != null)
	await shot("03-close")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	check("...once", root.find_children("ThicketConfirm*", "", true, false).size() == 1, root.find_children("ThicketConfirm*", "", true, false))
	var esc = InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await wait(0.2)
	check("...and Escape stays", asked.call() == null)
	root.get_node("Thicket").downloading = "x"
	check("...it warns of a download", main.close_text().contains("download"), main.close_text())
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	check("485: the window's own close asks too", asked.call() != null)
	await shot("04-close-download")
	root.push_input(esc)
	root.get_node("Thicket").downloading = ""
	await wait(0.2)
	check("485: nothing closed by itself", !auto_accept_quit and asked.call() == null)
	check("488: no Creator button", !navi.buttons_for("settings", false, navi.CREATOR and true).any(func(b): return b.title == "Creator"))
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
