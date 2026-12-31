extends Control

## What the bell opens (518): invites to answer here, and what happened to this account's builds and orders. A press beside it
## closes it. [member Service.notices] keeps the list.

signal open_group(uuid:String)
## A company was joined: what this account may do has changed.
signal company_joined()

const NoticeAsk = preload("res://elements/notice_ask.tscn")
const NoticeUpdate = preload("res://elements/notice_update.tscn")
const WIDTH = 440
const EDGE = 12  # from the window's sides

var agreements  # the agreement dialog beside it, from MainWindow
var _gone := {}  # the update dismissed last, for Undo
var _joined := ""  # the group joined just now, for Open

func _ready() -> void:
	Service.notices.changed.connect(show_notices)
	Service.notices.answered.connect(_on_answered)
	Service.notices.refused.connect(func(_ask, error):
		say(error)
		show_notices())
	show_notices()

## Shows it under top, a place in the window.
func open(top:float) -> void:
	%Panel.offset_top = top
	%Done.hide()
	%Undone.hide()
	say("")
	show()
	Service.notices.refresh()
	_fit()

func say(text:String) -> void:
	%Message.text = text
	%Message.visible = text != ""

func show_notices() -> void:
	for list in [%Asks, %Updates]:
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
	for a in Service.notices.asks:
		var row = NoticeAsk.instantiate()
		if %Asks.get_child_count() > 0:
			%Asks.add_child(HSeparator.new())
		%Asks.add_child(row)
		row.load_ask(a)
		row.answered.connect(_on_ask_answered.bind(row))
	for u in Service.notices.updates:
		var row = NoticeUpdate.instantiate()
		if %Updates.get_child_count() > 0:
			%Updates.add_child(HSeparator.new())
		%Updates.add_child(row)
		row.load_update(u)
		row.dismissed.connect(_on_update_dismissed)
	%AsksTitle.visible = !Service.notices.asks.is_empty()
	%NoAsks.visible = Service.notices.asks.is_empty()
	%UpdatesTitle.visible = !Service.notices.updates.is_empty()
	%MarkRead.visible = Service.notices.updates.any(func(u): return !u.read)
	_fit()

func _fit() -> void:
	if !is_node_ready() or size.x <= 0:
		return
	%Panel.custom_minimum_size.x = minf(WIDTH, size.x - EDGE * 2)
	%Panel.offset_right = -EDGE
	%Panel.offset_left = %Panel.offset_right - %Panel.custom_minimum_size.x
	%Scroll.custom_minimum_size.y = minf(%List.get_combined_minimum_size().y, maxf(120, size.y - %Panel.offset_top - 200))
	%Panel.reset_size.call_deferred()
	if is_inside_tree():  # a line that has just appeared knows its height only once it has a width
		await get_tree().process_frame
		%Panel.reset_size()

## Joining a company makes this account its staff, which takes that agreement first.
func _on_ask_answered(ask:Dictionary, join:bool, row) -> void:
	say("")
	var send = func():
		if is_instance_valid(row):
			row.wait(true)
		Service.notices.answer(ask, join)
	if join and ask.kind == "company":
		agreements.need(["staff"], send, "To join %s:" % ask.name)
	elif join and ask.kind == "family":
		agreements.need(["family"], send, "To join %s:" % ask.name)
	elif join and ask.kind == "child" and ask.invite.kind == "buy":
		say("Pay in your browser. The question goes once it's paid.")
		Service.family.pay(ask.invite, "game", true, func(ok, r): if !ok: say(str(r)))
	else:
		send.call()

func _on_answered(ask:Dictionary, joined:bool) -> void:
	%DoneText.text = ("%s hears that you said yes" if joined else "%s hears that you said no") % ask.name if ask.kind == "child" else ("You joined %s" if joined else "You declined %s") % ask.name
	_joined = str(ask.invite.get("group_uuid", "")) if joined and ask.kind == "group" else ""
	%Open.text = "Open group"
	%Open.visible = _joined != ""
	%Done.show()
	if joined and ask.kind == "company":
		company_joined.emit()
	_fit()

func _on_open_pressed() -> void:
	hide()
	open_group.emit(_joined)

## News can be put away; what asks for an answer waits for it (567).
func _on_update_dismissed(u:Dictionary) -> void:
	_gone = u
	Service.notices.dismiss(u)
	%UndoneText.text = "Dismissed “%s”" % str(u.title)
	%Undone.show()
	_fit()

func _on_undo_pressed() -> void:
	%Undone.hide()
	Service.notices.restore(_gone)
	_gone = {}

func _on_mark_read_pressed() -> void:
	Service.notices.mark_read()

func _on_gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		hide()

func _unhandled_key_input(event:InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()
