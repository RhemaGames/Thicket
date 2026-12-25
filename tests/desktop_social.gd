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
	arrives("group_posts", {"uuid": "g1", "offset": 0, "posts": [post("p2", "u3", "Bo", "On my way.", 1766500600), post("p1", "u2", "Ada", "Anyone up for a race tonight?", 1766500000)]})
	arrives("profile_view", {"uuid": "u1", "username": "sample", "playing": {"now": [], "recent": [{"app": "a", "name": "Kart Cup", "last": 1766400000}, {"app": "b", "name": "Night Runner", "last": 1766300000}]}})
	await wait(1.2)
	check("people in several groups are listed once, without you", social.people.size() == 3 and !social.people.has("u1"), social.people.keys())
	check("it says what they play", social.get_node("%PeopleRows").get_child(0).get_node("Activity").text == "Playing Kart Cup")
	check("your own page shows news and history", social.chat.get_node("%Messages").get_child_count() == 1 and social.get_node("Main/HBoxContainer/History/VBoxContainer/ScrollContainer/VBoxContainer").get_child_count() == 2)
	await shot("50-social")
	social.view("group", "g1")
	await wait(0.4)
	var texts = social.chat.get_node("%Messages").get_children().map(func(m): return m.get_node("%Text").text)
	check("a group's posts, the newest last", texts == ["Anyone up for a race tonight?", "On my way."], texts)
	check("you can write where you may post", social.chat.get_node("%InputArea").visible)
	await shot("51-group")
	social.view("group", "g2")
	check("and not where you can't", !social.chat.get_node("%InputArea").visible)
	arrives("group_posts", {"uuid": "g1", "offset": 0, "posts": [post("p3", "u2", "Ada", "Now!", 1766500900), post("p2", "u3", "Bo", "On my way.", 1766500600), post("p1", "u2", "Ada", "Anyone up for a race tonight?", 1766500000)]})
	var pals = social.get_node("%GroupRows").get_children().filter(func(r): return r.id == "g1")[0]
	check("a new post marks its group", pals.get_node("newMessage").visible)
	social.view("person", "u2")
	arrives("profile_view", {"uuid": "u2", "username": "ada"})
	await wait(0.3)
	check("someone's posts, and no history if they hide it", social.chat.get_node("%Messages").get_child_count() == 2 \
		and social.get_node("Main/HBoxContainer/History/VBoxContainer/ScrollContainer/VBoxContainer").get_child(0).text.contains("themselves"))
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

	root.get_node("Thicket").set_setting("Apps", true)
	main.get_node("Navi").open("Apps")
	var apps = main.get_node("WindowContainer/Applications")
	var list = [{"id": "zed", "name": "Zed", "icon": "", "program": "/bin/true", "args": PackedStringArray()}, {"id": "able", "name": "Able", "icon": "", "program": "/bin/true", "args": PackedStringArray()}]
	root.get_node("Thicket").set_in_list("favourite_apps", "zed", true)
	await apps.show_apps(list)
	var grid = apps.get_node("applicationList/ScrollContainer/GridContainer")
	check("favourite programs come first", grid.get_child(0).app.id == "zed" and grid.get_child_count() == 2)
	await wait(1.0)
	await shot("54-apps")
	apps._on_execute(list[0])
	check("starting one says so", main.get_node("Loading").visible)
	await wait(2.3)
	check("and then goes on", !main.get_node("Loading").visible)
	print("SUMMARY  desktop_social")
	quit()
