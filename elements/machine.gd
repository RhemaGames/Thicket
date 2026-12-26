extends CanvasLayer

## This machine (0.4.0, 216): for the claiming company's owner or an admin, at the arcade. After they log in it
## shows where the arcade is claimed, the server it links to, its addresses and whether SSH is on, and lets them
## turn the screen (Thicket-OS). The owner may also Start over: the arcade checks their signature itself, retires,
## and goes back to first-time setup, which then offers a new server, company and location. An admin retires it
## from Mgr.

const ThicketOS = preload("res://Backend/thicket_os.gd")
const Look = preload("res://Backend/look.gd")
const AppMode = preload("res://Backend/app_mode.gd")
const ServerAddress = preload("res://addons/thicket_sdk/network/server_address.gd")

var claim:Dictionary = {}
var company:Dictionary = {}
var location_name := ""
var is_owner := false  # the login is the company's owner
var _asked := false  # this panel logged in, and waits for the answers

func _ready() -> void:
	%ThemeChoice.mode = Look.saved()
	%ScreenTitle.visible = ThicketOS.available()  # the screen turns only on Thicket-OS
	%Turns.visible = ThicketOS.available()
	Service.from_peer.connect(_on_from_peer)
	Service.auth.connect(_on_auth)
	Service.network_info.connect(_on_network_info)
	Service.kiosk_wifi.connect(_on_kiosk_wifi)

## 271: a console (Mgr) changed this arcade's Wi-Fi. Thicket-OS's helper joins it, and the console hears how it went.
func _on_kiosk_wifi(ssid:String, psk:String) -> void:
	if !ThicketOS.available():
		Service.report_wifi(ssid, "this machine isn't on Thicket-OS: set its Wi-Fi in its own settings")
		return
	ThicketOS.ask({"WIFI_SSID": ssid, "WIFI_PSK": psk}, func(err): Service.report_wifi(ssid, err))

func _on_password_text_submitted(_t:String) -> void:
	_login()

func _turn(rotation:String) -> void:
	%Status.text = "Turning…"
	ThicketOS.ask({"DISPLAY_ROTATION": rotation}, func(err): %Status.text = "Turned." if err == "" else "Couldn't turn it: " + err)

## Light or dark, kept on this machine.
func _on_look_chosen(mode:String) -> void:
	Look.save(mode)
	Look.apply(get_tree().root)

func _on_start_over_pressed() -> void:
	%Confirm.visible = true
	%Status.text = "This retires the arcade: it leaves %s and goes back to first-time setup. Press Retire to go on." % company.get("company_name", "the company")

## 0.4.5 (407): the way back for someone's own computer that was set to be an arcade. An arcade never offers it.
func _on_desktop_pressed() -> void:
	AppMode.save(AppMode.DESKTOP)
	OS.set_restart_on_exit(true)
	get_tree().quit()

func show_panel() -> void:
	visible = true
	%Desktop.visible = !AppMode.thicket_os() and !Service.on_arcade()
	%LoginBox.visible = true
	%InfoBox.visible = false
	%Confirm.visible = false
	%Status.text = ""
	%Password.text = ""
	%Username.grab_focus.call_deferred()

func hide_panel() -> void:
	visible = false
	if _asked:
		_asked = false
		Service.account_logout()

func _login() -> void:
	%Status.text = "Checking…"
	_asked = true
	Service.account_login(%Username.text, %Password.text)

func _on_auth(type, data) -> void:
	if !visible or !_asked:
		return
	match type:
		"login":
			Service.request_claim_info()
		"auth_error":
			%Status.text = str(data)

func _on_from_peer(_id, type, data) -> void:
	if !visible or !_asked:
		return
	match type:
		"claim_info":
			claim = data
			if str(claim.get("company", "")) == "":
				%Status.text = "This arcade isn't claimed: first-time setup claims it."
				return
			Service.request_companies()
		"companies":
			var mine = data.filter(func(c): return str(c.uuid) == str(claim.company))
			if mine.is_empty():
				%Status.text = "That account isn't in the company that owns this arcade."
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
				%Status.text = "Only the company's owner or an admin can see this."
		"locations":
			for l in data.locations:
				if str(l.uuid) == str(claim.location):
					location_name = str(l.location_name)
			_show_details()
		"arcade_retired":
			if str(data.rdns) == str(claim.get("rdns", "")):
				%Status.text = "Retired. First-time setup starts again."
				get_tree().create_timer(2.0).timeout.connect(func():
					hide_panel()
					Service.get_system_config())  # setup shows itself again for an unowned arcade

func _allowed() -> void:
	%LoginBox.visible = false
	%InfoBox.visible = true
	%StartOver.visible = is_owner
	%Status.text = "" if is_owner else "To start over, the company's owner can do it here, or an admin can retire this arcade in Mgr."
	location_name = ""
	_show_details()
	Service.request_locations(int(company.id))

## The details shown, from claim_info, the company and Thicket-OS's own files.
func _show_details() -> void:
	%Details.text = details_text(claim, str(company.get("company_name", "")), location_name, ThicketOS.addresses(),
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
	%Confirm.visible = false
	%Status.text = "Retiring…"
	Service.arcade_retire_here()

func _on_network_info(type, info) -> void:
	if visible and _asked and type == "error" and info is Dictionary and str(info.get("kind", "")) in ["system.retire", "system.claim_info", "company.list", "company.members"]:
		%Status.text = "Couldn't: " + str(info.get("error", ""))
