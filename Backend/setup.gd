extends CanvasLayer

## First-boot setup, shown while this device has no owner. Someone at the machine logs in through the
## Thicket service and claims it for a company and location, or types a claim code, and the network settings are
## saved as the device settings. Companies and locations are made on the Dashboard.
##
## On Thicket-OS (0.4.0) the steps also change the machine itself, through Thicket-OS's settings helper: how the
## screen is turned (Screen, 215), the Wi-Fi it joins (Network, 214) and the server it links to (Server, 213).

const ThicketOS = preload("res://Backend/thicket_os.gd")
const ServerAddress = preload("res://addons/thicket_sdk/network/server_address.gd")
## How long to wait for the service to link to a new server.
const LINK_WAIT = 90.0
## The width text wraps at in a step: a wrapped label measured before it has a width is as tall as its letters.
const TEXT_WIDTH = 360
## Where a tarball or package install keeps the service's config.
const SERVICE_CONFIG = "/etc/thicket/thicket.config"

@onready var panels = [$Welcomne, $Network, $Owner, $Device]
@onready var connection = $Network/VBoxContainer/settingContainer/Connection
@onready var connection_type = $Network/VBoxContainer/settingContainer/ConnectionType
@onready var owner_form = $Owner/VBoxContainer/VBoxContainer
var logged_in := false
var on_os := false  # Thicket-OS, with its settings helper
var place := PanelContainer.new()
var place_info := Label.new()
var company_pick := OptionButton.new()
var location_pick := OptionButton.new()
var companies:Array = []
var locations:Array = []
var screen:PanelContainer
var screen_info := Label.new()
var server:PanelContainer
var server_rhema := CheckBox.new()
var server_own := CheckBox.new()
var server_address := LineEdit.new()
var server_info := Label.new()
var server_next:Button
var network_info := Label.new()
var code_entry := LineEdit.new()
var code_info := Label.new()
var claim_info:Dictionary = {}  # system.claim_info, once asked
var _linking := {}  # the server being linked to: {host, port, fingerprint, until}

func _ready() -> void:
	on_os = ThicketOS.available()
	owner_form.get_node("Passphrase/entry").secret = true
	var welcome = $Welcomne/VBoxContainer/RichTextLabel
	welcome.fit_content = false  # measured before it has a width, it grew the panel off the screen
	welcome.custom_minimum_size = Vector2(TEXT_WIDTH, 200)
	for l in [screen_info, server_info, network_info, code_info, place_info]:
		l.custom_minimum_size.x = TEXT_WIDTH
	connection_type.get_node("WifiOpts/WifiPassword/Password").secret = true
	_build_screen()
	_build_server()
	_build_place()
	_build_code()
	_show(null)
	network_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	$Network/VBoxContainer.add_child(network_info)
	$Network/VBoxContainer.move_child(network_info, $Network/VBoxContainer/Control.get_index())
	$Welcomne/VBoxContainer/Control/Welcome.pressed.connect(func(): _show(screen if on_os else $Network))
	$Network/VBoxContainer/Control/Next.pressed.connect(_on_network_next)
	$Network/VBoxContainer/Control/Cancel.pressed.connect(_show.bind(null))
	owner_form.get_node("HBoxContainer/Button").pressed.connect(_on_connect_pressed)
	$Owner/VBoxContainer/Control/Back.pressed.connect(_show.bind(server))
	$Owner/VBoxContainer/Control/Continue.pressed.connect(func():
		if logged_in:
			_show(place)
			Service.request_companies())
	$Device/VBoxContainer/Control/Back.pressed.connect(_show.bind(place))
	$Device/VBoxContainer/Control/Finish.pressed.connect(_on_finish_pressed)
	Service.from_peer.connect(_on_from_peer)
	Service.auth.connect(_on_auth)
	Service.network_info.connect(_on_network_info)

## A step's panel, like the scene's, with a title. Returns [panel, its box].
func _step(title_text:String, before:Node) -> Array:
	var p = PanelContainer.new()
	p.name = title_text
	add_child(p)
	panels.insert(panels.find(before), p)
	p.custom_minimum_size = Vector2(400, 600)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.add_theme_stylebox_override("panel", $Network.get_theme_stylebox("panel"))
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	p.add_child(box)
	var title = Label.new()
	title.text = title_text
	title.uppercase = true
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	box.add_child(title)
	box.add_child(HSeparator.new())
	return [p, box]

## Back and a next button at the foot of a step. Returns the next button.
static func _buttons(box:Container, back:Callable, next_text:String, next:Callable) -> Button:
	var gap = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gap)
	var row = HBoxContainer.new()
	box.add_child(row)
	var b = Button.new()
	b.text = "Back"
	b.pressed.connect(back)
	row.add_child(b)
	var fill = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fill)
	var n = Button.new()
	n.text = next_text
	n.pressed.connect(next)
	row.add_child(n)
	return n

static func _wrapped(text:String = "") -> Label:
	var l = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = TEXT_WIDTH
	return l

## Screen (215, Thicket-OS only): how the screen is mounted. It turns at once, so the rest of setup is upright.
func _build_screen() -> void:
	var made = _step("Screen", $Network)
	screen = made[0]
	var box = made[1]
	box.add_child(_wrapped("How is this screen mounted?"))
	for r in ThicketOS.ROTATIONS:
		var b = Button.new()
		b.name = r
		b.text = ThicketOS.ROTATIONS[r]
		b.pressed.connect(_turn.bind(r))
		box.add_child(b)
	screen_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(screen_info)
	_buttons(box, _show.bind($Welcomne), "Next", _show.bind($Network))

func _turn(rotation:String) -> void:
	screen_info.text = "Turning…"
	ThicketOS.ask({"DISPLAY_ROTATION": rotation}, func(err):
		screen_info.text = ("Turned: %s." % ThicketOS.ROTATIONS[rotation]) if err == "" else "Couldn't turn it: " + err)

## Network's Next: on Thicket-OS, Wi-Fi is joined now (214), and Next waits to say whether it worked.
func _on_network_next() -> void:
	var ssid = connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text.strip_edges()
	if !on_os or !connection_type.get_node("wifi").button_pressed or ssid == "":
		_to_server()
		return
	network_info.text = "Joining %s…" % ssid
	var psk = connection_type.get_node("WifiOpts/WifiPassword/Password").text
	ThicketOS.ask({"WIFI_SSID": ssid, "WIFI_PSK": psk}, func(err):
		if err == "":
			network_info.text = "Connected to %s." % ssid
			_to_server()
		else:
			network_info.text = "Couldn't join %s: %s" % [ssid, err])

## Server (213): Rhema Games' network, or the company's own server.
func _build_server() -> void:
	var made = _step("Server", $Owner)
	server = made[0]
	var box = made[1]
	box.add_child(_wrapped("Which network does this arcade join?"))
	var group = ButtonGroup.new()
	server_rhema.text = "Rhema Games' network"
	server_own.text = "Our own server"
	for c in [server_rhema, server_own]:
		c.button_group = group
		box.add_child(c)
	server_rhema.button_pressed = true
	server_address.placeholder_text = "host:port#fingerprint"
	server_address.editable = false
	server_own.toggled.connect(func(on): server_address.editable = on)
	box.add_child(server_address)
	server_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(server_info)
	server_next = _buttons(box, _show.bind($Network), "Next", _on_server_next)

func _to_server() -> void:
	server_info.text = ""
	_show(server)
	Service.request_claim_info()

## The server the Server step asks for: {host, port, fingerprint}, host "" for Rhema Games' network; {} if the
## address isn't valid.
func wanted_server() -> Dictionary:
	if server_rhema.button_pressed:
		return {"host": "", "port": 63000, "fingerprint": ""}
	return ServerAddress.parse(server_address.text)

## True if a and b ({host, port, fingerprint}) are the same server. Every Rhema Games one (host "") is.
static func same_server(a:Dictionary, b:Dictionary) -> bool:
	var host = str(a.get("host", ""))
	return host == str(b.get("host", "")) and (host == "" or (int(a.get("port", 0)) == int(b.get("port", 0))
		and str(a.get("fingerprint", "")).to_lower() == str(b.get("fingerprint", "")).to_lower()))

## What to do as root where there's no helper (a tarball or package install keeps its config).
static func manual_change(want:Dictionary) -> String:
	return "Set these under [Network] in %s as root, then restart it (sudo systemctl restart thicket-service):\nSERVER_HOST=\"%s\"\nSERVER_PORT=%d\nSERVER_FINGERPRINT=\"%s\"" % [
		SERVICE_CONFIG, want.host, want.port, want.fingerprint]

func _on_server_next() -> void:
	var want = wanted_server()
	if want.is_empty():
		server_info.text = "That should look like thicket.example.com:63000#fingerprint (64 hex digits)."
		return
	if same_server(want, claim_info.get("server", {})):
		_show($Owner)
		return
	if !on_os:
		server_info.text = "This arcade can't change its own server. " + manual_change(want)
		return
	server_info.text = "Changing the server…"
	server_next.disabled = true
	ThicketOS.ask({"SERVER_HOST": want.host, "SERVER_PORT": str(want.port), "SERVER_FINGERPRINT": want.fingerprint}, func(err):
		if err != "":
			server_next.disabled = false
			server_info.text = "Couldn't change it: " + err
			return
		server_info.text = "Linking to %s…" % ("Rhema Games' network" if want.host == "" else want.host)
		_linking = want.duplicate()
		_linking.until = Time.get_ticks_msec() + int(LINK_WAIT * 1000)
		_poll_link())

## After a new server: the service restarts and links again; asks until it has.
func _poll_link() -> void:
	if _linking.is_empty():
		return
	if Time.get_ticks_msec() > _linking.until:
		server_next.disabled = false
		server_info.text = "Saved, but it hasn't linked yet. Check the address and fingerprint, or press Next to go on."
		claim_info.server = {"host": _linking.host, "port": _linking.port, "fingerprint": _linking.fingerprint}
		_linking = {}
		return
	Service.request_claim_info()
	get_tree().create_timer(2.0).timeout.connect(_poll_link)

## The company and location panel.
func _build_place() -> void:
	add_child(place)
	panels.insert(panels.find($Device), place)
	place.custom_minimum_size = Vector2(480, 0)
	place.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	place.grow_horizontal = Control.GROW_DIRECTION_BOTH
	place.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box = VBoxContainer.new()
	place.add_child(box)
	var title = Label.new()
	title.text = "Who owns this machine?"
	box.add_child(title)
	box.add_child(company_pick)
	box.add_child(location_pick)
	place_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(place_info)
	var buttons = HBoxContainer.new()
	box.add_child(buttons)
	var back = Button.new()
	back.text = "Back"
	back.pressed.connect(_show.bind($Owner))
	buttons.add_child(back)
	var next = Button.new()
	next.text = "Continue"
	next.pressed.connect(func():
		if location_pick.selected >= 0:
			_show($Device))
	buttons.add_child(next)
	company_pick.item_selected.connect(func(i): Service.request_locations(int(companies[i].id)))

## Owner (225): or a claim code from Mgr, which needs no login.
func _build_code() -> void:
	owner_form.add_child(HSeparator.new())
	owner_form.add_child(_wrapped("Have a claim code?"))
	var row = HBoxContainer.new()
	owner_form.add_child(row)
	code_entry.placeholder_text = "thicket-claim-code:…"
	code_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(code_entry)
	var claim = Button.new()
	claim.text = "Claim"
	claim.pressed.connect(func():
		code_info.text = "Claiming…"
		Service.arcade_claim_code(code_entry.text))
	row.add_child(claim)
	code_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	owner_form.add_child(code_info)

func _show(panel) -> void:
	visible = panel != null  # the layer itself: loading.tscn starts it hidden (233)
	for p in panels:
		p.visible = p == panel
	if panel:  # back to its own size, centred: a step that grew once (text laid out before it had a width) stays on screen
		panel.reset_size()
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

func _showing() -> bool:
	return panels.any(func(p): return p.visible)

func _on_from_peer(_id, type, data) -> void:
	match type:
		"hello":
			Service.get_system_config()
			Service.request_claim_info()
		"system_config":
			if str(data.get("owner_id", "")) != "":
				return
			if _showing():  # the service came back mid-setup (a new server restarts it): stay on this step
				return
			connection.get_node("local").button_pressed = data.get("network_local", false)
			connection.get_node("internet").button_pressed = data.get("network_internet", false)
			connection_type.get_node("wifi").button_pressed = data.get("network_wireless", false)
			connection_type.get_node("wired").button_pressed = data.get("network_wired", false)
			connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text = str(data.get("network_ssid", ""))
			_show($Welcomne)
			_code_refused()
		"claim_info":
			claim_info = data
			_fill_server(data.get("server", {}))
			if !_linking.is_empty():
				var s = data.get("server", {})
				if str(s.get("host", "")) == _linking.host and str(s.get("linked", "")) != "":
					_linking = {}
					server_next.disabled = false
					server_info.text = "Linked to %s." % s.linked
					_show($Owner)
			_code_refused()
		"system_config_saved":
			_show(null)
		"companies":
			companies = data
			company_pick.clear()
			location_pick.clear()
			for c in companies:
				company_pick.add_item(str(c.company_name))
			place_info.text = "Create your company on the Dashboard first, then come back." if companies.is_empty() else ""
			if !companies.is_empty():
				Service.request_locations(int(companies[company_pick.selected].id))
		"locations":
			locations = data.locations
			location_pick.clear()
			for l in locations:
				location_pick.add_item(str(l.location_name))
			place_info.text = "Add a location on the Dashboard first, then come back." if locations.is_empty() else ""
		"arcade_claimed":
			code_info.text = ""
			if logged_in:  # saving the device settings needs the login that claimed it
				Service.set_system_config(_network_settings())
			else:  # a claim code: the claim made its signer the owner, so setup is done
				_show(null)

## The Server step starts from the server the service is set to (not while someone is on it).
func _fill_server(s) -> void:
	if !(s is Dictionary) or s.is_empty() or server.visible:
		return
	var own = str(s.get("host", "")) != ""
	server_own.button_pressed = own
	server_rhema.button_pressed = !own
	server_address.text = ServerAddress.text(str(s.host), int(s.port), str(s.fingerprint)) if own else ""

## The installer's claim code was refused: setup opens on Owner and says why.
func _code_refused() -> void:
	var err = str(claim_info.get("code_error", ""))
	if err == "" or str(claim_info.get("company", "")) != "" or !$Welcomne.visible:
		return
	code_info.text = "The claim code from the installer wasn't taken: %s. Log in to claim this machine, or type another code." % err
	_show($Owner)

func _on_network_info(type, info) -> void:
	if type == "error" and info is Dictionary and info.get("kind") == "system.claim" and $Owner.visible:
		code_info.text = "Couldn't claim it: " + str(info.get("error", ""))

func _on_connect_pressed() -> void:
	owner_form.get_node("info").text = "checking"
	Service.account_login(owner_form.get_node("Username/entry").text, owner_form.get_node("Passphrase/entry").text)

func _on_auth(type, data) -> void:
	match type:
		"login":
			logged_in = true
			owner_form.get_node("info").text = "Connected as " + Service.network_data.username
		"auth_error":
			logged_in = false
			owner_form.get_node("info").text = str(data)
		"logout":
			logged_in = false

func _on_finish_pressed() -> void:
	Service.arcade_claim(companies[company_pick.selected].uuid, locations[location_pick.selected].uuid)

func _network_settings() -> Dictionary:
	return {
		"network_local": connection.get_node("local").button_pressed,
		"network_internet": connection.get_node("internet").button_pressed,
		"network_wireless": connection_type.get_node("wifi").button_pressed,
		"network_wired": connection_type.get_node("wired").button_pressed,
		"network_ssid": connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text,
		"network_password": connection_type.get_node("WifiOpts/WifiPassword/Password").text}
