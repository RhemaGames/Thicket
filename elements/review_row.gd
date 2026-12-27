extends Button

## A build in the reviewers' list (465): its game, version, company, and where its review stands.

var build := {}

## b: a row of Service.request_reviews ({file_uuid, company_name, rdns, app_name, type, name, meta, size, signed_at, review, note}).
func load_build(b:Dictionary) -> void:
	build = b
	%Title.text = title_of(b)
	%About.text = "%s · %s" % [str(b.get("company_name", "")), str(b.get("type", "")).capitalize()]
	%Status.text = state_of(b)
	tooltip_text = %Title.text

static func title_of(b:Dictionary) -> String:
	var meta = b.get("meta") if b.get("meta") is Dictionary else {}
	var app = str(b.get("app_name", ""))
	return ("%s %s" % [app if app != "" else str(b.get("rdns", "")), str(meta.get("version", ""))]).strip_edges()

static func state_of(b:Dictionary) -> String:
	return {"approved": "Approved", "rejected": "Rejected"}.get(str(b.get("review", "")), "Waiting")
