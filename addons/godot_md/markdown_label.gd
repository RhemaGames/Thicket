@tool
extends RichTextLabel
## Shows Markdown.
##
## Set [member markdown]. Pictures are shown only when [member image_loader] provides them, so the app decides what may
## load and from where. A clicked link arrives as [signal link_clicked]: nothing opens by itself.
## Colours and heading sizes come from the theme, type [code]MarkdownLabel[/code]: colors [code]link[/code],
## [code]quote[/code], [code]code[/code], [code]line[/code], and constants [code]h1[/code] to [code]h6[/code] for the sizes. A label with a
## [member theme_type_variation] takes those that variation has first.

## A link was clicked.
signal link_clicked(url:String)

const Parser = preload("res://addons/godot_md/parser.gd")
const Bbcode = preload("res://addons/godot_md/bbcode.gd")
const THEME_TYPE := &"MarkdownLabel"

## The Markdown to show.
@export_multiline var markdown := "":
	set(value):
		markdown = value
		_tree = null
		_refresh()

## Shows each line end inside a paragraph as a new line, as GitHub's comments do.
@export var line_breaks := false:
	set(value):
		line_breaks = value
		_refresh()

## [code]func(url:String, done:Callable) -> void[/code]. Call [code]done.call(texture)[/code] now or later; with null, or
## never, the picture's description is shown.
var image_loader := Callable():
	set(value):
		image_loader = value
		_pictures = {}
		_refresh()

var _tree:RefCounted  # what show_tree was given
var _pictures := {}  # url -> Texture2D, or null while it's asked for
var _queued := false
var _shown_width := 0  # the width pictures were last fitted to

## Shows a tree from parser.gd, or a part of one put in a document node, instead of [member markdown].
func show_tree(document:RefCounted) -> void:
	_tree = document
	_refresh()

func _init() -> void:
	bbcode_enabled = true
	fit_content = true

func _ready() -> void:
	resized.connect(_on_resized)
	if !meta_clicked.is_connected(_on_meta_clicked):
		meta_clicked.connect(_on_meta_clicked)
	_show()

func _notification(what:int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_refresh()

func _on_resized() -> void:
	if _pictures.values().any(func(t): return t != null) and int(size.x) != _shown_width:
		_refresh()

func _refresh() -> void:
	if is_node_ready() and !_queued:
		_queued = true
		_show.call_deferred()

func _show() -> void:
	_queued = false
	_shown_width = int(size.x)
	var r = Bbcode.new()
	for type in [THEME_TYPE, theme_type_variation] if theme_type_variation != &"" else [THEME_TYPE]:
		for c in r.colors:
			if has_theme_color(c, type):
				r.colors[c] = get_theme_color(c, type)
		for i in 6:
			if has_theme_constant("h%d" % (i + 1), type):
				r.heading_sizes[i] = get_theme_constant("h%d" % (i + 1), type)
	r.image_path = _picture
	r.line_breaks = line_breaks
	r.image_width = int(size.x) if size.x >= 32 else 0  # a wider picture is made to fit; before layout there is no width
	var shown = r.render(_tree if _tree else Parser.new().parse(markdown))
	if shown != text:
		text = shown

func _picture(url:String) -> String:
	if !image_loader.is_valid():
		return ""
	if !_pictures.has(url):
		_pictures[url] = null
		image_loader.call(url, _on_picture.bind(url))
	var t = _pictures[url]
	return t.resource_path if t else ""

func _on_picture(texture:Texture2D, url:String) -> void:
	if texture == null:
		return
	if texture.resource_path == "":  # BBCode finds a picture by its path
		texture.take_over_path("res://godot_md_picture_%d.tres" % texture.get_instance_id())
	_pictures[url] = texture
	_refresh()

func _on_meta_clicked(meta) -> void:
	link_clicked.emit(str(meta))
