@tool
extends ScrollContainer
## The Live layout of markdown_editor.tscn: each block of the text is shown finished, and only the one being edited is
## text. All of the text stays in [member source], so undo goes back through all of it.

## A link in a finished block was clicked.
signal link_clicked(url:String)

const Parser = preload("res://addons/godot_md/parser.gd")
const MdNode = preload("res://addons/godot_md/node.gd")
const Block = preload("res://addons/godot_md/markdown_label.tscn")

## The whole text.
var source:TextEdit
## Called with each new block's label, to give it what the app set on the editor.
var set_up := Callable()

var _from := -1  # the lines of source being edited, _from up to _to. -1: none
var _to := -1
var _over_link := false

## The text box of the block being edited. If there's none, one opens at the end.
func target() -> TextEdit:
	if _from < 0:
		edit_end()
	return %Edit

func is_editing() -> bool:
	return _from >= 0

## Where each block of text is: [{node, from, to}], lines from 0, to not included. Blank lines between blocks are in none.
static func spans(text:String) -> Array:
	var lines = text.split("\n")
	var nodes = Parser.new().parse(text).children
	var out = []
	for i in nodes.size():
		var n = nodes[i]
		var from = n.line - 1 if i > 0 else _first(lines)  # what's before the first block is link addresses
		var limit = nodes[i + 1].line - 1 if i + 1 < nodes.size() else lines.size()
		var to = limit
		while to > from + 1 and lines[to - 1].strip_edges() == "":
			to -= 1
		if n.type == "code" and n.data.get("fenced") and (to == from + 1 or RegEx.create_from_string("^ {0,3}(`{3,}|~{3,})\\s*$").search(lines[to - 1]) == null):
			to = limit  # not closed yet: blank lines at its end are in it
		out.append({"node": n, "from": from, "to": to})
	if out.is_empty() and text.strip_edges() != "":  # only link addresses
		var n = MdNode.new("paragraph")
		n.add(MdNode.new("text", text.strip_edges()))
		n.release_parents()
		out.append({"node": n, "from": 0, "to": lines.size()})
	return out

static func _first(lines:PackedStringArray) -> int:
	for i in lines.size():
		if lines[i].strip_edges() != "":
			return i
	return 0

## Shows the text again, with nothing being edited unless the text is empty.
func refresh() -> void:
	_from = -1
	_to = -1
	if source.text.strip_edges() == "":
		_load(0, source.get_line_count(), 0, 0)
	draw_blocks()

## Edits the block that has this line of the text, or the blank line itself.
func edit(line:int, column:int) -> void:
	line = clampi(line, 0, source.get_line_count() - 1)
	var from = line
	var to = line + 1
	for s in spans(source.text):
		if line >= s.from and line < s.to:
			from = s.from
			to = s.to
	_load(from, to, line - from, column)
	draw_blocks()
	%Edit.grab_focus()
	_follow.call_deferred()

## Edits a new block after the last one.
func edit_end() -> void:
	var last = source.get_line_count() - 1
	if source.text.strip_edges() != "" and source.get_line(last).strip_edges() != "":
		var before = 1 if last > 0 and source.get_line(last).strip_edges() == "" else 2
		_replace(last, last + 1, source.get_line(last) + "\n".repeat(before))
	edit(source.get_line_count() - 1, 0)

func finish() -> void:
	refresh()

func _follow() -> void:
	if is_inside_tree() and %Edit.visible:
		ensure_control_visible(%Edit)

func _load(from:int, to:int, line:int, column:int) -> void:
	_from = from
	_to = to
	var now = "\n".join(range(from, to).map(func(i): return source.get_line(i)))
	if %Edit.text != now:
		%Edit.text = now
	%Edit.set_caret_line(line)
	%Edit.set_caret_column(column)

## Puts text in place of these lines of the source.
func _replace(from:int, to:int, text:String) -> void:
	source.begin_complex_operation()
	source.remove_secondary_carets()
	source.select(from, 0, to - 1, source.get_line(to - 1).length())
	source.delete_selection()
	source.set_caret_line(from)
	source.set_caret_column(0)
	source.insert_text_at_caret(text)
	source.end_complex_operation()

func take_edit() -> void:
	if _from < 0:
		return
	_replace(_from, _to, %Edit.text)
	_to = _from + %Edit.get_line_count()

## The typing paused: a block that became two is shown as two, with the one at the cursor still open.
func settle() -> void:
	if _from < 0:
		draw_blocks()
		return
	if %Edit.has_selection():
		return
	var line = _from + %Edit.get_caret_line()
	var column = %Edit.get_caret_column()
	var from = line
	var to = line + 1
	for s in spans(source.text):
		if line >= s.from and line < s.to:
			from = s.from
			to = s.to
	if source.text.strip_edges() == "":
		from = 0
		to = source.get_line_count()
	if from != _from or to != _to:
		_load(from, to, line - from, column)
		_follow.call_deferred()
	draw_blocks()

## Lays out a finished label for each block but the one being edited. A label is used again while its text is the same.
func draw_blocks() -> void:
	var old = {}
	for c in %Blocks.get_children():
		if c != %Edit and c != %After:
			old.get_or_add(c.get_meta("source"), []).append(c)
	var at = 0
	var placed = _from < 0
	for s in spans(source.text):
		if !placed and s.from >= _from:
			%Blocks.move_child(%Edit, at)
			at += 1
			placed = true
		if _from >= 0 and s.from < _to and s.to > _from:
			continue
		var text = "\n".join(range(s.from, s.to).map(func(i): return source.get_line(i)))
		var label
		if old.get(text, []).is_empty():
			label = Block.instantiate()
			label.focus_mode = Control.FOCUS_ALL
			label.mouse_filter = Control.MOUSE_FILTER_PASS
			label.mouse_default_cursor_shape = Control.CURSOR_IBEAM
			label.theme_type_variation = &"MarkdownBlock"
			label.set_meta("source", text)
			if set_up.is_valid():
				set_up.call(label)
			label.gui_input.connect(_on_block_input.bind(label))
			label.link_clicked.connect(func(url): link_clicked.emit(url))
			label.meta_hover_started.connect(func(_m): _over_link = true)
			label.meta_hover_ended.connect(func(_m): _over_link = false)
			%Blocks.add_child(label)
		else:
			label = old[text].pop_front()
		var doc = MdNode.new("document")
		doc.children = [s.node]
		label.set_meta("line", s.from)
		label.set_meta("last", s.to - 1)
		label.show_tree(doc)
		%Blocks.move_child(label, at)
		at += 1
	if !placed:
		%Blocks.move_child(%Edit, at)
	%Blocks.move_child(%After, -1)
	%Edit.visible = _from >= 0
	for list in old.values():
		for c in list:
			%Blocks.remove_child(c)
			c.queue_free()

func _on_block_input(event:InputEvent, label:Control) -> void:
	var click = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and !_over_link
	if click or event.is_action_pressed("ui_accept"):
		label.accept_event()
		var last = label.get_meta("last")
		edit.call_deferred(last, source.get_line(last).length())

func _on_after_gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		edit_end.call_deferred()

## Keys that go past the block: up and down to its neighbours, Backspace and Delete to join them, undo through all of the
## text, and Escape to finish.
func _on_edit_gui_input(event:InputEvent) -> void:
	if !(event is InputEventKey) or !event.pressed:
		return
	var e = %Edit
	var line = e.get_caret_line()
	var column = e.get_caret_column()
	var first = line == 0 and e.get_caret_wrap_index() == 0
	var last = line == e.get_line_count() - 1 and e.get_caret_wrap_index() == e.get_line_wrap_count(line)
	var go = Callable()
	if event.is_action("ui_undo", true) or event.is_action("ui_redo", true):
		go = _step.bind(event.is_action("ui_undo", true))
	elif event.is_action("ui_cancel", true):
		go = finish
	elif e.has_selection() or event.shift_pressed:
		return
	elif event.is_action("ui_text_caret_up", true) and first and _beside(-1) >= 0:
		go = _go_to.bind(_beside(-1))
	elif event.is_action("ui_text_caret_down", true) and last and _beside(1) >= 0:
		go = edit.bind(_beside(1), 0)
	elif event.is_action("ui_text_backspace", true) and line == 0 and column == 0 and _beside(-1) >= 0:
		go = _join.bind(_beside(-1), _from)
	elif event.is_action("ui_text_delete", true) and line == e.get_line_count() - 1 and column == e.get_line(line).length() and _beside(1) >= 0:
		go = _join.bind(_to - 1, _beside(1))
	if go.is_valid():
		e.accept_event()
		go.call()

## The nearest line with text before (-1) or after (1) the block being edited, or -1.
func _beside(way:int) -> int:
	var i = _from - 1 if way < 0 else _to
	while i >= 0 and i < source.get_line_count():
		if source.get_line(i).strip_edges() != "":
			return i
		i += way
	return -1

func _go_to(line:int) -> void:
	edit(line, source.get_line(line).length())

## Puts line b at the end of line a.
func _join(a:int, b:int) -> void:
	var column = source.get_line(a).length()
	_replace(a, b + 1, source.get_line(a) + source.get_line(b))
	edit(a, column)

func _step(back:bool) -> void:
	if back:
		source.undo()
	else:
		source.redo()
	source.deselect()
	edit(source.get_caret_line(), source.get_caret_column())
