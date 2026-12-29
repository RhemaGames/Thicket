extends VBoxContainer

## One invite that waits for an answer, in the notifications dialog.

const FamilyWords = preload("res://addons/thicket_design/components/family/family_words.gd")

signal answered(ask:Dictionary, join:bool)

var ask:Dictionary

## a: an entry of Service.notices.asks.
func load_ask(a:Dictionary) -> void:
	ask = a
	%Face.person = str(a.name)
	%Title.text = str(a.title)
	%About.text = str(a.about)
	if a.kind == "child":  # a question for a parent
		var words = FamilyWords.buttons(a.invite, int(a.minutes))
		%Decline.text = words[0]
		%Join.text = words[1]

## Its buttons wait while the answer is on its way.
func wait(on:bool) -> void:
	%Join.disabled = on
	%Decline.disabled = on

func _on_answer_pressed() -> void:
	answered.emit(ask, false)

func _on_join_pressed() -> void:
	answered.emit(ask, true)
