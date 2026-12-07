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

const GameButton = preload("res://elements/game_button.tscn")
const PriceButton = preload("res://elements/price_button.tscn")

signal machine_wanted()  # 0.4.0 (216): This machine was pressed; the scene shows the Machine panel

var games:Array = []
var pid := -1
var play_time := {"left": 0.0, "counting": false, "pay_to_play": false, "locked": false, "grace": false}

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.connection_state.connect(func(st):
		if st.state == "connected":
			Service.request_games()
			Service.request_play_time())
	Service.play_time_changed.connect(_on_play_time)

func _on_this_machine_pressed() -> void:
	visible = false
	machine_wanted.emit()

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
	for c in %Grid.get_children():
		%Grid.remove_child(c)
		c.queue_free()
	for g in games:
		var b = GameButton.instantiate()
		%Grid.add_child(b)
		b.load_game(g, _icon(g.config))
		b.chosen.connect(launch)
	if visible:
		_focus_first.call_deferred()

## Shows this location's play-time prices as buttons; one starts a walk-in sale shown as a QR code (the customer
## pays on their phone; the arcade itself needs no login).
func show_prices() -> void:
	_clear_prices()
	%PriceNote.text = "Loading prices…"
	%PriceNote.visible = true
	Service.arcade_location(func(company:String, location:String):
		if location == "":
			%PriceNote.text = "This arcade isn't set up at a location yet."
			return
		Service.get_products(company, "location", location, func(ok, list):
			if !ok or list.is_empty():
				%PriceNote.text = "Play time isn't for sale here." if ok else str(list)
				return
			show_price_list(list)))

## The prices, one button each (a PriceButton). 272: play time with no minutes set would credit nothing, so it isn't
## offered.
func show_price_list(list:Array) -> void:
	_clear_prices()
	var selling = list.filter(func(p): return p.get("minutes") != null and int(p.minutes) > 0)
	%PriceNote.visible = selling.is_empty()
	%PriceNote.text = "Play time isn't for sale here."
	for p in selling:
		var b = PriceButton.instantiate()
		%Prices.add_child(b)
		b.load_product(p)
		b.chosen.connect(_buy)
	if %Prices.get_child_count() > 0:
		%Prices.get_child(%Prices.get_child_count() - 1).grab_focus.call_deferred()

func _clear_prices() -> void:
	for c in %Prices.get_children():
		%Prices.remove_child(c)
		c.queue_free()

func _buy(p:Dictionary) -> void:
	Service.arcade_checkout_qr([{"product_id": p.uuid, "qty": 1}], self, "%s: %s" % [p.name, money(int(p.amount), str(p.currency))],
		func(ok, r, _panel):
			if !ok:
				push_warning("Can't start the sale: %s" % r))

## amount (minor units) as money: 500 usd -> "$5.00".
static func money(amount:int, currency:String) -> String:
	return load("res://elements/price_button.gd").money(amount, currency)

func _focus_first() -> void:
	for c in %Grid.get_children():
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
	%PlayTime.visible = play_time.get("pay_to_play") == true or left > 0
	if play_time.get("locked") == true:
		%PlayTime.text = "Time's up: buy play time to play"
	else:
		%PlayTime.text = "Play time left: %d:%02d" % [left / 60, left % 60]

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
