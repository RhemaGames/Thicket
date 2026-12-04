extends CanvasLayer

## Games installed on this arcade, from the Thicket service. Start toggles the list. Launching a
## game hides it until the game exits, and tells the service a session is running.
## Play time (0.4.x, 247b): the time left on this machine shows above the games. Where the location sells play time
## (pay-to-play), games don't start while it's locked (no time left), and Buy play time opens instead. A game that's
## running when the time runs out plays on; once it's over (the game says game over, or it exits) the arcade locks,
## and a game still open then is closed.

## A Godot binary that runs a game's .pck. Release exports refuse --main-pack (no path overrides), so the
## packages ship Godot's own binary next to the app as godot-runner; the user:// one is for a hand-made setup.
const RUNNER_NEXT_TO_APP = "godot-runner"
const RUNNER = "user://runners/godot_runner_linux"

var games:Array = []
var pid := -1
var grid := GridContainer.new()
var buy := Button.new()  # 0.4.0: Buy play time (this location's prices, paid by scanning a QR code)
var buy_list := VBoxContainer.new()
var machine_button := Button.new()  # 0.4.0 (216): This machine, for the company's owner or an admin
var machine = preload("res://Backend/machine.gd").new()
var time_label := Label.new()  # 247b
var play_time := {"left": 0.0, "counting": false, "pay_to_play": false, "locked": false, "grace": false}

func _ready() -> void:
	layer = 10
	visible = false
	var panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll = ScrollContainer.new()
	var column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.name = "BuyPlayTime"
	buy.text = "Buy play time"
	buy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	buy.pressed.connect(show_prices)
	var top = HBoxContainer.new()
	top.add_child(buy)
	machine_button.name = "ThisMachine"
	machine_button.text = "This machine"
	machine_button.pressed.connect(func():
		visible = false
		machine.show_panel())
	top.add_child(machine_button)
	time_label.name = "PlayTime"
	time_label.visible = false
	top.add_child(time_label)
	column.add_child(top)
	buy_list.name = "Prices"
	column.add_child(buy_list)
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(grid)
	scroll.add_child(column)
	panel.add_child(scroll)
	add_child(panel)
	machine.name = "Machine"
	get_parent().add_child.call_deferred(machine)  # its own layer beside this one, shown while this list hides
	Service.from_peer.connect(_on_from_peer)
	Service.connection_state.connect(func(st):
		if st.state == "connected":
			Service.request_games()
			Service.request_play_time())
	Service.play_time_changed.connect(_on_play_time)

func toggle() -> void:
	if pid != -1:  # a game is running
		return
	visible = !visible
	if visible:
		Service.request_games()
		_focus_first()

func _unhandled_input(event:InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		visible = false
		get_viewport().set_input_as_handled()

func _on_from_peer(_id, type, data) -> void:
	if type == "games":
		games = data
		_build()

func _build() -> void:
	for c in grid.get_children():
		c.queue_free()
	for g in games:
		var b = Button.new()
		b.text = g.name
		b.custom_minimum_size = Vector2(200, 200)
		b.icon = _icon(g.config)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.pressed.connect(launch.bind(g))
		grid.add_child(b)
	if visible:
		_focus_first.call_deferred()

## Shows this location's play-time prices as buttons; one starts a walk-in sale shown as a QR code (the customer
## pays on their phone; the arcade itself needs no login).
func show_prices() -> void:
	for c in buy_list.get_children():
		c.queue_free()
	var note = Label.new()
	note.text = "Loading prices…"
	buy_list.add_child(note)
	Service.arcade_location(func(company:String, location:String):
		if location == "":
			note.text = "This arcade isn't set up at a location yet."
			return
		Service.get_products(company, "location", location, func(ok, list):
			if !is_instance_valid(note):
				return
			if !ok or list.is_empty():
				note.text = "Play time isn't for sale here." if ok else str(list)
				return
			note.queue_free()
			for p in list:
				var b = Button.new()
				b.text = "%s  %s" % [p.name, money(int(p.amount), str(p.currency))]
				b.pressed.connect(_buy.bind(p))
				buy_list.add_child(b)
			buy_list.get_child(buy_list.get_child_count() - 1).grab_focus.call_deferred()))

func _buy(p:Dictionary) -> void:
	Service.arcade_checkout_qr([{"product_id": p.uuid, "qty": 1}], self, "%s: %s" % [p.name, money(int(p.amount), str(p.currency))],
		func(ok, r, _panel):
			if !ok:
				push_warning("Can't start the sale: %s" % r))

## amount (minor units) as money: 500 usd -> "$5.00".
static func money(amount:int, currency:String) -> String:
	var whole = "%d.%02d" % [amount / 100, amount % 100]
	return "$" + whole if currency.to_lower() == "usd" else "%s %s" % [whole, currency.to_upper()]

func _focus_first() -> void:
	for c in grid.get_children():
		if !c.is_queued_for_deletion():
			c.grab_focus()
			return

## The first image anywhere in a game's catalog config, as a texture.
func _icon(config) -> Texture2D:
	var image = _first_image(config)
	return ImageTexture.create_from_image(image) if image else null

func _first_image(v) -> Image:
	var image = Config.to_image(v)
	if image:
		return image
	if v is Dictionary:
		v = v.values()
	if v is Array:
		for item in v:
			image = _first_image(item)
			if image:
				return image
	return null

## The arcade's play time changed (247b). Locked with a game still open: its round is over, so it's closed.
func _on_play_time(state:Dictionary) -> void:
	play_time = state
	_show_time()
	if play_time.get("locked") == true and pid != -1:
		print("Play time is up and the game is over: closing it")
		OS.kill(pid)

func _show_time() -> void:
	var left = int(play_time.get("left", 0.0))
	time_label.visible = play_time.get("pay_to_play") == true or left > 0
	if play_time.get("locked") == true:
		time_label.text = "Time's up: buy play time to play"
	else:
		time_label.text = "Play time left: %d:%02d" % [left / 60, left % 60]

func launch(game:Dictionary) -> void:
	if play_time.get("locked") == true:  # 247b: pay-to-play with no time left
		_show_time()
		show_prices()
		return
	var path = game.path
	var args = []
	if game.kind == "pck":
		args = ["--fullscreen", "--main-pack", path]
		path = _runner()
	pid = OS.create_process(path, args)
	if pid == -1:
		push_error("Cannot start %s (%s)" % [game.name, path])
		return
	visible = false
	Service.session_start(game.rdns)

## The binary that runs .pck games: godot-runner next to the app, else the user:// runner, else the app itself
## (which works only when it isn't a release export, as in the editor).
func _runner() -> String:
	var beside := OS.get_executable_path().get_base_dir().path_join(RUNNER_NEXT_TO_APP)
	if FileAccess.file_exists(beside):
		return beside
	if FileAccess.file_exists(RUNNER):
		return ProjectSettings.globalize_path(RUNNER)
	return OS.get_executable_path()

func _process(delta:float) -> void:
	if play_time.get("counting") == true and float(play_time.get("left", 0.0)) > 0.0:  # between the service's pushes
		var was = int(play_time.left)
		play_time.left = maxf(float(play_time.left) - delta, 0.0)
		if int(play_time.left) != was:
			_show_time()
	if pid != -1 and !OS.is_process_running(pid):
		pid = -1
		Service.session_end()
		visible = true
		_focus_first()
