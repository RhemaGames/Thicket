extends PanelContainer
## The game that was chosen on the Games page (411): its page, and Download, Buy, Update, Play, Favorite and Remove.
## A download goes to user://cache first; Thicket checks who made it and every byte, then installs it.

signal play(rdns:String)
## A game was installed or removed.
signal changed()

const AskParent = preload("res://addons/thicket_design/components/family/ask_parent.gd")
const FamilyRules = preload("res://addons/thicket_sdk/network/family_rules.gd")
const FamilyWords = preload("res://addons/thicket_design/components/family/family_words.gd")
const FileSize = preload("res://addons/thicket_design/components/file_size.gd")
const Library = preload("res://Backend/game_library.gd")
const Tile = preload("res://elements/game_tile.gd")
const Card = preload("res://elements/GameBig.gd")
const Details = preload("res://elements/game_details.gd")
const PriceButton = preload("res://elements/price_button.gd")
const NOT_BOUGHT = "This game has to be bought first"

var limits                   # family_time.gd, from Games
var game:Dictionary = {}
var owned := false
var build:Dictionary = {}    # its newest published build, once known
var product:Dictionary = {}  # what it's sold as, {} if it's free
var in_review:Dictionary = {}  # the newest one that waits for review, for its company and reviewers (465)
var _known := false          # its builds are in
var _priced := false         # what it costs is in: until then nothing offers to download or buy it
var _busy := ""              # sha256 of the download that's going, of this game or another
var _busy_game:Dictionary = {}
var _busy_build:Dictionary = {}
var _getting := false        # a child waits for the server's yes to a free game (510)
var _order := ""             # the sale that was started here

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.network_info.connect(_on_network_info)
	Service.payment_updated.connect(_on_payment)
	Service.family.changed.connect(func(): if visible: _show())

func open(g:Dictionary, is_owned:bool) -> void:
	game = g
	owned = is_owned
	build = {}
	in_review = {}
	product = {}
	_order = ""
	_getting = false
	_known = false
	_priced = false
	_reset_remove()
	%Title.text = Tile.title_of(g)
	%Company.text = Card.company_of(g)
	%Facts.text = Details.facts_of(g, int(Thicket.list("plays").get(g.rdns, 0)))
	%About.text = Details.about_of(g)
	%Placeholder.show_game(g)
	say("")
	visible = true
	if Service.connection.state == "connected":
		Service.get_products("", "app", g.rdns, _on_products.bind(g.rdns))
		Service.request_files(g.rdns, "game")
	_show()
	if %Play.visible:
		%Play.grab_focus()

func close() -> void:
	visible = false

func say(text:String) -> void:
	%Note.text = text

func _on_products(ok, list, rdns:String) -> void:
	if rdns != str(game.get("rdns", "")):
		return
	product = {}
	_priced = ok and list is Array
	if _priced:
		for p in list:
			if str(p.get("ref", "")) == rdns and p.get("active", true) == true and int(p.get("amount", 0)) > 0:
				product = p
	else:
		say("Thicket didn't say what this costs. Close this and try again.")
	_show()

func _on_from_peer(_id, type, data) -> void:
	match type:
		"files":
			if data.app is String and data.app == str(game.get("rdns", "-")) and data.type == "game":
				build = Library.newest(data.files)
				in_review = Library.newest(data.files, true)
				if int(in_review.get("signed_at", 0)) < int(build.get("signed_at", 0)):
					in_review = {}
				if build.is_empty():
					build = in_review
				_known = true
				_show()
		"app_got":
			if _getting and str(data.rdns) == str(game.get("rdns", "")):
				_getting = false
				_download()
		"file_progress":
			if _busy != "" and str(data.sha256) == _busy:
				%Progress.value = 100.0 * float(data.done) / maxf(float(data.total), 1.0)
		"file_downloaded":
			if _busy != "" and str(data.sha256) == _busy:
				_install(str(data.path))

func _on_network_info(type, info) -> void:
	if type == "error" and info is Dictionary and str(info.get("kind", "")) == "file.fetch" and _busy != "":
		_busy = ""
		Thicket.downloading = ""
		_show()
		say(str(info.error) if str(info.error) == NOT_BOUGHT else "The download stopped: %s. Press Download to go on." % info.error)
	elif type == "error" and info is Dictionary and str(info.get("kind", "")) == "app.got" and _getting:
		_getting = false
		_show()
		_refused(str(info.error), "get", str(game.rdns))

## A child was refused something: says so, and offers to ask a parent.
func _refused(error:String, kind:String, ref:String) -> void:
	say(error)
	AskParent.offer(self, Service.family, error, kind, ref, say)

func _on_ask_pressed() -> void:
	if !Service.family.is_known():
		say("Thicket can send the question once you're connected.")
	else:
		Service.family.ask("app", str(game.rdns))

func _on_payment(info:Dictionary) -> void:
	if _order == "" or str(info.get("order_id", "")) != _order:
		return
	if str(info.status) == "paid":
		_order = ""
		owned = true
		say("Thank you. You can download it now.")
		_show()
	elif str(info.status) in ["failed", "expired"]:
		_order = ""
		say("The payment didn't go through.")

## Shows the buttons that apply now.
func _show() -> void:
	var here = Library.game(str(game.get("rdns", "")))
	var installed = !here.is_empty()
	var paid = !product.is_empty() and !owned
	var update = installed and !build.is_empty() and str(build.sha256) != str(here.sha256)
	var locked = limits != null and !limits.may_open(str(game.get("rdns", "")), game.get("config"))  # a child asks first (510)
	var asked = Service.family.is_asked("app", str(game.get("rdns", "")))
	%Ask.visible = locked and installed
	%Ask.disabled = asked
	%Ask.text = "Asked a parent" if asked else "Ask a parent"
	if locked and installed:
		say("%s. A parent has to say yes." % FamilyWords.rated(FamilyRules.rating_of(game.get("config"))))
	%Play.visible = installed and !locked
	%Remove.visible = installed
	%Buy.visible = paid and !installed
	%Buy.text = "Buy  " + PriceButton.money(int(product.get("amount", 0)), str(product.get("currency", "usd")))
	%Download.visible = !build.is_empty() and (update or (!installed and _priced and !paid))
	%Download.text = "Update" if update else "Download  " + FileSize.text(int(build.get("size", 0)))
	%Download.disabled = _busy != "" or _getting
	%Free.visible = _priced and product.is_empty() and !installed and Service.says_free(game.get("config", {}))
	%Review.visible = !in_review.is_empty()
	if %Review.visible:
		var version = Library.version_of(in_review)
		%Review.text = "In review: only its company and reviewers have it." if build == in_review else "Version %s is in review." % version if version != "" else "A newer version is in review."
	%Remove.disabled = _busy != ""
	%Favorite.set_pressed_no_signal(Thicket.in_list("favourites", str(game.get("rdns", ""))))
	%Progress.visible = _busy != "" and str(_busy_game.get("rdns", "")) == str(game.get("rdns", "-"))
	if _known and build.is_empty() and !installed and %Note.text == "":
		say("There's no version for this computer yet.")

func _on_download_pressed() -> void:
	if build.is_empty() or _busy != "":
		return
	if Thicket.downloading != "":
		say("Another download is running. Try again when it's done.")
		return
	if OS.get_name() != "Linux":
		say("Thicket's games run on Linux only for now.")
		return
	if %Free.visible and !owned and Service.can_get_free_apps():  # 504: it goes in the account's library, so its company knows how many have it
		if !Thicket.logged_in():
			say("Log in to get free games.")
			return
		Service.get_free_app(str(game.rdns))
		if limits.is_child():  # "app_got" comes first
			_getting = true
			_show()
			return
	_download()

func _download() -> void:
	_busy = str(build.sha256)
	Thicket.downloading = _busy
	_busy_game = game
	_busy_build = build
	%Progress.value = 0
	say("")
	_show()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://cache/games"))
	Service.file_fetch(build, "user://cache/games/" + _busy)

func _install(path:String) -> void:
	var g = _busy_game
	var info = {"sha256": _busy, "version": Library.version_of(_busy_build), "config": _kept(g.config)}
	var err = Library.install(g.rdns, path, info)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_busy = ""
	Thicket.downloading = ""
	if str(game.get("rdns", "")) == g.rdns:
		say(err if err != "" else "Ready to play.")
	_show()
	changed.emit()

## The parts of a game's config the library shows, without pictures' bytes (they don't fit JSON).
static func _kept(config:Dictionary) -> Dictionary:
	var out = {}
	for k in ["project", "store", "input", "rating"]:
		if config.get(k) is Dictionary:
			out[k] = config[k]
	return out

func _on_buy_pressed() -> void:
	if !Thicket.logged_in():
		say("Log in to buy games.")
		return
	say("Pay in your browser. This changes by itself once it's paid.")
	Service.checkout([{"product_id": product.uuid, "qty": 1}], "game", "", false, true, func(ok, r):
		if ok:
			_order = str(r.order_id)
		else:
			if Service.family.is_limit(str(r)):
				_refused(str(r), "buy", str(product.uuid))
			else:
				say("Can't start the sale: %s" % r))

func _on_play_pressed() -> void:
	say("")
	play.emit(str(game.rdns))

func _on_favorite_toggled(on:bool) -> void:
	Thicket.set_in_list("favourites", str(game.rdns), on)

## Asks once: the button says so, and a second press removes it.
func _on_remove_pressed() -> void:
	if %Remove.text == "Remove":
		%Remove.text = "Really remove?"
		return
	_reset_remove()
	Library.uninstall(str(game.rdns))
	say("Removed.")
	_show()
	changed.emit()

func _reset_remove() -> void:
	%Remove.text = "Remove"

func _on_close_pressed() -> void:
	close()
