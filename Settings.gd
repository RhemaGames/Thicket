extends Control
## Settings (410): the account's profile and privacy, this computer's folders, and the connection. Creator mode opens
## the Dashboard, which does what the old creator pages were for (G12).

const AppMode = preload("res://Backend/app_mode.gd")
const PARTS = {"Account": "AccountContainer", "System": "SystemContainer", "Network": "NetworkContainer"}
const PRIVATE = {"owned": "nobody", "playing": "nobody", "groups": "nobody", "searchable": false}
const OPEN = {"owned": "everyone", "playing": "everyone", "groups": "everyone", "searchable": true}

var _shown := {}      # the profile's fields as they came, so only changed ones are saved
var _privacy := {}

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.auth.connect(_on_auth)
	Service.network_info.connect(_on_network_info)
	Service.connection_state.connect(func(_st): _show_network())
	Thicket.settings_changed.connect(_show_settings)
	_show_settings()
	_show_account({}, true)
	_show_network()
	open_part("")

func open_part(which:String) -> void:
	if which == "Creator":
		OS.shell_open(Thicket.DASHBOARD)
		return
	which = which if PARTS.has(which) else "Account"
	for p in PARTS:
		%Panel.get_node(PARTS[p]).visible = p == which
	if which == "Account" and Thicket.logged_in():
		Service.get_profile()
		Service.request_privacy()

#### Account

func _on_auth(type, _data) -> void:
	match type:
		"login":
			if is_visible_in_tree():
				open_part("Account")
			%Contact.show_user(Thicket.user_id())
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
	%Contact.show_user(Thicket.user_id())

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
	%applications.set_pressed_no_signal(Thicket.settings.Apps)
	%applications.disabled = !preload("res://Backend/linux_apps.gd").possible()
	%MusicFolder.text = Thicket.music_folder()
	%ThemeChoice.mode = Thicket.settings.look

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

## Asks once: the button says so, and a second press does it.
func _on_arcade_pressed() -> void:
	if %Arcade.text != "Really make it an arcade?":
		%Arcade.text = "Really make it an arcade?"
		return
	AppMode.save(AppMode.ARCADE)
	OS.set_restart_on_exit(true)
	get_tree().quit()

#### Network

func _show_network() -> void:
	var st = str(Service.connection.state)
	%Connection.text = {"connected": "Connected to Thicket.", "disconnected": "Not connected.",
		"failed": "The connection to Thicket stopped (%s). Restart Thicket to try again." % str(Service.connection.get("reason", "")).replace("_", " "),
		"reconnecting": "The connection was lost. Trying again…"}.get(st, "Connecting…")
