extends SceneTree
## Which screen the app opens (0.4.5, 407). Headless: godot --headless -s res://tests/start_test.gd, by tests/start.sh.

const M = preload("res://Backend/app_mode.gd")

func check(what:String, ok:bool, more = "") -> void:
	print("PASS  " if ok else "FAIL  ", what, "" if ok else "  %s" % [more])

func start(mode:String) -> Node:
	if mode != "":
		M.save(mode)
	change_scene_to_file("res://start.tscn")
	for i in 60:
		await process_frame
	return current_scene

func _init() -> void:
	var none = PackedStringArray()
	var desk = PackedStringArray(["--mode=desktop"])
	check("Thicket-OS is an arcade, whatever else is said", M.decide(desk, true, M.DESKTOP, false) == M.ARCADE)
	check("an argument decides", M.decide(desk, false, M.ARCADE, true) == M.DESKTOP and M.decide(PackedStringArray(["--mode=arcade"]), false, "", false) == M.ARCADE)
	check("an argument that means nothing doesn't", M.decide(PackedStringArray(["--mode=toaster"]), false, "", false) == "")
	check("then what was chosen", M.decide(none, false, M.DESKTOP, true) == M.DESKTOP and M.decide(none, false, M.ARCADE, false) == M.ARCADE)
	check("an install from before 0.4.5 stays an arcade", M.decide(none, false, "", true) == M.ARCADE)
	check("a new one asks", M.decide(none, false, "", false) == "")
	check("one closed at the question asks again", M.decide(none, false, M.ASKING, true) == "")
	const F = "user://mode_test.cfg"
	M.save(M.DESKTOP, F)
	check("the choice is kept", M.saved(F) == M.DESKTOP and M.saved("user://none.cfg") == "")
	var f = FileAccess.open(F, FileAccess.WRITE)
	f.store_string("[app]\nmode=\"<junk>\"\n")
	f.close()
	check("a file with something else in it is no choice", M.saved(F) == "")
	await process_frame
	if M.thicket_os():
		print("SUMMARY  start (on Thicket-OS: the rest needs another machine)")
		quit()
		return
	var s = await start(M.ARCADE)
	check("an arcade opens the arcade's screen", s != null and s.scene_file_path == "res://BG/loading.tscn", s)
	check("and nothing of the desktop has begun", !DirAccess.dir_exists_absolute("user://playlists"))
	var laid = Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	check("its background is scaled from the size it's laid out for", s.initial_window_size == Vector2i(laid) \
		and s.get_node("Sprite2D").scale.is_equal_approx(Vector2(root.size) / laid), [s.initial_window_size, s.get_node("Sprite2D").scale, root.size])
	s = await start(M.DESKTOP)
	check("a desktop opens the 2020 app", s != null and s.scene_file_path == "res://MainWindow.tscn", s)
	s = await start(M.ASKING)
	check("no choice shows neither yet", s != null and s.scene_file_path == "res://start.tscn" and !s.get_node("%Question").visible, s)
	s._on_wait_timeout()
	check("then it asks", s.get_node("%Question").visible)
	s._on_desktop_pressed()
	for i in 60:
		await process_frame
	check("the answer opens it, and is kept", current_scene.scene_file_path == "res://MainWindow.tscn" and M.saved() == M.DESKTOP)
	print("SUMMARY  start")
	quit()
