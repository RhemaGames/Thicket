extends SceneTree
## 0.4.0 (215): the arcade's screens on a portrait screen (800x1280) and, to compare, landscape (1280x800). Each is
## drawn in an offscreen viewport of that size and saved as a PNG, for a person to look over; it also checks that
## no step's panel runs off the screen, and that an unclaimed arcade shows setup by itself. Needs a display (it renders), not a Thicket service:
##   tests/portrait.sh [OUT]   (OUT: ~/Videos/thicket-portrait-<date>)
var fails = 0
func ok(what, cond, detail = ""):
	print("%s  %s  %s" % ["PASS" if cond else "FAIL", what, str(detail)])
	if !cond: fails += 1

var out := ""

func _init():
	await process_frame
	out = OS.get_environment("OUT")
	DirAccess.make_dir_recursive_absolute(out)
	for size in [Vector2i(800, 1280), Vector2i(1280, 800)]:
		await _screens(size)
	print("SUMMARY  portrait %d failed" % fails)
	quit(1 if fails > 0 else 0)

func _screens(size:Vector2i) -> void:
	var tag = "portrait" if size.y > size.x else "landscape"
	var vp = SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var scene = load("res://BG/loading.tscn").instantiate()
	vp.add_child(scene)
	await create_timer(1.0).timeout
	var setup = scene.get_node("Setup")
	if tag == "portrait":  # 233: an unclaimed arcade's setup shows by itself (the layer starts hidden in loading.tscn)
		ok("setup is hidden until the service answers", !setup.visible)
		root.get_node("Service").from_peer.emit(0, "system_config", {"owner_id": ""})
		await create_timer(0.3).timeout
		ok("an unclaimed arcade shows setup's Welcome step", setup.visible and setup.get_node("Welcomne").is_visible_in_tree())
		await _shot(vp, "portrait-setup-unclaimed")
		root.get_node("Service").from_peer.emit(0, "system_config_saved", {})
		await create_timer(0.1).timeout
		ok("setup hides again once it's saved", !setup.visible)
	for p in setup.panels:
		setup._show(p)
		await create_timer(0.3).timeout
		await _shot(vp, "%s-setup-%s" % [tag, str(p.name).to_lower()])
		var r = p.get_global_rect()
		ok("%s: setup step %s fits the screen" % [tag, p.name], r.position.x >= 0 and r.position.y >= 0 and r.end.x <= size.x and r.end.y <= size.y, r)
	if tag == "portrait":
		await _setup_fixes(setup, vp, size)
		await _install_sync(setup, vp)
		await _hostname_step(setup, vp)
		await _ssh_step(setup, vp)
		await _claimed_meanwhile(setup)
	setup._show(null)
	var list = scene.get_node("GameList")
	list.games = [{"name": "Space Duel", "config": {}}, {"name": "Rhythm Racer", "config": {}}, {"name": "Maker", "config": {}},
		{"name": "Reader", "config": {}}, {"name": "Chat", "config": {}}]
	list.visible = true
	list._build()
	for c in list.buy_list.get_children():
		c.queue_free()
	for t in ["30 minutes play  $3.00", "1 hour play  $5.00"]:
		var b = Button.new()
		b.text = t
		list.buy_list.add_child(b)
	await create_timer(0.3).timeout
	await _shot(vp, "%s-games-and-buy-play-time" % tag)
	ok("%s: This machine is next to Buy play time" % tag, list.machine_button.get_global_rect().end.x <= size.x)
	var panel = load("res://addons/thicket_sdk/UI/checkout_panel.gd").new()
	panel.order = {"order_id": "o1", "url": "https://checkout.stripe.com/c/pay/cs_test_portrait", "expires_at": int(Time.get_unix_time_from_system()) + 900}
	panel.caption = "30 minutes play: $3.00"
	panel.can_open = false
	list.add_child(panel)
	await create_timer(0.5).timeout
	await _shot(vp, "%s-buy-play-time-qr" % tag)
	panel.queue_free()
	list.visible = false
	var m = scene.get_node("Machine")
	m.show_panel()
	await create_timer(0.3).timeout
	await _shot(vp, "%s-this-machine-login" % tag)
	m.claim = {"rdns": "com.rhemagames.thicket-arcade.0123456789abcdef", "company": "c", "location": "l",
		"server": {"host": "thicket.example.com", "port": 63000, "fingerprint": "ab".repeat(32), "linked": "thicket.example.com:63000"}}
	m.company = {"company_name": "Examples Co", "id": 1}
	m.location_name = "Examples Arcade"
	m.is_owner = true
	m.login_box.visible = false
	m.info_box.visible = true
	m.start_over.visible = true
	m.details.text = m.details_text(m.claim, "Examples Co", "Examples Arcade", PackedStringArray(["192.168.1.20"]), true)
	await create_timer(0.3).timeout
	await _shot(vp, "%s-this-machine" % tag)
	var mr = m.get_child(0).get_global_rect()
	ok("%s: This machine fits the screen" % tag, mr.position.x >= 0 and mr.position.y >= 0 and mr.end.x <= size.x and mr.end.y <= size.y, mr)
	m.hide_panel()
	vp.queue_free()
	await process_frame

## 235-237: the claim code from a file, the company step's errors, and the Device step's details and Claim.
func _setup_fixes(setup, vp:SubViewport, size:Vector2i) -> void:
	var svc = root.get_node("Service")
	var OSH = load("res://Backend/thicket_os.gd")
	var f = FileAccess.open("user://claim-1.code", FileAccess.WRITE)
	f.store_string("thicket-claim-code:dGVzdA==\r\n")
	f.close()
	var path = ProjectSettings.globalize_path("user://claim-1.code")
	ok("235: a claim code file's path gives its code", OSH.claim_code_from(path) == {"code": "thicket-claim-code:dGVzdA=="}, OSH.claim_code_from(path))
	ok("235: a pasted code is taken as it is", OSH.claim_code_from(" thicket-claim-code:dGVzdA== ") == {"code": "thicket-claim-code:dGVzdA=="})
	ok("235: a path that isn't there says so", OSH.claim_code_from("/nonexistent/claim-1.code").get("error", "").begins_with("There's no file"))
	ok("235: Choose file… is next to the code", setup.owner_form.find_child("*", true, false) != null and setup.code_entry.get_parent().get_children().any(func(c): return c is Button and c.text == "Choose file…"))

	setup._show(setup.place)
	setup._load_companies()
	# here no service answers, so the request fails at once and says so; on an arcade it says "Loading…" until then
	ok("236: the company step says it's loading, or why not", (setup.place_info.text == "Loading your companies…"
		or setup.place_info.text.begins_with("Couldn't load your companies: ")) and setup.place_next.disabled, setup.place_info.text)
	svc.network_info.emit("error", {"kind": "company.list", "error": "Server unreachable"})
	ok("236: ...and why the lists are empty, with Try again", setup.place_info.text == "Couldn't load your companies: Server unreachable" and setup.place_retry.visible, setup.place_info.text)
	svc.from_peer.emit(1, "companies", [{"company_name": "Examples Co", "id": 1, "uuid": "c1"}])
	svc.from_peer.emit(1, "locations", {"company_id": 1, "locations": [{"location_name": "Home Server", "uuid": "l1"}]})
	ok("236: the lists fill, and Continue works", setup.company_pick.item_count == 1 and setup.location_pick.item_count == 1 and !setup.place_next.disabled and !setup.place_retry.visible)

	setup.claim_info = {"rdns": "com.rhemagames.thicket-arcade.38e6d9f2c9d939be81d8143f6b5464d4",
		"server": {"host": "", "port": 63000, "fingerprint": "", "linked": "192.168.1.88:63000"}}
	setup.place_next.pressed.emit()
	await create_timer(0.3).timeout
	ok("237: Continue opens the Device step", setup.get_node("Device").visible)
	var t = setup.device_details.text
	ok("237: it shows the company, location, arcade and server", t.contains("Claim for: Examples Co, at Home Server") and t.contains("Arcade: com.rhemagames.thicket-arcade.38e6")
		and t.contains("Server: Rhema Games' network") and t.contains("Linked to: 192.168.1.88:63000") and t.contains("Network: ") and t.contains("Thicket app "), t)
	ok("237: the button says what it does", setup.finish.text == "Claim this machine")
	await _shot(vp, "portrait-setup-device-details")
	var r = setup.get_node("Device").get_global_rect()
	ok("237: the Device step fits the screen", r.position.x >= 0 and r.position.y >= 0 and r.end.x <= size.x and r.end.y <= size.y, r)
	svc.auth.emit("key_needed", {})
	ok("237: a claim that needs the key asks for the password", setup.device_key.visible and setup.device_status.text.contains("password"))
	await _shot(vp, "portrait-setup-device-password")
	svc.network_info.emit("error", {"kind": "system.claim", "error": "Not allowed"})
	ok("237: a refused claim says why, on the Device step", setup.device_status.text == "Couldn't claim it: Not allowed" and !setup.finish.disabled, setup.device_status.text)

## 242: what the installer set isn't asked again.
func _install_sync(setup, vp:SubViewport) -> void:
	var S = setup.get_script()
	var inst = {"DISPLAY_ROTATION": "right", "WIFI_SSID": "Arcade Wi-Fi", "SERVER_HOST": "", "INSTALLED": "1796300000"}
	ok("242: the install's screen, Wi-Fi and server are skipped while linked", S.skipped(inst, true, true) == ["screen", "network", "server"], S.skipped(inst, true, true))
	ok("242: ...but not the Wi-Fi while it isn't linked", S.skipped(inst, true, false) == ["screen", "server"])
	ok("242: ...and nothing off Thicket-OS, or on an older install", S.skipped(inst, false, true) == [] and S.skipped({}, true, true) == [])
	ok("242: Welcome says what the install set", S.preset_text(inst, true) == "Set when it was installed: screen: %s, Wi-Fi Arcade Wi-Fi, Rhema Games' network. Setup goes past these; use Back to change one." % load("res://Backend/thicket_os.gd").ROTATIONS.right, S.preset_text(inst, true))
	ok("242: ...a cable and an own server too", S.preset_text({"WIFI_SSID": "", "SERVER_HOST": "thicket.example.com", "INSTALLED": "1"}, true).contains("a network cable, server thicket.example.com"))
	var f = FileAccess.open("user://settings.env", FileAccess.WRITE)
	f.store_string("# test\nSERVER_HOST=\nSERVER_PORT=63000\nDISPLAY_ROTATION=right\nWIFI_SSID=Arcade Wi-Fi\nINSTALLED=1796300000\n")
	f.close()
	setup.settings_path = ProjectSettings.globalize_path("user://settings.env")
	setup.on_os = true
	setup.claim_info = {"rdns": "com.rhemagames.thicket-arcade.38e6d9f2c9d939be81d8143f6b5464d4",
		"server": {"host": "", "port": 63000, "fingerprint": "", "linked": "192.168.1.88:63000"}}
	setup._show(null)  # system_config shows Welcome only when no step is up
	root.get_node("Service").from_peer.emit(0, "system_config", {"owner_id": ""})
	await create_timer(0.3).timeout
	ok("242: Welcome shows what the install set", setup.preset_info.visible and setup.preset_info.text.begins_with("Set when it was installed"), setup.preset_info.text)
	await _shot(vp, "portrait-setup-welcome-installed")
	setup.get_node("Welcomne/VBoxContainer/Control/Welcome").pressed.emit()
	await create_timer(0.3).timeout
	ok("242: Welcome goes past Screen and Network to Server, which waits for the link", setup.server.visible and setup.server_info.text.begins_with("Set at install: Rhema Games' network") and setup.server_next.disabled, setup.server_info.text)
	ok("242: the Wi-Fi set at install is what gets saved", setup.connection_type.get_node("WifiOpts/WifiSSID/NetworkName").text == "Arcade Wi-Fi" and setup.connection_type.get_node("wifi").button_pressed)
	await _shot(vp, "portrait-setup-server-installed")
	for i in 3:
		root.get_node("Service").from_peer.emit(0, "claim_info", setup.claim_info)
	await create_timer(0.3).timeout
	ok("242: once the link is steady it goes on by itself, to SSH on Thicket-OS (245b: the install no longer asks)", setup.ssh.visible)
	setup.ssh_next.pressed.emit()  # off, as it is
	await create_timer(0.1).timeout
	ok("245b: SSH left off goes on to Owner", setup.get_node("Owner").visible)
	setup._linking = {}
	setup.on_os = false
	setup.preset = {}

## 243: the Device step names the arcade, then claims it.
func _hostname_step(setup, vp:SubViewport) -> void:
	var S = setup.get_script()
	var svc = root.get_node("Service")
	ok("243: the name offered is the arcade's own", S.suggested_hostname({"hostname": "bar-left"}, "ben-desktop") == "bar-left")
	ok("243: ...or the machine's", S.suggested_hostname({}, "ben-desktop") == "ben-desktop")
	ok("243: ...but not a generic one (Thicket-OS's own, localhost)", S.suggested_hostname({}, "thicket-arcade") == "" and S.suggested_hostname({}, "localhost") == "")
	ok("243: Welcome says the name the install set", S.preset_text({"HOSTNAME": "lobby-left", "INSTALLED": "1"}, true).begins_with("Set when it was installed: name lobby-left"))
	setup.claim_info = {"rdns": "com.rhemagames.thicket-arcade.38e6d9f2c9d939be81d8143f6b5464d4", "hostname": "",
		"server": {"host": "", "port": 63000, "fingerprint": "", "linked": "192.168.1.88:63000"}}
	setup.device_hostname.text = ""
	setup._show_device()
	await create_timer(0.3).timeout
	ok("243: the Device step has a Name", setup.device_hostname.is_visible_in_tree())
	setup.device_hostname.text = "Lobby Left!"
	setup.finish.pressed.emit()
	ok("243: a bad name is refused before anything is sent", setup.device_status.text.begins_with("A name is") and !setup.finish.disabled, setup.device_status.text)
	setup.device_hostname.text = "Lobby-Left"
	setup.finish.pressed.emit()
	# here no service answers, so the request fails at once and says so; on an arcade it says "Naming it…" until then
	ok("243: a good one is sent first (lower case)", setup.device_status.text == "Naming it lobby-left…"
		or setup.device_status.text == "Couldn't name it: Not connected to the Thicket service", setup.device_status.text)
	svc.network_info.emit("error", {"kind": "system.hostname", "error": "Not allowed"})
	ok("243: a refused name says why, and Claim works again", setup.device_status.text == "Couldn't name it: Not allowed" and !setup.finish.disabled)
	setup._claim_after_name = true  # as while the name is on its way
	setup.finish.disabled = true
	svc.from_peer.emit(1, "arcade_hostname", {"hostname": "lobby-left"})
	await create_timer(0.1).timeout
	# the claim needs the login's key: here none is open, so it asks for the password (237)
	ok("243: once it's named, it's claimed", setup.device_status.text.begins_with("Claiming") or setup.device_status.text.begins_with("Couldn't claim")
		or setup.device_status.text.contains("password"), setup.device_status.text)
	setup.device_details.text = S.device_text(setup._device_facts())
	ok("243: the details say its name", setup.device_details.text.contains("Name: lobby-left"), setup.device_details.text)
	await _shot(vp, "portrait-setup-device-name")

func _ssh_step(setup, vp:SubViewport) -> void:
	var S = setup.get_script()
	var T = load("res://Backend/thicket_os.gd")
	var tmp = OS.get_cache_dir().path_join("thicket-portrait-ssh-%d" % randi())
	DirAccess.make_dir_recursive_absolute(tmp.path_join("media/sdb1/Arcade setup/THICKET-AUTO"))
	var out = []
	OS.execute("ssh-keygen", ["-q", "-t", "ed25519", "-N", "", "-C", "tech@shop", "-f", tmp.path_join("k")], out)
	var key = FileAccess.get_file_as_string(tmp.path_join("k.pub")).strip_edges()
	out = []
	OS.execute("ssh-keygen", ["-lf", tmp.path_join("k.pub")], out)
	var want = str(out[0]).split(" ")[1] if out.size() > 0 and str(out[0]).split(" ").size() > 1 else "?"
	ok("245b: a key's fingerprint is OpenSSH's", T.fingerprint(key) == want, "%s vs %s" % [T.fingerprint(key), want])
	ok("245b: a key looks like one, a sentence doesn't", T.looks_like_key(key) and !T.looks_like_key("my key please") and !T.looks_like_key(key + "|x"))
	ok("245b: keys are read one per line, comments and repeats left out",
		S.keys_from("# mine\n%s\n\n%s\n" % [key, key]).get("keys", []) == [key])
	ok("245b: a bad line is named", S.keys_from(key + "\nhello there").get("error", "").begins_with("That isn't an SSH public key: hello there"))
	var f = FileAccess.open(tmp.path_join("media/sdb1/Arcade setup/THICKET-AUTO/authorized_keys"), FileAccess.WRITE)
	f.store_string("# for the shop\n" + key + "\n")
	f.close()
	ok("245b: keys on a USB stick are found, in a THICKET-AUTO folder one folder down", T.keys_on_media(tmp.path_join("media")) == [key])
	ok("245b: the step says it's off, or on with the host key", S.ssh_text([], "") == "SSH is off."
		and S.ssh_text([key], "SHA256:abc") == "SSH is on, for 1 key.\nThis machine's host key: SHA256:abc")
	var was = setup.on_os
	setup.on_os = true
	setup._after_server()
	await create_timer(0.3).timeout
	ok("245b: on Thicket-OS the Server step goes on to SSH", setup.ssh.visible)
	setup.ssh_keys.text = key
	setup.ssh_keys.text_changed.emit()  # as typing or pasting does
	ok("245b: a pasted key turns it on", setup.ssh_allow.button_pressed)
	await _shot(vp, "portrait-setup-ssh")
	setup.ssh_keys.text = "not a key"
	setup.ssh_keys.text_changed.emit()
	setup.ssh_next.pressed.emit()
	ok("245b: Next refuses a bad key, and says which", setup.ssh_info.text.begins_with("That isn't an SSH public key"), setup.ssh_info.text)
	setup.on_os = was
	_rm(tmp)

func _rm(path:String) -> void:
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

func _shot(vp:SubViewport, name:String) -> void:
	await RenderingServer.frame_post_draw
	var img = vp.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))

## The installer's claim code claims the arcade after setup came up (seen live 2026-12-05): setup ends by itself,
## on whatever step it's on, instead of asking for a login and a claim the server then refuses as "Already claimed".
func _claimed_meanwhile(setup) -> void:
	var svc = root.get_node("Service")
	var where = {"company": "", "location": "", "server": {}}
	for step in [setup.get_node("Welcomne"), setup.get_node("Owner"), setup.place, setup.get_node("Device")]:
		setup.set("_claiming", false)
		setup._show(step)
		svc.from_peer.emit(0, "claim_info", where)
		await create_timer(0.1).timeout
		ok("unclaimed: setup stays on %s" % step.name, setup.visible and step.visible)
		svc.from_peer.emit(0, "claim_info", where.merged({"company": "c1", "location": "l1"}, true))
		await create_timer(0.1).timeout
		ok("...claimed by the installer's code meanwhile: setup ends (from %s)" % step.name, !setup.visible and !setup._showing())
	setup._show(setup.get_node("Owner"))
	svc.from_peer.emit(0, "system_config", {"owner_id": "u1"})
	await create_timer(0.1).timeout
	ok("...also when the device settings come back with an owner", !setup._showing())
	setup._show(setup.get_node("Device"))
	setup.set("_claiming", true)  # this setup's own Claim, under way
	svc.from_peer.emit(0, "claim_info", where.merged({"company": "c1", "location": "l1"}, true))
	await create_timer(0.1).timeout
	ok("its own claim under way: setup stays to save the settings", setup.get_node("Device").visible)
	svc.network_info.emit("error", {"kind": "system.claim", "error": "Already claimed"})
	await create_timer(0.1).timeout
	ok("a refused claim is no longer under way", setup.get("_claiming") == false)
	ok("a claim check runs every few seconds while setup shows", setup.get("_claim_check") is Timer and setup._claim_check.wait_time <= 5.0 and !setup._claim_check.is_stopped())
	setup._show(null)

