extends RefCounted
## The inline half of parser.gd: emphasis, code, links, images, autolinks, line breaks and entities.

const MdNode = preload("res://addons/godot_md/node.gd")
const Uni = preload("res://addons/godot_md/unicode_data.gd")

const ATTRIBUTE := "(?:\\s+[a-zA-Z_:][a-zA-Z0-9:._-]*(?:\\s*=\\s*(?:[^\"'=<>`\\x00-\\x20]+|'[^']*'|\"[^\"]*\"))?)"
const OPEN_TAG := "<[A-Za-z][A-Za-z0-9-]*" + ATTRIBUTE + "*\\s*/?>"
const CLOSE_TAG := "</[A-Za-z][A-Za-z0-9-]*\\s*>"
const HTML_TAG := "(?:" + OPEN_TAG + "|" + CLOSE_TAG + "|<!-->|<!--->|<!--[\\s\\S]*?-->|<[?][\\s\\S]*?[?]>|<![A-Za-z]+[^>]*>|<!\\[CDATA\\[[\\s\\S]*?\\]\\]>)"
const ESCAPABLE := "!\"#$%&'()*+,./:;<=>?@[\\]^_`{|}~-"
const ENTITY := "&(?:#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[a-zA-Z][a-zA-Z0-9]{1,31});"

static var _re := {}

var _refs:Dictionary
var _github:bool
var _s := ""
var _i := 0
var _into:MdNode
var _delims:Array = []    # {node, char, count, orig, open, close, active}
var _brackets:Array = []  # {node, image, at, delims, active, after}

func _init(refs:Dictionary, github:bool) -> void:
	_refs = refs
	_github = github

static func re(pattern:String) -> RegEx:
	if !_re.has(pattern):
		_re[pattern] = RegEx.create_from_string(pattern)
	return _re[pattern]

static func match_at(pattern:String, s:String, at:int) -> String:
	var m = re("\\G(?:" + pattern + ")").search(s, at)
	return m.get_string() if m else ""

static func decode_entity(e:String) -> String:
	if e[1] == "#":
		var n = e.substr(3, e.length() - 4).hex_to_int() if e[2] in ["x", "X"] else int(e.substr(2, e.length() - 3))
		return char(0xFFFD) if n == 0 or n > 0x10FFFF or (n >= 0xD800 and n <= 0xDFFF) else char(n)
	return Uni.ENTITIES.get(e.substr(1, e.length() - 2), "")

## Backslash escapes and entities as the characters they stand for.
static func unescape(s:String) -> String:
	if !s.contains("\\") and !s.contains("&"):
		return s
	var out = ""
	var i = 0
	while i < s.length():
		if s[i] == "\\" and i + 1 < s.length() and ESCAPABLE.contains(s[i + 1]):
			out += s[i + 1]
			i += 2
			continue
		if s[i] == "&":
			var e = match_at(ENTITY, s, i)
			var c = decode_entity(e) if e != "" else ""
			if c != "":
				out += c
				i += e.length()
				continue
		out += s[i]
		i += 1
	return out

static func normalize_label(label:String) -> String:
	return re("[ \\t\\r\\n]+").sub(label.strip_edges(), " ", true).to_lower().replace("ß", "ss").replace("ẞ", "ss")

# --- Links

## A link's address at i: [text, end], or [] if there's none.
static func read_destination(s:String, i:int) -> Array:
	if i < s.length() and s[i] == "<":
		var m = match_at("<(?:[^<>\\n\\\\]|\\\\.)*>", s, i)
		return [unescape(m.substr(1, m.length() - 2)), i + m.length()] if m != "" else []
	var start = i
	var depth = 0
	while i < s.length():
		var c = s[i]
		if c == "\\" and i + 1 < s.length() and ESCAPABLE.contains(s[i + 1]):
			i += 1
		elif c == "(":
			depth += 1
			if depth > 32:
				return []
		elif c == ")":
			if depth == 0:
				break
			depth -= 1
		elif c.unicode_at(0) <= 32 or c.unicode_at(0) == 127:
			break
		i += 1
	if depth != 0:
		return []
	return [unescape(s.substr(start, i - start)), i]

static func read_title(s:String, i:int) -> Array:
	var m = match_at("\"(?:[^\"\\\\]|\\\\[\\s\\S])*\"|'(?:[^'\\\\]|\\\\[\\s\\S])*'|\\((?:[^()\\\\]|\\\\[\\s\\S])*\\)", s, i)
	if m == "" or re("\\n[ \\t]*\\n").search(m):
		return []
	return [unescape(m.substr(1, m.length() - 2)), i + m.length()]

static func read_label(s:String, i:int) -> int:
	var m = match_at("\\[(?:[^\\\\\\[\\]]|\\\\[\\s\\S]){0,1000}\\]", s, i)
	return m.length() if m.length() <= 1001 else 0

static func _spaces(s:String, i:int) -> int:
	return i + match_at("[ \\t]*(?:\\n[ \\t]*)?", s, i).length()

## Reads the link reference s starts with into refs. Returns how many characters it took, 0 if there's none.
static func read_reference(s:String, refs:Dictionary) -> int:
	var n = read_label(s, 0)
	if n == 0 or n >= s.length() or s[n] != ":":
		return 0
	var label = normalize_label(s.substr(1, n - 2))
	if label == "":
		return 0
	var at = _spaces(s, n + 1)
	var dest = read_destination(s, at)
	if dest.is_empty() or dest[1] == at:
		return 0
	var end = dest[1]
	var title = ""
	var before = _spaces(s, end)
	var t = read_title(s, before) if before > end else []
	var tail = ""
	if !t.is_empty():
		tail = match_at("[ \\t]*(?:\\n|$)", s, t[1])
		if tail != "" or t[1] == s.length():
			title = t[0]
			end = t[1] + tail.length()
		else:
			t = []
	if t.is_empty():
		tail = match_at("[ \\t]*(?:\\n|$)", s, end)
		if tail == "" and end != s.length():
			return 0
		end += tail.length()
	if !refs.has(label):
		refs[label] = {"url": dest[0], "title": title}
	return end

# --- The text of one block

func parse_into(node:MdNode, text:String) -> void:
	_s = text.strip_edges()
	_i = 0
	_into = node
	_delims = []
	_brackets = []
	while _i < _s.length():
		_one()
	_emphasis(0)
	_merge(node)
	if _github:
		_autolinks(node)

func _text(s:String) -> MdNode:
	return _into.add(MdNode.new("text", s))

func _one() -> void:
	var c = _s[_i]
	match c:
		"\n":
			_i += 1
			var last = _into.children[-1] if !_into.children.is_empty() else null
			var hard = false
			if last and last.type == "text":
				hard = last.literal.ends_with("  ")
				last.literal = last.literal.rstrip(" ")
			_into.add(MdNode.new("break" if hard else "softbreak"))
			_i += match_at(" *", _s, _i).length()
		"\\":
			_i += 1
			if _i < _s.length() and _s[_i] == "\n":
				_i += 1
				_into.add(MdNode.new("break"))
				_i += match_at(" *", _s, _i).length()
			elif _i < _s.length() and ESCAPABLE.contains(_s[_i]):
				_text(_s[_i])
				_i += 1
			else:
				_text("\\")
		"`":
			_code()
		"*", "_":
			_delimiter(c)
		"~":
			if _github:
				_delimiter(c)
			else:
				_text(c)
				_i += 1
		"[":
			_i += 1
			_bracket(_text("["), false)
		"!":
			_i += 1
			if _i < _s.length() and _s[_i] == "[":
				_i += 1
				_bracket(_text("!["), true)
			else:
				_text("!")
		"]":
			_close_bracket()
		"<":
			_angle()
		"&":
			var e = match_at(ENTITY, _s, _i)
			var d = decode_entity(e) if e != "" else ""
			_text(d if d != "" else "&")
			_i += e.length() if d != "" else 1
		_:
			var m = match_at("[^\\n`\\[\\]\\\\!<&*_~]+", _s, _i)
			_text(m)
			_i += m.length()

func _code() -> void:
	var ticks = match_at("`+", _s, _i)
	var start = _i + ticks.length()
	var at = start
	while true:
		var m = re("`+").search(_s, at)
		if !m:
			break
		at = m.get_end()
		if m.get_string().length() == ticks.length():
			var body = _s.substr(start, m.get_start() - start).replace("\n", " ")
			if body.length() > 1 and body.begins_with(" ") and body.ends_with(" ") and body.strip_edges() != "":
				body = body.substr(1, body.length() - 2)
			_into.add(MdNode.new("code_span", body))
			_i = at
			return
	_text(ticks)
	_i = start

func _angle() -> void:
	var m = match_at("<[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*>", _s, _i)
	var mail = m != ""
	if !mail:
		m = match_at("<[A-Za-z][A-Za-z0-9.+-]{1,31}:[^<>\\x00-\\x20]*>", _s, _i)
	if m != "":
		var url = m.substr(1, m.length() - 2)
		var l = _into.add(MdNode.new("link"))
		l.data = {"url": ("mailto:" if mail else "") + url, "title": ""}
		l.add(MdNode.new("text", url))
	else:
		m = match_at(HTML_TAG, _s, _i)
		if m == "":
			_text("<")
			_i += 1
			return
		_into.add(MdNode.new("html_span", m))
	_i += m.length()

static func _is_space(c:String) -> bool:
	return c == "" or c in [" ", "\t", "\n", "\f", "\r"] or c.unicode_at(0) in [0xA0, 0x1680, 0x202F, 0x205F, 0x3000] or (c.unicode_at(0) >= 0x2000 and c.unicode_at(0) <= 0x200A)

static func _is_punctuation(c:String) -> bool:
	if c == "":
		return false
	var u = c.unicode_at(0)
	if u < 128:
		return ESCAPABLE.contains(c)
	var i = Uni.PUNCTUATION.bsearch(u)  # the ranges as first, last pairs
	return i < Uni.PUNCTUATION.size() and (i % 2 == 1 or Uni.PUNCTUATION[i] == u)

func _delimiter(c:String) -> void:
	var run = match_at("\\%s+" % c if c != "_" else "_+", _s, _i)
	var before = _s[_i - 1] if _i > 0 else ""
	var after = _s[_i + run.length()] if _i + run.length() < _s.length() else ""
	var left = !_is_space(after) and (!_is_punctuation(after) or _is_space(before) or _is_punctuation(before))
	var right = !_is_space(before) and (!_is_punctuation(before) or _is_space(after) or _is_punctuation(after))
	var d = {"char": c, "count": run.length(), "orig": run.length(), "open": left, "close": right}
	if c == "_":
		d.open = left and (!right or _is_punctuation(before))
		d.close = right and (!left or _is_punctuation(after))
	d.node = _text(run)
	_i += run.length()
	if c != "~" or run.length() <= 2:
		_delims.append(d)

func _bracket(node:MdNode, image:bool) -> void:
	if !_brackets.is_empty():
		_brackets[-1].after = true
	_brackets.append({"node": node, "image": image, "at": _i, "delims": _delims.size(), "active": true, "after": false})

func _close_bracket() -> void:
	_i += 1
	if _brackets.is_empty():
		_text("]")
		return
	var b = _brackets[-1]
	if !b.active:
		_brackets.pop_back()
		_text("]")
		return
	var found = {}
	var start = _i
	if _i < _s.length() and _s[_i] == "(":
		var at = _spaces(_s, _i + 1)
		var dest = read_destination(_s, at)
		if !dest.is_empty():
			var title = ""
			at = _spaces(_s, dest[1])
			if at > dest[1]:
				var t = read_title(_s, at)
				if !t.is_empty():
					title = t[0]
					at = _spaces(_s, t[1])
			if at < _s.length() and _s[at] == ")":
				found = {"url": dest[0], "title": title}
				_i = at + 1
	if found.is_empty():
		var n = read_label(_s, start) if start < _s.length() else 0
		var label = ""
		if n > 2:
			label = _s.substr(start + 1, n - 2)
		elif !b.after:
			label = _s.substr(b.at, start - 1 - b.at)
		label = normalize_label(label)
		if label != "" and label.length() < 1000 and _refs.has(label):
			found = _refs[label].duplicate()
			_i = start + n
	if found.is_empty():
		_brackets.pop_back()
		_text("]")
		return
	var node = MdNode.new("image" if b.image else "link")
	node.data = found
	_emphasis(b.delims)
	var kids = _into.children
	var from = kids.find(b.node)
	for k in kids.slice(from + 1):
		node.add(k)
	kids.resize(from)
	_into.add(node)
	_brackets.pop_back()
	if !b.image:
		for o in _brackets:  # no links in links
			if !o.image:
				o.active = false

func _emphasis(bottom:int) -> void:
	var floor_ = {}
	var c = bottom
	while c < _delims.size():
		var closer = _delims[c]
		if !closer.close:
			c += 1
			continue
		var key = "%s%s%d" % [closer.char, closer.open, closer.orig % 3]
		var o = c - 1
		var low = maxi(floor_.get(key, bottom), bottom)
		var opener = null
		while o >= low:
			var d = _delims[o]
			if d.open and d.char == closer.char:
				if closer.char == "~":
					if d.count == closer.count:
						opener = d
						break
				elif !((d.close or closer.open) and (d.orig + closer.orig) % 3 == 0 and !(d.orig % 3 == 0 and closer.orig % 3 == 0)):
					opener = d
					break
			o -= 1
		if opener == null:
			floor_[key] = c
			if !closer.open:
				_delims.remove_at(c)
			else:
				c += 1
			continue
		var use = closer.count if closer.char == "~" else (2 if closer.count >= 2 and opener.count >= 2 else 1)
		var n = MdNode.new("strike" if closer.char == "~" else ("strong" if use == 2 else "emph"))
		var kids = _into.children
		var from = kids.find(opener.node)
		var to = kids.find(closer.node)
		for k in kids.slice(from + 1, to):
			n.add(k)
		_into.children = kids.slice(0, from + 1) + [n] + kids.slice(to)
		n.parent = _into
		for i in range(c - 1, o, -1):
			_delims.remove_at(i)
		c = o + 1
		for d in [opener, closer]:
			d.count -= use
			d.node.literal = d.node.literal.substr(use)
		if closer.count == 0:
			closer.node.unlink()
			_delims.remove_at(c)
		if opener.count == 0:
			opener.node.unlink()
			_delims.remove_at(o)
			c -= 1
		for k in floor_:
			floor_[k] = mini(floor_[k], o)
	_delims.resize(mini(bottom, _delims.size()))

func _merge(n:MdNode) -> void:
	var out = []
	for k in n.children:
		if k.type == "text" and !out.is_empty() and out[-1].type == "text":
			out[-1].literal += k.literal
		elif k.type != "text" or k.literal != "":
			out.append(k)
			_merge(k)
	n.children = out

# --- GitHub's autolinks: addresses with no brackets around them

const _BARE := "(?i)(?<![a-z0-9@/])(?:(?:https?|ftp)://|www\\.)[a-z0-9][^\\s<]*|[a-z0-9._+-]+@[a-z0-9_-]+(?:\\.[a-z0-9_-]+)+"

func _autolinks(n:MdNode) -> void:
	if n.type in ["link", "image"]:
		return
	var out = []
	for k in n.children:
		if k.type != "text":
			_autolinks(k)
			out.append(k)
			continue
		var s = k.literal
		var done = 0
		var at = 0
		while true:
			var m = re(_BARE).search(s, at)
			if !m:
				break
			var url = _trim_url(m.get_string())
			at = m.get_start() + maxi(url.length(), 1)
			if url == "":
				at = m.get_end()
				continue
			if m.get_start() > done:
				out.append(MdNode.new("text", s.substr(done, m.get_start() - done)))
			var l = MdNode.new("link")
			var low = url.to_lower()
			l.data = {"url": ("http://" if low.begins_with("www.") else ("" if low.contains("://") else "mailto:")) + url, "title": ""}
			l.add(MdNode.new("text", url))
			out.append(l)
			done = at
		if done == 0:
			out.append(k)
		elif done < s.length():
			out.append(MdNode.new("text", s.substr(done)))
	n.children = out

## The part of what looks like an address that is one, or "".
static func _trim_url(url:String) -> String:
	var low = url.to_lower()
	if !low.begins_with("www.") and !low.contains("://"):
		return "" if url[-1] in ["-", "_"] else url
	while url != "":
		var last = url[-1]
		if last in ["?", "!", ".", ",", ":", "*", "_", "~", "'", "\""]:
			url = url.left(-1)
		elif last == ")" and url.count(")") > url.count("("):
			url = url.left(-1)
		elif last == ";":
			var m = re("&[a-zA-Z0-9]+;$").search(url)
			url = url.left(m.get_start()) if m else url.left(-1)
		else:
			break
	var host = re("^(?:[a-zA-Z]+://)?([^/?#:]*)").search(url).get_string(1).split(".")
	if host.size() < 2 or host[-1].contains("_") or host[-2].contains("_") or host.has(""):
		return ""
	return url
