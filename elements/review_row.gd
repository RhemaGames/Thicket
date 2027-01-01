extends Button

## A build in the reviewers' list (465): its game, version, company, and where its review stands.

var build := {}

## b: a row of Service.request_reviews ({file_uuid, company_name, rdns, app_name, app_type, type, name, meta, size, signed_at, review, note}).
func load_build(b:Dictionary) -> void:
	build = b
	%Title.text = title_of(b)
	%About.text = "%s · %s" % [str(b.get("company_name", "")), type_of(b)]
	%Status.text = state_of(b)
	tooltip_text = %Title.text

static func title_of(b:Dictionary) -> String:
	var meta = b.get("meta") if b.get("meta") is Dictionary else {}
	var app = str(b.get("app_name", ""))
	return ("%s %s" % [app if app != "" else str(b.get("rdns", "")), str(meta.get("version", ""))]).strip_edges()

## "Game", "App" and so on: the app's own type, and the build's where that says more ("App, update"). A server from before
## 0.4.6.7 says only the build's.
static func type_of(b:Dictionary) -> String:
	var app = str(b.get("app_type", ""))
	var type = str(b.get("type", ""))
	if app == "":
		return _word(type)
	return _word(app) if type in ["game", "app"] else "%s, %s" % [_word(app), type if type != "dlc" else "DLC"]

static func _word(type:String) -> String:
	return {"dlc": "DLC", "ui": "UI"}.get(type, type.capitalize())

static func state_of(b:Dictionary) -> String:
	return {"approved": "Approved", "rejected": "Rejected"}.get(str(b.get("review", "")), "Waiting")
