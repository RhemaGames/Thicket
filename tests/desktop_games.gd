extends "res://tests/desktop_base.gd"
## The desktop's Games page (0.4.5, 411): the parts' lists, installing every kind of build, and the page's pictures.
## Run by TEST=desktop_games tests/desktop.sh: no network, a home folder of its own.

const Library = preload("res://Backend/game_library.gd")
const ROOT = "user://test_games"

func put(path:String, bytes:PackedByteArray) -> String:
	var f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return path

func zip(path:String, files:Dictionary) -> String:
	var z = ZIPPacker.new()
	z.open(path)
	for n in files:
		z.start_file(n)
		z.write_file(str(files[n]).to_utf8_buffer())
		z.close_file()
	z.close()
	return path

func cfg(name:String, genre:String, about := "") -> Dictionary:
	return {"project": {"name": name, "genre": [genre], "company": "Sample Company", "version": "1.2"},
		"store": {"about": about}, "input": {"available": ["Keyboard", "Gamepad"]}}

func library_tests() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	var info = {"sha256": "ab", "version": "1.0", "config": cfg("Pack Game", "Puzzle")}
	check("a pack installs", Library.install("com.a.pack", put("user://a.bin", "GDPCxxxx".to_utf8_buffer()), info, ROOT) == "")
	var g = Library.game("com.a.pack", ROOT)
	check("it knows its kind, name and version", g.get("kind") == "pck" and g.get("name") == "Pack Game" and g.get("version") == "1.0", g)
	check("a pack runs through --main-pack", "--main-pack" in Library.command(g).args)
	var elf = PackedByteArray([0x7f, 0x45, 0x4c, 0x46, 1, 2])
	check("a program installs", Library.install("com.a.elf", put("user://b.bin", elf), info, ROOT) == "")
	check("a zip installs", Library.install("com.a.zip", zip("user://c.zip", {"run.sh": "#!/bin/sh\ntrue\n", "data/x.txt": "x"}), info, ROOT) == "")
	check("its run.sh can run", OS.execute(Library.command(Library.game("com.a.zip", ROOT)).program, []) == 0)
	check("a zip with an unsafe path is refused", Library.install("com.a.bad", zip("user://d.zip", {"../../evil": "x", "run.sh": "x"}), info, ROOT) != "" \
		and !FileAccess.file_exists("user://evil"))
	check("a zip with nothing to run is refused", Library.install("com.a.pack", zip("user://e.zip", {"readme": "x"}), info, ROOT) != "")
	check("the old game is still there after a failed update", Library.game("com.a.pack", ROOT).get("kind") == "pck")
	check("something else is refused", Library.install("com.a.bad", put("user://f.bin", "hello".to_utf8_buffer()), info, ROOT) != "")
	check("names with paths are refused", !Library.name_ok("../x") and !Library.name_ok("a/b") and !Library.name_ok(".x") and !Library.name_ok(""))
	check("three games are listed", Library.installed(ROOT).size() == 3, Library.installed(ROOT))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://outside"))
	put("user://outside/keep", elf)
	OS.execute("ln", ["-s", Library.real("user://outside"), Library.real(ROOT + "/com.a.zip/link")])
	Library.uninstall("com.a.zip", ROOT)
	check("removing a game doesn't follow its links", FileAccess.file_exists("user://outside/keep") and Library.game("com.a.zip", ROOT).is_empty())
	var file = func(sha, at, status, type = "game"): return {"sha256": sha, "signed_at": at, "status": status, "type": type, "meta": {"version": sha}}
	check("the newest published build is picked", Library.newest([file.call("a", 5, "published"), file.call("b", 9, "in_review"),
		file.call("c", 7, "published"), file.call("d", 10, "published", "dlc")]).get("sha256") == "c")

func list_tests() -> void:
	var Games = load("res://Games.gd")
	var cat = {}
	for x in [["r.a", "Alpha", "Puzzle"], ["r.b", "Beta", "Racing"], ["r.c", "Gamma", "Puzzle"]]:
		cat[x[0]] = {"rdns": x[0], "name": x[1], "config": cfg(x[1], x[2])}
	var here = [cat["r.b"], {"rdns": "r.z", "name": "Zed", "config": cfg("Zed", "Racing")}]
	var ids = func(l): return l.map(func(g): return g.rdns)
	check("Store has the catalog", ids.call(Games.games_of("Store", cat, here, {}, [], [])) == ["r.a", "r.b", "r.c"])
	check("Library has what's here and what's bought", ids.call(Games.games_of("Library", cat, here, {"r.c": true}, [], [])) == ["r.b", "r.c", "r.z"])
	check("Recent keeps its order", ids.call(Games.games_of("Recent", cat, here, {}, [], ["r.z", "r.a", "gone"])) == ["r.z", "r.a"])
	check("Favorites", ids.call(Games.games_of("Favorites", cat, here, {}, ["r.c"], [])) == ["r.c"])
	check("a genre", ids.call(Games.games_of("Store", cat, here, {}, [], [], "Puzzle")) == ["r.a", "r.c"])
	check("a search finds games here too", ids.call(Games.games_of("Search", cat, here, {}, [], [], "", "ze")) == ["r.z"])

func _init() -> void:
	await process_frame
	library_tests()
	list_tests()
	await open_main()
	main.get_node("Wizards/Welcome").hide()
	var games = main.get_node("WindowContainer/Games")
	Library.install("com.sample.run", zip("user://run.zip", {"run.sh": "#!/bin/sh\nsleep 2\n"}), {"sha256": "old", "version": "1.0", "config": cfg("Night Runner", "Platformer")})
	games.take_catalog({"com.sample.run": cfg("Night Runner", "Platformer", "Run through the night."), "com.sample.kart": cfg("Kart Cup", "Racing", "Four karts, one cup."),
		"com.sample.cubes": cfg("Cubes", "Puzzle"), "com.sample.sky": cfg("Sky Hell", "Bullet Hell")})
	main.get_node("Navi").open("Games")
	await wait(1.2)
	await shot("20-games-library")
	main.get_node("Navi").open("Store")
	await wait(0.3)
	await shot("21-games-store")
	var info = games.get_node("%GameInfo")
	games._on_card_chosen(games.catalog["com.sample.kart"])
	info._on_from_peer(1, "files", {"app": "com.sample.kart", "type": "game", "files": [{"sha256": "new", "size": 52428800, "status": "published", "type": "game", "signed_at": 1, "meta": {"version": "2"}}]})
	check("nothing is offered before the price is known", !info.get_node("%Buy").visible and !info.get_node("%Download").visible)
	info._on_products(true, [{"uuid": "p", "ref": "com.sample.kart", "amount": 499, "currency": "usd"}], "com.sample.kart")
	check("a paid game offers Buy, not Download", info.get_node("%Buy").visible and !info.get_node("%Download").visible)
	await shot("22-game-to-buy")
	info._order = "o1"
	root.get_node("Service").payment_updated.emit({"order_id": "other", "status": "paid"})
	check("someone else's sale changes nothing", info.get_node("%Buy").visible)
	root.get_node("Service").payment_updated.emit({"order_id": "o1", "status": "paid"})
	check("once paid it can be downloaded", !info.get_node("%Buy").visible and info.get_node("%Download").visible)
	games._on_card_chosen(games.catalog["com.sample.run"])
	info._on_from_peer(1, "files", {"app": "com.sample.run", "type": "game", "files": [{"sha256": "new", "size": 1, "status": "published", "type": "game", "signed_at": 1, "meta": {}}]})
	check("an installed game offers Play and Update", info.get_node("%Play").visible and info.get_node("%Download").text == "Update")
	await shot("23-game-installed")
	info._on_play_pressed()
	check("Play starts it", games.pid > 0)
	games.launch("com.sample.run")
	check("a second one waits", info.get_node("%Note").text.contains("running"))
	await wait(4.0)
	check("the page notices when it ends", games.pid == -1)
	check("it's in Recent", root.get_node("Thicket").list("recent_games") == ["com.sample.run"])
	info._on_remove_pressed()
	check("Remove asks first", !Library.game("com.sample.run").is_empty())
	info._on_remove_pressed()
	check("then removes it", Library.game("com.sample.run").is_empty())
	print("SUMMARY  desktop_games")
	quit()
