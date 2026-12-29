extends "res://tests/desktop_base.gd"
## A child's limits and a family's page on the desktop (510), with a pretend family.
## Run by TEST=desktop_family tests/desktop.sh: no network, a home folder of its own.

const Fake = preload("res://addons/thicket_design/tests/family_fake.gd")
const Library = preload("res://Backend/game_library.gd")
const Confirm = preload("res://addons/thicket_design/components/confirm.gd")

const YES = [{"kind": "app", "ref": "com.s.duel"}]

func cfg(name:String, rating:String) -> Dictionary:
	return {"project": {"name": name, "genre": ["Racing"], "company": "Sample Company", "version": "1.2"}, "store": {"about": "A sample."}, "input": {"available": ["Keyboard"]}, "rating": {"age": rating}}

## The family as the server gives it to someone logged in as role.
func family(role:String, change := {}, left := 4200, allowed := []) -> void:
	var fake = Fake.new()
	var kid = fake.children[0].duplicate(true)
	kid.merge({"left": left, "why": "time" if left == 0 else "", "again": int(Time.get_unix_time_from_system()) + 50000 if left == 0 else 0}, true)
	kid.settings.merge({"bed": "", "utc": int(Time.get_time_zone_from_system().bias)}.merged(change, true), true)
	var f = service().family
	service().connection.features = ["family"]
	f._user = str(service().network_data.id)
	if role == "child":
		kid.uuid = f._user
	fake.parents[0].user_uuid = "u1"
	f._take({"role": role, "family": fake.family.merged({"owner_uuid": "u1"}, true), "parents": fake.parents, "children": fake.children if role == "parent" else [kid], "asks": fake.asks if role == "parent" else [], "allowed": allowed})

func install(rdns:String, name:String, rating:String) -> void:
	var z = ZIPPacker.new()
	z.open("user://g.zip")
	z.start_file("run.sh")
	z.write_file("#!/bin/sh\nsleep 300 &\nwait\n".to_utf8_buffer())  # a game started by its script
	z.close_file()
	z.close()
	check("installed " + name, Library.install(rdns, "user://g.zip", {"sha256": "ab", "version": "1", "config": cfg(name, rating)}) == "")

func _init() -> void:
	await process_frame
	await open_main()
	main.get_node("Wizards/Welcome").hide()
	service().connection.state = "connected"
	install("com.s.kart", "Kart Cup", "E")
	install("com.s.duel", "Space Duel", "T")
	var limits = main.get_node("%FamilyTime")
	var games = main.get_node("WindowContainer/Games")
	var social = main.get_node("WindowContainer/Social")
	var up = main.get_node("%TimesUp")
	var cards = func():
		var out = {}
		for c in games.get_node("%Cards").get_children(): out[c.game.rdns] = c
		return out

	log_in()
	main.get_node("Navi").open("Games")
	await wait(1.0)
	check("someone who isn't a child sees nothing of it", !limits.is_child() and limits.left() == -1 and !games.get_node("%ChildCard").visible and !cards.call()["com.s.duel"].get_node("%Ask").visible and !social.get_node("%FamilyTitle").visible)

	log_in("mia", "mia_f")
	family("child")
	await wait(0.3)
	check("a child sees their time", games.get_node("%ChildCard").visible and "1 h 10 min left today" in games.get_node("%ChildCard/%Left").text, games.get_node("%ChildCard/%Left").text)
	check("a game above the limit is locked, with its rating", cards.call()["com.s.duel"].get_node("%Ask").visible and cards.call()["com.s.duel"].get_node("%State").text == "Rated Teen" and !cards.call()["com.s.kart"].get_node("%Ask").visible)
	await shot("60-child-games")
	games._on_card_chosen(cards.call()["com.s.duel"].game)
	var info = games.get_node("%GameInfo")
	check("...and its page has no Play", !info.get_node("%Play").visible and info.get_node("%Ask").visible)
	await shot("61-child-game")
	games.launch("com.s.duel")
	check("...nor any other way in: that asks", games.pid == -1)
	main.get_node("Wizards/Login").hide()  # a question is signed, which takes the password here
	family("child", {}, 4200, YES)
	check("a parent's yes unlocks it", info.get_node("%Play").visible and !info.get_node("%Ask").visible)
	info.close()

	print("STEP  Time runs out")
	var warned = []
	limits.warned.connect(func(m): warned.append(m))
	family("child", {}, 620, YES)
	games.launch("com.s.duel")
	var pid = games.pid
	check("the game runs", pid > 0 and OS.is_process_running(pid) and main.get_node("%FamilyTime")._game)
	limits.tick()
	check("nothing is said early", warned.is_empty())
	limits._last -= 25000
	limits.tick()
	limits.tick()
	check("10 minutes before, once", warned == [10], warned)
	limits._last -= 300000
	limits.tick()
	check("and 5", warned == [10, 5], warned)
	family("child", {}, 601 + 600, YES)
	check("10 minutes more from a parent count", absi(limits.left() - (296 + 581)) < 8, limits.left())
	family("child", {}, 601 + 600, YES)
	check("...once", absi(limits.left() - (296 + 581)) < 8, limits.left())
	limits._last -= 1000000
	limits.tick()
	await wait(1.0)
	check("then the game and what it started are closed", !OS.is_process_running(pid) and OS.execute("pgrep", ["-g", str(pid)]) != 0)
	check("...and it says so", up.visible and up.get_node("%Title").text == "Time's up for today" and up.get_node("%About").text.begins_with("Thicket closed Space Duel. You can play again "), up.get_node("%About").text)
	check("...on the page behind it too", "up for today" in games.get_node("%ChildCard/%Left").text, games.get_node("%ChildCard/%Left").text)
	await wait(1.0)
	await shot("62-time-up")
	up.hide()
	games.launch("com.s.duel")
	check("it doesn't start again", up.visible and !OS.is_process_running(games.pid))
	up.hide()

	print("STEP  Without a connection")
	service().network_data.id = ""
	service().session_token = "t"
	service().family._clear()
	check("what was used stays used", limits.is_child() and limits.left() == 0 and limits.refuses("com.s.kart", cfg("Kart Cup", "E")) == "time")
	limits._kept.left = 500.0
	check("...and the ratings hold", limits.refuses("com.s.kart", cfg("Kart Cup", "E")) == "" and limits.refuses("com.x", cfg("X", "T")) == "rating" and limits.refuses("com.s.duel", cfg("Space Duel", "T")) == "")
	var t = Time.get_time_dict_from_system()
	limits._kept.settings.bed = "%02d:%02d-%02d:%02d" % [t.hour, 0, (t.hour + 2) % 24, 0]
	check("...and bedtime", limits.left() == 0 and limits.reason().why == "bed", [limits.left(), limits.reason()])
	limits._kept.settings.bed = ""
	limits._kept.day -= 86400
	check("a new day starts over", limits.left() == 7200, limits.left())
	limits._keep()
	var again = load("res://Backend/family_time.gd").new()
	root.add_child(again)
	check("it's kept for the next start", again.is_child() and again.left() == 7200)
	again.queue_free()
	service().session_token = ""
	log_in()
	check("someone else's login forgets it", !limits.is_child() and !FileAccess.file_exists("user://family.dat"))

	print("STEP  The family's page")
	family("parent")
	var bell = main.get_node("%Bell")
	check("three questions under the bell", bell.count == 3, bell.count)
	main.open_family()
	await wait(1.2)
	check("a parent's page opens under Social", main.page == "Social" and social.get_node("%FamilySheet").visible and !social.get_node("%Main").visible and social.get_node("%FamilyRows").get_child(0).title == "The Rivers family")
	await shot("63-family")
	social.get_node("%FamilyPage").open_child("mia")
	await wait(0.2)
	await shot("64-family-child")
	bell.pressed.emit()
	await wait(0.3)
	var first = main.get_node("%Notifications/%Asks").get_child(0)
	check("a question has its own buttons", first.get_node("%Join").text == "Give 30 min" and first.get_node("%Decline").text == "Not today")
	await shot("65-family-questions")
	main.get_node("%Notifications").hide()
	social.view("me", "")
	check("and back to the rest of Social", social.get_node("%Main").visible and !social.get_node("%FamilySheet").visible)
	log_in("mia", "mia_f")
	family("child")
	social.view("family", "")
	await wait(0.2)
	await shot("66-child-page")
	for size in [Vector2i(1280, 720), Vector2i(720, 720)]:
		root.size = size
		main.get_node("Navi").open("Games")
		await wait(1.2)
		await shot("67-%dx%d-child-games" % [size.x, size.y])
		up.open({"why": "bed", "again": int(Time.get_unix_time_from_system()) + 30000}, "A game with quite a long name that goes on")
		await wait(0.2)
		await shot("68-%dx%d-time-up" % [size.x, size.y])
		up.hide()
		main.open_family()
		await wait(1.2)
		await shot("69-%dx%d-child-page" % [size.x, size.y])
	service().connection.features = []
	service().family._clear()
	check("switched off, nothing of it is left", !social.get_node("%FamilyTitle").visible and social.get_node("%Main").visible)
	print("SUMMARY  desktop_family")
	quit()
