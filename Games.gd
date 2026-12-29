extends Control
## The Games page (411): the store, and the library of games on this computer. Backend/game_library.gd installs and
## starts them; elements/GameInfo is the panel of the one that's chosen.

const Library = preload("res://Backend/game_library.gd")
const GameBig = preload("res://elements/GameBig.tscn")
const GenreButton = preload("res://elements/GenreButton.tscn")
const FamilyRules = preload("res://addons/thicket_sdk/network/family_rules.gd")
const FamilyWords = preload("res://addons/thicket_design/components/family/family_words.gd")
const PlaceholderArt = preload("res://elements/placeholder_art.gd")
const Tile = preload("res://elements/game_tile.gd")
const EMPTY = {"Recent": "Games you play show here.", "Favorites": "No favorites yet: open a game and press Favorite.",
	"Library": "No games yet. The Store has some.", "Search": "No game by that name.", "Store": "No games here yet."}
const TITLES = {"Recent": "Recently played", "Favorites": "Your favorites", "Store": "Store", "Library": "Your games", "Search": "Search", "Reviews": "Reviews"}

## "Recent", "Favorites", "Store", "Library", "Search" or, for reviewers, "Reviews" (465).
var part := "Library"
var genre := ""
var query := ""
var catalog := {}    # rdns -> {rdns, config}, from the server
var owned := {}      # rdns -> true: bought by this account
var _covers := {}    # sha256 -> the cards waiting for it
var pid := -1
var running := ""    # the name of the game that runs
var limits           # MainWindow's family_time.gd (510)

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.connection_state.connect(func(st): if st.state == "connected": Service.request_game_catalog())
	Service.auth.connect(_on_auth)
	Service.payment_updated.connect(_on_payment)
	Thicket.list_changed.connect(func(n): if n in ["favourites", "recent_games"] and part in ["Favorites", "Recent"]: refresh())
	%GameInfo.play.connect(launch)
	%GameInfo.changed.connect(refresh)
	%Reviews.play.connect(start)
	Thicket.access_changed.connect(_on_access_changed)
	limits = get_node("/root/MainWindow").get_node("%FamilyTime")
	%GameInfo.limits = limits
	%ChildCard.left_here = limits.left
	%ChildCard.use(Service.family)
	limits.changed.connect(func():
		%ChildCard.show_left()
		refresh()
		if %GameInfo.visible:
			%GameInfo._show())
	Service.family.changed.connect(func(): if limits.is_child(): refresh())  # what was asked
	Thicket.playing_changed.connect(%ChildCard.show_left)
	open_part("")

func open_part(which:String) -> void:
	part = which if which != "" else "Library"
	%GameInfo.close()
	%mainMenu.visible = part in ["Store", "Search"]
	%title.text = TITLES[part]
	%Reviews.visible = part == "Reviews"
	%Scroll.visible = part != "Reviews"
	if part == "Reviews":
		%error.hide()
		%Reviews.refresh()
		return
	if part == "Search":
		%Find.grab_focus()
	else:
		query = ""
		%Find.text = ""
	if part == "Store" and Service.connection.state == "connected":
		Service.request_game_catalog()
	refresh()

func _on_from_peer(_id, type, data) -> void:
	match type:
		"game_catalog":
			take_catalog(data if data is Dictionary else {})
		"owned":
			if str(data.get("uuid", "")) == Thicket.user_id():
				owned.clear()
				for a in data.get("apps", []):
					if a.get("purchased") == true:
						owned[str(a.app)] = true
				refresh()
		"image":
			for card in _covers.get(str(data.sha256), []):
				if is_instance_valid(card):
					card.set_cover(data.texture)
			_covers.erase(str(data.sha256))

## Who may review changed, or which builds wait.
func _on_access_changed() -> void:
	if part == "Reviews" and !Thicket.reviewer:
		open_part("")
	else:
		refresh()

func take_catalog(c:Dictionary) -> void:
	catalog.clear()
	for rdns in c:
		if c[rdns] is Dictionary and Library.name_ok(rdns):
			catalog[rdns] = {"rdns": rdns, "config": c[rdns]}
			catalog[rdns].name = Library.name_of(catalog[rdns])
	refresh()

func _on_auth(type, data) -> void:
	if type == "login":
		Service.request_owned()
		Service.request_game_catalog()  # 527: with the games in review this account may see
	elif type == "logout":
		if Service.is_drop(type, data):
			return  # it logs back in by itself
		owned.clear()
		for rdns in catalog.keys():
			if catalog[rdns].config.get("in_review") == true:
				catalog.erase(rdns)
		refresh()

func _on_payment(info:Dictionary) -> void:
	if str(info.get("status", "")) in ["paid", "refunded"] and Thicket.logged_in():
		Service.request_owned()

## The games of a part, in the order they show. here: those installed.
static func games_of(which:String, catalog_:Dictionary, here:Array, owned_:Dictionary, favourites:Array, recent:Array, genre_ := "", query_ := "") -> Array:
	var by = {}
	for g in here:
		by[g.rdns] = catalog_.get(g.rdns, g)
	var out = []
	match which:
		"Store":
			out = catalog_.values()
		"Library":
			out = by.values()
			for rdns in owned_:
				if catalog_.has(rdns) and !by.has(rdns):
					out.append(catalog_[rdns])
		"Search":
			out = catalog_.values() + by.values().filter(func(g): return !catalog_.has(g.rdns))
		"Recent", "Favorites":
			for rdns in recent if which == "Recent" else favourites:
				if by.has(rdns) or catalog_.has(rdns):
					out.append(by.get(rdns, catalog_.get(rdns)))
			if which == "Recent":
				return out
	if genre_ != "":
		out = out.filter(func(g): return genre_ in genres_of(g))
	if query_ != "":
		out = out.filter(func(g): return query_.to_lower() in Tile.title_of(g).to_lower())
	out.sort_custom(func(a, b): return Tile.title_of(a).naturalnocasecmp_to(Tile.title_of(b)) < 0)
	return out

static func genres_of(g:Dictionary) -> Array:
	var cfg = g.get("config") if g.get("config") is Dictionary else {}
	var project = cfg.get("project") if cfg.get("project") is Dictionary else {}
	var list = project.get("genre", [])
	return (list if list is Array else [list]).map(func(x): return str(x)).filter(func(x): return x != "")

func refresh() -> void:
	if !is_node_ready() or part == "Reviews":
		return
	var here = Library.installed()
	var names = here.map(func(g): return g.rdns)
	var games = games_of(part, catalog, here, owned, Thicket.list("favourites"), Thicket.list("recent_games"), genre if %mainMenu.visible else "", query)
	for c in %Cards.get_children():
		%Cards.remove_child(c)
		c.queue_free()
	_covers.clear()
	var waiting = Thicket.waiting().map(func(b): return str(b.get("rdns", "")))
	var avoid = PlaceholderArt.avoiding(games)
	for g in games:
		var card = GameBig.instantiate()
		%Cards.add_child(card)
		card.show_game(g, avoid.get(g.rdns, -1))
		card.show_state("In review" if g.rdns in waiting or g.config.get("in_review") == true else "" if g.rdns in names else "Bought" if owned.has(g.rdns)
			else "In the store" if part != "Store" else "Free" if Service.says_free(g.config) else "")
		if !limits.may_open(g.rdns, g.config):  # a child asks first (510)
			card.show_locked(FamilyWords.rated(FamilyRules.rating_of(g.config)), Service.family.is_asked("app", g.rdns))
			card.ask_parent.connect(func(game): ask_parent(str(game.rdns)))
		card.chosen.connect(_on_card_chosen)
		_cover(card, g)
	%error.visible = games.is_empty()
	%Says.text = EMPTY[part] if part != "Store" or Service.connection.state == "connected" else "The store needs a connection."
	_show_genres()

func _cover(card:Control, g:Dictionary) -> void:
	var store = g.config.get("store") if g.config.get("store") is Dictionary else {}
	var images = store.get("images") if store.get("images") is Dictionary else {}
	var art = images.get("box_art") if images.get("box_art") is Dictionary else {}
	var sha = str(art.get("sha256", ""))
	if sha.length() != 64:
		return
	var first = !_covers.has(sha)
	_covers.get_or_add(sha, []).append(card)
	if first and (Service.connection.state == "connected" or FileAccess.file_exists("user://cache/images/" + sha)):
		Service.load_image({"sha256": sha})

func _show_genres() -> void:
	var all = {}
	for g in catalog.values():
		for x in genres_of(g):
			all[x] = true
	var names = all.keys()
	names.sort()
	for c in %Genres.get_children():
		%Genres.remove_child(c)
		c.queue_free()
	for x in ["All"] + names:
		var b = GenreButton.instantiate()
		b.text = x
		%Genres.add_child(b)
		b.pressed.connect(_on_genre_pressed.bind("" if x == "All" else x))

func _on_genre_pressed(which:String) -> void:
	genre = which
	refresh()

func _on_find_text_changed(text:String) -> void:
	query = text.strip_edges()
	refresh()

func _on_store_pressed() -> void:
	get_node("/root/MainWindow/Navi").open("Store")

func _on_library_pressed() -> void:
	get_node("/root/MainWindow/Navi").open("Library")

func _on_card_chosen(g:Dictionary) -> void:
	%GameInfo.open(g, owned.has(g.rdns))

#### Playing

func launch(rdns:String) -> void:
	if pid != -1 and OS.is_process_running(pid):
		%GameInfo.say("Another game is running.")
		return
	var g = Library.game(rdns)
	if g.is_empty():
		return
	match limits.refuses(rdns, catalog.get(rdns, g).config):
		"rating":
			ask_parent(rdns)
			return
		"time":
			get_node("/root/MainWindow").get_node("%TimesUp").open(limits.reason())
			return
	if !start(g):
		%GameInfo.say("The game didn't start.")
		return
	Thicket.used("recent_games", rdns)

## Starts g, as Library.game gives it. False if it can't.
func start(g:Dictionary) -> bool:
	if pid != -1 and OS.is_process_running(pid):
		return false
	var c = Library.command(g)
	pid = OS.create_process(c.program, c.args)
	if pid == -1:
		return false
	running = Tile.title_of(g)
	get_node("/root/MainWindow").game_running(true)
	$Watch.start()
	return true

## A child's time is over: closes the game that runs, and gives its name. Thicket can't save it for them.
func close_game() -> String:
	if pid == -1 or !OS.is_process_running(pid):
		return ""
	limits.close(pid, get_tree())
	return running

## Asks a parent whether this game is all right.
func ask_parent(rdns:String) -> void:
	if !Service.family.is_known():
		%GameInfo.say("Ask a parent. Thicket can send them the question once you're connected.")
	elif !Service.family.is_asked("app", rdns):
		Service.family.ask("app", rdns)

func _on_child_card_more_pressed() -> void:
	get_node("/root/MainWindow").get_node("%TimesUp").open()

func _on_child_card_settings_pressed() -> void:
	get_node("/root/MainWindow").open_family()

func _on_watch_timeout() -> void:
	if pid != -1 and OS.is_process_running(pid):
		return
	pid = -1
	$Watch.stop()
	get_node("/root/MainWindow").game_running(false)
