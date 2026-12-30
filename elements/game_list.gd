extends CanvasLayer

## Games installed on this arcade, from the Thicket service. Start toggles the list. Launching a
## game hides it until the game exits, and tells the service a session is running.
## Play time (0.4.x, 247b): the time left on this machine shows above the games. Where the location sells play time
## (pay-to-play), games don't start while it's locked (no time left), and Buy play time opens instead. A game that's
## running when the time runs out plays on; once it's over (the game says game over, or it exits) the arcade locks,
## and a game still open then is closed.
## A child who is logged in plays what their parents allow, for as long as they allow (510, Backend/family_time.gd).
## 0.4.0 (296): a grid of box art that a controller moves through, scrolling as it goes; the focused game's details
## beside it (below it on a portrait screen) with Play and Favourite; All, Favourites and Recently played; the
## location's name and logo on top. Games a console turned off aren't shown, and nothing starts while the arcade is
## locked (284b). Favourites, recent games and how often each was played are kept in LISTS.

## A Godot binary that runs a game's .pck. Release exports refuse --main-pack (no path overrides), so the
## packages ship Godot's own binary next to the app as godot-runner; the user:// one is for a hand-made setup.
const RUNNER_NEXT_TO_APP = "godot-runner"
const RUNNER = "user://runners/godot_runner_linux"
const LISTS = "user://kiosk_lists.cfg"
const RECENT_MAX = 12
## A tile's width and the gap between tiles, to fit the columns to the screen.
const TILE_W = 196

const GameTile = preload("res://elements/game_tile.tscn")
const PlaceholderArt = preload("res://elements/placeholder_art.gd")
const FamilyWords = preload("res://addons/thicket_design/components/family/family_words.gd")
const PriceButton = preload("res://elements/price_button.tscn")
const Kiosk = preload("res://Backend/kiosk.gd")

signal machine_wanted()  # 0.4.0 (216): This machine was pressed; the scene shows the Machine panel

var games:Array = []
var pid := -1
var play_time := {"left": 0.0, "counting": false, "pay_to_play": false, "locked": false, "grace": false}
## Backend/kiosk.gd, set by the scene: the lock, games turned off, and images by sha256.
var kiosk:Node = null
var filter := "all"
var lists := ConfigFile.new()
var balance := {}      # the player's with this location's company (547), {} none
var _location := ""
var _avoid := {}  # rdns -> the placeholder icon its neighbour has, so the two differ (405)

func _ready() -> void:
	lists.load(LISTS)
	Service.from_peer.connect(_on_from_peer)
	Service.connection_state.connect(func(st):
		if st.state == "connected":
			Service.request_games()
			Service.request_play_time())
	Service.play_time_changed.connect(_on_play_time)
	Service.auth.connect(func(_type, _data): family_note(""))
	Service.family.time.connect(func(left, _why, _again): if left != 0: family_note(""))

func _on_this_machine_pressed() -> void:
	visible = false
	machine_wanted.emit()

## The one game this arcade plays (536), {} when the player chooses.
func only() -> Dictionary:
	var rdns = str(kiosk.only_game) if kiosk else ""
	if rdns != "":
		for g in games:
			if g is Dictionary and str(g.get("rdns", "")) == rdns:
				return g
	return {}

## Start was pressed: the list opens or closes; with one game set, that game starts. When it may not (no play time, a child's limits), the
## list opens with only that game, and says why.
func toggle() -> void:
	if pid != -1:  # a game is running
		return
	var one = only()
	if !one.is_empty() and !visible:
		launch(one)
		if pid == -1 and !(kiosk and kiosk.locked()):
			visible = true
			if %Prices.get_child_count() == 0:
				_focus_first()
		return
	visible = !visible
	if visible:
		family_note("")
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
	var one = only()
	var shown = [one] if !one.is_empty() else shown_games(games, filter, favourites(), recent(), kiosk.games_on if kiosk else {})
	var favs = favourites()
	_avoid = PlaceholderArt.avoiding(shown)
	for g in shown:
		var t = GameTile.instantiate()
		%Grid.add_child(t)
		t.load_game(g, _icon(g.get("config", {})), str(g.get("rdns", "")) in favs, _avoid.get(str(g.get("rdns", "")), -1))
		t.chosen.connect(launch)
		t.focused.connect(_show_details)
		_art(g, "box_art", func(tex): t.set_art(tex))
	%Empty.visible = shown.is_empty()
	%Says.text = {"favourites": "No favorites yet: choose a game, then Favorite.",
		"recent": "Nothing played here yet."}.get(filter, "No games here yet.")
	if !shown.is_empty():
		_show_details(shown[0])
	if visible:
		_focus_first.call_deferred()

## The games to show for a filter ("all", "favourites" or "recent"), without those turned off: all by name;
## favourites by name; recent newest first.
static func shown_games(all:Array, which:String, favs:Array, rec:Array, on:Dictionary) -> Array:
	var out = all.filter(func(g): return g is Dictionary and on.get(str(g.get("rdns", "")), true) == true)
	var name_of = func(g): return preload("res://elements/game_tile.gd").title_of(g).to_lower()
	match which:
		"favourites":
			out = out.filter(func(g): return str(g.get("rdns", "")) in favs)
		"recent":
			out = out.filter(func(g): return str(g.get("rdns", "")) in rec)
			out.sort_custom(func(a, b): return rec.find(str(a.rdns)) < rec.find(str(b.rdns)))
			return out
	out.sort_custom(func(a, b): return name_of.call(a) < name_of.call(b))
	return out

## A console turned games on or off (284d): the grid shows only those on.
func _on_games_on_changed(_on:Dictionary) -> void:
	_build()

## A console set one game, or any game again (536).
func _on_only_game_changed(rdns:String) -> void:
	filter = "all"
	_build()
	if rdns != "" and pid == -1:
		visible = false

func _on_filter_pressed(which:String) -> void:
	filter = which
	_build()

func _show_details(g:Dictionary) -> void:
	var rdns = str(g.get("rdns", ""))
	%Details.show_game(g, _icon(g.get("config", {})), rdns in favourites(), int(plays().get(rdns, 0)), _avoid.get(rdns, -1))
	_art(g, "banner" if _has_art(g, "banner") else "box_art", func(tex):
		if %Details.game == g:
			%Details.set_banner(tex))

## True if g's store page has an image for slot.
static func _has_art(g:Dictionary, slot:String) -> bool:
	return str(_art_of(g, slot).get("sha256", "")).length() == 64

static func _art_of(g:Dictionary, slot:String) -> Dictionary:
	var cfg = g.get("config") if g.get("config") is Dictionary else {}
	var store = cfg.get("store") if cfg.get("store") is Dictionary else {}
	var images = store.get("images") if store.get("images") is Dictionary else {}
	return images.get(slot) if images.get(slot) is Dictionary else {}

## Gets a store image of g (box_art, banner) through the kiosk, then calls done(texture).
func _art(g:Dictionary, slot:String, done:Callable) -> void:
	if kiosk == null or !_has_art(g, slot):
		return
	kiosk.fetch(str(_art_of(g, slot).sha256), func(path):
		var tex = Kiosk.texture_of(path)
		if tex:
			done.call(tex))

#### Favourites and recent games

func favourites() -> Array:
	return lists.get_value("lists", "favourites", [])

func recent() -> Array:
	return lists.get_value("lists", "recent", [])

func plays() -> Dictionary:
	return lists.get_value("lists", "plays", {})

func set_favourite(g:Dictionary, on:bool) -> void:
	var favs = favourites().filter(func(r): return r != str(g.rdns))
	if on:
		favs.append(str(g.rdns))
	lists.set_value("lists", "favourites", favs)
	lists.save(LISTS)
	for t in %Grid.get_children():
		if t.has_method("set_favourite") and str(t.game.get("rdns", "")) == str(g.rdns):
			t.set_favourite(on)
	if filter == "favourites" and !on:
		_build()

## A game was started: it goes first among the recent ones, and its plays go up.
func played(rdns:String) -> void:
	var rec = recent().filter(func(r): return r != rdns)
	rec.push_front(rdns)
	lists.set_value("lists", "recent", rec.slice(0, RECENT_MAX))
	var p = plays()
	p[rdns] = int(p.get(rdns, 0)) + 1
	lists.set_value("lists", "plays", p)
	lists.save(LISTS)

#### The location and the screen

## The location's name and logo on top (283).
func show_location(name_text:String, logo:Texture2D) -> void:
	%LocationName.text = name_text if name_text != "" else "Games"
	%Logo.texture = logo
	%Logo.visible = logo != null

## Details beside the grid on a wide screen, below it on a tall one; as many columns as fit.
func _on_body_resized() -> void:
	var size = %Body.size
	%Body.vertical = size.y > size.x
	%Side.vertical = !%Body.vertical  # the corner code keeps to the lower right either way
	%Details.custom_minimum_size = Vector2(0, 420) if %Body.vertical else Vector2(320, 0)
	var w = %Scroll.size.x if %Scroll.size.x > 0 else size.x
	%Grid.columns = maxi(1, int(w / TILE_W))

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
		_location = location
		_ask_balance(company)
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

## What the player who's logged in has here, where the server has balances (547).
func _ask_balance(company:String) -> void:
	balance = {}
	var who = str(Service.network_data.get("id", ""))
	var features = Service.connection.get("features", [])
	if who == "" or !("funds" in features or "funds_relay" in features):  # not funds.available(): on an arcade that waits for this
		return
	Service.funds.mine(func(ok, r):
		if ok and is_inside_tree() and who == str(Service.network_data.get("id", "")):
			for b in r.balances:
				if str(b.company_uuid) == company and int(b.amount) > 0:
					balance = b.merged({"user": who}))

func _buy(p:Dictionary) -> void:
	if !balance.is_empty() and balance.user == str(Service.network_data.get("id", "")):
		%BalancePay.open(p, _location, balance)
	else:
		_buy_by_card(p)

func _on_balance_pay_paid(p:Dictionary, after:int) -> void:
	balance.amount = after
	%PriceNote.text = "Paid: %s is on your account. %s is left on your balance." % [p.name, money(after, str(balance.currency))]
	%PriceNote.visible = true
	Service.request_play_time()

func _buy_by_card(p:Dictionary) -> void:
	Service.arcade_checkout_qr([{"product_id": p.uuid, "qty": 1}], self, "%s: %s" % [p.name, money(int(p.amount), str(p.currency))],
		func(ok, r, _panel):
			if !ok:
				push_warning("Can't start the sale: %s" % r))

## amount (minor units) as money: 500 usd -> "$5.00".
static func money(amount:int, currency:String) -> String:
	return load("res://elements/price_button.gd").money(amount, currency)

func _focus_first() -> void:
	for c in %Grid.get_children():
		if c is Button and !c.is_queued_for_deletion():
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
	if kiosk and kiosk.locked():  # 284b: the lock screen is up
		return
	if play_time.get("locked") == true:  # 247b: pay-to-play with no time left
		_show_time()
		show_prices()
		return
	match %FamilyTime.refuses(str(game.rdns), game.get("config")):
		"rating":
			family_note("A parent has to allow %s first: they can in Thicket, under Family." % game.name)
			return
		"time":
			family_note(time_over_text())
			return
	family_note("")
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
	%FamilyTime.playing(true)
	played(str(game.rdns))
	Service.session_start(game.rdns)

#### A child's limits (510)

func family_note(text:String) -> void:
	%FamilyNote.text = text
	%FamilyNote.visible = text != ""

func time_over_text() -> String:
	var r = %FamilyTime.reason()
	return "%s. You can play again %s." % ["It's bedtime" if r.why == "bed" else "Time's up for today", FamilyWords.when(int(r.again))]

func _on_family_time_warned(_minutes:int) -> void:
	$FamilyTime/Note.play()

func _on_family_time_over() -> void:
	if pid != -1:
		%FamilyTime.close(pid, get_tree())
	family_note(time_over_text())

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
		%FamilyTime.playing(false)
		Service.session_end()
		visible = only().is_empty()  # with one game the arcade shows what Start does (BG/loading.gd)
		if visible:
			_focus_first()
