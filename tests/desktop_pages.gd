extends "res://tests/desktop_base.gd"
## Settings' groups and the reviewers' page (464, 465) in small windows, with long names.

func _init() -> void:
	await process_frame
	await open_main()
	log_in()
	main.get_node("Wizards/Welcome").hide()
	var navi = main.get_node("Navi")
	var settings = main.get_node("WindowContainer/Settings")
	var reviews = main.get_node("WindowContainer/Games").get_node("%Reviews")
	root.get_node("Thicket").set_setting("benchmark", {"score_2d": 12000, "score_3d": 9000, "sound": 1250, "network": 400, "total": 22650, "at": 1764000000})
	arrives("companies", [{"id": 1, "uuid": "c1", "company_name": "The Long Named Corner Arcade And Family Fun Center", "owner_id": "u9"}])
	var build = {"file_uuid": "f1", "company_uuid": "c1", "company_name": "The Long Named Corner Arcade And Family Fun Center", "rdns": "com.sample.sky", "app_name": "Sky Hell And The Long Way Home",
		"type": "game", "name": "sky-hell-and-the-long-way-home-linux.zip", "meta": {"version": "0.9"}, "size": 5242880, "signed_at": 5, "review": "", "note": null}
	service().connection.features = ["review_reports"]
	arrives("reviews", {"reviews": [build]})
	for size in [Vector2i(1280, 720), Vector2i(1024, 640), Vector2i(720, 720)]:
		root.size = size
		var name = "%dx%d" % [size.x, size.y]
		navi.open("Settings")
		await wait(1.2)
		for part in ["Thicket", "System", "Network", "Tools"]:
			navi.open(part)
			if part == "Network":
				arrives("locations", {"company_id": 1, "locations": [{"location_name": "The one behind the station", "address": "1200 North Long Street, Springfield 12345"}]})
				arrives("company_members", {"company_id": 1, "members": [{"user_uuid": "u1", "username": "sample", "role": "admin"}]})
			await wait(0.2)
			await shot("70-%s-%s" % [name, part.to_lower()])
			var box = settings.get_node("%Panel").get_node(settings.PARTS[part])
			check("%s: %s isn't wider than the window" % [name, part], box.get_child(0).size.x <= box.size.x + 1, [box.get_child(0).size, box.size])
		navi.open("Games")
		navi.open("Reviews")
		arrives("reviews", {"reviews": [build]})
		await wait(1.2)
		await shot("71-%s-reviews" % name)
		reviews.open(build)
		await wait(0.3)
		await shot("72-%s-review" % name)
		reviews.close()
	print("SUMMARY  desktop_pages")
	quit()
