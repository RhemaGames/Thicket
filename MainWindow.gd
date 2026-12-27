extends Control
## Thicket on someone's own computer (the 2020 app, repaired for 0.4.5, 409): the top bar, the pages that slide up from
## below, the nav buttons and the music bar. start.gd opens it; an arcade opens BG/loading.tscn instead.

signal loading_complete()

## The pages that slide in, by the name of their animation in WindowContainer/AnimationPlayer.
const PAGES = ["Games", "Music", "Social", "Settings", "Apps"]
const PAGE_IN = 3.0   # the animation's speed: the original's
const PAGE_OUT = 5.0
const DRAWN = Vector2i(1900, 1060)

## The page that's up, or "" for the background alone.
var page := ""
var _next := ""  # the page to bring in once the last one is out
var _loaded := false

func _ready() -> void:
	Thicket.settings_load()
	Thicket.apply_look()
	if Thicket.settings.full_screen:
		Thicket.apply_full_screen()
	$background/SubViewport.add_child(load("res://BG/dancing.tscn").instantiate())
	Thicket.begin()
	$background.resized.connect(_fit_background)
	_fit_background()
	Service.auth.connect(_on_auth)
	Service.connection_state.connect(_on_connection_state)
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
	$TopBar/HBoxContainer2/Nav.text = "Applications" if which == "Apps" else which

func _bring_in() -> void:
	if _next == "":
		return
	page = _next
	_next = ""
	$WindowContainer/AnimationPlayer.play(page, -1, PAGE_IN)

func _on_AnimationPlayer_animation_finished(_anim_name) -> void:
	_bring_in()

func _on_Home_pressed() -> void:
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

func _on_Search_pressed() -> void:
	$Navi.open("Games")
	$Navi.open("Search")

func _on_Account_pressed() -> void:
	$Navi.open("Settings")
	$Navi.open("Account")

func _on_Power_pressed() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()

## A game was started from here, or has ended: while one runs, nothing here moves or plays.
func game_running(on:bool) -> void:
	Thicket.playing = on
	still(on)
	if on:
		$WindowContainer/Music.pause()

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
	if first in PAGES and page == "" and (first != "Apps" or Thicket.settings.Apps):
		$Navi.open(first)
	if !Thicket.logged_in() and Service.session_token == "":
		$Wizards/Welcome.open()

func _on_auth(type, _data) -> void:
	match type:
		"login":
			$Wizards/Welcome.hide()
		"logout", "resume_failed":
			if _loaded:
				$Wizards/Welcome.open()

func _on_connection_state(state:Dictionary) -> void:
	if state.state in ["connected", "failed"]:
		$Loading.finish()

func _process(_delta:float) -> void:
	$TopBar/Time.text = Time.get_time_string_from_system().left(5)
