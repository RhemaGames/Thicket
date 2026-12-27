extends RefCounted
## The pictures and videos in review reports (465). Godot plays only Ogg Theora by itself, so a video opens in the computer's own
## player.

const DIR = "user://cache/videos"
const ENDINGS = {"video/mp4": "mp4", "video/webm": "webm", "video/ogg": "ogv", "video/quicktime": "mov"}

## For godot-md: calls done(texture) with the network's picture at url, or null.
static func picture(url:String, done:Callable) -> void:
	var sha = Service.media_sha(url)
	if sha == "":
		done.call(null)
		return
	_when(sha, func(type, data): return data.texture if type == "image" else null, done)
	Service.load_image({"sha256": sha})

## Opens video, a {sha256, mime, name}, once it's here.
static func play(video:Dictionary) -> void:
	var path = DIR.path_join(str(video.sha256) + "." + ENDINGS.get(str(video.mime), "mp4"))
	if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == str(video.sha256):
		OS.shell_open(ProjectSettings.globalize_path(path))
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	_when(str(video.sha256), func(type, _data): return true if type == "file_data" else null, func(got):
		if got and FileAccess.file_exists(path):
			OS.shell_open(ProjectSettings.globalize_path(path)))
	Service.file_download({"sha256": str(video.sha256)}, path)

## Calls done once: with what read(type, data) makes of the first answer about sha, or null if it failed.
static func _when(sha:String, read:Callable, done:Callable) -> void:
	var on = {}
	var end = func(value):
		Service.from_peer.disconnect(on.got)
		Service.network_info.disconnect(on.failed)
		if done.is_valid():
			done.call(value)
	on.got = func(_id, type, data):
		if data is Dictionary and str(data.get("sha256", "")) == sha:
			var value = read.call(type, data)
			if value != null:
				end.call(value)
	on.failed = func(type, info):
		if type == "error" and info is Dictionary and info.get("kind") == "file.get" and str(info.get("sha256", "")) == sha:
			end.call(null)
	Service.from_peer.connect(on.got)
	Service.network_info.connect(on.failed)
