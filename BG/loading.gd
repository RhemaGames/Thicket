extends Node2D

var current_bg = 0
@onready var game_list = $GameList

var initial_window_size
## 0.4.0 (296): the kiosk's look as consoles set it: backgrounds (sha256 of each, else the location's background, else
## the app's own shared Background images), how one gives way to the next (cut, fade, slide) and how often, music
## and its volume, and seconds idle before attract mode (0: never).
const Kiosk = preload("res://Backend/kiosk.gd")
const GameTile = preload("res://elements/game_tile.gd")
const TRANSITION_SECS = 1.2
const ONE_GAME_IDLE = 60  # with one game (536), attract mode comes back after this long when the look has none
var look:Dictionary = {}
var _bg_shas:Array = []
var _bg_index := -1
var _front:TextureRect  # the background showing now
var _logo:Texture2D = null
var _playing := false
var _location_name := ""
var _server_name := ""  # what Attract says when the location has no name (528)

func _ready() -> void:
	preload("res://Backend/look.gd").apply(get_tree().root)
	_front = %BgA
	$GameList.kiosk = %Kiosk
	get_viewport().gui_focus_changed.connect(func(_c): _woke())
	Service.auth.connect(func(type, _data): if type == "login": _woke())
	# Diagnosis loads the config and connects to the service before this runs.
	if Config.data.is_empty():
		Config.loaded.connect(_on_config_loaded, CONNECT_ONE_SHOT)
	else:
		$Timer.start()
	get_window().size_changed.connect(screen_resize)
	# The size the background is laid out for. Not the window's: start.gd opens this scene once it's full screen (407).
	initial_window_size = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	screen_resize()
	if get_window().mode == 3:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_config_loaded():
	$Timer.start()

func _on_timer_timeout() -> void:
	if _bg_shas.is_empty():
		call_deferred("change_background")
	else:
		next_background()

func _input(event):
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventScreenTouch \
			or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		if %Attract.visible:
			%Attract.hide_attract()
			get_viewport().set_input_as_handled()
			_woke()
			if event.is_action_pressed("Start") and !game_list.only().is_empty():
				game_list.toggle()
			return
		_woke()
	if event.is_action_pressed("ui_fullscreen"):
		if get_tree().root.mode != 3:
			get_tree().root.mode = 3
		else:
			get_tree().root.mode = 0
	if event.is_action_pressed("Start"):
		game_list.toggle()
	elif _is_back(event) and !game_list.only().is_empty() and !game_list.visible and _at_rest():
		game_list.visible = true  # with one game Start opens it, so This machine and play time are reached this way
		get_viewport().set_input_as_handled()

## Escape, or B or Select on a controller.
static func _is_back(event:InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]

## Nothing is up over the background, and no game runs.
func _at_rest() -> bool:
	return $GameList.pid == -1 and !(%LockScreen.visible or $Setup.visible or $Machine.visible)

func change_background():
	var data = Config.data.get("shared", {}).get("Background", {}).get("Image", {}).get("data", {})
	if data.is_empty():
		return
	if current_bg < data.keys().size()-1:
		current_bg += 1
	else:
		current_bg = 0
	var image = Config.to_image(data[data.keys()[current_bg]])
	if image:
		$Sprite2D.texture = ImageTexture.create_from_image(image)

func screen_resize():
	var screen_size = get_window().size
	$Camera2D.position = screen_size / 2
	$Diagnosis.position = screen_size / 2
	$Sprite2D.position = screen_size / 2
	$Clouds.position = screen_size / 2
	
	var x = float(screen_size.x) / float(initial_window_size.x)
	var y = float(screen_size.y) / float(initial_window_size.y)
	
	$Sprite2D.scale = Vector2(x,y)
	$Clouds.scale = Vector2(x,y) * 4
	if y <= x:
		$Diagnosis.scale = Vector2(y,y) * 0.6
	else:
		$Diagnosis.scale = Vector2(x,x) * 0.6

	


#### 0.4.0 (296): the look, attract mode, the lock and the location

func _on_look_changed(l:Dictionary) -> void:
	look = l
	_bg_shas = (l.get("kiosk_backgrounds") if l.get("kiosk_backgrounds") is Array else []).filter(func(x): return str(x).length() == 64)
	if _bg_shas.is_empty() and str(%Kiosk.location.get("background_sha256", "")).length() == 64:
		_bg_shas = [str(%Kiosk.location.background_sha256)]
	$Timer.wait_time = clampf(float(l.get("kiosk_background_secs", 20)), 3.0, 3600.0)
	_bg_index = -1
	if !_bg_shas.is_empty():
		next_background()
	_music(str(l.get("kiosk_music", "")), int(l.get("kiosk_music_volume", 50)))
	_woke()

## Shows the next of the backgrounds, with the chosen transition.
func next_background() -> void:
	if _bg_shas.is_empty():
		return
	_bg_index = (_bg_index + 1) % _bg_shas.size()
	%Kiosk.fetch(str(_bg_shas[_bg_index]), func(path):
		var tex = Kiosk.texture_of(path)
		if tex:
			show_background(tex, str(look.get("kiosk_transition", "fade"))))

## Puts tex on the back view and brings it in: "cut" at once, "fade" over it, "slide" in from the right.
func show_background(tex:Texture2D, transition:String) -> void:
	var back = %BgB if _front == %BgA else %BgA
	back.texture = tex
	back.position = Vector2.ZERO
	$Sprite2D.visible = false  # the plain backdrop goes once there are images
	var t = create_tween().set_parallel(true)
	match transition:
		"cut":
			back.modulate.a = 1.0
			_front.modulate.a = 0.0
		"slide":
			var w = get_viewport().get_visible_rect().size.x
			back.modulate.a = 1.0
			back.position.x = w
			t.tween_property(back, "position:x", 0.0, TRANSITION_SECS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			t.tween_property(_front, "position:x", -w, TRANSITION_SECS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_:
			back.modulate.a = 0.0
			t.tween_property(back, "modulate:a", 1.0, TRANSITION_SECS)
			t.tween_property(_front, "modulate:a", 0.0, TRANSITION_SECS)
	back.move_to_front()
	_front = back

func _music(sha:String, volume:int) -> void:
	%Music.volume_db = linear_to_db(clampf(volume / 100.0, 0.0, 1.0)) if volume > 0 else -80.0
	if sha.length() != 64:
		%Music.stop()
		%Music.set_meta("sha", "")
		return
	if %Music.get_meta("sha", "") == sha and %Music.playing:
		return
	%Kiosk.fetch(sha, func(path):
		var stream = Kiosk.music_of(path)
		if stream == null:
			push_warning("The kiosk's music isn't Ogg Vorbis or MP3")
			return
		%Music.set_meta("sha", sha)
		%Music.stream = stream
		if $GameList.pid == -1:
			%Music.play())

## Something was pressed, or a game ended: attract mode, and logging the player out (404), wait again from now.
func _woke() -> void:
	if str(Service.network_data.get("id", "")) != "":
		%PlayerIdle.start()
	var secs = int(look.get("kiosk_attract_secs", 0))
	if secs <= 0 and %Kiosk.only_game != "":
		secs = ONE_GAME_IDLE
	if secs > 0:
		%Idle.start(secs)
	else:
		%Idle.stop()

## Nobody touched the arcade for a while: whoever is logged in is logged out, so the next player isn't them. Not during
## a game (its end starts the wait again) or setup.
func _on_player_idle_timeout() -> void:
	if $GameList.pid != -1:
		return
	if $Setup.visible:
		%PlayerIdle.start()
	elif str(Service.network_data.get("id", "")) != "":
		Service.account_logout(true)

func _on_idle_timeout() -> void:
	if !_at_rest():
		_woke()
		return
	$GameList.visible = false
	var one = $GameList.only()
	%Attract.show_attract(_location_name if _location_name != "" else _server_name, _logo, GameTile.title_of(one) if !one.is_empty() else "")

## With one game (536) the arcade rests in attract mode, which says what Start opens; else a wait brings it.
func _rest() -> void:
	if !$GameList.only().is_empty() and !$GameList.visible and _at_rest():
		_on_idle_timeout()

func _on_only_game_changed(_rdns:String) -> void:
	_woke()
	if %Attract.visible:
		_on_idle_timeout()
	else:
		_rest()

func _process(_delta:float) -> void:
	var playing = $GameList.pid != -1
	if _playing and !playing:
		_woke()
		_rest()
	_playing = playing
	# The corner code of the main view; the game list has its own (403)
	%Corner.visible = !(playing or $Setup.visible or $GameList.visible or $Machine.visible or %LockScreen.visible or %Attract.visible)
	# The music rests while a game plays
	if %Music.stream and $GameList.pid != -1 and %Music.playing:
		%Music.stop()
	elif %Music.stream and $GameList.pid == -1 and !%Music.playing and %Music.get_meta("sha", "") != "":
		%Music.play()

func _on_lock_changed(on:bool, message:String) -> void:
	%LockScreen.show_lock(on, message, _logo)
	if on:
		$GameList.visible = false
		%Attract.hide_attract()

func _on_location_changed(info:Dictionary) -> void:
	_location_name = str(info.get("name", ""))
	_server_name = str(info.get("server_name", ""))
	_logo = null
	$GameList.show_location(_location_name, null)
	var logo_sha = str(info.get("logo_sha256", ""))
	if logo_sha.length() == 64:
		%Kiosk.fetch(logo_sha, func(path):
			_logo = Kiosk.texture_of(path)
			$GameList.show_location(_location_name, _logo)
			%LockScreen.set_logo(_logo))
	if look.get("kiosk_backgrounds", []).is_empty() and str(info.get("background_sha256", "")).length() == 64:
		_on_look_changed(look)
