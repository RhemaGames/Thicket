extends PanelContainer

## An account agreement (465): its text, "I'm 18 or older and I agree", and Agree. need() is how a page asks for one before
## something new. The server keeps the signed yes, and refuses what's new without it, whatever a page does.
## The same scene is in the Dashboard, the Manager and the companion: change them all.

## docs or required are new.
signal changed

const WIDTH = 680

var required := false  # this network asks for them: it has a primary company
var docs:Array = []    # as Service.request_agreements gives them
var _asked:Array = []  # the docs this dialog offers now: any one of them will do
var _doc:Dictionary = {}
var _then := Callable()
var _pending := []     # [names, then, why] waiting for the list

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.network_info.connect(_on_network_info)
	Service.auth.connect(func(type, data): if type == "logout" and !Service.is_drop(type, data): forget())
	resized.connect(_fit)
	%VBox.minimum_size_changed.connect(_fit, CONNECT_DEFERRED)

## doc's row, or {}.
func row(doc:String) -> Dictionary:
	for d in docs:
		if d.doc == doc:
			return d
	return {}

## Forgets whose answers it has, when the account logs out.
func forget() -> void:
	docs = []
	required = false
	_pending = []
	close()

## Calls then() if the account agreed to the current version of one of names, or this server doesn't ask. Else shows it, and
## calls then() once they agree. why: a line above the text.
func need(names:Array, then:Callable, why := "") -> void:
	if !Service.has_agreements():
		then.call()
	elif docs.is_empty():
		_pending = [names, then, why]
		Service.request_agreements()
	elif !required or names.any(func(n): return row(n).get("current", false)):
		then.call()
	else:
		ask(names, then, why)

## Shows the agreements names; one that's agreed to already is only there to read.
func ask(names:Array, then := Callable(), why := "") -> void:
	_asked = names.map(row).filter(func(d): return !d.is_empty())
	if _asked.is_empty():
		return
	_then = then
	%Why.text = why
	%Why.visible = why != ""
	%Which.visible = _asked.size() > 1
	%Which.clear()
	for d in _asked:
		%Which.add_item(str(d.title))
	show()
	show_doc(_asked[0])

func show_doc(d:Dictionary) -> void:
	_doc = d
	%Heading.text = str(d.title)
	%Meta.text = "Version %d%s" % [int(d.version), ", a draft" if d.draft else ""]
	%Text.markdown = _body(str(d.text))
	%Yes.button_pressed = false
	%Yes.disabled = false
	for c in [%Yes, %Agree]:
		c.visible = !d.current  # agreed already: just to read
	%Cancel.text = "Close" if d.current else "Not now"
	%Agree.disabled = true
	say("")
	%Scroll.scroll_vertical = 0
	_fit.call_deferred()

## The text without its title, which the heading shows.
static func _body(text:String) -> String:
	return text.substr(text.find("\n") + 1).strip_edges() if text.begins_with("# ") else text

func say(text:String) -> void:
	%Message.text = text
	%Message.visible = text != ""

func close() -> void:
	_then = Callable()
	_doc = {}
	hide()

func _fit() -> void:
	if !is_visible_in_tree():
		return
	var frame = %Panel.get_theme_stylebox("panel").get_minimum_size()
	%VBox.custom_minimum_size.x = clampf(size.x - frame.x - 32, 0, WIDTH)
	var rest = 0.0
	for c in %VBox.get_children():
		if c != %Scroll and c.visible:
			rest += c.get_combined_minimum_size().y + %VBox.get_theme_constant("separation")
	%Scroll.custom_minimum_size.y = clampf(size.y - frame.y - rest - 32, 80, maxf(80, %Text.get_combined_minimum_size().y))

func _on_which_item_selected(i:int) -> void:
	show_doc(_asked[i])

func _on_yes_toggled(on:bool) -> void:
	%Agree.disabled = !on

func _on_agree_pressed() -> void:
	%Agree.disabled = true
	%Yes.disabled = true
	say("Saving…")
	Service.agree(_doc, true)

func _on_cancel_pressed() -> void:
	close()

func _unhandled_key_input(event:InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _on_from_peer(_id, type, data) -> void:
	match type:
		"agreements":
			docs = data.docs
			required = data.required
			changed.emit()
			var p = _pending
			_pending = []
			if !p.is_empty():
				need(p[0], p[1], p[2])
		"agreement_saved":
			for d in docs:
				if d.doc == data.doc:
					d.agreed = data.action == "agree"
					d.current = d.agreed
					d.needed = false
			if visible and data.action == "agree" and data.doc == _doc.get("doc"):
				var then = _then
				close()
				if then.is_valid():
					then.call()
			changed.emit()
			Service.request_agreements()  # what may be turned off now

func _on_network_info(type, info) -> void:
	if type != "error" or !(info is Dictionary):
		return
	if info.get("kind") == "agreement.sign" and visible:
		say("It wasn't saved: %s" % info.error)
		%Yes.disabled = false
		%Agree.disabled = !%Yes.button_pressed
	elif info.get("kind") == "agreement.list" and !_pending.is_empty():
		_pending[1].call()  # the server says it itself if it needs one
		_pending = []
