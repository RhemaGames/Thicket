extends Control
## The Social page (412). Connections are the people in your groups (G1), the chat panel shows a group's posts (G2) or
## Thicket's news (G7), and History is the games someone played, if they let you see (G3, G4).

const Person = preload("res://elements/Contact_info.tscn")
const REFRESH = 60.0  # seconds between looks for new posts while the page is up

var groups := {}      # uuid -> row of request_groups
var invites:Array = []
var people := {}      # uuid -> {uuid, username, displayname, playing?}, everyone but you in your groups
var members := {}     # group uuid -> [member]
var posts := {}       # group uuid -> [post]
var news:Array = []
var found:Array = []  # what a search on the server found
## Who or what is open: {kind: "me"|"person"|"group"|"invite"|"family", id}.
var open_ := {"kind": "me", "id": ""}
var _typed := ""

@onready var chat = %ChatLog

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.auth.connect(_on_auth)
	Service.network_info.connect(_on_network_info)
	chat.send.connect(_on_send)
	chat.answered.connect(_on_answered)
	%FamilyPage.use(Service.family, Service.avatars)
	Service.family.changed.connect(_on_family)
	$status_update.wait_time = REFRESH
	$status_update.start()
	_show_lists()
	view("me", "")

func open_part(_which:String) -> void:
	refresh()

func refresh() -> void:
	if Service.connection.state != "connected":
		return
	if Thicket.logged_in():
		Service.family.refresh()
	Service.together(func():
		Service.request_news({"limit": 20})
		if Thicket.logged_in():
			Service.request_groups()
			Service.request_group_invites()
			Service.request_profile_view(open_.id if open_.kind == "person" else ""))

func _on_status_update_timeout() -> void:
	if is_visible_in_tree() and get_parent().get_parent().page == "Social":
		refresh()

func _on_auth(type, data) -> void:
	if Service.is_drop(type, data):
		return
	if type == "login" and data is Dictionary and data.get("back") == true:  # the same person after a short drop: what's open stays
		refresh()
		return
	if type in ["login", "logout"]:
		groups = {}
		invites = []
		people = {}
		members = {}
		posts = {}
		found = []
		_show_lists()
		view("me", "")
		if type == "login":
			refresh()

func _on_from_peer(_id, type, data) -> void:
	match type:
		"groups":
			groups = {}
			for g in data:
				groups[str(g.uuid)] = g
				Service.request_group(g, ["members", "posts"])
			for gone in members.keys().filter(func(u): return !groups.has(u)):
				members.erase(gone)
				posts.erase(gone)
			_gather()
			if open_.kind == "group" and !groups.has(open_.id):
				view("me", "")
		"group_invites":
			invites = data
			_show_lists()
		"group_members":
			members[str(data.uuid)] = data.get("members", [])
			_gather()
		"group_posts":
			if groups.has(str(data.uuid)) and int(data.get("offset", 0)) == 0:
				_new_posts(str(data.uuid), data.get("posts", []))
		"group_joined", "group_left":
			view("me", "")
			refresh()
		"group_post_saved":
			chat.sent()
			Service.request_group_posts(str(data.group_uuid))
		"news":
			news = data if data is Array else []
			_show_chat()
		"profile_view":
			_show_history(data)
		"users_found":
			if str(data.query) == _typed and _typed != "":
				found = data.results.filter(func(u): return str(u.uuid) != Thicket.user_id())
				_show_lists()
		"profile_saved":
			_show_me()

func _on_network_info(type, info) -> void:
	if type == "error" and info is Dictionary and str(info.get("kind", "")) == "group.post":
		chat.failed(str(info.error))

## Everyone in your groups, once each.
func _gather() -> void:
	people = {}
	for g in members:
		for m in members[g]:
			var uuid = str(m.get("user_uuid", ""))
			if uuid != "" and uuid != Thicket.user_id():
				people[uuid] = {"uuid": uuid, "username": str(m.get("username", "")), "displayname": str(m.get("displayname", "")),
					"playing": m.get("profile", {}).get("playing") if m.get("profile") is Dictionary else null}
	_show_lists()
	_show_banner()

## A sound and a mark for a group with posts that weren't there before.
func _new_posts(group:String, list:Array) -> void:
	var before = posts.get(group)
	posts[group] = list
	if before != null and open_ != {"kind": "group", "id": group}:
		var had = before.map(func(p): return str(p.uuid))
		if list.any(func(p): return !(str(p.uuid) in had) and str(p.get("user_uuid", "")) != Thicket.user_id()):
			for c in %GroupRows.get_children():
				if c.id == group:
					c.new_message()
	_show_chat()

#### The family (510)

func _on_family() -> void:
	if open_.kind == "family" and !Service.family.available():
		view("me", "")
	_show_lists()

## What the family's line says below its name.
static func family_line(f) -> String:
	if f.role == "":
		return "Accounts for your children" if f.invites.is_empty() else "You're invited"
	if f.role == "child":
		return "Time and settings"
	return "%d question%s" % [f.asks.size(), "" if f.asks.size() == 1 else "s"] if !f.asks.is_empty() else "1 child" if f.children.size() == 1 else "%d children" % f.children.size()

func _on_family_agreement_wanted(then:Callable) -> void:
	get_node("/root/MainWindow").get_node("%Agreements").need(["family"], then)

func _on_family_pay_wanted(ask:Dictionary) -> void:
	%FamilyPage.say("Pay in your browser. The question goes once it's paid.")
	Service.family.pay(ask, "game", true, func(ok, r): if !ok: %FamilyPage.say(str(r)))

func _on_family_turned() -> void:
	%Family.scroll_vertical = 0

#### The lists at the left

static func name_of(p:Dictionary) -> String:
	return str(p.displayname) if str(p.get("displayname", "")) != "" else str(p.get("username", ""))

## "Playing X", if their privacy shows it.
static func activity_of(playing) -> String:
	var now = playing.get("now", []) if playing is Dictionary else []
	return "Playing %s" % str(now[0].get("name", now[0].get("app", ""))) if now is Array and !now.is_empty() else ""

func _show_me() -> void:
	var me = %User_info
	var shown = str(Service.profile.get("displayname", ""))
	me.show_info("me", "", shown if shown != "" else Thicket.username() if Thicket.logged_in() else "Nobody", "Account: " + Thicket.username() if Thicket.logged_in() else "Not logged in")
	me.get_node("%Contact").show_user(Thicket.user_id(), me.title)

## Whether text has what's typed in the search ("" is in everything, which GDScript's "in" denies).
func _matches(text:String) -> bool:
	return _typed == "" or _typed.to_lower() in text.to_lower()

func _show_lists() -> void:
	_show_me()
	for rows in [%FamilyRows, %PeopleRows, %GroupRows]:
		for c in rows.get_children():
			rows.remove_child(c)
			c.queue_free()
	var f = Service.family
	%FamilyTitle.visible = f.available() and Thicket.logged_in()
	if %FamilyTitle.visible:
		_row(%FamilyRows, "family", "", str(f.family.get("name", "")) if f.role != "" else str(f.invites[0].name) if !f.invites.is_empty() else "Set up a family", family_line(f), false)
	var list = people.values().filter(func(p): return _matches(name_of(p)) or _matches(p.username))
	list.sort_custom(func(a, b): return name_of(a).naturalnocasecmp_to(name_of(b)) < 0)
	for p in list:
		var doing = activity_of(p.playing)
		_row(%PeopleRows, "person", p.uuid, name_of(p), doing if doing != "" else p.username, true)
	for u in found:
		if !people.has(str(u.uuid)):
			_row(%PeopleRows, "person", str(u.uuid), name_of(u), "Not in your groups", true)
	for i in invites:
		_row(%GroupRows, "invite", str(i.get("group_uuid", i.get("uuid", ""))), str(i.get("groupname", "")), "You're invited", false)
	for g in groups.values():
		if _matches(str(g.groupname)):
			_row(%GroupRows, "group", str(g.uuid), str(g.groupname), "Yours" if str(g.get("owner_id", "")) == Thicket.user_id() else "", false)

func _row(into:Control, kind:String, id:String, title:String, below:String, is_person:bool) -> void:
	var row = Person.instantiate()
	into.add_child(row)
	row.show_info(kind, id, title, below)
	if is_person:
		row.get_node("%Contact").show_user(id, title)
	else:
		row.group_picture()
	row.view.connect(view)

func _on_search_text_changed(text:String) -> void:
	_typed = text.strip_edges()
	found = []
	_show_lists()

## Enter looks for them on Thicket too.
func _on_search_text_submitted(_text:String) -> void:
	if _typed != "" and Thicket.logged_in():
		Service.search_users(_typed)

#### The middle

func view(kind:String, id:String) -> void:
	var same = open_ == {"kind": kind, "id": id}
	open_ = {"kind": kind, "id": id}
	%FamilySheet.visible = kind == "family"
	%Main.visible = kind != "family"
	if kind == "family":
		%FamilyPage.back()
		%Family.scroll_vertical = 0
		return
	if !same:
		$AnimationPlayer.play("Load")
	_show_banner()
	_show_chat()
	_show_history({})
	if Service.connection.state == "connected" and Thicket.logged_in() and kind in ["me", "person"]:
		Service.request_profile_view(id)

func _person(id:String) -> Dictionary:
	if people.has(id):
		return people[id]
	for u in found:
		if str(u.uuid) == id:
			return {"uuid": id, "username": str(u.username), "displayname": str(u.get("displayname", "")), "playing": null}
	return {"uuid": id, "username": "", "displayname": "", "playing": null}

func _show_banner() -> void:
	var title = ""
	var line = ""
	var count = people.size()
	var what = "Connections"
	var picture = %Contact
	match open_.kind:
		"me":
			title = %User_info.title
			line = str(Service.profile.get("about", ""))
			picture.show_user(Thicket.user_id(), title)
		"person":
			var p = _person(open_.id)
			title = name_of(p)
			line = activity_of(p.playing) if activity_of(p.playing) != "" else p.username
			count = members.values().filter(func(list): return list.any(func(m): return str(m.get("user_uuid", "")) == open_.id)).size()
			what = "Shared Groups"
			picture.show_user(open_.id, title)
		"group":
			title = str(groups.get(open_.id, {}).get("groupname", ""))
			count = members.get(open_.id, []).size()
			what = "Members"
			picture.show_group()
		"invite":
			title = str(_invite(open_.id).get("groupname", ""))
			line = "You're invited to this group."
			picture.show_group()
	%Name.text = title
	%TagLine.text = line
	%total.show_number(count, what)
	%total.visible = open_.kind != "invite"

func _invite(id:String) -> Dictionary:
	for i in invites:
		if str(i.get("group_uuid", i.get("uuid", ""))) == id:
			return i
	return {}

func _show_chat() -> void:
	match open_.kind:
		"me":
			chat.show_messages("News", news.map(func(n): return {"name": str(n.get("company_name", "")), "at": int(n.get("posted_at", 0)), "user": "",
				"title": str(n.get("title", "")), "text": str(n.get("body", ""))}), "No news yet.", false)
		"person":
			var theirs = []
			for g in posts:
				for p in posts[g]:
					if str(p.get("user_uuid", "")) == open_.id:
						theirs.append(p)
			theirs.sort_custom(func(a, b): return int(a.posted_at) > int(b.posted_at))
			chat.show_messages("Posts", theirs.map(_message), "No posts in the groups you share.", false)
		"group":
			chat.show_messages("Chat", posts.get(open_.id, []).map(_message), "No posts yet.", "post" in groups.get(open_.id, {}).get("my_rights", []))
		"invite":
			chat.show_question("Join %s?" % str(_invite(open_.id).get("groupname", "this group")))

func _message(p:Dictionary) -> Dictionary:
	var title = str(p.get("title", ""))
	if str(p.get("type", "")) == "recommend":
		var app = p.get("app_name")
		title = "Recommends %s" % (str(app) if app is String and app != "" else str(p.get("app", "")))
	return {"name": name_of(p), "at": int(p.get("posted_at", 0)), "user": str(p.get("user_uuid", "")), "title": title, "text": str(p.get("body", ""))}

func _on_send(text:String) -> void:
	if open_.kind == "group":
		Service.group_post(open_.id, "", text)

func _on_answered(yes:bool) -> void:
	var i = _invite(open_.id)
	if i.is_empty():
		return
	if yes:
		Service.group_accept(i)
	else:
		Service.group_decline(i)
		invites.erase(i)
		_show_lists()
		view("me", "")

func _show_history(p:Dictionary) -> void:
	var history = %History
	if open_.kind in ["group", "invite"]:
		history.show_games([], "")
		return
	var mine = open_.kind == "me"
	if p.is_empty():
		history.show_games([], "" if Thicket.logged_in() else "Log in to see what you've played.")
	elif str(p.get("uuid", "")) == (Thicket.user_id() if mine else open_.id):
		if p.get("playing") is Dictionary:
			history.show_games(p.playing.get("recent", []), "No games played yet.")
		else:
			history.show_games([], "They keep what they play to themselves.")
