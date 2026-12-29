extends PanelContainer
## A child's time is over for today (510): which game was closed, when they can play again, and asking for more.

const Words = preload("res://addons/thicket_design/components/family/family_words.gd")

func _ready() -> void:
	%AskTime.use(Service.family)
	Service.family.time.connect(func(left, _why, _again): if left != 0: hide())
	Service.auth.connect(func(type, _data): if type == "logout": hide())

## reason: family_time.gd's. closed: the game that was closed, "" if none was. Without a reason it only asks for more time.
func open(reason := {}, closed := "") -> void:
	var me = Service.family.me()
	%Title.visible = !reason.is_empty()
	%About.visible = !reason.is_empty()
	if !reason.is_empty():
		%Title.text = "It's bedtime" if reason.why == "bed" else "Time's up for today"
		%About.text = ("Thicket closed %s. " % closed if closed != "" else "") + "You can play again %s." % Words.when(int(reason.again))
	%AskTime.visible = !me.is_empty() and me.settings.more_time  # asking takes a connection
	show()
	%Close.grab_focus()

func _on_log_out_pressed() -> void:
	hide()
	Service.account_logout()

func _unhandled_key_input(event:InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()
