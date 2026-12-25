extends "res://tests/desktop_base.gd"
## The desktop's shell and its pages, empty, as pictures (0.4.5, 409).

func _init() -> void:
	await process_frame
	await open_main()
	await shot("01-welcome")
	main.get_node("Wizards/Welcome").hide()
	await wait(3.0)
	await shot("02-main")
	var navi = main.get_node("Navi")
	for p in ["Games", "Music", "Social", "Settings"]:
		navi.open(p)
		await wait(1.2)
		await shot("10-" + p.to_lower())
		main._on_Home_pressed()
		await wait(0.5)
	check("home puts every page away", main.page == "")
	print("SUMMARY  desktop")
	quit()
