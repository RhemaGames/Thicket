extends PanelContainer
## The chat panel, in the look of OpenSeed's (412): posts, and a line to write one where you may.

signal send(text:String)
signal answered(yes:bool)

const Message = preload("res://elements/MessageBox.tscn")

var _shown := []

## list: [{name, at, user, title, text}], newest first; the newest shows at the bottom.
func show_messages(title:String, list:Array, empty:String, can_write:bool) -> void:
	%Title.text = title
	%Question.hide()
	%InputArea.visible = can_write
	%Hint.visible = can_write
	%Empty.visible = list.is_empty()
	%Empty.text = empty
	if list == _shown:
		return
	_shown = list.duplicate(true)
	for c in %Messages.get_children():
		%Messages.remove_child(c)
		c.queue_free()
	for i in range(list.size() - 1, -1, -1):
		var m = Message.instantiate()
		%Messages.add_child(m)
		m.show_message(list[i])
	await get_tree().process_frame
	await get_tree().process_frame
	%Scroll.scroll_vertical = int(%Scroll.get_v_scroll_bar().max_value)

func show_question(text:String) -> void:
	show_messages("Invitation", [], "", false)
	%Empty.hide()
	%Question.show()
	%Ask.text = text

func sent() -> void:
	%message.text = ""
	%message.editable = true
	%Note.text = ""

func failed(why:String) -> void:
	%message.editable = true
	%Note.text = why

func _on_message_text_submitted(_text:String) -> void:
	_on_send_pressed()

func _on_send_pressed() -> void:
	var text = %message.text.strip_edges()
	if text != "" and %message.editable:
		%message.editable = false
		%Note.text = ""
		send.emit(text)

func _on_yes_pressed() -> void:
	answered.emit(true)

func _on_no_pressed() -> void:
	answered.emit(false)
