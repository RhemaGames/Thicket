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
	check("544: a search in the Store finds games here too", ids.call(Games.games_of("Store", cat, here, {}, [], [], "", "ze")) == ["r.z"])
	check("544: and one in the Library only yours", ids.call(Games.games_of("Library", cat, here, {"r.c": true}, [], [], "", "a")) == ["r.b", "r.c"])

func file(uuid:String, review:String, at:int, version:String) -> Dictionary:
	return {"uuid": uuid, "sha256": uuid.repeat(32).left(64), "size": 5242880, "status": "published", "type": "game", "signed_at": at, "review": review, "meta": {"version": version}}

## Free games (454) and builds in review (465).
func review_tests(games, info) -> void:
	log_in()
	main.get_node("Navi").open("Store")
	var free = cfg("Kite Day", "Puzzle")
	free.store["free"] = true
	games.take_catalog({"com.sample.kite": free, "com.sample.sky": cfg("Sky Hell", "Bullet Hell")})
	var states = {}
	for c in games.get_node("%Cards").get_children():
		states[c.game.rdns] = c.get_node("%State").text
	check("454: a free game's card says so", states["com.sample.kite"] == "Free" and states["com.sample.sky"] == "", states)
	games._on_card_chosen(games.catalog["com.sample.kite"])
	info._on_from_peer(1, "files", {"app": "com.sample.kite", "type": "game", "files": [file("aa", "approved", 1, "1.0"), file("bb", "waiting", 2, "1.1")]})
	check("454: nothing says Free before the price is known", !info.get_node("%Free").visible)
	info._on_products(true, [], "com.sample.kite")
	check("454: then its page says Free, with Download", info.get_node("%Free").visible and info.get_node("%Download").visible and !info.get_node("%Buy").visible)
	check("465: the approved build is the one offered, and the waiting one is named", info.build.uuid == "aa" and info.get_node("%Review").text == "Version 1.1 is in review.", info.get_node("%Review").text)
	await shot("24-game-free")
	service().connection.features = ["app_gets"]
	service().network_data.id = ""
	info._on_download_pressed()
	check("504: a free game takes a login", info.get_node("%Note").text == "Log in to get free games." and info._busy == "", info.get_node("%Note").text)
	log_in()
	service().connection.features = []
	info._on_products(true, [{"uuid": "p", "ref": "com.sample.kite", "amount": 100, "currency": "usd"}], "com.sample.kite")
	check("454: a price counts more", !info.get_node("%Free").visible and info.get_node("%Buy").visible)
	info._on_from_peer(1, "files", {"app": "com.sample.kite", "type": "game", "files": [file("cc", "rejected", 3, "2"), file("bb", "waiting", 2, "1.1")]})
	check("465: with none approved the waiting one says who has it, never a rejected one", info.build.uuid == "bb" and "only its company" in info.get_node("%Review").text)
	check("no Reviews before this account may review", !main.get_node("Navi/Main").get_children().any(func(b): return b.title == "Reviews"))
	var build = {"file_uuid": "f1", "company_uuid": "c1", "company_name": "Sample Games", "rdns": "com.sample.sky", "app_name": "Sky Hell", "type": "game", "name": "sky.zip",
		"meta": {"version": "0.9"}, "size": 5242880, "signed_at": 5, "review": "", "note": null}
	service().connection.features = ["review_reports"]
	arrives("reviews", {"reviews": [build]})
	check("465: a waiting build's card says In review", games.get_node("%Cards").get_children().any(func(c): return c.game.rdns == "com.sample.sky" and c.get_node("%Tag").visible))
	# 527: the server says which of those it sends wait, to someone of the game's company who doesn't review
	var says = func(rdns): return games.get_node("%Cards").get_children().any(func(c): return c.game.rdns == rdns and c.get_node("%Tag").visible)
	games.take_catalog({"com.sample.kite": free.merged({"in_review": true}), "com.sample.sky": cfg("Sky Hell", "Bullet Hell")})
	check("527: a game the server says is in review says so on its card", says.call("com.sample.kite"))
	info.close()
	await shot("28-games-in-review")
	service().auth.emit("logout", {"dropped": true, "uuid": "u1"})
	check("525: a short drop keeps it, and what's open", says.call("com.sample.kite") and !main.get_node("Wizards/Welcome").visible)
	service().auth.emit("logout", {})
	check("527: logged out it's gone from the store", !games.catalog.has("com.sample.kite") and games.catalog.has("com.sample.sky"))
	log_in()
	arrives("reviews", {"reviews": [build]})
	main.get_node("Navi").open("Reviews")
	arrives("reviews", {"reviews": [build, build.merged({"file_uuid": "f2", "app_name": "A game with quite a long name that goes on", "type": "update", "app_type": "app"}, true)]})
	var page = games.get_node("%Reviews")
	check("465: reviewers have the list", page.visible and page.get_node("%Rows").get_child_count() == 2)
	var about = page.get_node("%Rows").get_children().map(func(r): return r.get_node("%About").text.get_slice(" · ", 1))
	check("the list says what each app is, and a server that doesn't tell leaves the build's type", about == ["Game", "App, update"], about)
	await shot("25-reviews")
	page.open(build.merged({"type": "game", "app_type": "app"}, true))
	check("...and so does the build that's open, with its size in words", " · App · 5 MB · " in page.opened().get_node("%About").text and page.opened().get_node("%Play").visible, page.opened().get_node("%About").text)
	page.open(build)
	var view = page.opened()
	arrives("review_checks", {"file_uuid": "f1", "checks": [{"name": "Starts", "ok": true, "detail": ""}, {"name": "Icon", "ok": false, "detail": "none"}], "pending": false})
	arrives("review_reports", {"file_uuid": "f1", "reports": [{"uuid": "r1", "app": "com.sample.sky", "version": "0.9", "user_uuid": "u2", "username": "kim", "displayname": "", "body": "**Good**, but level 2 is silent.", "media": [], "posted_at": 1764000000}]})
	await wait(0.3)
	await shot("26-review")
	view.get_node("%Play").pressed.emit()
	check("465: with no connection Play says so", view.get_node("%PlayNote").text.begins_with("It can't be downloaded") and !view.get_node("%Play").disabled)
	view._wanted = true  # as if the question went out
	view.show_play()
	check("465: Play waits for the build", view.get_node("%Play").disabled and view.get_node("%Progress").visible)
	var zipped = zip("user://sky.zip", {"run.sh": "#!/bin/sh\nsleep 2\n"})
	var row = file("f1", "waiting", 5, "0.9")
	row.uuid = "f1"
	row.sha256 = "f".repeat(64)
	arrives("files", {"app": "com.sample.sky", "type": "game", "status": "published", "files": [file("zz", "approved", 1, "0.1"), row]})
	check("465: it downloads this very build", root.get_node("Thicket").downloading == row.sha256, view.get_node("%PlayNote").text)
	arrives("file_downloaded", {"sha256": row.sha256, "path": zipped, "size": 1})
	check("465: then starts it, apart from the installed games", games.pid > 0 and !view.here().is_empty() and Library.game("com.sample.sky").is_empty(), view.get_node("%PlayNote").text)
	check("465: it isn't in Recent", !("com.sample.sky" in root.get_node("Thicket").list("recent_games")))
	await wait(4.0)
	check("465: Play again needs no download", view.get_node("%Play").text == "Play" and !view.get_node("%Play").disabled)
	view.get_node("%Body").markdown = "Level **2** has no sound."
	view._on_text_changed("")
	page.open(build)
	view = page.opened()
	check("465: a report being written survives", view.get_node("%Body").markdown == "Level **2** has no sound.")
	view._on_send_report_pressed()
	check("465: it says it's sending", view.get_node("%SendReport").disabled)
	arrives("review_report_saved", {"uuid": "r2", "file_uuid": "f1"})
	check("465: and that it's sent", !view.get_node("%SendReport").disabled)
	arrives("review_saved", {"file_uuid": "f1", "status": "approved"})
	check("465: a decided build doesn't stay here", view.get_node("%Status").text == "Approved" and view.here().is_empty())
	service().network_info.emit("error", {"kind": "review.list", "error": "Not allowed"})
	check("465: without the right the page goes", games.part == "Library" and !page.visible)

func _init() -> void:
	await process_frame
	library_tests()
	list_tests()
	await open_main()
	main.get_node("Wizards/Welcome").hide()
	log_in()
	var games = main.get_node("WindowContainer/Games")
	Library.install("com.sample.run", zip("user://run.zip", {"run.sh": "#!/bin/sh\nsleep 2\n"}), {"sha256": "old", "version": "1.0", "config": cfg("Night Runner", "Platformer")})
	games.take_catalog({"com.sample.run": cfg("Night Runner", "Platformer", "Run through the night."), "com.sample.kart": cfg("Kart Cup", "Racing", "Four karts, one cup."),
		"com.sample.cubes": cfg("Cubes", "Puzzle"), "com.sample.sky": cfg("Sky Hell", "Bullet Hell")})
	main.get_node("Navi").open("Games")
	await wait(1.2)
	var find = games.get_node("%Find")
	var shown = func(): return games.get_node("%Cards").get_children().map(func(c): return c.get_node("%Label").text)
	var state = func(rdns): return games.get_node("%Cards").get_children().filter(func(c): return c.game.rdns == rdns)[0].get_node("%State").text
	check("544: the Library has a search field, and no genres", find.is_visible_in_tree() and find.placeholder_text == "Search your games" and !games.get_node("%mainMenu").visible)
	check("544: a card says it's installed", state.call("com.sample.run") == "Installed", state.call("com.sample.run"))
	arrives("files", {"app": "com.sample.run", "type": "game", "files": [file("cc", "approved", 9, "1.2")]})
	check("544: and when there's an update", state.call("com.sample.run") == "Update ready", state.call("com.sample.run"))
	await shot("20-games-library")
	check("544: no Search button at the bottom", !main.get_node("Navi/Main").get_children().any(func(b): return b.title == "Search"))
	main.get_node("Navi").open("Recent")
	check("544: Recent and Favorites have no field", !find.visible)
	main.show_page("")
	main.get_node("Navi").nav_buttons("main")
	main.get_node("TopBar/HBoxContainer2/Search").pressed.emit()
	await wait(1.2)
	check("544: the icon at the top opens the Store with its field ready", main.page == "Games" and games.part == "Store" and find.has_focus() and find.placeholder_text == "Search all games")
	games._on_prices(true, [{"uuid": "p", "ref": "com.sample.kart", "amount": 499, "currency": "usd"}, {"uuid": "q", "ref": "com.sample.run", "amount": 299, "currency": "usd"}])
	check("544: a card says the price, or that it's yours", [state.call("com.sample.kart"), state.call("com.sample.run"), state.call("com.sample.sky")] == ["$4.99", "Yours", ""], state.call("com.sample.kart"))
	check("544: the panel at the left has only the genres", games.get_node("%mainMenu").find_children("*", "Button", true, false).all(func(b): return b.get_parent() == games.get_node("%Genres")))
	await shot("21-games-store")
	find.text = "ru"
	find.text_changed.emit("ru")
	check("544: typing finds games", shown.call() == ["Night Runner"], shown.call())
	await shot("27-games-store-find")
	games._on_genre_pressed("Racing")
	check("544: within the genre that's picked", shown.call().is_empty() and games.get_node("%Says").text == "No game by that name.")
	games._on_genre_pressed("")
	main.get_node("Navi").open("Library")
	check("544: the next part starts without it", find.text == "" and games.query == "")
	main.get_node("Navi").open("Store")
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
	await review_tests(games, info)
	print("SUMMARY  desktop_games")
	quit()
