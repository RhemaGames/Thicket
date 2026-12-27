extends Control
## The first scene (0.4.5, 407): opens the arcade's screen or the desktop, asking which this machine is when nothing
## says so (Backend/app_mode.gd).

const AppMode = preload("res://Backend/app_mode.gd")
const SCENES = {AppMode.ARCADE: "res://BG/loading.tscn", AppMode.DESKTOP: "res://MainWindow.tscn"}
## The desktop grows with windows larger than DESKTOP_SIZE. Smaller ones get less room, not smaller text, down to
## DESKTOP_LEAST; from there it shrinks.
const DESKTOP_SIZE = Vector2i(1600, 900)
const DESKTOP_LEAST = Vector2i(1024, 640)

func _ready() -> void:
	var mode = AppMode.decide(OS.get_cmdline_user_args(), AppMode.thicket_os(), AppMode.saved(), AppMode.ran_before())
	if mode != "":
		if AppMode.saved() in ["", AppMode.ASKING] and AppMode.from_args(OS.get_cmdline_user_args()) == "":
			AppMode.save(mode)
		open.call_deferred(mode)
		return
	AppMode.save(AppMode.ASKING)
	Service.from_peer.connect(_on_from_peer)
	Service.connection_up = true  # this machine's own service, if there is one
	$Wait.start()

## An arcade's service answered, however late: nobody has to say so.
func _on_from_peer(_id, type, _data) -> void:
	if type == "hello" and Service.on_arcade():
		_choose(AppMode.ARCADE)

func _on_wait_timeout() -> void:
	%Question.visible = true
	%Desktop.grab_focus()

func _on_desktop_pressed() -> void:
	_choose(AppMode.DESKTOP)

func _on_arcade_pressed() -> void:
	_choose(AppMode.ARCADE)

func _choose(mode:String) -> void:
	if is_queued_for_deletion() or $Wait.has_meta("done"):
		return
	$Wait.set_meta("done", true)
	$Wait.stop()
	Service.from_peer.disconnect(_on_from_peer)
	Service.connection_up = false  # the screen that opens connects its own way
	AppMode.save(mode)
	open(mode)

func open(mode:String) -> void:
	if mode == AppMode.DESKTOP:
		desktop_window(get_window())
	get_tree().change_scene_to_file(SCENES[mode])

## The desktop's window, now and at every size it gets.
static func desktop_window(w:Window) -> void:
	_fit(w)
	if !w.size_changed.is_connected(_fit.bind(w)):
		w.size_changed.connect(_fit.bind(w))
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

static func _fit(w:Window) -> void:
	w.content_scale_size = w.size.clamp(DESKTOP_LEAST, DESKTOP_SIZE)
