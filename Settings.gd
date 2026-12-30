extends Control
## Settings (410, 464): the account's profile and privacy; Thicket (music folder, this computer's apps, look, start page);
## System (full screen, the benchmark, what this machine is); Network (the server, and the account's companies, their
## locations and its rights); and the tools those rights allow. Creator mode opens the Dashboard, which does what the old
## creator pages were for (G12).

const Confirm = preload("res://addons/thicket_design/components/confirm.gd")
const LinuxApps = preload("res://Backend/linux_apps.gd")
const AppMode = preload("res://Backend/app_mode.gd")
const Benchmark = preload("res://Backend/benchmark.tscn")
const CompanyCard = preload("res://elements/company_card.tscn")
const PARTS = {"Account": "AccountContainer", "Thicket": "ThicketContainer", "System": "SystemContainer", "Network": "NetworkContainer", "Tools": "ToolsContainer"}
const SCORES = {"2D": "score_2d", "3D": "score_3d", "Sound": "sound", "Network": "network", "Total": "total"}
const START_PAGES = ["", "Games", "Music", "Social", "Apps"]
const PRIVATE = {"owned": "nobody", "playing": "nobody", "groups": "nobody", "searchable": false}
const OPEN = {"owned": "everyone", "playing": "everyone", "groups": "everyone", "searchable": true}

var _shown := {}      # the profile's fields as they came, so only changed ones are saved
var _privacy := {}
var _part := "Account"
var _to_ask := []  # the ids of companies whose members are still to be asked for

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.auth.connect(_on_auth)
	Service.network_info.connect(_on_network_info)
	Service.connection_state.connect(func(_st): _show_network())
	Thicket.settings_changed.connect(_show_settings)
	Thicket.access_changed.connect(_show_access)
	Thicket.playing_changed.connect(_show_benchmark)
	for p in START_PAGES:
		%StartPage.add_item("Just the background" if p == "" else p)
	_show_settings()
	_show_account({}, true)
	_show_network()
	_show_access()
	open_part("")

func open_part(which:String) -> void:
	if which == "Creator":
		OS.shell_open(Thicket.DASHBOARD)
		return
	which = which if PARTS.has(which) else "Account"
	_part = which
	for p in PARTS:
		%Panel.get_node(PARTS[p]).visible = p == which
	if which == "Account" and Thicket.logged_in():
		Service.together(func():
			Service.get_profile()
			Service.request_privacy())
	elif which == "Network":
		_ask_companies()

#### Account

func _on_auth(type, data) -> void:
	if Service.is_drop(type, data):
		return
	match type:
		"login":
			if get_node("/root/MainWindow").page == "Settings" and !(data is Dictionary and data.get("back") == true):
				get_node("/root/MainWindow/Navi").open("Account")
			%Contact.show_user(Thicket.user_id(), Thicket.username())
		"logout":
			_shown = {}
			_privacy = {}
			%Contact.show_user("")
			_show_account({}, true)

func _on_from_peer(_id, type, data) -> void:
	match type:
		"profile":
			_show_account(data.profile, data.locked)
		"profile_saved":
			_shown.merge(data, true)
			%Saved.text = "Saved."
		"privacy":
			_privacy = data
			%privMode.set_pressed_no_signal(is_private(data))
		"locations":
			for c in %Companies.get_children():
				if int(c.company.get("id", -1)) == int(data.company_id):
					c.show_locations(data.locations)
		"company_members":
			for c in %Companies.get_children():
				if int(c.company.get("id", -1)) == int(data.company_id):
					c.show_members(data.members)
		"privacy_saved":
			_privacy.merge(data, true)
			%Saved.text = "Private mode is on." if is_private(_privacy) else "Private mode is off."

func _on_network_info(type, info) -> void:
	if type == "error" and info is Dictionary and str(info.get("kind", "")) in ["profile.set", "privacy.set", "profile.get"]:
		%Saved.text = str(info.error)
		%privMode.set_pressed_no_signal(is_private(_privacy))

static func is_private(p:Dictionary) -> bool:
	return PRIVATE.keys().all(func(k): return p.get(k) == PRIVATE[k])

## locked: the email and about need the password first.
func _show_account(p:Dictionary, locked:bool) -> void:
	var in_ = Thicket.logged_in()
	_shown = {"displayname": str(p.get("displayname", "")), "email": str(p.get("email", "")), "about": str(p.get("about", ""))}
	%Name.text = _shown.displayname
	%Name.placeholder_text = Thicket.username()
	%Email.text = _shown.email
	%About.text = _shown.about
	%Name.editable = in_
	%Email.editable = in_ and !locked
	%About.editable = in_ and !locked
	%Unlock.visible = in_ and locked
	%Save.disabled = !in_
	%privMode.disabled = !in_
	%LogOut.text = "Log out" if in_ else "Log in"
	%Saved.text = "" if in_ else "You aren't logged in."
	%Contact.show_user(Thicket.user_id(), Thicket.username())

func _on_save_pressed() -> void:
	var now = {"displayname": %Name.text.strip_edges(), "email": %Email.text.strip_edges(), "about": %About.text}
	var changed = {}
	for k in now:
		if now[k] != _shown.get(k, "") and (k == "displayname" or !%Unlock.visible):
			changed[k] = now[k]
	if changed.is_empty():
		%Saved.text = "Nothing has changed."
		return
	%Saved.text = "Saving…"
	Service.set_profile(changed)

func _on_unlock_pressed() -> void:
	Service.unlock_profile()

func _on_log_out_pressed() -> void:
	if Thicket.logged_in():
		Service.account_logout()
	else:
		get_node("/root/MainWindow/Wizards/Login").open()

func _on_creatorMode_toggled(on:bool) -> void:
	Thicket.set_setting("creatorMode", on)
	if on:
		OS.shell_open(Thicket.DASHBOARD)

## On hides everything the account's privacy settings can; off brings back what they were before.
func _on_privMode_toggled(on:bool) -> void:
	if on:
		if !_privacy.is_empty() and !is_private(_privacy):
			var before = {}
			for k in PRIVATE:
				before[k] = _privacy[k]
			Thicket.set_setting("privacy_before", before)
		Service.set_privacy(PRIVATE)
	else:
		var back = Thicket.settings.privacy_before
		Service.set_privacy(back if !back.is_empty() else OPEN)

#### System

func _show_settings() -> void:
	%creatorMode.set_pressed_no_signal(Thicket.settings.creatorMode)
	%applications.set_pressed_no_signal(Thicket.settings.Apps and LinuxApps.possible())
	%NoApps.text = LinuxApps.why_not()
	%NoApps.visible = %NoApps.text != ""
	%applications.disabled = %NoApps.visible
	%MusicFolder.text = Thicket.music_folder()
	%ThemeChoice.mode = Thicket.settings.look
	%StartPage.select(maxi(START_PAGES.find(Thicket.settings.start_page), 0))
	%StartPage.set_item_disabled(START_PAGES.find("Apps"), !%applications.button_pressed)
	%FullScreen.set_pressed_no_signal(Thicket.settings.full_screen)
	_show_benchmark()

func _on_start_page_selected(i:int) -> void:
	Thicket.set_setting("start_page", START_PAGES[i])

func _on_full_screen_toggled(on:bool) -> void:
	Thicket.set_full_screen(on)

## The last result, and whether it can run now.
func _show_benchmark() -> void:
	var b = Thicket.settings.benchmark
	var running = has_node("Benchmark")
	%RunBenchmark.disabled = running or Thicket.playing
	%Scores.visible = !b.is_empty()
	for k in SCORES:
		get_node("%Score" + k).text = str(int(b.get(SCORES[k], 0)))
	%BenchmarkNote.text = "Running…" if running else "Close the game first." if Thicket.playing \
		else "Not run yet." if b.is_empty() else "Last run %s." % Time.get_date_string_from_unix_time(int(b.get("at", 0)))

## The arcades' own test (464b). Its scores stay here: the server keeps them for arcades only.
func _on_run_benchmark_pressed() -> void:
	if has_node("Benchmark") or Thicket.playing:
		return
	var bench = Benchmark.instantiate()
	bench.name = "Benchmark"
	add_child(bench)
	_show_benchmark()
	var main = get_node("/root/MainWindow")
	main.still(true)
	bench.finished.connect(func(scores):
		main.still(false)
		remove_child(bench)
		bench.queue_free()
		scores.at = int(Time.get_unix_time_from_system())
		Thicket.set_setting("benchmark", scores), CONNECT_ONE_SHOT)
	bench.run()

func _on_music_folder_submitted(path:String) -> void:
	path = path.strip_edges()
	if path != "" and !DirAccess.dir_exists_absolute(path):
		%FolderNote.text = "There's no folder there."
		return
	%FolderNote.text = ""
	Thicket.set_setting("MusicFolder", path)

func _on_choose_pressed() -> void:
	%FolderDialog.current_dir = Thicket.music_folder()
	%FolderDialog.popup_centered_ratio(0.6)

func _on_look_chosen(mode:String) -> void:
	Thicket.set_setting("look", mode)
	Thicket.apply_look()

func _on_applications_toggled(on:bool) -> void:
	Thicket.set_setting("Apps", on)

func _on_arcade_pressed() -> void:
	Confirm.ask(self, "Make this computer an arcade?", "Thicket restarts as an arcade's screen, and everything here is put away. The arcade's own settings have the way back.",
		"Make it an arcade", _make_arcade)

func _make_arcade() -> void:
	AppMode.save(AppMode.ARCADE)
	OS.set_restart_on_exit(true)
	get_tree().quit()

#### Network

func _show_network() -> void:
	var c = Service.connection
	%Connection.text = {"connected": "Connected to Thicket.", "disconnected": "Not connected.",
		"failed": "The connection to Thicket stopped (%s). Restart Thicket to try again." % str(c.get("reason", "")).replace("_", " "),
		"reconnecting": "The connection was lost. Trying again…"}.get(str(c.state), "Connecting…")
	var server = [str(c.get("node_name", "")), str(c.get("company", "")), "Thicket " + str(c.version) if str(c.get("version", "")) != "" else ""]
	%Info.text = "Server: " + " · ".join(server.filter(func(t): return t != ""))
	%Info.visible = str(c.state) == "connected" and %Info.text != "Server: "

## The account, its companies, and the tools its rights give.
func _show_access() -> void:
	var in_ = Thicket.logged_in()
	%WhoAmI.text = "Logged in as %s." % Thicket.username() if in_ else "You aren't logged in."
	%EditAccount.text = "Edit account" if in_ else "Log in"
	%CompaniesTitle.visible = !Thicket.companies.is_empty()
	for c in %Companies.get_children():
		%Companies.remove_child(c)
		c.queue_free()
	for c in Thicket.companies:
		var card = CompanyCard.instantiate()
		%Companies.add_child(card)
		card.load_company(c)
	if _part == "Network" and is_visible_in_tree():
		_ask_companies()
	%ReviewsTool.visible = Thicket.reviewer
	var waiting = Thicket.waiting().size()
	%ReviewsWaiting.text = "Nothing waits for review." if waiting == 0 else "1 build waits for review." if waiting == 1 else "%d builds wait for review." % waiting
	%DashboardTool.visible = !Thicket.companies.is_empty()
	%NoTools.visible = !Thicket.reviewer and Thicket.companies.is_empty()

func _ask_companies() -> void:
	_to_ask = Thicket.companies.map(func(c): return int(c.id))
	for id in _to_ask:
		Service.request_locations(id)
	_ask_members()

## One company at a time: the service allows a few such questions at once, then one every two seconds.
func _ask_members() -> void:
	if !_to_ask.is_empty():
		Service.request_company_members(_to_ask.pop_front())
		$AskMembers.start()

func _on_edit_account_pressed() -> void:
	if Thicket.logged_in():
		get_node("/root/MainWindow/Navi").open("Account")
	else:
		get_node("/root/MainWindow/Wizards/Login").open()

#### Tools

func _on_open_reviews_pressed() -> void:
	get_node("/root/MainWindow/Navi").open("Games")
	get_node("/root/MainWindow/Navi").open("Reviews")

func _on_open_dashboard_pressed() -> void:
	OS.shell_open(Thicket.DASHBOARD)
