extends CanvasLayer

## First-boot setup, shown while this device has no owner. Someone at the machine logs in through the
## Thicket service and claims it for a company and location, or types a claim code, and the network settings are
## saved as the device settings. Companies and locations are made on the Dashboard.
##
## On Thicket-OS (0.4.0) the steps also change the machine itself, through Thicket-OS's settings helper: how the
## screen is turned (Screen, 215), the Wi-Fi it joins (Network, 214) and the server it links to (Server, 213).
##
## The claim code can come from a file on a USB stick (Choose file…, 235). The Device step (237) shows what's about to
## be claimed and the machine's settings; its Claim asks for the password if the login's key isn't open, and shows
## why a claim fails. A new arcade is moved to a nearer node seconds after it links, so the Server step waits until
## the link is steady, and the company step says when its lists can't load (236).
##
## SSH (245b, Thicket-OS only): remote access for maintenance, which the installer no longer asks about. It takes
## only the keys given here (pasted, or read from a USB stick's authorized_keys and *.pub), and shows the machine's
## own host key to check the first login against.
##
## The Device step also names the arcade (243): consoles (Mgr) show its hostname in place of its id, and Thicket-OS
## names the machine after it.
##
## What the installer already set (242: settings.env's DISPLAY_ROTATION, WIFI_SSID and SERVER_HOST) isn't asked
## again: Welcome says what was set, and setup goes past those steps (the server's once its link is steady). Back
## still reaches them, to change one.

const ThicketOS = preload("res://Backend/thicket_os.gd")
const ServerAddress = preload("res://addons/thicket_sdk/network/server_address.gd")
## How long to wait for the service to link to a new server.
const LINK_WAIT = 90.0
## How many 2 s checks in a row the link must stay at the same node before the Owner step (236): a new arcade is moved
## to a nearer node seconds after it links.
const STEADY_CHECKS = 3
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
var _linking := {}  # the server being linked to: {host, port, fingerprint, until, seen, steady}
var _mounted := false  # MEDIA=mount asked (235)
var preset := {}  # settings.env when Welcome's button was pressed: what the install set (242)
var preset_info := Label.new()
var settings_path := ThicketOS.SETTINGS  # where preset comes from (a test points it elsewhere)
var _server_auto := true  # the Server step set at install goes by itself once; after that it's asked (242)
var place_retry := Button.new()
var place_next := Button.new()
var device_details := Label.new()
var device_status := Label.new()
var device_key := HBoxContainer.new()  # the password, when the claim needs the login's key (237)
var device_password := LineEdit.new()
var device_hostname := LineEdit.new()  # 243: what this arcade is called
var _claim_after_name := false  # Claim pressed: claim once the name is taken
var _claiming := false  # this setup's own claim (Claim on the Device step, or a claim code) is under way
var _claim_check := Timer.new()  # while setup shows: asks whether the arcade got claimed meanwhile
const CLAIM_CHECK_EVERY = 3.0
var finish:Button
var ssh:PanelContainer  # 245b
var ssh_allow := CheckBox.new()
var ssh_keys := TextEdit.new()
var ssh_info := Label.new()
var ssh_next:Button

func _ready() -> void:
	on_os = ThicketOS.available()
	owner_form.get_node("Passphrase/entry").secret = true
	var welcome = $Welcomne/VBoxContainer/RichTextLabel
	welcome.fit_content = false  # measured before it has a width, it grew the panel off the screen
	welcome.custom_minimum_size = Vector2(TEXT_WIDTH, 200)
	for l in [screen_info, server_info, network_info, code_info, place_info, device_details, device_status, ssh_info]:
		l.custom_minimum_size.x = TEXT_WIDTH
	connection_type.get_node("WifiOpts/WifiPassword/Password").secret = true
	_build_screen()
	_build_server()
	_build_ssh()
	_build_place()
	_build_code()
	_build_device()
	_show(null)
	network_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	$Network/VBoxContainer.add_child(network_info)
	$Network/VBoxContainer.move_child(network_info, $Network/VBoxContainer/Control.get_index())
	preset_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preset_info.custom_minimum_size.x = TEXT_WIDTH
	$Welcomne/VBoxContainer.add_child(preset_info)
	$Welcomne/VBoxContainer.move_child(preset_info, $Welcomne/VBoxContainer/Control.get_index())
	$Welcomne/VBoxContainer/Control/Welcome.pressed.connect(_after_welcome)
	$Network/VBoxContainer/Control/Next.pressed.connect(_on_network_next)
	$Network/VBoxContainer/Control/Cancel.pressed.connect(_show.bind(null))
	owner_form.get_node("HBoxContainer/Button").pressed.connect(_on_connect_pressed)
	$Owner/VBoxContainer/Control/Back.pressed.connect(func():
		if on_os:
			_show_ssh()
		else:
			_show(server))
	$Owner/VBoxContainer/Control/Continue.pressed.connect(func():
		if logged_in:
			_show(place)
			_load_companies())
	$Device/VBoxContainer/Control/Back.pressed.connect(_show.bind(place))
	Service.from_peer.connect(_on_from_peer)
	Service.auth.connect(_on_auth)
	Service.network_info.connect(_on_network_info)
	_claim_check.wait_time = CLAIM_CHECK_EVERY
	_claim_check.timeout.connect(func():
		if _showing():
			Service.request_claim_info())
	add_child(_claim_check)
	_claim_check.start()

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
	_buttons(box, _show.bind($Welcomne), "Next", _after_screen)

func _turn(rotation:String) -> void:
	screen_info.text = "Turning…"
	ThicketOS.ask({"DISPLAY_ROTATION": rotation}, func(err):
		screen_info.text = ("Turned: %s." % ThicketOS.ROTATIONS[rotation]) if err == "" else "Couldn't turn it: " + err)

## The steps the install already answered (242), of "screen", "network" and "server": from settings (settings.env;
## an install writes DISPLAY_ROTATION, WIFI_SSID, "" for a cable, and SERVER_HOST, "" for Rhema Games' network),
## skipped only on Thicket-OS. The network is skipped only while the service is linked through it.
static func skipped(settings:Dictionary, os:bool, linked:bool) -> Array:
	var out = []
	if !os:
		return out
	if settings.has("DISPLAY_ROTATION") and str(settings.DISPLAY_ROTATION) in ThicketOS.ROTATIONS:
		out.append("screen")
	if settings.has("WIFI_SSID") and linked:
		out.append("network")
	if settings.has("SERVER_HOST"):
		out.append("server")
	return out

## True if claim_info (system.claim_info) says the arcade is claimed and this setup didn't do it: the installer's
## claim code claimed it once it was online, after setup came up. Setup then ends, since it can't claim it again.
static func claimed_elsewhere(info:Dictionary, claiming:bool) -> bool:
	return str(info.get("company", "")) != "" and !claiming

## Welcome's line about what the install set (242), "" if nothing.
static func preset_text(settings:Dictionary, os:bool) -> String:
	if !os or !settings.has("INSTALLED"):
		return ""
	var parts = []
	if str(settings.get("DISPLAY_ROTATION", "")) in ThicketOS.ROTATIONS:
		parts.append("screen: " + ThicketOS.ROTATIONS[str(settings.DISPLAY_ROTATION)])
	if settings.has("WIFI_SSID"):
		parts.append(("Wi-Fi " + str(settings.WIFI_SSID)) if str(settings.WIFI_SSID) != "" else "a network cable")
	if settings.has("SERVER_HOST"):
		parts.append(("server " + str(settings.SERVER_HOST)) if str(settings.SERVER_HOST) != "" else "Rhema Games' network")
	if str(settings.get("HOSTNAME", "")) != "" and !(str(settings.HOSTNAME) in ThicketOS.GENERIC_HOSTNAMES):
		parts.insert(0, "name " + str(settings.HOSTNAME))  # 243
	if parts.is_empty():
		return ""
	return "Set when it was installed: %s. Setup goes past these; use Back to change one." % ", ".join(parts)

func _linked() -> bool:
	return str(claim_info.get("server", {}).get("linked", "")) != ""

func _after_welcome() -> void:
	preset = ThicketOS.settings(settings_path) if on_os else {}
	if on_os and !("screen" in skipped(preset, on_os, _linked())):
		_show(screen)
	else:
		_after_screen()

func _after_screen() -> void:
	var skip = skipped(preset, on_os, _linked())
	if "network" in skip:
		var ssid = str(preset.get("WIFI_SSID", ""))
		connection_type.get_node("wifi").button_pressed = ssid != ""
		connection_type.get_node("wired").button_pressed = ssid == ""
		connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text = ssid
		_to_server()
	else:
		if on_os and preset.has("WIFI_SSID") and str(preset.WIFI_SSID) != "":
			network_info.text = "The Wi-Fi set at install (%s) isn't linked to the server yet: check it, or choose another." % preset.WIFI_SSID
		_show($Network)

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
	_fill_server(claim_info.get("server", {}))
	_show(server)
	Service.request_claim_info()
	if _server_auto and "server" in skipped(preset, on_os, _linked()) and same_server(wanted_server(), claim_info.get("server", {})):
		# set at install (242): no question, only the wait for a steady link (236), then Owner
		_server_auto = false
		var want = wanted_server()
		server_info.text = "Set at install: %s. Linking…" % ("Rhema Games' network" if want.host == "" else want.host)
		server_next.disabled = true
		_linking = want.duplicate()
		_linking.until = Time.get_ticks_msec() + int(LINK_WAIT * 1000)
		_poll_link()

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
		_after_server()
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

## SSH (245b) on Thicket-OS, then Owner. Once it has keys (an unattended install's, or set here before) it's
## skipped, as other answered steps are (242); Back from Owner still reaches it.
func _after_server() -> void:
	if !on_os or !ThicketOS.keys().is_empty():
		_show($Owner)
		return
	_show_ssh()

func _show_ssh() -> void:
	var keys = ThicketOS.keys()
	ssh_allow.button_pressed = !keys.is_empty()
	ssh_keys.text = "\n".join(keys)
	ssh_info.text = ssh_text(keys, ThicketOS.host_key_fingerprint())
	_show(ssh)

func _build_ssh() -> void:
	var made = _step("SSH", $Owner)
	ssh = made[0]
	var box = made[1]
	box.add_child(_wrapped("Remote access (SSH) for maintenance, with keys only: no passwords. Leave it off if nobody needs it."))
	ssh_allow.text = "Allow SSH with these keys"
	box.add_child(ssh_allow)
	ssh_keys.placeholder_text = "Paste public keys here, one per line (ssh-ed25519 AAAA… name)"
	ssh_keys.custom_minimum_size = Vector2(TEXT_WIDTH, 140)
	ssh_keys.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	ssh_keys.text_changed.connect(func(): ssh_allow.button_pressed = ssh_keys.text.strip_edges() != "")
	box.add_child(ssh_keys)
	var from_stick = Button.new()
	from_stick.text = "Keys from a USB stick"
	from_stick.pressed.connect(_ssh_from_stick)
	box.add_child(from_stick)
	ssh_info.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY  # a fingerprint is one long word
	box.add_child(ssh_info)
	ssh_next = _buttons(box, _show.bind(server), "Next", _on_ssh_next)

## The SSH step's line: how it is now.
static func ssh_text(keys:Array, host_key:String) -> String:
	if keys.is_empty():
		return "SSH is off."
	return "SSH is on, for %d key%s.%s" % [keys.size(), "" if keys.size() == 1 else "s",
		("\nThis machine's host key: " + host_key) if host_key != "" else ""]

## The SSH keys in text: one per line, comments and blank lines left out. {keys} or {error} for the first bad line.
static func keys_from(text:String) -> Dictionary:
	var out = []
	for line in text.split("\n"):
		var l = line.strip_edges()
		if l == "" or l.begins_with("#"):
			continue
		if !ThicketOS.looks_like_key(l):
			return {"error": "That isn't an SSH public key: %s…" % l.left(30)}
		if !(l in out):
			out.append(l)
	return {"keys": out}

func _on_ssh_next() -> void:
	var got = keys_from(ssh_keys.text) if ssh_allow.button_pressed else {"keys": []}
	if got.has("error"):
		ssh_info.text = got.error
		return
	if ssh_allow.button_pressed and got.keys.is_empty():
		ssh_info.text = "Paste a key, or turn SSH off."
		return
	if got.keys == ThicketOS.keys():
		_show($Owner)
		return
	ssh_info.text = "Saving…"
	ssh_next.disabled = true
	ThicketOS.ask({"SSH_KEYS": "|".join(got.keys)}, func(err):
		ssh_next.disabled = false
		if err != "":
			ssh_info.text = "Couldn't change SSH: " + err
			return
		ssh_info.text = ssh_text(got.keys, ThicketOS.host_key_fingerprint())
		if got.keys.is_empty():
			_show($Owner)
		else:  # on: the host key stays shown until Next again, to note it
			ssh_keys.text = "\n".join(got.keys))

## Keys from USB sticks (mounted read-only, as for a claim code file): authorized_keys and *.pub at the top of each,
## and in a THICKET-AUTO folder there or one folder down.
func _ssh_from_stick() -> void:
	ssh_info.text = "Looking at the USB sticks…"
	var read = func():
		var found = ThicketOS.keys_on_media(ThicketOS.MEDIA)
		if found.is_empty():
			ssh_info.text = "No keys found: put authorized_keys or a .pub file at the top of the stick, plug it in, and try again."
			return
		var have = keys_from(ssh_keys.text).get("keys", [])
		for k in found:
			if !(k in have):
				have.append(k)
		ssh_keys.text = "\n".join(have)
		ssh_allow.button_pressed = true
		ssh_info.text = "Found %d key%s. Next turns SSH on for them." % [found.size(), "" if found.size() == 1 else "s"]
	if _mounted:
		read.call()
		return
	ThicketOS.ask({"MEDIA": "mount"}, func(err):
		if err != "":
			ssh_info.text = "Couldn't open the USB sticks: " + err
			return
		_mounted = true
		read.call())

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
	place_retry.text = "Try again"
	place_retry.visible = false
	place_retry.pressed.connect(_load_companies)
	buttons.add_child(place_retry)
	place_next.text = "Continue"
	place_next.pressed.connect(func():
		if company_pick.selected >= 0 and location_pick.selected >= 0:
			_show_device())
	buttons.add_child(place_next)
	company_pick.item_selected.connect(func(i):
		place_info.text = "Loading the locations…"
		Service.request_locations(int(companies[i].id)))

## The company step's lists, asked again (236): says so until they come, or why they didn't.
func _load_companies() -> void:
	place_retry.visible = false
	place_next.disabled = true
	company_pick.clear()
	location_pick.clear()
	place_info.text = "Loading your companies…"
	Service.request_companies()

## Owner (225): or a claim code from Mgr, which needs no login.
func _build_code() -> void:
	owner_form.add_child(HSeparator.new())
	owner_form.add_child(_wrapped("Have a claim code?"))
	var row = HBoxContainer.new()
	owner_form.add_child(row)
	code_entry.placeholder_text = "a claim code file, or the code"
	code_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(code_entry)
	var choose = Button.new()
	choose.text = "Choose file…"
	choose.pressed.connect(_choose_code)
	row.add_child(choose)
	var claim = Button.new()
	claim.text = "Claim"
	claim.pressed.connect(func():
		var got = ThicketOS.claim_code_from(code_entry.text)
		if got.has("error"):
			code_info.text = got.error
			return
		code_info.text = "Claiming…"
		_claiming = true
		Service.arcade_claim_code(got.code))
	row.add_child(claim)
	code_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	owner_form.add_child(code_info)

func _show(panel) -> void:
	visible = panel != null  # the layer itself: loading.tscn starts it hidden (233)
	if panel == null and _mounted:  # setup is over: the sticks go again (235)
		_mounted = false
		ThicketOS.ask({"MEDIA": "unmount"}, func(_err): pass)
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
				if _showing() and !_claiming:  # claimed meanwhile (the installer's claim code): setup is over
					_show(null)
				return
			if _showing():  # the service came back mid-setup (a new server restarts it): stay on this step
				return
			connection.get_node("local").button_pressed = data.get("network_local", false)
			connection.get_node("internet").button_pressed = data.get("network_internet", false)
			connection_type.get_node("wifi").button_pressed = data.get("network_wireless", false)
			connection_type.get_node("wired").button_pressed = data.get("network_wired", false)
			connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text = str(data.get("network_ssid", ""))
			preset_info.text = preset_text(ThicketOS.settings(settings_path), on_os)
			preset_info.visible = preset_info.text != ""
			_show($Welcomne)
			_code_refused()
		"claim_info":
			claim_info = data
			if _showing() and claimed_elsewhere(claim_info, _claiming):
				_show(null)  # the installer's claim code claimed it while setup was up: nothing left to ask
				return
			_fill_server(data.get("server", {}))
			if $Device.visible:
				device_details.text = device_text(_device_facts())
			if !_linking.is_empty():
				var s = data.get("server", {})
				if str(s.get("host", "")) == _linking.host and str(s.get("linked", "")) != "":
					# steady: the same node on STEADY_CHECKS checks in a row (a move to a nearer node comes first, 236)
					_linking.steady = _linking.get("steady", 0) + 1 if str(s.linked) == _linking.get("seen", "") else 1
					_linking.seen = str(s.linked)
					server_info.text = "Linked to %s. Making sure it stays…" % s.linked
					if _linking.steady >= STEADY_CHECKS:
						_linking = {}
						server_next.disabled = false
						server_info.text = "Linked to %s." % s.linked
						_after_server()
			_code_refused()
		"system_config_saved":
			_show(null)
		"companies":
			companies = data
			company_pick.clear()
			location_pick.clear()
			for c in companies:
				company_pick.add_item(str(c.company_name))
			place_info.text = "Create your company on the Dashboard first, then come back." if companies.is_empty() else "Loading the locations…"
			place_retry.visible = companies.is_empty()
			if !companies.is_empty():
				Service.request_locations(int(companies[company_pick.selected].id))
		"locations":
			locations = data.locations
			location_pick.clear()
			for l in locations:
				location_pick.add_item(str(l.location_name))
			place_info.text = "Add a location on the Dashboard first, then come back." if locations.is_empty() else ""
			place_retry.visible = locations.is_empty()
			place_next.disabled = locations.is_empty()
		"arcade_hostname":  # 243
			claim_info.hostname = str(data.get("hostname", ""))
			device_hostname.text = claim_info.hostname
			if _claim_after_name and $Device.visible:
				_claim_after_name = false
				_claim()
		"arcade_claimed":
			_claiming = false
			code_info.text = ""
			if logged_in:  # saving the device settings needs the login that claimed it
				device_status.text = "Claimed. Saving this machine's settings…"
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
	if type != "error" or !(info is Dictionary):
		return
	var kind = str(info.get("kind", ""))
	var err = str(info.get("error", ""))
	if kind == "system.claim":  # refused ("Already claimed" ends setup once claim_info says so)
		_claiming = false
		Service.request_claim_info()
	if kind == "system.claim" and $Owner.visible:
		code_info.text = "Couldn't claim it: " + err
	elif kind in ["company.list", "location.list"] and place.visible:  # 236: say why the lists are empty
		place_info.text = "Couldn't load your %s: %s" % ["companies" if kind == "company.list" else "locations", err]
		place_retry.visible = true
	elif kind == "system.hostname" and $Device.visible:  # 243
		_claim_after_name = false
		device_status.text = "Couldn't name it: " + err
		finish.disabled = false
	elif kind in ["system.claim", "system.set_config"] and $Device.visible:  # 237
		device_status.text = "Couldn't claim it: " + err
		finish.disabled = false

func _on_connect_pressed() -> void:
	owner_form.get_node("info").text = "checking"
	Service.account_login(owner_form.get_node("Username/entry").text, owner_form.get_node("Passphrase/entry").text)

func _on_auth(type, data) -> void:
	match type:
		"login":
			logged_in = true
			owner_form.get_node("info").text = "Connected as " + Service.network_data.username
		"auth_error":
			if $Device.visible and device_key.visible:  # the password for the key was wrong: logged in still
				device_status.text = "That password didn't open your key: " + str(data)
				finish.disabled = false
				return
			logged_in = false
			owner_form.get_node("info").text = str(data)
		"key_needed":  # 237: the claim is signed with the login's key, which a resumed login hasn't opened
			if $Device.visible:
				device_key.visible = true
				device_status.text = "Type your password to sign the claim."
				device_password.grab_focus()
		"key_unlocked":
			device_key.visible = false
			device_password.text = ""
			device_status.text = "Claiming…"
		"logout":
			logged_in = false

## The Device step (237): what this machine is, what it's about to be claimed for, and Claim.
func _build_device() -> void:
	var box = $Device/VBoxContainer/VBoxContainer
	var name_row = HBoxContainer.new()  # 243
	var name_label = Label.new()
	name_label.text = "Name"
	name_row.add_child(name_label)
	device_hostname.placeholder_text = "e.g. lobby-left"
	device_hostname.max_length = 63
	device_hostname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	device_hostname.tooltip_text = "What consoles call this arcade: a-z, 0-9 and -"
	name_row.add_child(device_hostname)
	box.add_child(name_row)
	device_details.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY  # an arcade id or fingerprint is one long word
	box.add_child(device_details)
	device_password.secret = true
	device_password.placeholder_text = "your password"
	device_password.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	device_password.text_submitted.connect(func(_t): _unlock())
	device_key.add_child(device_password)
	var unlock = Button.new()
	unlock.text = "Sign"
	unlock.pressed.connect(_unlock)
	device_key.add_child(unlock)
	device_key.visible = false
	box.add_child(device_key)
	device_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(device_status)
	finish = $Device/VBoxContainer/Control/Finish
	finish.text = "Claim this machine"
	finish.pressed.connect(_on_finish_pressed)

func _show_device() -> void:
	if device_hostname.text == "":
		device_hostname.text = suggested_hostname(claim_info, ThicketOS.machine_hostname())
	device_status.text = ""
	device_key.visible = false
	finish.disabled = false
	device_details.text = device_text(_device_facts())
	_show($Device)
	Service.request_claim_info()  # the server and link, fresh

## The name the Device step offers (243): the arcade's own, or the machine's unless it's a generic one, or "".
static func suggested_hostname(info:Dictionary, machine:String) -> String:
	var h = str(info.get("hostname", ""))
	if h != "":
		return h
	var valid = RegEx.create_from_string("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$").search(machine) != null
	return machine if valid and !(machine in ThicketOS.GENERIC_HOSTNAMES) else ""

## What the Device step shows, from setup's answers and the machine.
func _device_facts() -> Dictionary:
	var os = ThicketOS.settings() if on_os else {}
	var wifi = connection_type.get_node("wifi").button_pressed
	return {
		"company": str(companies[company_pick.selected].company_name) if company_pick.selected >= 0 and company_pick.selected < companies.size() else "",
		"location": str(locations[location_pick.selected].location_name) if location_pick.selected >= 0 and location_pick.selected < locations.size() else "",
		"owner": str(Service.network_data.get("username", "")),
		"hostname": str(claim_info.get("hostname", "")),
		"arcade": str(claim_info.get("rdns", "")),
		"server": claim_info.get("server", {}),
		"network": ("Wi-Fi " + connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text.strip_edges()) if wifi else "Network cable",
		"addresses": ThicketOS.addresses(),
		"ssh": ThicketOS.ssh_on() if on_os else null,
		"screen": ThicketOS.ROTATIONS.get(str(os.get("DISPLAY_ROTATION", "normal")), "Landscape") if on_os else "",
		"system": "Thicket-OS" if on_os else OS.get_distribution_name(),
		"app": str(ProjectSettings.get_setting("application/config/version", "")),
		"service": str(Service.connection.get("version", "")),
	}

## The Device step's text for facts ([method _device_facts]).
static func device_text(f:Dictionary) -> String:
	var lines = ["Claim for: %s, at %s" % [f.get("company", "") if str(f.get("company", "")) != "" else "(no company picked)",
		f.get("location", "") if str(f.get("location", "")) != "" else "(no location picked)"]]
	if str(f.get("owner", "")) != "":
		lines.append("Claimed by: " + str(f.owner))
	lines.append("")
	if str(f.get("hostname", "")) != "":
		lines.append("Name: " + str(f.hostname))
	lines.append("Arcade: " + (str(f.arcade) if str(f.get("arcade", "")) != "" else "…"))
	var s = f.get("server", {})
	if s is Dictionary and !s.is_empty():
		lines.append("Server: " + ("Rhema Games' network" if str(s.get("host", "")) == "" else ServerAddress.text(str(s.host), int(s.port), "")))
		lines.append("Linked to: " + (str(s.linked) if str(s.get("linked", "")) != "" else "not linked now"))
	lines.append("Network: " + str(f.get("network", "")))
	var a = Array(f.get("addresses", PackedStringArray()))
	var v4 = a.filter(func(x): return !str(x).contains(":"))  # IPv4 first: the ones someone types into SSH
	lines.append("Addresses: " + (", ".join(v4 if !v4.is_empty() else a) if !a.is_empty() else "none"))
	if f.get("ssh") != null:
		lines.append("SSH: " + ("on" if f.ssh else "off (no keys)"))
	if str(f.get("screen", "")) != "":
		lines.append("Screen: " + str(f.screen))
	lines.append("System: " + str(f.get("system", "")))
	lines.append("Thicket app %s, service %s" % [f.get("app", ""), f.get("service", "") if str(f.get("service", "")) != "" else "?"])
	return "\n".join(lines)

func _on_finish_pressed() -> void:
	if company_pick.selected < 0 or location_pick.selected < 0 or company_pick.selected >= companies.size() or location_pick.selected >= locations.size():
		device_status.text = "Pick a company and a location first (Back)."
		return
	var n = device_hostname.text.strip_edges().to_lower()
	if n != "" and !Service.valid_hostname(n):
		device_status.text = "A name is 1 to 63 of a-z, 0-9 and -, not starting or ending with -."
		return
	finish.disabled = true
	if n != "" and n != str(claim_info.get("hostname", "")):  # 243: named first, then claimed
		device_status.text = "Naming it %s…" % n
		_claim_after_name = true
		Service.set_arcade_hostname(n)
		return
	_claim()

func _claim() -> void:
	_claiming = true
	device_status.text = "Claiming…"
	Service.arcade_claim(companies[company_pick.selected].uuid, locations[location_pick.selected].uuid)

func _unlock() -> void:
	if device_password.text == "":
		return
	device_status.text = "Opening your key…"
	Service.unlock_key(device_password.text)

## Choose file… (235): on Thicket-OS the USB sticks are mounted read-only first; a file dialog puts the path in the entry.
func _choose_code() -> void:
	if on_os and !_mounted:
		code_info.text = "Looking at the USB sticks…"
		ThicketOS.ask({"MEDIA": "mount"}, func(err):
			if err != "":
				code_info.text = "Couldn't open the USB sticks: " + err
				return
			_mounted = true
			code_info.text = ""
			_open_code_dialog())
		return
	_open_code_dialog()

func _open_code_dialog() -> void:
	var d = FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	d.title = "The claim code file (claim-1.code, in the THICKET-AUTO folder)"
	d.filters = PackedStringArray(["*.code ; Claim codes", "* ; Any file"])
	d.current_dir = ThicketOS.MEDIA if on_os else _media_dir()
	d.file_selected.connect(func(path):
		code_entry.text = path
		code_info.text = "Press Claim to claim this machine with it."
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered_ratio(0.8)
	if on_os and DirAccess.get_directories_at(ThicketOS.MEDIA).is_empty():
		code_info.text = "No USB stick found: plug one in and press Choose file… again."

## Where USB sticks show up off Thicket-OS (a desktop mounts them under /run/media or /media).
static func _media_dir() -> String:
	var user = OS.get_environment("USER")
	for d in ["/run/media/" + user, "/media/" + user, "/media", OS.get_environment("HOME")]:
		if d != "" and DirAccess.dir_exists_absolute(d):
			return d
	return "/"

func _network_settings() -> Dictionary:
	return {
		"network_local": connection.get_node("local").button_pressed,
		"network_internet": connection.get_node("internet").button_pressed,
		"network_wireless": connection_type.get_node("wifi").button_pressed,
		"network_wired": connection_type.get_node("wired").button_pressed,
		"network_ssid": connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text,
		"network_password": connection_type.get_node("WifiOpts/WifiPassword/Password").text}
