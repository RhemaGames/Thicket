extends RefCounted
## One node of a parsed Markdown document. Block types: document, quote, list, item, heading, code, html, paragraph,
## rule, table, row, cell. Inline types: text, code_span, emph, strong, strike, link, image, html_span, softbreak, break.

const MdNode = preload("res://addons/godot_md/node.gd")

var type := ""
var children:Array = []
## The text of a text, code, code_span, html or html_span node.
var literal := ""
## heading: its level. list: ordered, start, delimiter, bullet, tight. item: task (true, false or missing).
## code: info. link and image: url, title. table: align (one per column). row: head. cell: align.
var data := {}

# Used while parsing only.
var parent:MdNode
var open := true
var raw := ""
var line := 0
var blank_after := false

func _init(t:String, text := "") -> void:
	type = t
	literal = text

func add(n:MdNode) -> MdNode:
	n.parent = self
	children.append(n)
	return n

func unlink() -> void:
	if parent:
		parent.children.erase(self)
	parent = null

## The words in this node and below it, with no formatting.
func plain_text() -> String:
	if type in ["text", "code_span"]:
		return literal
	if type in ["softbreak", "break"]:
		return " "
	var out := ""
	for c in children:
		out += c.plain_text()
	return out

## Forgets who holds whom, so the tree is freed when its last user lets go of it.
func release_parents() -> void:
	parent = null
	for c in children:
		c.release_parents()
