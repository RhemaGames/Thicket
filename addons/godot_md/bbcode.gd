extends RefCounted
## A tree from parser.gd as BBCode for a RichTextLabel.

const NBSP := " "
const Parser = preload("res://addons/godot_md/parser.gd")

## Font sizes of the headings, level 1 first.
var heading_sizes:PackedInt32Array = [32, 26, 21, 18, 16, 16]
## Colours: link, quote (a quote's background), code (code's background), line (rules and table borders).
var colors := {"link": Color("0b6fa8"), "quote": Color(0.5, 0.5, 0.5, 0.12), "code": Color(0.5, 0.5, 0.5, 0.18), "line": Color(0.5, 0.5, 0.5, 0.5)}
## func(url:String) -> String: the path of a picture that can be shown now, or "" to show its description instead.
var image_path := Callable()
## The widest a picture is shown, in pixels. 0: as wide as it is.
var image_width := 0
## True shows each line end inside a paragraph as a new line, as GitHub's comments do.
var line_breaks := false

static func escape(s:String) -> String:
	return s.replace("[", "[lb]")

## An address that can't end its tag early.
static func escape_url(s:String) -> String:
	return s.replace("[", "%5B").replace("]", "%5D").replace("\"", "%22").replace(" ", "%20").replace("\n", "")

static func from_markdown(markdown:String) -> String:
	return new().render(Parser.new().parse(markdown))

func render(doc) -> String:
	return _blocks(doc.children, "\n\n")

func _hex(name:String) -> String:
	return "#" + colors[name].to_html()

func _blocks(nodes:Array, gap:String) -> String:
	var out = PackedStringArray()
	for n in nodes:
		out.append(_block(n))
	return gap.join(out)

func _block(n) -> String:
	match n.type:
		"paragraph":
			return _inline(n)
		"heading":
			return "[font_size=%d][b]%s[/b][/font_size]" % [heading_sizes[clampi(n.data.level, 1, 6) - 1], _inline(n)]
		"rule":
			return "[hr height=1 width=100%% color=%s]" % _hex("line")
		"quote":
			return _panel("quote", _blocks(n.children, "\n\n"))
		"code":
			return _panel("code", "[code]%s[/code]" % escape(n.literal.trim_suffix("\n")))
		"html":
			return escape(n.literal)
		"list":
			return _list(n)
		"table":
			return _table(n)
	return ""

## Text on a background. Godot leaves a cell's side padding out when it wraps the cell's text, so the sides are cells.
func _panel(color:String, body:String) -> String:
	var side = "[cell border=#00000001 bg=%s padding=0,8,0,8]%s[/cell]" % [_hex(color), NBSP.repeat(3)]
	return "[table=3]%s[cell expand=1 border=#00000001 bg=%s padding=0,8,0,8]%s[/cell]%s[/table]" % [side, _hex(color), body, side]

## A two-column table, mark and content, so any block can be in an item and long lines stay clear of the mark.
func _list(n) -> String:
	var out = "[table=2]"
	for i in n.children.size():
		var item = n.children[i]
		var mark = "%d%s" % [n.data.start + i, n.data.delimiter] if n.data.ordered else "•"
		if item.data.has("task"):
			mark = "☑" if item.data.task else "☐"
		out += "[cell border=#00000001 padding=0,0,0,%d]%s[/cell][cell expand=1 border=#00000001]%s[/cell]" % [2 if n.data.tight else 10, NBSP.repeat(2) + mark + NBSP.repeat(2), _blocks(item.children, "\n" if n.data.tight else "\n\n")]
	return out + "[/table]"

func _table(n) -> String:
	var columns = n.data.align.size()
	var out = "[table=%d]" % (columns + 1)
	for row in n.children:
		for c in row.children:
			var body = _inline(c)
			if row.data.head:
				body = "[b]%s[/b]" % body
			if c.data.align in ["center", "right"]:
				body = "[%s]%s[/%s]" % [c.data.align, body, c.data.align]
			out += "[cell border=%s padding=10,5,10,5%s]%s[/cell]" % [_hex("line"), " bg=" + _hex("quote") if row.data.head else "", body]
		out += "[cell border=#00000001]%s[/cell]" % NBSP.repeat(columns * 5)  # room for the padding, which Godot leaves out
	return out + "[/table]"

func _inline(n) -> String:
	var out = ""
	for c in n.children:
		match c.type:
			"text", "html_span": out += escape(c.literal)
			"code_span": out += "[bgcolor=%s][code]%s[/code][/bgcolor]" % [_hex("code"), escape(c.literal)]
			"emph": out += "[i]%s[/i]" % _inline(c)
			"strong": out += "[b]%s[/b]" % _inline(c)
			"strike": out += "[s]%s[/s]" % _inline(c)
			"softbreak": out += "\n" if line_breaks else " "
			"break": out += "\n"
			"link": out += "[url=%s][color=%s]%s[/color][/url]" % [escape_url(c.data.url), _hex("link"), _inline(c)]
			"image": out += _image(c)
	return out

func _image(n) -> String:
	var path = str(image_path.call(n.data.url)) if image_path.is_valid() else ""
	if path != "":
		var picture = load(path) if image_width > 0 else null
		return "[img%s]%s[/img]" % [" width=%d" % image_width if picture is Texture2D and picture.get_width() > image_width else "", path]
	var alt = n.plain_text()
	return "[i]%s[/i]" % escape(alt if alt != "" else n.data.url.get_file())
