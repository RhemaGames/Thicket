extends CanvasLayer

## This machine (0.4.0, 216): for the claiming company's owner or an admin, at the arcade. After they log in it
## shows where the arcade is claimed, the server it links to, its addresses and whether SSH is on, and lets them
## turn the screen (Thicket-OS). The owner may also Start over: the arcade checks their signature itself, retires,
## and goes back to first-time setup, which then offers a new server, company and location. An admin retires it
## from Mgr.

const ThicketOS = preload("res://Backend/thicket_os.gd")
const ServerAddress = preload("res://addons/thicket_sdk/network/server_address.gd")

var login_box := VBoxContainer.new()
var username := LineEdit.new()
var password := LineEdit.new()
var info_box := VBoxContainer.new()
var details := Label.new()
var status := Label.new()
var start_over := Button.new()
var confirm := Button.new()
var claim:Dictionary = {}
var company:Dictionary = {}
var location_name := ""
var is_owner := false  # the login is the company's owner
var _asked := false  # this panel logged in, and waits for the answers

func _ready() -> void:
	layer = 20
	visible = false
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var title = Label.new()
	title.text = "This machine"
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)
	box.add_child(login_box)
	login_box.add_child(_label("Log in as the company's owner or an admin."))
	username.placeholder_text = "Account name"
	password.placeholder_text = "Password"
	password.secret = true
	login_box.add_child(username)
	login_box.add_child(password)
	var go = Button.new()
	go.text = "Log in"
	go.pressed.connect(_login)
	password.text_submitted.connect(func(_t): _login())
	login_box.add_child(go)
	box.add_child(info_box)
	details.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY  # a fingerprint is one 64-letter word
	details.custom_minimum_size.x = 400
	info_box.add_child(details)
	if ThicketOS.available():
		info_box.add_child(_label("Screen"))
		var turns = HFlowContainer.new()
		for r in ThicketOS.ROTATIONS:
			var b = Button.new()
			b.text = ThicketOS.ROTATIONS[r]
			b.pressed.connect(func():
				status.text = "Turning…"
				ThicketOS.ask({"DISPLAY_ROTATION": r}, func(err): status.text = "Turned." if err == "" else "Couldn't turn it: " + err))
			turns.add_child(b)
		info_box.add_child(turns)
	start_over.text = "Start over…"
	start_over.pressed.connect(func():
		confirm.visible = true
		status.text = "This retires the arcade: it leaves %s and goes back to first-time setup. Press Retire to go on." % company.get("company_name", "the company"))
	info_box.add_child(start_over)
	confirm.text = "Retire it"
	confirm.visible = false
	confirm.pressed.connect(_retire)
	info_box.add_child(confirm)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	var close = Button.new()
	close.text = "Close"
	close.pressed.connect(hide_panel)
	box.add_child(close)
	Service.from_peer.connect(_on_from_peer)
	Service.auth.connect(_on_auth)
	Service.network_info.connect(_on_network_info)

static func _label(text:String) -> Label:
	var l = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func show_panel() -> void:
	visible = true
	login_box.visible = true
	info_box.visible = false
	confirm.visible = false
	status.text = ""
	password.text = ""
	username.grab_focus.call_deferred()

func hide_panel() -> void:
	visible = false
	if _asked:
		_asked = false
		Service.account_logout()

func _login() -> void:
	status.text = "Checking…"
	_asked = true
	Service.account_login(username.text, password.text)

func _on_auth(type, data) -> void:
	if !visible or !_asked:
		return
	match type:
		"login":
			Service.request_claim_info()
		"auth_error":
			status.text = str(data)

func _on_from_peer(_id, type, data) -> void:
	if !visible or !_asked:
		return
	match type:
		"claim_info":
			claim = data
			if str(claim.get("company", "")) == "":
				status.text = "This arcade isn't claimed: first-time setup claims it."
				return
			Service.request_companies()
		"companies":
			var mine = data.filter(func(c): return str(c.uuid) == str(claim.company))
			if mine.is_empty():
				status.text = "That account isn't in the company that owns this arcade."
				return
			company = mine[0]
			is_owner = str(company.get("owner_id", "")) == str(Service.network_data.id)
			if is_owner:
				_allowed()
			else:
				Service.request_company_members(int(company.id))
		"company_members":
			if int(data.company_id) != int(company.get("id", -1)):
				return
			var me = data.members.filter(func(m): return str(m.user_uuid) == str(Service.network_data.id))
			if !me.is_empty() and str(me[0].role) == "admin":
				_allowed()
			else:
				status.text = "Only the company's owner or an admin can see this."
		"locations":
			for l in data.locations:
				if str(l.uuid) == str(claim.location):
					location_name = str(l.location_name)
			_show_details()
		"arcade_retired":
			if str(data.rdns) == str(claim.get("rdns", "")):
				status.text = "Retired. First-time setup starts again."
				get_tree().create_timer(2.0).timeout.connect(func():
					hide_panel()
					Service.get_system_config())  # setup shows itself again for an unowned arcade

func _allowed() -> void:
	login_box.visible = false
	info_box.visible = true
	start_over.visible = is_owner
	status.text = "" if is_owner else "To start over, the company's owner can do it here, or an admin can retire this arcade in Mgr."
	location_name = ""
	_show_details()
	Service.request_locations(int(company.id))

## The details shown, from claim_info, the company and Thicket-OS's own files.
func _show_details() -> void:
	details.text = details_text(claim, str(company.get("company_name", "")), location_name, ThicketOS.addresses(),
		ThicketOS.ssh_on() if ThicketOS.available() else null)

## The details as text. ssh is null where this app can't tell (not Thicket-OS).
static func details_text(c:Dictionary, company_name:String, location:String, addresses:PackedStringArray, ssh) -> String:
	var s = c.get("server", {})
	var lines = ["Company: " + company_name, "Location: " + (location if location != "" else str(c.get("location", "")))]
	if s is Dictionary and !s.is_empty():
		lines.append("Server: " + ("Rhema Games' network" if str(s.get("host", "")) == ""
			else ServerAddress.text(str(s.host), int(s.port), "")))
		if str(s.get("fingerprint", "")) != "":
			lines.append("Fingerprint: " + str(s.fingerprint))
		lines.append("Linked to: " + (str(s.linked) if str(s.get("linked", "")) != "" else "not linked now"))
	lines.append("Addresses: " + (", ".join(addresses) if !addresses.is_empty() else "none"))
	if ssh != null:
		lines.append("SSH: " + ("on" if ssh else "off (no keys)"))
	lines.append("Arcade: " + str(c.get("rdns", "")))
	return "\n".join(lines)

func _retire() -> void:
	confirm.visible = false
	status.text = "Retiring…"
	Service.arcade_retire_here()

func _on_network_info(type, info) -> void:
	if visible and _asked and type == "error" and info is Dictionary and str(info.get("kind", "")) in ["system.retire", "system.claim_info", "company.list", "company.members"]:
		status.text = "Couldn't: " + str(info.get("error", ""))
