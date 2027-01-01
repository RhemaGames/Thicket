extends VBoxContainer

## One build for a reviewer (465): what it is, Play, its automated checks, the reports on it, this reviewer's own report in Markdown with
## pictures and videos, and Approve or Reject with a note.

## Start this build, a game as Library.game gives it.
signal play(game:Dictionary)
signal decide(build:Dictionary, approve:bool, note:String, checks:Array)

const FileSize = preload("res://addons/thicket_design/components/file_size.gd")
const ReviewRow = preload("res://elements/review_row.gd")
const Report = preload("res://elements/review_report.tscn")
const ReportScript = preload("res://elements/review_report.gd")
const Media = preload("res://elements/review_media.gd")
const Library = preload("res://Backend/game_library.gd")
const ROOT = "user://reviews"  # builds being reviewed, apart from the games that are installed
const CACHE = "user://cache/games/"
const PICTURES = ["*.png, *.jpg, *.jpeg, *.webp ; Pictures"]
const VIDEOS = ["*.mp4, *.webm, *.ogv, *.mov ; Videos"]
const REPORT_MAX = 20000  # characters, as the service has it
const MIMES = {"png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "webp": "image/webp",
	"mp4": "video/mp4", "webm": "video/webm", "ogv": "video/ogg", "mov": "video/quicktime"}

static var drafts:Dictionary = {}  # file uuid -> {text, media}: a report being written survives a look at another build

var build := {}
var checks:Array = []
var media:Array = []  # the pictures and videos uploaded for this report: [{sha256, mime, name}]
var _adding := {}     # the one being uploaded
var _sending := false
var _wanted := false  # Play was pressed, and its file row is asked for

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	Service.network_info.connect(_on_network_info)
	%Body.image_loader = Media.picture
	Thicket.playing_changed.connect(show_play)

func load_build(b:Dictionary) -> void:
	build = b
	var review = str(b.get("review", ""))
	%Title.text = ReviewRow.title_of(b)
	%About.text = "%s · %s · %s · %s" % [str(b.get("company_name", "")), ReviewRow.type_of(b), FileSize.text(int(b.get("size", 0))), str(b.get("name", ""))]
	%Status.text = ReviewRow.state_of(b)
	%Note.text = str(b.get("note", "")) if b.get("note") != null else ""
	%Approve.disabled = review == "approved"
	%Reject.disabled = review == "rejected"
	%ReportsCard.visible = Service.can_report_reviews()
	var draft = drafts.get(uuid(), {})
	%Body.markdown = str(draft.get("text", ""))
	media = draft.get("media", []).duplicate()
	show_play()
	Service.together(func():
		_ask_checks()
		if %ReportsCard.visible:
			Service.request_review_reports(uuid()))

func uuid() -> String:
	return str(build.get("file_uuid", ""))

#### Playing it

## The copy of this build that's here, or {}.
func here() -> Dictionary:
	var g = Library.game(str(build.get("rdns", "")), ROOT)
	return g if str(g.get("sha256", "")) == sha() else {}

func sha() -> String:
	return str(build.get("sha256", ""))

func show_play(note := "") -> void:
	var busy = _wanted or (sha() != "" and Thicket.downloading == sha())
	%Play.visible = str(build.get("type", "")) in ["game", "app"]
	%Play.text = "Play" if !here().is_empty() else "Download and play"
	%Play.disabled = busy or Thicket.playing
	%Progress.visible = busy
	%PlayNote.text = note
	%PlayNote.visible = note != ""

func _on_play_pressed() -> void:
	if !here().is_empty():
		play.emit(here())
	elif OS.get_name() != "Linux":
		show_play("Thicket's games run on Linux only for now.")
	elif Thicket.downloading != "":
		show_play("Another download is running. Try again when it's done.")
	else:
		_wanted = true
		%Progress.value = 0
		show_play()
		Service.request_files(str(build.rdns), str(build.type))  # its signed row, which the download is checked against

func _on_files(files:Array) -> void:
	_wanted = false
	for f in files:
		if str(f.get("uuid", "")) == uuid():
			build.sha256 = str(f.sha256)
			if !here().is_empty():
				show_play()
				play.emit(here())
				return
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE))
			Thicket.downloading = sha()
			show_play()
			Service.file_fetch(f, CACHE + sha())
			return
	show_play("This build isn't there any more.")

func _on_downloaded(path:String) -> void:
	Thicket.downloading = ""
	var err = Library.install(str(build.rdns), path, {"sha256": sha(), "version": str((build.meta if build.get("meta") is Dictionary else {}).get("version", "")),
		"config": {"project": {"name": str(build.get("app_name", ""))}}}, ROOT)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	show_play(err)
	if err == "":
		play.emit(here())

#### Checks

func _ask_checks() -> void:
	Service.request_review_checks(uuid())

## The automated checks: [{name, ok, detail}]. pending: the server is still reading the file, so ask again.
func show_checks(list:Array, pending:bool = false) -> void:
	checks = list
	var lines = list.map(func(c): return "%s %s%s" % ["✓" if c.get("ok") else "✗", str(c.get("name", "")),
		(": " + str(c.detail)) if str(c.get("detail", "")) != "" else ""])
	if pending:
		lines.append("Checking the rest…")
		%CheckAgain.start()
	%Checks.text = "\n".join(lines) if !lines.is_empty() else "None ran."

#### Reports

func show_reports(list:Array) -> void:
	for c in %Reports.get_children():
		%Reports.remove_child(c)
		c.queue_free()
	for r in list:
		if r.user_uuid == Service.network_data.id:
			if !drafts.has(uuid()):  # what's being written stays
				media = r.get("media", []).duplicate()
				%Body.markdown = str(r.body)
			%SendReport.text = "Send it again"
			_note("Sent %s." % Time.get_date_string_from_unix_time(int(r.posted_at)))
		else:
			var row = Report.instantiate()
			%Reports.add_child(row)
			row.load_report(r)

func _note(text:String) -> void:
	%ReportNote.text = text

func _on_text_changed(_text:String) -> void:
	drafts[uuid()] = {"text": %Body.markdown, "media": media}
	_note("Not sent yet.")

func _on_picture_wanted() -> void:
	_choose(PICTURES)

func _on_add_video_pressed() -> void:
	_choose(VIDEOS)

func _choose(filters:Array) -> void:
	%MediaDialog.filters = PackedStringArray(filters)
	%MediaDialog.popup_centered_ratio(0.6)

func _on_media_picked(path:String) -> void:
	var mime = MIMES.get(path.get_extension().to_lower(), "")
	if mime == "":
		_note("Choose a PNG, JPEG or WebP picture, or an MP4, WebM or Ogg video.")
		return
	_adding = {"mime": mime, "name": path.get_file(), "path": path, "file_uuid": uuid()}
	_note("Adding %s…" % path.get_file())
	Service.share_review_media(uuid(), path, mime)

## The media whose address the text still has.
func used_media() -> Array:
	return media.filter(func(m): return Service.media_url(str(m.sha256)) in %Body.markdown)

func _on_send_report_pressed() -> void:
	var text = %Body.markdown.strip_edges()
	if text == "":
		_note("Write something first.")
	elif text.length() > REPORT_MAX:
		_note("That's %d characters too long." % (text.length() - REPORT_MAX))
	else:
		_sending = true
		%SendReport.disabled = true
		_note("Sending…")
		Service.send_review_report(build, text, used_media())

func _on_link_clicked(url:String) -> void:
	ReportScript.open_link(url, media)

#### Decision

func _on_decide(approve:bool) -> void:
	%Approve.disabled = true
	%Reject.disabled = true
	decide.emit(build, approve, %Note.text, checks)

func _on_from_peer(_id, type, data) -> void:
	match type:
		"files":
			if _wanted and data.app is String and data.app == str(build.get("rdns", "")):
				_on_files(data.files)
		"file_progress":
			if sha() != "" and str(data.sha256) == sha():
				%Progress.value = 100.0 * float(data.done) / maxf(float(data.total), 1.0)
		"file_downloaded":
			if sha() != "" and Thicket.downloading == sha() and str(data.sha256) == sha():
				_on_downloaded(str(data.path))
		"review_checks":
			if str(data.file_uuid) == uuid():
				show_checks(data.get("checks", []), data.get("pending") == true)
		"review_reports":
			if str(data.file_uuid) == uuid():
				show_reports(data.reports)
		"review_report_saved":
			if str(data.file_uuid) == uuid():
				_sending = false
				%SendReport.disabled = false
				drafts.erase(uuid())
				Service.request_review_reports(uuid())
		"file_saved":
			if !_adding.is_empty() and str(data.sha256) == FileAccess.get_sha256(_adding.path):
				var m = {"sha256": str(data.sha256), "mime": _adding.mime, "name": _adding.name}
				_adding = {}
				media.append(m)
				if str(m.mime).begins_with("video/"):
					%Body.insert_link(Service.media_url(m.sha256), "Video: " + m.name)
				else:
					%Body.insert_image(Service.media_url(m.sha256), m.name.get_basename())
				_on_text_changed("")

func _on_network_info(type, info) -> void:
	if type != "error" or !(info is Dictionary):
		return
	var kind = str(info.get("kind", ""))
	if kind == "file.list" and _wanted or kind == "file.fetch" and sha() != "" and Thicket.downloading == sha():
		_wanted = false
		Thicket.downloading = ""
		show_play("It can't be downloaded: %s" % info.error)
	elif !_adding.is_empty() and kind == "file.chunk":  # the SDK sends that piece again
		_note("The connection is slow. Trying again…")
	elif !_adding.is_empty() and (kind in ["file.begin", "file.commit", "file.upload"] or kind.begins_with("media.")):
		_adding = {}
		_note("It wasn't added: %s" % info.error)
	elif kind == "review.report_set" and _sending:
		_sending = false
		%SendReport.disabled = false
		_note("Not sent: %s" % info.error)
	elif kind == "review.checks":
		%Checks.text = "The checks can't be had now: %s" % info.error
	elif kind == "review.decide":
		var review = str(build.get("review", ""))
		%Approve.disabled = review == "approved"
		%Reject.disabled = review == "rejected"
