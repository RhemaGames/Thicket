extends Control
## Thicket on someone's own computer (the 2020 app, repaired for 0.4.5, 409): the top bar, the pages that slide up from
## below, the nav buttons and the music bar. start.gd opens it; an arcade opens BG/loading.tscn instead.

signal loading_complete()

## The pages that slide in, by the name of their animation in WindowContainer/AnimationPlayer.
const PAGES = ["Games", "Music", "Social", "Settings", "Apps"]
const PAGE_IN = 3.0   # the animation's speed: the original's
const PAGE_OUT = 5.0
const Confirm = preload("res://addons/thicket_design/components/confirm.gd")
const DRAWN = Vector2i(1900, 1060)

## The page that's up, or "" for the background alone.
var page := ""
var _next := ""  # the page to bring in once the last one is out
var _wanted := ""  # the page someone pressed before logging in: it opens once they have
var _loaded := false

func _ready() -> void:
	Thicket.settings_load()
	Thicket.apply_look()
	if Thicket.settings.full_screen:
		Thicket.apply_full_screen()
	$background/SubViewport.add_child(load("res://BG/dancing.tscn").instantiate())
	Thicket.begin()
	Service.ask_before_quit()
	$background.resized.connect(_fit_background)
	_fit_background()
	Service.auth.connect(_on_auth)
	Service.connection_state.connect(_on_connection_state)
	%Notifications.agreements = %Agreements
	%Notifications.company_joined.connect(Service.request_companies)
	Service.notices.changed.connect(func(): %Bell.count = Service.notices.count())
	Service.notices.watch()
	%Bell.visible = Thicket.logged_in()
	$Loading.start()

func _input(event:InputEvent) -> void:
	if event is InputEventKey and event.pressed and !event.echo and event.keycode in [KEY_F10, KEY_F11]:
		Thicket.set_full_screen(get_window().mode < Window.MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()

## The background was drawn for a window of DRAWN: it covers a window of any other shape, without stretching.
func _fit_background() -> void:
	var drawn = Vector2(DRAWN)
	var cover = maxf($background.size.x / drawn.x, $background.size.y / drawn.y)
	if cover > 0:
		$background/SubViewport.size_2d_override_stretch = true
		$background/SubViewport.size_2d_override = Vector2i(($background.size / cover).ceil())

#### Pages

## Slides which up, after what's there has gone down. "" goes back to the background.
func show_page(which:String) -> void:
	if which == page:
		return
	_next = which
	var player:AnimationPlayer = $WindowContainer/AnimationPlayer
	if page != "":
		var was = page
		page = ""
		player.play(was, -1, -PAGE_OUT, true)
	elif !player.is_playing():
		_bring_in()
	show_where(which)

func _bring_in() -> void:
	if _next == "":
		return
	page = _next
	_next = ""
	$WindowContainer/AnimationPlayer.play(page, -1, PAGE_IN)

func _on_AnimationPlayer_animation_finished(_anim_name) -> void:
	_bring_in()

## The word beside the icon says what's open (487): "Games", or "Games · Store". On Home it's "Thicket".
func show_where(which:String, part := "") -> void:
	$TopBar/Controls/Home.text = "Thicket" if which == "" else which if part == "" else "%s · %s" % [which, part]

func _on_icon_gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_Home_pressed()

func _on_Home_pressed() -> void:
	_wanted = ""
	show_page("")
	$Navi.nav_buttons("main")

func _on_Settings_pressed() -> void:
	$Navi.open("Settings")

func _on_Social_pressed() -> void:
	$Navi.open("Social")

func _on_Games_pressed() -> void:
	$Navi.open("Games")

func _on_Audio_pressed() -> void:
	$Navi.open("Music")

## Invites and updates (518), under the bell.
func _on_bell_pressed() -> void:
	%Notifications.open($TopBar.size.y + 8)

## The bar at the bottom would cover the agreement's buttons.
func _on_agreements_visibility_changed() -> void:
	$Navi.visible = !%Agreements.visible

## A group just joined: its page.
func _on_open_group(uuid:String) -> void:
	$Navi.open("Social")
	$WindowContainer/Social.view("group", uuid)

## The Store, with its field ready (544).
func _on_Search_pressed() -> void:
	$Navi.open("Games")
	if Thicket.has_account():  # without one it asks for a login first
		$Navi.open("Store")
		$WindowContainer/Games.find()

func _on_Account_pressed() -> void:
	$Navi.open("Settings")
	$Navi.open("Account")

func _on_Power_pressed() -> void:
	ask_close()

func _notification(what:int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		ask_close.call_deferred()  # the tree is busy while it tells everyone

## The power button and the window's own close both ask first (485).
func ask_close() -> void:
	if Confirm.open_in(self) and Confirm.open_in(self).has_meta("close"):
		return
	Confirm.ask(self, "Close Thicket?", close_text(), "Close Thicket", Service.quit, false, "Stay").set_meta("close", true)

## What closing now means for a game or a download.
func close_text() -> String:
	var out = []
	if Thicket.playing:
		out.append("A game is still running. It stays open.")
	if Thicket.downloading != "":
		out.append("A download isn't finished. Press Download again next time, and it goes on from where it was.")
	return " ".join(out)

## A game was started from here, or has ended: while one runs, nothing here moves or plays.
func game_running(on:bool) -> void:
	Thicket.playing = on
	%FamilyTime.playing(on)
	still(on)
	if on:
		$WindowContainer/Music.pause()

## A child's game stops soon (510). It covers this window, so the computer's own notification and a note say it.
func _on_family_time_warned(minutes:int) -> void:
	var text = "%d minute%s left to play today. Save your game." % [minutes, "" if minutes == 1 else "s"]
	OS.create_process("notify-send", ["--app-name=Thicket", "Thicket", text])
	get_window().request_attention()
	$FamilyTime/Note.play()

func _on_family_time_over() -> void:
	var closed = $WindowContainer/Games.close_game()
	%TimesUp.open(%FamilyTime.reason(), closed)
	get_window().grab_focus()

## The family's page, under Social (510).
func open_family() -> void:
	$Navi.open("Social")
	$WindowContainer/Social.view("family", "")

## Stops the moving background, for a game or the benchmark.
func still(on:bool) -> void:
	$background/SubViewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS
	$background.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT

#### Starting and the login

## Connected, or not reachable: either way the app opens. Nobody logged in sees Welcome.
func _on_Loading_alldone() -> void:
	if _loaded:
		return
	_loaded = true
	$Loading.hide()
	loading_complete.emit()
	var first = Thicket.settings.start_page
	if first in PAGES and page == "" and (first == "Settings" or Thicket.has_account()) and (first != "Apps" or Thicket.settings.Apps):
		$Navi.open(first)
	if !Thicket.logged_in() and Service.session_token == "":
		$Wizards/Welcome.open()

func _on_auth(type, data) -> void:
	if Service.is_drop(type, data):
		return  # 525: a short drop, and the login comes back by itself
	%Bell.visible = Thicket.logged_in()
	if !Thicket.logged_in():
		%Notifications.hide()
	match type:
		"login":
			$Wizards/Welcome.hide()
			if _wanted != "":
				var to = _wanted
				_wanted = ""
				$Navi.open(to)
		"logout", "resume_failed", "deleted":
			if !Thicket.has_account():
				_on_Home_pressed()  # nothing of the account stays on screen (484)
			if _loaded:
				$Wizards/Welcome.open()

## A page that needs an account was pressed with nobody logged in (486): the login opens, and after it the page.
func log_in_for(which:String) -> void:
	$Wizards/Login.open()
	_wanted = which

func _on_login_visibility_changed() -> void:
	if !$Wizards/Login.visible and !Thicket.logged_in():
		_wanted = ""  # "Not now"

func _on_connection_state(state:Dictionary) -> void:
	if state.state in ["connected", "failed"]:
		$Loading.finish()

func _process(_delta:float) -> void:
	$TopBar/Time.text = Time.get_time_string_from_system().left(5)
