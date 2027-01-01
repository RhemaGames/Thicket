extends SceneTree
## 388: setup while the arcade's link to its server changes: the lists and the claim are tried again by themselves,
## and "Connected" goes when the login does. A fake link answers the SDK's requests; no display, no service:
##   GODOT=/path/to/godot-4.6 tests/setup_relink.sh
var fails = 0
func ok(what, cond, detail = ""):
	print("%s  %s  %s" % ["PASS" if cond else "FAIL", what, str(detail)])
	if !cond: fails += 1

class FakeLink:
	extends RefCounted
	var info := {}
	var error := ""         # what company.list, location.list and system.claim answer, "" for ok
	var asked := {}         # kind -> how often
	var claimed := ""       # the company in claim_info
	func is_ready(_id) -> bool: return true
	func is_open() -> bool: return true
	var resting := true  # the SDK leaves such a link alone: it is not looked after
	var _target := {"host": "x", "port": 1}
	func check(done:Callable = Callable(), _secs:float = 0.0) -> void:
		if done.is_valid():
			done.call(true)
	func received() -> int: return 1
	func get_peer_hello(_id) -> Dictionary: return {}
	func close() -> void: pass
	func connect_to(_host, _port, _tls = null, _tries = -1) -> void: pass
	func request(_id, kind, _body, cb) -> void:
		asked[kind] = asked.get(kind, 0) + 1
		var out = {"ok": true}
		match kind:
			"company.list": out.result = [{"id": 1, "uuid": "c1", "company_name": "Co"}]
			"location.list": out.result = [{"id": 1, "uuid": "l1", "location_name": "Arcade"}]
			"system.claim_info": out.merge({"rdns": "arc", "company": claimed, "location": "", "server": {"linked": "x:1"}, "hostname": ""})
			"system.get_config": out.config = {"owner_id": ""}
			"account.resume": return
		if error != "" and kind in ["company.list", "location.list", "system.claim", "system.set_config"]:
			out = {"ok": false, "error": error}
		cb.call.call_deferred(true, out)

func _init():
	await process_frame
	var svc = root.get_node("Service")
	var real = svc.link
	var fake = FakeLink.new()
	svc.link = fake
	var scene = load("res://BG/loading.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.5).timeout
	var s = scene.get_node("Setup")
	s.on_os = false
	var owner_text = func(): return s.owner_form.get_node("info").text
	var wait = s.RETRY_EVERY + 0.6

	s._show(s.get_node("Owner"))
	s._on_owner_continue_pressed()
	ok("not logged in: Next says what to do", owner_text.call().contains("Press Connect"), owner_text.call())
	svc.user_key = Crypto.new().generate_rsa(1024)
	svc._session_token = "tok"
	svc._logged_in("ann", {"uuid": "u1", "type": "guest"})
	ok("logged in: it says so", owner_text.call() == "Connected as ann" and s.logged_in)

	fake.error = "Login required"
	s._on_owner_continue_pressed()
	await create_timer(0.3).timeout
	ok("the lists are refused while the link changes: it says so, and doesn't ask to connect", s.get_node("%Place").visible and s.get_node("%PlaceInfo").text == s.RELINKING, s.get_node("%PlaceInfo").text)
	fake.error = ""
	await create_timer(wait).timeout
	ok("...and they come by themselves", s.get_node("%CompanyPick").item_count == 1 and s.get_node("%LocationPick").item_count == 1 and !s.get_node("%PlaceNext").disabled and s.get_node("%PlaceInfo").text == "", s.get_node("%PlaceInfo").text)
	fake.error = "Database error"
	s._load_companies()
	await create_timer(0.3).timeout
	ok("another error is shown, with Retry", s.get_node("%PlaceInfo").text.contains("Database error") and s.get_node("%PlaceRetry").visible, s.get_node("%PlaceInfo").text)
	fake.error = "Server unreachable"
	s._retry_until = 1
	s._load_companies()
	await create_timer(0.3).timeout
	ok("too long: the reason, with Retry", s.get_node("%PlaceInfo").text.contains("Server unreachable") and s.get_node("%PlaceRetry").visible, s.get_node("%PlaceInfo").text)
	fake.error = ""
	s._load_companies()
	await create_timer(0.3).timeout

	s._show(s.get_node("Device"))
	s.get_node("%DeviceHostname").text = ""
	fake.error = "Can't reach a server"
	s._on_finish_pressed()
	await create_timer(0.3).timeout
	ok("the claim meets the change: it says so", s.get_node("%DeviceStatus").text == s.RELINKING and s.get_node("%Finish").disabled, s.get_node("%DeviceStatus").text)
	fake.error = ""
	await create_timer(wait).timeout
	ok("...and is made again, once, then setup ends", fake.asked["system.claim"] == 2 and fake.asked.get("system.set_config", 0) == 1 and !s._showing(), fake.asked)

	fake.asked.clear(); fake.error = "timeout"
	s._show(s.get_node("Device"))
	s._on_finish_pressed()
	await create_timer(0.3).timeout
	fake.error = ""; fake.claimed = "c1"
	await create_timer(wait).timeout
	ok("a claim that went through though its answer got lost isn't made twice", fake.asked["system.claim"] == 1 and !s._showing(), fake.asked)
	fake.claimed = ""

	s._show(s.get_node("%Place"))
	svc._login_lost()
	ok("the login is lost, and the SDK is logging back in: setup waits, and doesn't say Connected", s.get_node("%Place").visible and owner_text.call() == "Logging back in…", owner_text.call())
	svc._logged_in("ann", {"uuid": "u1", "type": "guest"})
	ok("...and is connected again", owner_text.call() == "Connected as ann" and s.logged_in)
	svc._session_token = ""
	svc._login_lost()
	ok("a login that won't come back: Owner, saying so", s.get_node("Owner").visible and !s.logged_in and owner_text.call().contains("Press Connect"), owner_text.call())
	svc.link = real
	print("SUMMARY  setup_relink %d failed" % fails)
	quit(1 if fails > 0 else 0)
