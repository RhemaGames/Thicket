@tool
extends VBoxContainer
## A Markdown editor: a toolbar, the text, and a live preview.
##
## Read or set [member markdown]. The picture button only emits [signal image_requested]: the app picks and stores the
## picture, then calls [method insert_image].

## The text was changed by the person typing or by a button.
signal changed(markdown:String)
## The picture button was pressed.
signal image_requested()
## A link in the preview was clicked.
signal link_clicked(url:String)

## The Markdown being edited.
@export_multiline var markdown := "":
	set(value):
		markdown = value
		if is_node_ready() and %Text.text != value:
			%Text.text = value
			_preview()
	get:
		return %Text.text if is_node_ready() else markdown

## Shown while there's no text.
@export var placeholder := "":
	set(value):
		placeholder = value
		if is_node_ready():
			%Text.placeholder_text = value

## As MarkdownLabel's, for the preview.
@export var line_breaks := false:
	set(value):
		line_breaks = value
		if is_node_ready():
			%Preview.line_breaks = value

## As MarkdownLabel's.
var image_loader := Callable():
	set(value):
		image_loader = value
		if is_node_ready():
			%Preview.image_loader = value

func _ready() -> void:
	%Text.text = markdown
	%Text.placeholder_text = placeholder
	%Preview.image_loader = image_loader
	%Preview.line_breaks = line_breaks
	_preview()

## Puts a picture at the cursor.
func insert_image(url:String, description := "") -> void:
	_insert("![%s](%s)" % [description.replace("[", "\\[").replace("]", "\\]"), "<%s>" % url if url.contains(" ") else url])

## Puts a link at the cursor.
func insert_link(url:String, text:String) -> void:
	_insert("[%s](%s)" % [text.replace("[", "\\[").replace("]", "\\]"), "<%s>" % url if url.contains(" ") else url])

func _insert(what:String) -> void:
	%Text.insert_text_at_caret(what)
	%Text.grab_focus()

func _preview() -> void:
	%Preview.markdown = %Text.text

func _on_text_changed() -> void:
	%Delay.start()
	changed.emit(%Text.text)

## Puts mark on both sides of the selection, or takes it off.
func _wrap(mark:String) -> void:
	var t = %Text
	var s = t.get_selected_text()
	var bare = s.length() >= mark.length() * 2 and s.begins_with(mark) and s.ends_with(mark)
	t.begin_complex_operation()
	if bare:
		t.insert_text_at_caret(s.substr(mark.length(), s.length() - mark.length() * 2))
	else:
		t.insert_text_at_caret(mark + s + mark)
		if s == "":
			t.set_caret_column(t.get_caret_column() - mark.length())
	t.end_complex_operation()
	t.grab_focus()

## Starts each selected line with mark ("#" for a number), or takes it off if they all have it.
func _prefix(mark:String) -> void:
	var t = %Text
	var from = t.get_selection_from_line() if t.has_selection() else t.get_caret_line()
	var to = t.get_selection_to_line() if t.has_selection() else from
	var numbers = mark == "#. "
	var has_mark = func(i): return RegEx.create_from_string("^\\d+\\. ").search(t.get_line(i)) != null if numbers else t.get_line(i).begins_with(mark)
	var all = range(from, to + 1).all(has_mark)
	t.begin_complex_operation()
	for i in range(from, to + 1):
		var l = t.get_line(i)
		if all:
			t.set_line(i, l.substr(l.find(" ") + 1 if numbers else mark.length()))
		else:
			t.set_line(i, ("%d. " % (i - from + 1) if numbers else mark) + l)
	t.end_complex_operation()
	t.deselect()
	t.set_caret_line(to)
	t.set_caret_column(t.get_line(to).length())
	t.grab_focus()
	_on_text_changed()

func _on_heading_pressed() -> void: _prefix("## ")
func _on_bold_pressed() -> void: _wrap("**")
func _on_italic_pressed() -> void: _wrap("*")
func _on_strike_pressed() -> void: _wrap("~~")
func _on_code_pressed() -> void: _wrap("`")
func _on_quote_pressed() -> void: _prefix("> ")
func _on_bullets_pressed() -> void: _prefix("- ")
func _on_numbers_pressed() -> void: _prefix("#. ")
func _on_tasks_pressed() -> void: _prefix("- [ ] ")

func _on_link_pressed() -> void:
	var s = %Text.get_selected_text()
	_insert("[%s](https://)" % s)

func _on_table_pressed() -> void:
	_insert("\n| Heading | Heading |\n| --- | --- |\n| Text | Text |\n")

func _on_image_pressed() -> void:
	image_requested.emit()

func _on_preview_link_clicked(url:String) -> void:
	link_clicked.emit(url)
