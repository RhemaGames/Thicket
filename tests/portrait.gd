extends SceneTree
## 0.4.0 (215): the arcade's screens on a portrait screen (800x1280) and, to compare, landscape (1280x800). Each is
## drawn in an offscreen viewport of that size and saved as a PNG, for a person to look over; it also checks that
## no step's panel runs off the screen, and that an unclaimed arcade shows setup by itself. Needs a display (it renders), not a Thicket service:
##   tests/portrait.sh [OUT]   (OUT: ~/Videos/thicket-portrait-<date>)
var fails = 0
func ok(what, cond, detail = ""):
	print("%s  %s  %s" % ["PASS" if cond else "FAIL", what, str(detail)])
	if !cond: fails += 1

class FakeFunds:
	var asked := 0
	func available() -> bool: return false  # as on an arcade that hasn't asked yet
	func mine(done:Callable) -> void:
		asked += 1
		done.call(true, {"balances": [{"company_uuid": "c2", "amount": 100, "currency": "usd"}, {"company_uuid": "c1", "amount": 2450, "currency": "usd"}]})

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
	load("res://addons/thicket_design/theme_mode.gd").apply(root, OS.get_environment("MODE") if OS.get_environment("MODE") != "" else "dark")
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
		await _same_frame(setup, tag)
		await _setup_fixes(setup, vp, size)
		await _install_sync(setup, vp)
		await _hostname_step(setup, vp)
		await _ssh_step(setup, vp)
		await _claimed_meanwhile(setup)
	setup._show(null)
	var list = scene.get_node("GameList")
	var kiosk = scene.get_node("%Kiosk")
	kiosk.auto_benchmark = false
	list.lists = ConfigFile.new()  # no favourites from an earlier run
	list.games = [{"rdns": "com.ex.duel", "name": "Space Duel", "config": {"store": {"display_name": "Space Duel!", "about": "Two ships, one arena."},
			"project": {"genre": ["Action"], "version": "1.2"}, "input": {"available": ["Controller"]}}},
		{"rdns": "com.ex.racer", "name": "Rhythm Racer", "config": {}, "test": "1.2-try"}, {"rdns": "com.ex.maker", "name": "Maker", "config": {}},
		{"rdns": "com.ex.reader", "name": "Reader", "config": {}}, {"rdns": "com.ex.chat", "name": "Chat", "config": {}}]
	list.visible = true
	list._build()
	await create_timer(0.2).timeout
	var tiles = list.get_node("%Grid").get_children()
	ok("%s: 296: one tile per game, by name, the store's name first" % tag, tiles.size() == 5 and tiles[0].get_node("%Title").text == "Chat"
		and tiles.any(func(t): return t.get_node("%Title").text == "Space Duel!"), tiles.map(func(t): return t.get_node("%Title").text))
	var duel = tiles.filter(func(t): return t.game.rdns == "com.ex.duel")[0]
	duel.grab_focus()
	await create_timer(0.1).timeout
	var det = list.get_node("%Details")
	ok("%s: 296: the focused game's details: about, genres, how it's played" % tag, det.get_node("%Title").text == "Space Duel!"
		and det.get_node("%About").text == "Two ships, one arena." and det.get_node("%Facts").text.contains("Action")
		and det.get_node("%Facts").text.contains("Plays with controller"), det.get_node("%Facts").text)
	ok("%s: 296: the grid scrolls to the focused tile, and fits the screen" % tag, list.get_node("%Scroll").follow_focus
		and list.get_node("%Grid").columns >= 1 and list.get_node("%Body").get_global_rect().end.x <= size.x + 1, list.get_node("%Grid").columns)
	await _shot(vp, "%s-game-grid" % tag)
	await _placeholders(list, vp, tag)
	await _player_login(scene, list, vp, tag, size)
	duel = list.get_node("%Grid").get_children().filter(func(t): return t.game.rdns == "com.ex.duel")[0]
	if tag == "portrait":
		ok("296: details go below the grid on a tall screen", list.get_node("%Body").vertical)
		list.set_favourite(duel.game, true)
		list.played("com.ex.maker")
		list.played("com.ex.racer")
		list._on_filter_pressed("favourites")
		ok("296: Favourites shows only them", list.get_node("%Grid").get_child_count() == 1 and list.get_node("%Grid").get_child(0).get_node("%Star").visible)
		list._on_filter_pressed("recent")
		ok("296: Recently played, newest first", list.get_node("%Grid").get_children().map(func(t): return t.game.rdns) == ["com.ex.racer", "com.ex.maker"])
		ok("296: ...and plays are counted", list.plays().get("com.ex.maker") == 1)
		list._on_filter_pressed("all")
		kiosk.take("games", {"games": {"com.ex.chat": false}})
		ok("284d: a game a console turned off isn't shown", list.get_node("%Grid").get_child_count() == 4
			and !list.get_node("%Grid").get_children().any(func(t): return t.game.rdns == "com.ex.chat"))
		kiosk.take("games", {"games": {}})
		var started = []
		kiosk.take("lock", {"on": true, "message": "Back at 3pm"})
		await create_timer(0.2).timeout
		var lock = scene.get_node("%LockScreen")
		ok("284b: the lock screen shows the console's message, over the games", lock.visible and lock.get_node("%Message").text == "Back at 3pm" and !list.visible)
		await _shot(vp, "portrait-lock-screen")
		list.launch({"rdns": "com.ex.duel", "name": "Space Duel", "path": "/nonexistent", "kind": "exe"})
		ok("284b: no game starts while it's locked", list.pid == -1 and list.recent()[0] == "com.ex.racer")
		kiosk.take("lock", {"on": false})
		ok("284b: ...and it goes when unlocked", !lock.visible)
		kiosk.take("location", {"name": "Main Street Arcade"})
		ok("283: the location's name is on top", list.get_node("%LocationName").text == "Main Street Arcade")
		await _family(list, vp)
		kiosk.take("settings", {"kiosk_attract_secs": 1, "kiosk_transition": "slide", "kiosk_backgrounds": [], "kiosk_lock": "x"})
		ok("296: the look is taken, not the lock", scene.look.get("kiosk_attract_secs") == 1 and !scene.look.has("kiosk_lock") and !lock.visible)
		list.visible = false
		await create_timer(1.4).timeout
		var attract = scene.get_node("%Attract")
		ok("296: idle for kiosk_attract_secs: attract mode, with the location's name", attract.visible and attract.get_node("%Name").text == "Main Street Arcade")
		ok("542: no border, and words that can be read on any picture", attract.get_node("Center/Card").get_theme_stylebox("panel") is StyleBoxTexture and attract.get_node("%Name").get_theme_color("font_shadow_color").a > 0.5)
		await _shot(vp, "portrait-attract")
		var was = attract.get_node("%Name").text
		attract.show_attract("The Old Lighthouse Family Arcade and Café", null, "Rhythm Racer and the Long Way Home")
		await process_frame
		await process_frame
		var widest = [attract.get_node("%Name").get_global_rect(), attract.get_node("%Press").get_global_rect()]
		ok("542: long names go on below, on the screen", widest.all(func(r): return r.position.x >= 0 and r.end.x <= vp.size.x) and attract.get_node("%Name").get_line_count() > 1, widest)
		await _shot(vp, "portrait-attract-long")
		attract.show_attract(was, null)
		var press = InputEventJoypadButton.new()
		press.button_index = JOY_BUTTON_A
		press.pressed = true
		scene._input(press)
		ok("296: any button ends it", !attract.visible)
		kiosk.take("settings", {"kiosk_attract_secs": 0})
		kiosk.take("location", {"name": "", "server_name": "gameconsole"})
		scene._on_idle_timeout()
		ok("528: a location without a name: attract says its server's", attract.get_node("%Name").text == "gameconsole", attract.get_node("%Name").text)
		scene._input(press)
		await _one_game(scene, list, kiosk, vp, press)
		var img = Image.create(64, 36, false, Image.FORMAT_RGB8)
		img.fill(Color(0.2, 0.4, 0.8))
		scene.show_background(ImageTexture.create_from_image(img), "cut")
		ok("296: a cut shows the new background at once", scene._front.modulate.a == 1.0 and scene._front.texture != null)
		scene.show_background(ImageTexture.create_from_image(img), "fade")
		await create_timer(1.5).timeout
		ok("296: a fade ends on the new one", scene._front.modulate.a > 0.99 and (scene.get_node("%BgA") if scene._front == scene.get_node("%BgB") else scene.get_node("%BgB")).modulate.a < 0.01)
		var B = load("res://Backend/benchmark.gd")
		var sc = B.make_scores(60.0, 30.0, 12.5, 25.0)
		ok("295: benchmark scores from what was measured", sc == {"score_2d": 120, "score_3d": 90, "sound": 125, "network": 400, "total": 735, "version": "1"}, sc)
		ok("295: no link, no network score", B.make_scores(60.0, 30.0, 1.0, 0.0).network == 0)
		ok("295: an 8-voice mix is worked out faster than it plays", B.sound_seconds() > 1.0)
		var bench = load("res://Backend/benchmark.tscn").instantiate()
		root.add_child(bench)
		var got = []
		bench.finished.connect(func(r): got.append(r))
		bench.run()
		await create_timer(6.0).timeout
		ok("295: the benchmark runs and reports its five numbers", got.size() == 1 and ["score_2d", "score_3d", "sound", "network", "total"].all(func(k): return got[0].get(k) is int)
			and got[0].score_2d > 0 and got[0].score_3d > 0, got)
		bench.queue_free()
		var T = load("res://Backend/thicket_os.gd")
		ok("294: power and network go to Thicket-OS's helper as one request each", T.request_text({"POWER": "restart"}) == "POWER=restart\n"
			and T.request_text({"NETWORK_WIRED": "off", "NETWORK_WIRELESS": "on"}) == "NETWORK_WIRED=off\nNETWORK_WIRELESS=on\n")
	list.visible = true
	list._build()
	list.show_price_list([{"name": "Old play time", "amount": 300, "currency": "usd", "minutes": null}])
	ok("%s: 272: play time with no minutes isn't offered" % tag, list.get_node("%Prices").get_child_count() == 0
		and list.get_node("%PriceNote").visible and list.get_node("%PriceNote").text == "Play time isn't for sale here.")
	list.show_price_list([{"name": "30 minutes play", "amount": 300, "currency": "usd", "minutes": 30},
		{"name": "1 hour play", "amount": 500, "currency": "usd", "minutes": 60}, {"name": "Old play time", "amount": 300, "currency": "usd"}])
	ok("%s: one price button per product, named with its price" % tag, list.get_node("%Prices").get_child_count() == 2
		and list.get_node("%Prices").get_child(0).text == "30 minutes play  $3.00" and !list.get_node("%PriceNote").visible)
	await create_timer(0.3).timeout
	await _shot(vp, "%s-games-and-buy-play-time" % tag)
	ok("%s: This machine is next to Buy play time" % tag, list.get_node("%ThisMachine").get_global_rect().end.x <= size.x)
	# 547: with a balance here, a price asks how to pay
	var service = root.get_node("Service")
	var was = service.network_data.duplicate()
	service.network_data.id = "u9"
	service.network_data.username = "kim"
	var pay = list.get_node("%BalancePay")
	ok("%s: 547: no balance, nothing about one" % tag, !pay.visible and list.balance.is_empty())
	var relay = service.connection.duplicate()
	var funds = service.funds
	service.connection.features = ["funds_relay"]
	service.funds = FakeFunds.new()
	list._ask_balance("c1")
	ok("%s: 547: an arcade asks for the player's balance, and takes only this company's" % tag, service.funds.asked == 1 and int(list.balance.get("amount", 0)) == 2450)
	service.connection.features = []
	list._ask_balance("c1")
	ok("%s: 547: a server without balances isn't asked" % tag, service.funds.asked == 1 and list.balance.is_empty())
	service.funds = funds
	service.connection = relay
	list.balance = {"user": "u9", "amount": 2450, "currency": "usd"}
	list._buy({"uuid": "p2", "name": "1 hour play", "amount": 500, "currency": "usd", "minutes": 60})
	await create_timer(0.3).timeout
	ok("%s: 547: a price asks how to pay" % tag, pay.visible and pay.get_node("%UseBalance").text == "Use my balance ($24.50)" and !pay.get_node("%UseBalance").disabled)
	await _shot(vp, "%s-balance-choose" % tag)
	var ask = {"request": "0123456789abcdef0123456789abcdef", "kind": "spend", "amount": 541, "currency": "usd", "title": "1 hour play", "place": "", "company": "", "at": 0, "expires_at": int(Time.get_unix_time_from_system()) + 300}
	pay.show_confirm(ask)
	await create_timer(0.3).timeout
	await _shot(vp, "%s-balance-confirm" % tag)
	var card = pay.get_node("%Card").get_global_rect()
	ok("%s: 547: it fits the screen" % tag, card.position.y >= 0 and card.end.y <= size.y and card.position.x >= 0 and card.end.x <= size.x, card)
	service.funds.answered.emit({"request": ask.request, "approved": false})
	ok("%s: 547: no: nothing was paid, and they can choose again" % tag, pay.visible and pay.get_node("%Choose").visible and pay.get_node("%Note").text == "Nothing was paid.")
	pay.show_confirm(ask)
	service.funds.answered.emit({"request": ask.request, "approved": true, "after": 1909})
	ok("%s: 547: yes: it says so, with what's left" % tag, !pay.visible and list.get_node("%PriceNote").text == "Paid: 1 hour play is on your account. $19.09 is left on your balance.", list.get_node("%PriceNote").text)
	list.balance.amount = 100
	list._buy({"uuid": "p2", "name": "1 hour play", "amount": 500, "currency": "usd", "minutes": 60})
	ok("%s: 547: too little on it can't pay" % tag, pay.get_node("%UseBalance").disabled and pay.get_node("%ByPhone").visible)
	pay.dismiss()
	service.network_data.id = "u10"
	ok("%s: 547: the next player doesn't pay from it" % tag, list.balance.user != service.network_data.id)
	list.balance = {}
	service.network_data = was
	list.get_node("%PriceNote").visible = false
	var panel = load("res://addons/thicket_sdk/UI/checkout_panel.tscn").instantiate()
	panel.order = {"order_id": "o1", "url": "https://checkout.stripe.com/c/pay/cs_test_portrait", "expires_at": int(Time.get_unix_time_from_system()) + 900}
	panel.caption = "30 minutes play: $3.00"
	panel.can_open = false
	list.add_child(panel)
	await create_timer(0.5).timeout
	await _shot(vp, "%s-buy-play-time-qr" % tag)
	panel.queue_free()
	list.visible = false
	var m = scene.get_node("Machine")
	if tag == "portrait":  # 271: a console's Wi-Fi change; off Thicket-OS the arcade says why it can't, to its service
		var reported = []
		var heard = func(type, info):
			if type == "error" and str(info.get("kind", "")) == "system.wifi_result":
				reported.append(info)
		root.get_node("Service").network_info.connect(heard)
		root.get_node("Service").kiosk_wifi.emit("Shop", "a-new-password")
		root.get_node("Service").network_info.disconnect(heard)
		ok("271: the arcade answers a Wi-Fi change (here: off Thicket-OS, with no service to tell)", reported.size() == 1)
	m.show_panel()
	await create_timer(0.3).timeout
	await _shot(vp, "%s-this-machine-login" % tag)
	m.claim = {"rdns": "com.rhemagames.thicket-arcade.0123456789abcdef", "company": "c", "location": "l",
		"server": {"host": "thicket.example.com", "port": 63000, "fingerprint": "ab".repeat(32), "linked": "thicket.example.com:63000"}}
	m.company = {"company_name": "Examples Co", "id": 1}
	m.location_name = "Examples Arcade"
	m.is_owner = true
	m.get_node("%LoginBox").visible = false
	m.get_node("%InfoBox").visible = true
	m.get_node("%StartOver").visible = true
	m.get_node("%Details").text = m.details_text(m.claim, "Examples Co", "Examples Arcade", PackedStringArray(["192.168.1.20"]), true)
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
	ok("235: Choose file… is next to the code", setup.owner_form.find_child("*", true, false) != null and setup.get_node("%CodeEntry").get_parent().get_children().any(func(c): return c is Button and c.text == "Choose file…"))
	ok("257: the code only comes from a file: nothing to type it into", !setup.get_node("%CodeEntry").editable)
	setup.get_node("%CodeEntry").text = "thicket-claim-code:dGVzdA=="
	setup.get_node("%CodeEntry").get_parent().get_children().filter(func(c): return c is Button and c.text == "Claim")[0].pressed.emit()
	ok("257: ...a code that isn't a file isn't claimed with", setup.get_node("%CodeInfo").text == "Choose the claim code file first." and !setup._claiming, setup.get_node("%CodeInfo").text)
	setup.get_node("%CodeEntry").text = ""
	ok("256, 257, 258: no step has a box for an address, code or key", setup.find_children("*", "TextEdit", true, false).is_empty()
		and setup.find_children("*", "LineEdit", true, false).all(func(e): return !e.editable or !(e.placeholder_text.contains("host") or e.placeholder_text.contains("#")
			or e.placeholder_text.contains("code") or e.placeholder_text.contains("ssh-"))))

	setup._show(setup.get_node("%Place"))
	setup._load_companies()
	# here no service answers, so the request fails at once and says so; on an arcade it says "Loading…" until then
	ok("236: the company step says it's loading, or why not", (setup.get_node("%PlaceInfo").text == "Loading your companies…"
		or setup.get_node("%PlaceInfo").text == setup.RELINKING or setup.get_node("%PlaceInfo").text.begins_with("Couldn't load your companies: ")) and setup.get_node("%PlaceNext").disabled, setup.get_node("%PlaceInfo").text)
	svc.network_info.emit("error", {"kind": "company.list", "error": "Server unreachable"})
	ok("388: the link is changing: it says so and tries again", setup.get_node("%PlaceInfo").text == setup.RELINKING)
	svc.network_info.emit("error", {"kind": "company.list", "error": "Not allowed"})
	ok("236: ...and why the lists are empty, with Try again", setup.get_node("%PlaceInfo").text == "Couldn't load your companies: Not allowed" and setup.get_node("%PlaceRetry").visible, setup.get_node("%PlaceInfo").text)
	svc.from_peer.emit(1, "companies", [{"company_name": "Examples Co", "id": 1, "uuid": "c1"}])
	svc.from_peer.emit(1, "locations", {"company_id": 1, "locations": [{"location_name": "Home Server", "uuid": "l1"}]})
	ok("236: the lists fill, and Continue works", setup.get_node("%CompanyPick").item_count == 1 and setup.get_node("%LocationPick").item_count == 1 and !setup.get_node("%PlaceNext").disabled and !setup.get_node("%PlaceRetry").visible)

	setup.claim_info = {"rdns": "com.rhemagames.thicket-arcade.38e6d9f2c9d939be81d8143f6b5464d4",
		"server": {"host": "", "port": 63000, "fingerprint": "", "linked": "192.168.1.88:63000"}}
	setup.get_node("%PlaceNext").pressed.emit()
	await create_timer(0.3).timeout
	ok("237: Continue opens the Device step", setup.get_node("Device").visible)
	var t = setup.get_node("%DeviceDetails").text
	ok("237: it shows the company, location, arcade and server", t.contains("Claim for: Examples Co, at Home Server") and t.contains("Arcade: com.rhemagames.thicket-arcade.38e6")
		and t.contains("Server: Rhema Games' network") and t.contains("Linked to: 192.168.1.88:63000") and t.contains("Network: ") and t.contains("Thicket app "), t)
	ok("237: the button says what it does", setup.get_node("%Finish").text == "Claim this machine")
	await _shot(vp, "portrait-setup-device-details")
	var r = setup.get_node("Device").get_global_rect()
	ok("237: the Device step fits the screen", r.position.x >= 0 and r.position.y >= 0 and r.end.x <= size.x and r.end.y <= size.y, r)
	svc.auth.emit("key_needed", {})
	ok("237: a claim that needs the key asks for the password", setup.get_node("%DeviceKey").visible and setup.get_node("%DeviceStatus").text.contains("password"))
	await _shot(vp, "portrait-setup-device-password")
	svc.network_info.emit("error", {"kind": "system.claim", "error": "Not allowed"})
	ok("237: a refused claim says why, on the Device step", setup.get_node("%DeviceStatus").text == "Couldn't claim it: Not allowed" and !setup.get_node("%Finish").disabled, setup.get_node("%DeviceStatus").text)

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
	ok("242: Welcome shows what the install set", setup.get_node("%PresetInfo").visible and setup.get_node("%PresetInfo").text.begins_with("Set when it was installed"), setup.get_node("%PresetInfo").text)
	await _shot(vp, "portrait-setup-welcome-installed")
	setup.get_node("%Welcome").pressed.emit()
	await create_timer(0.3).timeout
	ok("242: Welcome goes past Screen and Network, to SSH on Thicket-OS (245b: the install no longer asks)", setup.get_node("%SSH").visible)
	ok("242: the Wi-Fi set at install is what gets saved", setup.get_node("%ConnectionType").get_node("WifiOpts/WifiSSID/NetworkName").text == "Arcade Wi-Fi" and setup.get_node("%ConnectionType").get_node("wifi").button_pressed)
	setup.get_node("%SshNext").pressed.emit()  # off, as it is
	await create_timer(0.1).timeout
	ok("245b: SSH left off goes on to Owner", setup.get_node("Owner").visible)
	var svc = root.get_node("Service")
	setup._show(setup.get_node("%Place"))
	svc.from_peer.emit(1, "companies", [{"company_name": "Examples Co", "id": 1, "uuid": "c1"}])
	svc.from_peer.emit(1, "locations", {"company_id": 1, "locations": [{"location_name": "Home Server", "uuid": "l1"}]})
	setup.get_node("%PlaceNext").pressed.emit()
	await create_timer(0.3).timeout
	ok("256: after the company and location comes Server; set at install, it only waits for the link", setup.get_node("%Server").visible
		and setup.get_node("%ServerInfo").text.begins_with("Set at install: Rhema Games' network") and setup.get_node("%ServerNext").disabled, setup.get_node("%ServerInfo").text)
	await _shot(vp, "portrait-setup-server-installed")
	for i in 3:
		svc.from_peer.emit(0, "claim_info", setup.claim_info)
	await create_timer(0.3).timeout
	ok("242: once the link is steady it goes on by itself, to Device", setup.get_node("Device").visible)
	await _server_step(setup, vp)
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
	setup.get_node("%DeviceHostname").text = ""
	setup._show_device()
	await create_timer(0.3).timeout
	ok("243: the Device step has a Name", setup.get_node("%DeviceHostname").is_visible_in_tree())
	setup.get_node("%DeviceHostname").text = "Lobby Left!"
	setup.get_node("%Finish").pressed.emit()
	ok("243: a bad name is refused before anything is sent", setup.get_node("%DeviceStatus").text.begins_with("A name is") and !setup.get_node("%Finish").disabled, setup.get_node("%DeviceStatus").text)
	setup.get_node("%DeviceHostname").text = "Lobby-Left"
	setup.get_node("%Finish").pressed.emit()
	# here no service answers, so the request fails at once and says so; on an arcade it says "Naming it…" until then
	ok("243: a good one is sent first (lower case)", setup.get_node("%DeviceStatus").text == "Naming it lobby-left…"
		or setup.get_node("%DeviceStatus").text == "Couldn't name it: Not connected to the Thicket service", setup.get_node("%DeviceStatus").text)
	svc.network_info.emit("error", {"kind": "system.hostname", "error": "Not allowed"})
	ok("243: a refused name says why, and Claim works again", setup.get_node("%DeviceStatus").text == "Couldn't name it: Not allowed" and !setup.get_node("%Finish").disabled)
	setup._claim_after_name = true  # as while the name is on its way
	setup.get_node("%Finish").disabled = true
	svc.from_peer.emit(1, "arcade_hostname", {"hostname": "lobby-left"})
	await create_timer(0.1).timeout
	# the claim needs the login's key: here none is open, so it asks for the password (237)
	ok("243: once it's named, it's claimed", setup.get_node("%DeviceStatus").text.begins_with("Claiming") or setup.get_node("%DeviceStatus").text.begins_with("Couldn't claim")
		or setup.get_node("%DeviceStatus").text.contains("password"), setup.get_node("%DeviceStatus").text)
	setup.get_node("%DeviceDetails").text = S.device_text(setup._device_facts())
	ok("243: the details say its name", setup.get_node("%DeviceDetails").text.contains("Name: lobby-left"), setup.get_node("%DeviceDetails").text)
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
	setup._after_network()
	await create_timer(0.3).timeout
	ok("245b: on Thicket-OS the Network step goes on to SSH", setup.get_node("%SSH").visible)
	ok("258: no box to paste keys in: a USB stick or a GitHub user name", setup.get_node("%SSH").find_children("*", "TextEdit", true, false).is_empty()
		and setup.get_node("%GithubName").is_visible_in_tree() and setup.get_node("%SSH").find_children("*", "Button", true, false).any(func(b): return b.text == "Keys from a USB stick"))
	setup.get_node("%SshAllow").button_pressed = true
	setup.get_node("%SshNext").pressed.emit()
	ok("258: on with no keys: Next says where keys come from", setup.get_node("%SshInfo").text == "Add keys from a USB stick or GitHub, or turn SSH off.", setup.get_node("%SshInfo").text)
	ok("258: keys found turn it on, and are listed by kind and name", setup.add_keys([key, key]) == 1 and setup.get_node("%SshAllow").button_pressed
		and setup.get_node("%SshList").text == "ed25519 key: tech@shop", setup.get_node("%SshList").text)
	await _shot(vp, "portrait-setup-ssh")
	setup.get_node("%GithubName").text = "not a name!"
	setup._ssh_from_github()
	ok("258: a GitHub user name is checked before asking", setup.get_node("%SshInfo").text == "That isn't a GitHub user name.")
	ok("258: GitHub's answer is read as keys", S.keys_from("%s\n" % key).keys == [key])
	setup.ssh_keys = []
	setup.on_os = was
	_rm(tmp)

## 256: the Server step lists the location's servers by name; nothing to type.
func _server_step(setup, vp:SubViewport) -> void:
	var S = setup.get_script()
	var fp = "ab".repeat(32)
	var fp2 = "cd".repeat(32)
	var fp3 = "ef".repeat(32)
	var servers = [
		{"node_id": "a", "name": "Head office", "location_uuid": "x", "location_name": "Office", "host": "far.example.com", "port": 63000, "fingerprint": fp},
		{"node_id": "b", "name": "Back room", "location_uuid": "l1", "host": "", "port": 63000, "fingerprint": fp2, "lan": []},
		{"node_id": "z", "name": "No print", "location_uuid": "l1", "host": "h", "port": 63000, "fingerprint": ""}]
	var lan = [{"node_id": "b", "name": "Back room", "host": "10.0.0.3", "port": 63000, "fingerprint": fp2, "company": "c1"},
		{"node_id": "c", "name": "Cellar", "host": "10.0.0.4", "port": 63000, "fingerprint": fp3, "company": "c1"},
		{"node_id": "d", "name": "Next door", "host": "10.0.0.5", "port": 63000, "fingerprint": "12".repeat(32), "company": "c9"}]
	var opts = S.server_options(servers, lan, "c1", "l1")
	ok("256: the location's server first, then the company's on this network, then its others, then Rhema Games' network",
		opts.map(func(o): return o.label) == ["Back room (this location's server)", "Cellar (on this network)", "Head office at Office", "Rhema Games' network"],
		opts.map(func(o): return o.label))
	ok("256: ...a server found on the LAN is reached there", opts[0].server == {"host": "10.0.0.3", "port": 63000, "fingerprint": fp2, "lan": ""})
	ok("256: ...none without a fingerprint, nor another company's found on the LAN", !opts.any(func(o): return o.label.begins_with("No print") or o.label.begins_with("Next door")))
	ok("256: the same server at another address is the same server", S.same_server({"host": "10.0.0.3", "port": 63000, "fingerprint": fp2},
		{"host": "back.example.com", "port": 63000, "fingerprint": fp2.to_upper()}) and !S.same_server({"host": "", "fingerprint": ""}, {"host": "h", "fingerprint": fp}))
	var was = setup.on_os
	setup.on_os = true
	setup._server_auto = false
	setup.claim_info.lan_servers = lan
	setup._to_server()
	await create_timer(0.2).timeout
	root.get_node("Service").from_peer.emit(1, "company_servers", {"company_uuid": "c1", "servers": servers})
	await create_timer(0.2).timeout
	var names = setup.get_node("%ServerChoices").get_children().map(func(b): return b.text)
	ok("256: Server lists them by name, the one it's on picked", setup.get_node("%Server").visible and names.size() == 4 and setup.get_node("%ServerChoices").get_child(3).button_pressed, names)
	await _shot(vp, "portrait-setup-server-list")
	var r = setup.get_node("%Server").get_global_rect()
	ok("256: the Server step fits the screen", r.position.x >= 0 and r.end.y <= vp.size.y, r)
	setup.get_node("%ServerChoices").get_child(0).button_pressed = true
	ok("256: picking one is its address and fingerprint, never typed", setup.wanted_server().fingerprint == fp2 and setup.wanted_server().host == "10.0.0.3")
	setup.get_node("%ServerChoices").get_child(3).button_pressed = true
	setup.get_node("%ServerNext").pressed.emit()
	await create_timer(0.2).timeout
	ok("256: the one it's on: Next goes on to Device", setup.get_node("Device").visible)
	setup.on_os = was

func _rm(path:String) -> void:
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

## 510: a child logged in on an arcade.
## 536: one game: attract mode names it, Start opens it, and there's no list.
func _one_game(scene, list, kiosk, vp, press) -> void:
	var attract = scene.get_node("%Attract")
	var games = list.games
	kiosk.take("only_game", {"game": "com.ex.gone"})
	scene.game_list.toggle()
	ok("536: a game that isn't here: the list, as before", list.visible and list.only().is_empty() and list.get_node("%Grid").get_child_count() > 1)
	list.visible = false
	list.games = games.map(func(g): return g.merged({"path": "/bin/sleep", "kind": "exe"}))
	kiosk.take("only_game", {"game": "com.ex.duel"})
	ok("536: the arcade rests in attract mode, which names the game", attract.visible and attract.get_node("%Press").text == "Press Start to play Space Duel!", attract.get_node("%Press").text)
	await _shot(vp, "portrait-one-game")
	var other = InputEventJoypadButton.new()
	other.button_index = JOY_BUTTON_B
	other.pressed = true
	scene._input(other)
	ok("536: another button only wakes it, for the login code", !attract.visible and !list.visible and list.pid == -1)
	scene._input(other)
	ok("536: ...and once more opens the page with This machine, with that game only", list.visible and list.get_node("%Grid").get_child_count() == 1)
	list.visible = false
	list.play_time = {"left": 0.0, "counting": false, "pay_to_play": true, "locked": true, "grace": false}
	scene._on_idle_timeout()
	scene._input(press)
	ok("536: no play time: Start says so instead of playing", list.pid == -1 and list.visible and list.get_node("%PlayTime").text.contains("Time's up"), list.get_node("%PlayTime").text)
	list.visible = false
	list.play_time = {"left": 0.0, "counting": false, "pay_to_play": false, "locked": false, "grace": false}
	list.games = list.games.map(func(g): return g.merged({"path": "/nonexistent"}, true))
	list.games[0].path = "/bin/true"
	scene._on_idle_timeout()
	scene._input(press)
	ok("536: Start opens the game at once", list.recent()[0] == "com.ex.duel" and !list.visible and !attract.visible, list.recent())
	for i in 40:
		if list.pid == -1 and attract.visible:
			break
		await create_timer(0.1).timeout
	ok("536: after the game attract mode is back, not the list", list.pid == -1 and attract.visible and !list.visible)
	kiosk.take("lock", {"on": true, "message": "Back at 3pm"})
	list.toggle()
	ok("536: closed for maintenance goes before it", list.pid == -1 and !list.visible)
	kiosk.take("lock", {"on": false})
	kiosk.take("only_game", {"game": ""})
	ok("536: any game again: the list is back", scene.game_list.only().is_empty() and list.get_node("%Grid").get_child_count() > 1)
	list.games = games
	list._build()
	attract.hide_attract()

func _family(list, vp) -> void:
	var svc = root.get_node("Service")
	var was = [svc.network_data.id, svc.network_data.username, svc.connection.features]
	svc.network_data.id = "mia"
	svc.network_data.username = "mia_f"
	svc.connection.features = ["family_relay"]
	svc.auth.emit("login", {"uuid": "mia", "type": "user"})
	var kid = load("res://addons/thicket_design/tests/family_fake.gd").new().children[0].merged({"uuid": "mia", "left": 1200}, true)
	kid.settings.bed = ""
	kid.settings.utc = int(Time.get_time_zone_from_system().bias)
	svc.family._user = "mia"
	svc.family._relayed = true
	svc.family._take({"role": "child", "family": {}, "parents": [], "children": [kid], "asks": [], "allowed": []})
	list.visible = true
	await create_timer(0.2).timeout
	ok("510: a child sees the time left by their name", list.get_node("%LoginCorner/%Time").text == "20 min left today", list.get_node("%LoginCorner/%Time").text)
	list.launch({"rdns": "com.ex.duel", "name": "Space Duel", "path": "/bin/true", "kind": "exe", "config": {"rating": {"age": "T"}}})
	ok("510: a game above the limit doesn't start, and it says why", list.pid == -1 and list.get_node("%FamilyNote").visible and "allow Space Duel" in list.get_node("%FamilyNote").text)
	await _shot(vp, "portrait-family")
	list.launch({"rdns": "com.ex.kart", "name": "Kart", "path": ProjectSettings.globalize_path("res://tests/wait.sh"), "kind": "exe", "config": {"rating": {"age": "E"}}})
	var pid = list.pid
	ok("510: one within it does", pid > 0 and !list.get_node("%FamilyNote").visible)
	list.get_node("%FamilyTime")._last -= 1300000
	list.get_node("%FamilyTime").tick()
	await create_timer(1.0).timeout
	ok("510: ...until the time is over", list.pid == -1 and !OS.is_process_running(pid) and list.visible and "Time's up for today" in list.get_node("%FamilyNote").text, list.get_node("%FamilyNote").text)
	svc.family._clear()
	svc.network_data.id = was[0]
	svc.network_data.username = was[1]
	svc.connection.features = was[2]
	svc.auth.emit("logout", {})
	list.get_node("%FamilyTime")._forget()

func _shot(vp:SubViewport, name:String) -> void:
	await RenderingServer.frame_post_draw
	var img = vp.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))

## The installer's claim code claims the arcade after setup came up (seen live 2026-12-05): setup ends by itself,
## on whatever step it's on, instead of asking for a login and a claim the server then refuses as "Already claimed".
func _claimed_meanwhile(setup) -> void:
	var svc = root.get_node("Service")
	var where = {"company": "", "location": "", "server": {}}
	for step in [setup.get_node("Welcomne"), setup.get_node("Owner"), setup.get_node("%Place"), setup.get_node("Device")]:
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
	ok("a claim check runs every few seconds while setup shows", setup.get_node("%ClaimCheck") is Timer and setup.get_node("%ClaimCheck").wait_time <= 5.0 and !setup.get_node("%ClaimCheck").is_stopped())
	setup._show(null)


## 405: a game without art shows its genre's icon, the same one each time, and a neighbour of its genre another.
func _placeholders(list, vp:SubViewport, tag:String) -> void:
	var P = load("res://elements/placeholder_art.gd")
	var was = list.games
	var made = []
	var genres = P.ICONS.keys()
	for i in genres.size() + 3:
		var genre = genres[mini(i, genres.size() - 1)]
		made.append({"rdns": "com.ex.g%d" % i, "name": "%02d %s" % [i, genre if genre != "" else "No genre"], "config": {"project": {"genre": [genre] if genre != "" else []}}})
	list.games = made
	list._build()
	await create_timer(0.3).timeout
	var tiles = list.get_node("%Grid").get_children()
	ok("%s: 405: every game without art has a placeholder" % tag, tiles.size() == made.size()
		and tiles.all(func(t): return t.get_node("%Placeholder").visible and t.get_node("%Placeholder").get_node("%Icon").texture != null))
	ok("%s: 405: ...of its genre" % tag, range(genres.size()).all(func(i): return tiles[i].get_node("%Placeholder").get_node("%Icon").texture in P.ICONS[genres[i]]))
	var alike = tiles.slice(genres.size() - 1).map(func(t): return t.get_node("%Placeholder").get_node("%Icon").texture)
	ok("%s: 405: neighbours of one genre differ" % tag, range(1, alike.size()).all(func(i): return alike[i] != alike[i - 1]))
	ok("%s: 405: the details show the same icon as the tile" % tag, tiles.all(func(t):
		list._show_details(t.game)
		return list.get_node("%Details").get_node("%Placeholder").get_node("%Icon").texture == t.get_node("%Placeholder").get_node("%Icon").texture))
	ok("%s: 405: genres are found in any case, unknown ones get the general icons" % tag, P.genre_of({"config": {"project": {"genre": ["Farming", "puzzle"]}}}) == "Puzzle"
		and P.genre_of({"config": {"project": {"genre": "Racing"}}}) == "Racing" and P.genre_of({"config": {"project": {"genre": ["Farming"]}}}) == "" and P.genre_of({}) == "")
	tiles[0].set_art(ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGB8)))
	ok("%s: 405: a game's own art takes the placeholder's place" % tag, !tiles[0].get_node("%Placeholder").visible)
	await _shot(vp, "%s-placeholders" % tag)
	list.games = was
	list._build()

## 403, 404: the code in the lower right corner, the player's name once logged in, and logging out when idle.
func _player_login(scene, list, vp:SubViewport, tag:String, size:Vector2i) -> void:
	var svc = root.get_node("Service")
	var was = svc.connection.duplicate()
	var link = svc.link
	if link != null:
		svc._unwire(link)  # it keeps trying to connect, and each try takes the code away
	svc.connection.features = ["phone_login"]
	svc.device_proved = true
	var code = func(): svc.from_peer.emit(1, "login_code", {"text": "https://app.rhemagames.com/#login=0123456789abcdef0123456789abcdef.0123456789abcdef.0123456789abcdef",
		"expires_at": int(Time.get_unix_time_from_system()) + 120})
	var inside = func(c):
		var r = c.get_global_rect()
		return r.end.x <= size.x and r.end.y <= size.y and r.end.x > size.x * 0.9 and r.end.y > size.y * 0.9 and r.size.x < size.x * 0.4
	code.call()
	await create_timer(0.3).timeout
	var c = list.get_node("%LoginCorner")
	ok("%s: 403: the game list has the code in its lower right" % tag, c.get_node("%LoginQr").is_visible_in_tree() and inside.call(c), c.get_global_rect())
	ok("%s: 403: ...and only one shows" % tag, !scene.get_node("%Corner").visible)
	await _shot(vp, "%s-corner-code-games" % tag)
	list.visible = false
	await create_timer(0.3).timeout
	var main = scene.get_node("Corner/Edge/LoginCorner")
	ok("%s: 403: so has the main view" % tag, main.get_node("%LoginQr").is_visible_in_tree() and inside.call(main), main.get_global_rect())
	await _shot(vp, "%s-corner-code" % tag)
	scene.get_node("Setup")._show(scene.get_node("Setup/Welcomne"))
	await create_timer(0.1).timeout
	ok("%s: 403: not during setup" % tag, !main.is_visible_in_tree())
	scene.get_node("Setup")._show(null)
	list.pid = OS.create_process("/bin/sleep", ["30"])  # a game
	await create_timer(0.1).timeout
	ok("%s: 403: nor while a game runs" % tag, !main.is_visible_in_tree())
	svc.network_data.id = "u1"
	svc.network_data.username = "pl45"
	svc.auth.emit("login", {"uuid": "u1"})
	scene._on_player_idle_timeout()
	ok("%s: 404: nobody is logged out during a game" % tag, svc.network_data.id == "u1")
	scene.get_node("%PlayerIdle").stop()
	OS.kill(list.pid)  # its end
	await create_timer(0.3).timeout
	list.visible = false  # it comes back when a game ends
	await create_timer(0.1).timeout
	ok("%s: 404: its end starts the wait" % tag, !scene.get_node("%PlayerIdle").is_stopped() and scene.get_node("%PlayerIdle").wait_time == 600.0)
	ok("%s: 403: logged in: the name and Log out in the code's place" % tag, main.get_node("%Who").is_visible_in_tree() and main.get_node("%Name").text == "pl45"
		and !main.get_node("%LoginQr").visible)
	await _shot(vp, "%s-corner-logged-in" % tag)
	svc.connection.state = "connected"
	svc.connection_state.emit(svc.connection)
	svc.network_data.id = ""
	svc.auth.emit("logout", {})
	await create_timer(0.1).timeout
	ok("%s: 403: logged out: the name goes" % tag, !main.get_node("%Who").visible)
	svc.connection = was
	if link != null:
		svc._wire(link)
	svc.connection_state.emit(was)
	ok("%s: 403: offline: no code" % tag, !main.get_node("%LoginQr").visible)
	svc.device_proved = false
	list.visible = true

## 406: every setup step has the same frame: its size, its title and line, and its buttons in the bar.
func _same_frame(setup, tag:String) -> void:
	for p in setup.panels:
		setup._show(p)
		await create_timer(0.1).timeout
		var bar = p.get_node("VBoxContainer/Bar")
		ok("%s: 406: %s has the steps' frame" % [tag, p.title], p.size == Vector2(460, 710) and p.get_node("%Title").text != "Step"
			and p.get_node("VBoxContainer/HSeparator").visible and bar.size.y == 49.0
			and !bar.find_children("*", "Button", true, false).is_empty(), [p.size, bar.size])
