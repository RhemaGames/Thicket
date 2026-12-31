extends "res://tests/desktop_base.gd"
## The desktop's Social and Apps pages (0.4.5, 412), with a server's answers made up.

const Apps = preload("res://Backend/linux_apps.gd")

func member(id:String, name:String, playing = null) -> Dictionary:
	return {"uuid": "m" + id, "user_uuid": id, "username": name.to_lower(), "displayname": name, "profile": {"playing": playing} if playing != null else {}}

func post(id:String, user:String, name:String, text:String, at:int) -> Dictionary:
	return {"uuid": id, "group_uuid": "g1", "user_uuid": user, "username": name.to_lower(), "displayname": name, "type": "news", "title": "", "body": text, "posted_at": at}

func app_tests() -> void:
	check("an Exec line's words", Apps.split("\"/opt/My App/run\" --name=x %U -c \"a b\" 100%%") == ["/opt/My App/run", "--name=x", "-c", "a b", "100%"],
		Apps.split("\"/opt/My App/run\" --name=x %U -c \"a b\" 100%%"))
	var a = Apps.read("[Desktop Entry]\nType=Application\nName=Good\nName[de]=Gut\nExec=good %f\nCategories=Game;\n[Desktop Action x]\nName=Other\nExec=other\n")
	check("a program's file", a.get("name") == "Good" and a.program == "good" and a.args.is_empty(), a)
	for no in ["NoDisplay=true", "Terminal=true", "Categories=Office;", "Hidden=true"]:
		check("left out: " + no, Apps.read("[Desktop Entry]\nName=A\nExec=a\n" + no).is_empty())

## 518: the bell, and what waits under it.
func notice_tests(social) -> void:
	var bell = main.get_node("%Bell")
	var notes = main.get_node("%Notifications")
	var agree = main.get_node("%Agreements")
	var now = int(Time.get_unix_time_from_system())
	arrives("group_invites", [])
	check("518: logged in, the bell is there with nothing to count", bell.visible and bell.count == 0)
	bell.pressed.emit()
	await wait(0.3)
	check("518: it opens the notifications", notes.visible and notes.get_node("%NoAsks").visible)
	await shot("55-notifications-none")
	arrives("company_invites", [{"uuid": "c1", "company_uuid": "co1", "company_name": "Pixel Palace", "role": "dev", "signed_at": now}])
	arrives("group_invites", [{"uuid": "i1", "group_uuid": "g3", "groupname": "Friday Night", "members": 5, "signed_at": now - 90000}])
	service().notices._on_reviews([{"file_uuid": "f1", "app_name": "Disciples", "version": "1.2.0", "review": "approved", "note": "", "at": now - 7200, "rdns": "a"}])
	check("518: two invites and an update", bell.count == 3 and notes.get_node("%Asks").get_child_count() == 3)
	await wait(0.3)
	await shot("56-notifications")
	check("567: what asks for an answer has no X", notes.get_node("%Asks").get_children().all(func(r): return !r.has_node("Dismiss")))
	notes.get_node("%Updates").get_child(0).get_node("Dismiss").pressed.emit()
	await wait(0.3)
	check("567: news goes with its X, and Undo is there", notes.get_node("%Updates").get_child_count() == 0 and notes.get_node("%Undone").visible and notes.get_node("%Panel").size.y < 500, notes.get_node("%Panel").size)
	await shot("56-notifications-undo")
	notes.get_node("%Undo").pressed.emit()
	await wait(0.3)
	check("567: Undo brings it back", notes.get_node("%Updates").get_child_count() == 1 and !notes.get_node("%Undone").visible)
	service().connection.features = ["agreements"]
	arrives("agreements", {"required": true, "docs": [{"doc": "staff", "title": "Staff agreement", "about": "", "version": 1, "draft": true, "text": "# Staff agreement\n\n" + "## What you agree to\n\nYou keep what you learn at work to yourself, and you follow the rules of the company you join.\n\n".repeat(12), "sha256": "", "agreed": false, "current": false, "agreed_version": 0, "agreed_at": 0, "needed": false, "can_leave": false}]})
	notes.get_node("%Asks").get_child(0).get_node("%Join").pressed.emit()
	await wait(0.3)
	check("518: a company takes the staff agreement first", agree.visible and agree.get_node("%Heading").text == "Staff agreement" and agree.get_node("%Why").text == "To join Pixel Palace:")
	var button = agree.get_node("%Agree").get_global_rect()
	check("518: nothing covers its buttons", !main.get_node("Navi").visible and button.end.y < main.size.y, button)
	await shot("57-staff-agreement")
	service().auth.emit("key_needed", {})
	await wait(0.2)
	var login = main.get_node("Wizards/Login")
	check("518: the password question is above it", login.visible and login.get_index() > agree.get_index() and login.get_index() > notes.get_index())
	login.hide()
	agree.close()
	check("518: the bar is back after it", main.get_node("Navi").visible)
	service().connection.features = []
	var invite = service().notices.asks.filter(func(a): return a.kind == "group")[0]
	service().notices._answering["g3"] = invite.merged({"join": true})
	arrives("group_joined", {"group_uuid": "g3"})
	arrives("groups", [{"uuid": "g3", "groupname": "Friday Night", "owner_id": "x", "my_rights": ["read"]}])
	check("518: joined, it says so", notes.get_node("%Done").visible and notes.get_node("%DoneText").text == "You joined Friday Night" and bell.count == 2, notes.get_node("%DoneText").text)
	notes.get_node("%Open").pressed.emit()
	await wait(1.0)
	check("518: Open group opens it under Social", main.page == "Social" and social.open_ == {"kind": "group", "id": "g3"} and !notes.visible, [main.page, social.open_])
	service().network_data.id = ""
	service().auth.emit("logout", {})
	check("518: no bell once logged out", !bell.visible and service().notices.asks.is_empty())
	main.get_node("Wizards/Welcome").hide()
	log_in()

func _init() -> void:
	await process_frame
	app_tests()
	await open_main()
	main.get_node("Wizards/Welcome").hide()
	service().connection.state = "connected"
	service().profile = {"displayname": "Sample Player", "about": "Does things and stuff"}
	log_in()
	main.get_node("Navi").open("Social")
	var social = main.get_node("WindowContainer/Social")
	arrives("news", [{"company_name": "Rhema Games", "title": "Thicket 0.4.5", "body": "Thicket is back on the desktop.", "posted_at": 1766500000}])
	arrives("groups", [{"uuid": "g1", "groupname": "Pixel Pals", "owner_id": "u1", "my_rights": ["read", "post"]}, {"uuid": "g2", "groupname": "Kart Club", "owner_id": "x", "my_rights": ["read"]}])
	arrives("group_invites", [{"uuid": "i1", "group_uuid": "g3", "groupname": "Night Shift"}])
	var playing = {"now": [{"app": "a", "name": "Kart Cup"}], "recent": []}
	arrives("group_members", {"uuid": "g1", "members": [member("u1", "Sample"), member("u2", "Ada", playing), member("u3", "Bo")]})
	arrives("group_members", {"uuid": "g2", "members": [member("u2", "Ada", playing), member("u4", "Cy")]})
	arrives("group_posts", {"uuid": "g1", "offset": 0, "posts": [post("p2", "u3", "Bo", "On my way. My best so far:\n\n1. Maze 12, *0:41*\n2. Maze 7, *0:52*", 1766500600), post("p1", "u2", "Ada", "Anyone up for a race **tonight**? Rules are [on our page](https://example.com).", 1766500000)]})
	arrives("profile_view", {"uuid": "u1", "username": "sample", "playing": {"now": [], "recent": [{"app": "a", "name": "Kart Cup", "last": 1766400000}, {"app": "b", "name": "Night Runner", "last": 1766300000}]}})
	await wait(1.2)
	check("people in several groups are listed once, without you", social.people.size() == 3 and !social.people.has("u1"), social.people.keys())
	check("it says what they play", social.get_node("%PeopleRows").get_child(0).get_node("%Activity").text == "Playing Kart Cup")
	check("your own page shows news and history", social.chat.get_node("%Messages").get_child_count() == 1 and social.get_node("%History/VBoxContainer/ScrollContainer/Games").get_child_count() == 2)
	await shot("50-social")
	social.view("group", "g1")
	await wait(0.4)
	var texts = social.chat.get_node("%Messages").get_children().map(func(m): return m.get_node("%Text").markdown)
	check("a group's posts, the newest last, as Markdown", texts.size() == 2 and texts[0].begins_with("Anyone up for a race **tonight**?") and texts[1].begins_with("On my way."), texts)
	check("568: nothing of the marks shows", !social.chat.get_node("%Messages").get_child(0).get_node("%Text").get_parsed_text().contains("*"))
	check("you can write where you may post", social.chat.get_node("%InputArea").visible)
	await shot("51-group")
	social.view("group", "g2")
	check("and not where you can't", !social.chat.get_node("%InputArea").visible)
	arrives("group_posts", {"uuid": "g1", "offset": 0, "posts": [post("p3", "u2", "Ada", "Now!", 1766500900), post("p2", "u3", "Bo", "On my way.", 1766500600), post("p1", "u2", "Ada", "Anyone up for a race tonight?", 1766500000)]})
	var pals = social.get_node("%GroupRows").get_children().filter(func(r): return r.id == "g1")[0]
	check("a new post marks its group", pals.get_node("%newMessage").visible)
	social.view("person", "u2")
	arrives("profile_view", {"uuid": "u2", "username": "ada"})
	await wait(0.3)
	check("someone's posts, and no history if they hide it", social.chat.get_node("%Messages").get_child_count() == 2 \
		and social.get_node("%History/VBoxContainer/ScrollContainer/Games").get_child(0).text.contains("themselves"))
	await shot("52-person")
	social.view("invite", "g3")
	check("an invitation asks", social.chat.get_node("%Question").visible)
	await shot("53-invite")
	social._on_search_text_changed("cy")
	check("typing narrows the lists", social.get_node("%PeopleRows").get_child_count() == 1)
	arrives("users_found", {"query": "cy", "offset": 0, "results": [{"uuid": "u9", "username": "cyan", "displayname": ""}, {"uuid": "u4", "username": "cy", "displayname": "Cy"}]})
	check("people found on Thicket are added", social.get_node("%PeopleRows").get_child_count() == 2)
	service().network_data.id = ""
	service().auth.emit("logout", {})
	check("logging out clears it", social.people.is_empty() and social.groups.is_empty() and social.chat.get_node("%Title").text == "News")
	main.get_node("Wizards/Login").hide()
	log_in()

	await notice_tests(social)

	root.get_node("Thicket").set_setting("Apps", true)
	main.get_node("Navi").open("Apps")
	var apps = main.get_node("WindowContainer/Applications")
	var list = [{"id": "zed", "name": "Zed", "icon": "", "program": "/bin/true", "args": PackedStringArray()}, {"id": "able", "name": "Able", "icon": "", "program": "/bin/true", "args": PackedStringArray()}]
	root.get_node("Thicket").set_in_list("favourite_apps", "zed", true)
	await apps.show_apps(list)
	var grid = apps.get_node("%Grid")
	check("favourite programs come first", grid.get_child(0).app.id == "zed" and grid.get_child_count() == 2)
	await wait(1.0)
	await shot("54-apps")
	apps._on_execute(list[0])
	check("starting one says so", main.get_node("Loading").visible)
	await wait(2.3)
	check("and then goes on", !main.get_node("Loading").visible)
	print("SUMMARY  desktop_social")
	quit()
