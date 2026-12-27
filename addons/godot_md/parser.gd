extends RefCounted
## Markdown to a tree of nodes: CommonMark 0.31.2 with GitHub's tables, task lists, strikethrough and autolinks.
## [codeblock]
## var tree = preload("res://addons/godot_md/parser.gd").new().parse("# Hello")
## [/codeblock]

const MdNode = preload("res://addons/godot_md/node.gd")
const Inlines = preload("res://addons/godot_md/inline_parser.gd")

const CODE_INDENT := 4
const ACCEPTS_LINES := ["code", "html", "paragraph", "table"]
const HTML_BLOCKS := "address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[123456]|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul"

## GitHub's additions. With false, plain CommonMark.
var github := true

static var _re := {}

var _doc:MdNode
var _tip:MdNode
var _old_tip:MdNode
var _last_matched:MdNode
var _line := ""
var _line_no := 0
var _offset := 0
var _column := 0
var _next := 0
var _next_column := 0
var _indent := 0
var _blank := false
var _partial_tab := false
var _all_closed := true
var _refs := {}

static func re(pattern:String) -> RegEx:
	if !_re.has(pattern):
		_re[pattern] = RegEx.create_from_string(pattern)
	return _re[pattern]

func parse(markdown:String) -> MdNode:
	_doc = MdNode.new("document")
	_tip = _doc
	_old_tip = _doc
	_last_matched = _doc
	_refs = {}
	_line_no = 0
	var lines = markdown.replace("\r\n", "\n").replace("\r", "\n").replace(char(0), char(0xFFFD)).split("\n")
	if lines[-1] == "":
		lines.remove_at(lines.size() - 1)
	for l in lines:
		_add_line(l)
	while _tip:
		_finish(_tip)
	_inlines(_doc, Inlines.new(_refs, github))
	var out = _doc
	out.release_parents()
	_doc = null
	_old_tip = null
	_last_matched = null
	return out

func _inlines(n:MdNode, inl) -> void:
	if n.type in ["paragraph", "heading", "cell"]:
		inl.parse_into(n, n.raw)
		n.raw = ""
		return
	for c in n.children:
		_inlines(c, inl)
	if n.type == "item" and github and !n.children.is_empty() and n.children[0].type == "paragraph":
		var first = n.children[0].children
		if !first.is_empty() and first[0].type == "text":
			var m = re("^\\[([ xX])\\][ \\t]+(?=\\S|$)").search(first[0].literal)
			if m and (m.get_end() < first[0].literal.length() or first.size() > 1):
				n.data.task = m.get_string(1) != " "
				first[0].literal = first[0].literal.substr(m.get_end())

# --- Lines

func _at(i:int) -> String:
	return _line[i] if i < _line.length() else ""

func _find_next() -> void:
	var i = _offset
	var cols = _column
	while i < _line.length():
		var c = _line[i]
		if c == " ":
			cols += 1
		elif c == "\t":
			cols += 4 - cols % 4
		else:
			break
		i += 1
	_blank = i >= _line.length()
	_next = i
	_next_column = cols
	_indent = cols - _column

func _advance(count:int, columns := false) -> void:
	while count > 0 and _offset < _line.length():
		if _line[_offset] == "\t":
			var to_tab = 4 - _column % 4
			if columns:
				_partial_tab = to_tab > count
				var by = mini(count, to_tab)
				_column += by
				_offset += 0 if _partial_tab else 1
				count -= by
			else:
				_partial_tab = false
				_column += to_tab
				_offset += 1
				count -= 1
		else:
			_partial_tab = false
			_offset += 1
			_column += 1
			count -= 1

func _skip_indent() -> void:
	_offset = _next
	_column = _next_column
	_partial_tab = false

func _keep() -> void:
	if _partial_tab:
		_offset += 1
		_tip.raw += " ".repeat(4 - _column % 4)
	_tip.raw += _line.substr(_offset) + "\n"

func _can_hold(p:MdNode, type:String) -> bool:
	match p.type:
		"document", "quote", "item":
			return type != "item"
		"list":
			return type == "item"
	return false

func _open(type:String) -> MdNode:
	while !_can_hold(_tip, type):
		_finish(_tip)
	var n = MdNode.new(type)
	n.line = _line_no
	_tip = _tip.add(n)
	return n

func _close_unmatched() -> void:
	if !_all_closed:
		while _old_tip != _last_matched:
			var p = _old_tip.parent
			_finish(_old_tip)
			_old_tip = p
		_all_closed = true

func _add_line(l:String) -> void:
	_line = l
	_line_no += 1
	_offset = 0
	_column = 0
	_partial_tab = false
	_blank = false
	var container = _doc
	_old_tip = _tip
	var matched = true
	while !container.children.is_empty() and container.children[-1].open:
		container = container.children[-1]
		_find_next()
		var r = _continue(container)
		if r == 2:
			return
		if r == 1:
			container = container.parent
			matched = false
			break
	_all_closed = container == _old_tip
	_last_matched = container
	var leaf = container.type in ["code", "html"]
	while !leaf:
		_find_next()
		var r = _start(container)
		if r == 0:
			_skip_indent()
			break
		container = _tip
		leaf = r == 2
	if !_all_closed and !_blank and _tip.type == "paragraph":
		_keep()  # a lazy continuation line
		return
	_close_unmatched()
	if _blank and !container.children.is_empty():
		container.children[-1].blank_after = true
	var t = container.type
	var blank_here = _blank and !(t == "quote" or (t == "code" and container.data.fenced) or (t == "item" and container.children.is_empty() and container.line == _line_no))
	var up = container
	while up:
		up.blank_after = blank_here if up == container else false
		up = up.parent
	if t in ACCEPTS_LINES:
		_keep()
		if t == "html" and container.data.kind < 6 and re(["</(?:script|pre|textarea|style)>", "-->", "\\?>", ">", "\\]\\]>"][container.data.kind - 1].insert(0, "(?i)")).search(_line, _offset):
			_finish(container)
	elif _offset < _line.length() and !_blank:
		_open("paragraph")
		_skip_indent()
		_keep()

## Whether an open block goes on with this line: 0 yes, 1 no, 2 the line is used up.
func _continue(n:MdNode) -> int:
	match n.type:
		"document", "list":
			return 0
		"quote":
			if _indent < CODE_INDENT and _at(_next) == ">":
				_skip_indent()
				_advance(1)
				if _at(_offset) in [" ", "\t"] and _offset < _line.length():
					_advance(1, true)
				return 0
			return 1
		"item":
			if _blank:
				if n.children.is_empty():
					return 1
				_skip_indent()
			elif _indent >= n.data.offset + n.data.padding:
				_advance(n.data.offset + n.data.padding, true)
			else:
				return 1
			return 0
		"code":
			if n.data.fenced:
				var m = re("\\G(?:`{3,}|~{3,})(?=[ \\t]*$)").search(_line, _next) if _indent < CODE_INDENT else null
				if m and m.get_string()[0] == n.data.fence and m.get_string().length() >= n.data.length:
					_last_matched = n
					_finish(n)
					return 2
				var i = n.data.indent
				while i > 0 and _at(_offset) in [" ", "\t"] and _offset < _line.length():
					_advance(1, true)
					i -= 1
			elif _indent >= CODE_INDENT:
				_advance(CODE_INDENT, true)
			elif _blank:
				_skip_indent()
			else:
				return 1
			return 0
		"html":
			return 1 if _blank and n.data.kind >= 6 else 0
		"paragraph", "table":
			return 1 if _blank else 0
	return 1

## Tries to start a block: 0 none, 1 one that holds others, 2 one that holds text.
func _start(container:MdNode) -> int:
	var c = _at(_next)
	if _indent >= CODE_INDENT:
		if _tip.type != "paragraph" and !_blank and container.type != "table":
			_advance(CODE_INDENT, true)
			_close_unmatched()
			_open("code").data = {"fenced": false, "info": ""}
			return 2
		return 0
	if c == "":
		return 0
	if c == ">":
		_skip_indent()
		_advance(1)
		if _offset < _line.length() and _at(_offset) in [" ", "\t"]:
			_advance(1, true)
		_close_unmatched()
		_open("quote")
		return 1
	if c == "#":
		var m = re("\\G#{1,6}(?:[ \\t]+|$)").search(_line, _next)
		if m:
			_skip_indent()
			_advance(m.get_string().length())
			_close_unmatched()
			var h = _open("heading")
			h.data.level = m.get_string().strip_edges().length()
			h.raw = re("[ \\t]+#+[ \\t]*$").sub(re("^[ \\t]*#+[ \\t]*$").sub(_line.substr(_offset), ""), "")
			_advance(_line.length() - _offset)
			return 2
	if c in ["`", "~"]:
		var m = re("\\G(?:`{3,}(?!.*`)|~{3,})").search(_line, _next)
		if m:
			var n = m.get_string().length()
			_close_unmatched()
			_open("code").data = {"fenced": true, "fence": c, "length": n, "indent": _indent, "info": ""}
			_skip_indent()
			_advance(n)
			return 2
	if c == "<":
		for kind in range(1, 8):
			if re("(?i)\\G" + ["<(?:script|pre|textarea|style)(?:\\s|>|$)", "<!--", "<[?]", "<![A-Za-z]", "<!\\[CDATA\\[", "</?(?:%s)(?:\\s|/?>|$)" % HTML_BLOCKS,
					"(?:%s|%s)\\s*$" % [Inlines.OPEN_TAG, Inlines.CLOSE_TAG]][kind - 1]).search(_line, _next):
				if kind < 7 or (container.type != "paragraph" and !(!_all_closed and !_blank and _tip.type == "paragraph")):
					_close_unmatched()
					_open("html").data.kind = kind
					return 2
	if container.type == "paragraph":
		if c in ["=", "-"]:
			var m = re("\\G(?:=+|-+)[ \\t]*$").search(_line, _next)
			if m:
				_close_unmatched()
				_take_references(container)
				if container.raw != "":
					var h = MdNode.new("heading")
					h.data.level = 1 if c == "=" else 2
					h.raw = container.raw
					h.parent = container.parent
					container.parent.children[-1] = h
					_tip = h
					_advance(_line.length() - _offset)
					return 2
		if github and c in ["|", "-", ":"] and _start_table(container):
			return 2
	if re("\\G(?:(?:\\*[ \\t]*){3,}|(?:_[ \\t]*){3,}|(?:-[ \\t]*){3,})[ \\t]*$").search(_line, _next):
		_close_unmatched()
		_open("rule")
		_advance(_line.length() - _offset)
		return 2
	if container.type != "list" or _indent < CODE_INDENT:
		var d = _list_marker(container)
		if !d.is_empty():
			_close_unmatched()
			if _tip.type != "list" or !_same_list(container.data, d):
				_open("list").data = d.duplicate()
			_open("item").data = d
			return 1
	return 0

func _same_list(a:Dictionary, b:Dictionary) -> bool:
	return a.get("ordered") == b.ordered and a.get("delimiter") == b.delimiter and a.get("bullet") == b.bullet

func _list_marker(container:MdNode) -> Dictionary:
	var d = {"ordered": false, "start": 1, "delimiter": "", "bullet": "", "tight": true, "offset": _indent, "padding": 0}
	var m = re("\\G[*+-]").search(_line, _next)
	if m:
		d.bullet = m.get_string()
	else:
		m = re("\\G(\\d{1,9})([.)])").search(_line, _next)
		if !m or (container.type == "paragraph" and int(m.get_string(1)) != 1):
			return {}
		d.ordered = true
		d.start = int(m.get_string(1))
		d.delimiter = m.get_string(2)
	var after = _at(_next + m.get_string().length())
	if !(after in ["", " ", "\t"]):
		return {}
	if container.type == "paragraph" and _line.substr(_next + m.get_string().length()).strip_edges() == "":
		return {}  # an empty item can't break into a paragraph
	_skip_indent()
	_advance(m.get_string().length(), true)
	var col = _column
	var off = _offset
	while true:
		_advance(1, true)
		if _column - col >= 5 or _offset >= _line.length() or !(_at(_offset) in [" ", "\t"]):
			break
	var is_blank = _offset >= _line.length()
	var spaces = _column - col
	if spaces >= 5 or spaces < 1 or is_blank:
		d.padding = m.get_string().length() + 1
		_column = col
		_offset = off
		_partial_tab = false
		if _offset < _line.length() and _at(_offset) in [" ", "\t"]:
			_advance(1, true)
	else:
		d.padding = m.get_string().length() + spaces
	return d

# --- Tables

static func split_row(row:String) -> PackedStringArray:
	var cells = PackedStringArray()
	var s = row.strip_edges()
	if s.begins_with("|"):
		s = s.substr(1)
	var cell = ""
	var i = 0
	while i < s.length():
		if s[i] == "\\" and i + 1 < s.length() and s[i + 1] == "|":
			cell += "|"
			i += 1
		elif s[i] == "\\" and i + 1 < s.length():
			cell += s.substr(i, 2)
			i += 1
		elif s[i] == "|":
			cells.append(cell.strip_edges())
			cell = ""
		else:
			cell += s[i]
		i += 1
	if cell.strip_edges() != "" or cells.is_empty():
		cells.append(cell.strip_edges())
	return cells

func _start_table(paragraph:MdNode) -> bool:
	var rule = _line.substr(_next)
	if !re("^\\|?[ \\t]*:?-+:?[ \\t]*(?:\\|[ \\t]*:?-+:?[ \\t]*)*\\|?[ \\t]*$").search(rule) or !rule.contains("|") and !paragraph.raw.contains("|"):
		return false
	var lines = paragraph.raw.trim_suffix("\n").split("\n")
	var head = lines[-1]
	var marks = split_row(rule)
	if split_row(head).size() != marks.size():
		return false
	_close_unmatched()
	lines.remove_at(lines.size() - 1)
	var align = []
	for m in marks:
		align.append(("center" if m.ends_with(":") else "left") if m.begins_with(":") else ("right" if m.ends_with(":") else ""))
	var holder = paragraph.parent
	if lines.is_empty():
		paragraph.unlink()
	else:
		paragraph.raw = "\n".join(lines) + "\n"
		_finish(paragraph)
	_tip = holder
	var t = _open("table")
	t.data.align = align
	_add_row(t, head, true)
	_advance(_line.length() - _offset)
	return true

func _add_row(t:MdNode, text:String, head:bool) -> void:
	var row = t.add(MdNode.new("row"))
	row.data.head = head
	row.open = false
	var cells = split_row(text)
	for i in t.data.align.size():
		var cell = row.add(MdNode.new("cell"))
		cell.open = false
		cell.data.align = t.data.align[i]
		cell.raw = cells[i] if i < cells.size() else ""

# --- Closing blocks

func _finish(n:MdNode) -> void:
	var above = n.parent
	n.open = false
	match n.type:
		"paragraph":
			_take_references(n)
			if n.raw.strip_edges() == "":
				n.unlink()
		"heading":
			n.raw = n.raw.strip_edges()
		"code":
			if n.data.fenced:
				var cut = n.raw.find("\n")
				n.data.info = Inlines.unescape(n.raw.substr(0, cut).strip_edges())
				n.literal = n.raw.substr(cut + 1)
			else:
				n.literal = re("(?:\\n[ \\t]*)+$").sub(n.raw, "") + "\n"
			n.raw = ""
		"html":
			n.literal = re("(?:\\n[ \\t]*)+$").sub(n.raw, "")
			n.raw = ""
		"table":
			for l in n.raw.split("\n"):
				if l.strip_edges() != "":
					_add_row(n, l, false)
			n.raw = ""
		"list":
			n.data.tight = _is_tight(n)
	_tip = above

func _is_tight(list:MdNode) -> bool:
	for i in list.children.size():
		var item = list.children[i]
		var last = i == list.children.size() - 1
		if !last and _ends_blank(item):
			return false
		for j in item.children.size():
			if (!last or j < item.children.size() - 1) and _ends_blank(item.children[j]):
				return false
	return true

func _ends_blank(n:MdNode) -> bool:
	while n:
		if n.blank_after:
			return true
		if n.type in ["list", "item"] and !n.children.is_empty():
			n = n.children[-1]
		else:
			return false
	return false

## Takes the link references a paragraph starts with out of it.
func _take_references(n:MdNode) -> void:
	while n.raw.begins_with("["):
		var used = Inlines.read_reference(n.raw, _refs)
		if used == 0:
			return
		n.raw = n.raw.substr(used)
