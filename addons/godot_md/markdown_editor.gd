@tool
extends VBoxContainer
## A Markdown editor: a bar of buttons over the text, in one of three layouts.
##
## Read or set [member markdown], and choose the [member layout]. The picture button only emits
## [signal image_requested]: the app picks and stores the picture, then calls [method insert_image].
## Its look comes from the theme: see the README.

## The text was changed by the person typing or by a button.
signal changed(markdown:String)
## The picture button was pressed.
signal image_requested()
## A link in the preview was clicked.
signal link_clicked(url:String)
## The person chose another layout.
signal layout_changed(layout:Layout)

## Side by side: the text and its preview. Tabs: one of them at a time. Live: each block is shown finished, and the one
## being edited is text.
enum Layout {SIDE_BY_SIDE, TABS, LIVE}

const THEME_TYPE := &"MarkdownEditor"

## The Markdown being edited.
@export_multiline var markdown := "":
	set(value):
		markdown = value
		if is_node_ready() and %Text.text != value:
			%Text.text = value
			%Text.clear_undo_history()
			_refresh()
	get:
		return %Text.text if is_node_ready() else markdown

## Side by side changes to tabs by itself while the editor is narrower than [member narrow].
@export var layout := Layout.SIDE_BY_SIDE:
	set(value):
		layout = value
		if is_node_ready():
			_lay_out()

## Lets the person choose the layout. Off, the app decides.
@export var layout_choice := true:
	set(value):
		layout_choice = value
		if is_node_ready():
			%Layout.visible = value
			_lay_out()

## Has the picture button. Off for an app that has no place to keep pictures; pictures in the text still show.
@export var pictures := true:
	set(value):
		pictures = value
		if is_node_ready():
			%Buttons/Image.visible = value

## In pixels: narrower than this, side by side is shown as tabs.
@export var narrow := 640:
	set(value):
		narrow = value
		if is_node_ready():
			_lay_out()

## Shown while there's no text.
@export var placeholder := "":
	set(value):
		placeholder = value
		if is_node_ready():
			%Text.placeholder_text = value
			%Edit.placeholder_text = value

## As MarkdownLabel's, for the preview.
@export var line_breaks := false:
	set(value):
		line_breaks = value
		if is_node_ready():
			for l in _labels():
				l.line_breaks = value

## As MarkdownLabel's.
var image_loader := Callable():
	set(value):
		image_loader = value
		if is_node_ready():
			for l in _labels():
				l.image_loader = value

var _shown := -1  # the layout on screen

func _ready() -> void:
	%Text.text = markdown
	%Text.placeholder_text = placeholder
	%Edit.placeholder_text = placeholder
	%Live.source = %Text
	%Live.set_up = _set_up
	_set_up(%Preview)
	%Layout.visible = layout_choice
	%Buttons/Image.visible = pictures
	resized.connect(_lay_out)
	_dress()
	_lay_out()

func _notification(what:int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_dress()

func _set_up(label:Control) -> void:
	label.line_breaks = line_breaks
	label.image_loader = image_loader

## Every label that shows finished text.
func _labels() -> Array:
	return [%Preview] + %Blocks.get_children().filter(func(c): return "image_loader" in c)

## The buttons' icons come from the theme. One the theme doesn't have shows its word.
func _dress() -> void:
	for b in %Buttons.get_children():
		if !(b is Button):
			continue
		if !b.has_meta("word"):
			b.set_meta("word", b.text)
		var icon_name = StringName(String(b.name).to_lower())
		var has = has_theme_icon(icon_name, THEME_TYPE)
		b.icon = get_theme_icon(icon_name, THEME_TYPE) if has else null
		b.text = "" if has else b.get_meta("word")
	if _shown >= 0:
		_fold.call_deferred(_shown)

func _lay_out() -> void:
	var now = Layout.TABS if layout == Layout.SIDE_BY_SIDE and size.x < narrow else layout
	%Layout.select(now)
	%Layout.set_item_disabled(Layout.SIDE_BY_SIDE, size.x < narrow)
	_fold.call_deferred(now)
	if now == _shown:
		return
	_shown = now
	%Tabs.visible = now == Layout.TABS
	%Live.visible = now == Layout.LIVE
	%Panes.visible = now != Layout.LIVE
	_show_panes()
	_refresh()

## The buttons go under the tabs and the layout choice when they don't fit between them.
func _fold(now:Layout) -> void:
	var wide = 0.0
	for c in %Buttons.get_children() + ([%Tabs] if now == Layout.TABS else []) + ([%Layout] if layout_choice else []):
		wide += c.get_combined_minimum_size().x + 6
	var under = wide > size.x and (now == Layout.TABS or layout_choice)
	%Space.visible = under
	if under != (%Buttons.get_parent() == %Rows):
		%Buttons.reparent(%Rows if under else %Row, false)
		if !under:
			%Row.move_child(%Buttons, 1)

func _show_panes() -> void:
	var preview = %PreviewTab.button_pressed and _shown == Layout.TABS
	%Text.visible = !preview
	%Line.visible = _shown == Layout.SIDE_BY_SIDE
	%PreviewScroll.visible = preview or _shown == Layout.SIDE_BY_SIDE
	for b in %Buttons.get_children():
		if b is Button:
			b.disabled = preview

## Shows the text again after it was set, or in another layout.
func _refresh() -> void:
	if _shown == Layout.LIVE:
		%Live.refresh()
	else:
		_preview()

## Puts a picture at the cursor.
func insert_image(url:String, description := "") -> void:
	_insert("![%s](%s)" % [description.replace("[", "\\[").replace("]", "\\]"), "<%s>" % url if url.contains(" ") else url])

## Puts a link at the cursor.
func insert_link(url:String, text:String) -> void:
	_insert("[%s](%s)" % [text.replace("[", "\\[").replace("]", "\\]"), "<%s>" % url if url.contains(" ") else url])

## The text box the buttons work on.
func _target() -> TextEdit:
	return %Live.target() if _shown == Layout.LIVE else %Text

func _insert(what:String) -> void:
	var t = _target()
	t.insert_text_at_caret(what)
	_focus(t)
	_took(t)

func _focus(t:TextEdit) -> void:
	if t.is_visible_in_tree():
		t.grab_focus()

## A button changed t. Live's box is copied to the whole text now, so markdown is right at once.
func _took(t:TextEdit) -> void:
	if t == %Edit:
		%Live.take_edit()

func _preview() -> void:
	%Preview.markdown = %Text.text

func _on_text_changed() -> void:
	%Delay.start()
	changed.emit(%Text.text)

func _on_edit_text_changed() -> void:
	%Live.take_edit()

func _on_delay_timeout() -> void:
	if _shown == Layout.LIVE:
		%Live.settle()
	else:
		_preview()

func _on_tab_pressed() -> void:
	_preview()
	_show_panes()
	if !%PreviewTab.button_pressed:
		_focus(%Text)

func _on_layout_item_selected(index:int) -> void:
	layout = index as Layout
	layout_changed.emit(layout)

## Puts mark on both sides of the selection, or takes it off.
func _wrap(mark:String) -> void:
	var t = _target()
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
	_focus(t)
	_took(t)

## Starts each selected line with mark ("#" for a number), or takes it off if they all have it.
func _prefix(mark:String) -> void:
	var t = _target()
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
	_focus(t)
	_took(t)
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
	var s = _target().get_selected_text()
	_insert("[%s](https://)" % s)

func _on_table_pressed() -> void:
	_insert("\n| Heading | Heading |\n| --- | --- |\n| Text | Text |\n")

func _on_image_pressed() -> void:
	image_requested.emit()

func _on_link_clicked(url:String) -> void:
	link_clicked.emit(url)
