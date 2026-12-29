extends VBoxContainer

## One invite that waits for an answer, in the notifications dialog.

signal answered(ask:Dictionary, join:bool)

var ask:Dictionary

## a: an entry of Service.notices.asks.
func load_ask(a:Dictionary) -> void:
	ask = a
	%Face.person = str(a.name)
	%Title.text = str(a.title)
	%About.text = str(a.about)

## Its buttons wait while the answer is on its way.
func wait(on:bool) -> void:
	%Join.disabled = on
	%Decline.disabled = on

func _on_answer_pressed() -> void:
	answered.emit(ask, false)

func _on_join_pressed() -> void:
	answered.emit(ask, true)
