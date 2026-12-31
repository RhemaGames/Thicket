extends PanelContainer

## What a reviewer wrote about a build (465): Markdown, with pictures, and links to videos, which open in the computer's own player.

const Markdown = preload("res://addons/thicket_design/components/markdown.gd")
const Media = preload("res://elements/review_media.gd")

var report := {}

## r: one of Service.request_review_reports' reports.
func load_report(r:Dictionary) -> void:
	report = r
	var who = str(r.get("displayname", "")) if str(r.get("displayname", "")) != "" else str(r.get("username", ""))
	%Who.text = "%s · %s · version %s" % [who, Time.get_date_string_from_unix_time(int(r.get("posted_at", 0))), str(r.get("version", ""))]
	%Text.image_loader = Media.picture
	%Text.markdown = str(r.get("body", ""))

func _on_link_clicked(url:String) -> void:
	open_link(url, report.get("media", []))

## Plays a video of media ([{sha256, mime, name}]), or opens a page of the web. Nothing else.
static func open_link(url:String, media:Array) -> void:
	var sha = Service.media_sha(url)
	for m in media:
		if sha != "" and str(m.sha256) == sha and str(m.mime).begins_with("video/"):
			Media.play(m)
			return
	Markdown.open(url)
