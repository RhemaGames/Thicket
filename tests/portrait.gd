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

func _shot(vp:SubViewport, name:String) -> void:
	await RenderingServer.frame_post_draw
	var img = vp.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
