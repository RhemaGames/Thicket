extends RefCounted
## The games installed on this computer (0.4.5, 411): one folder each under user://games, named by the game's rdns, holding
## a run.sh or a .pck, as an arcade's are (Thicket-Service's Network/arcade_control.gd, whose rules these are). INFO
## in it says which build it is and keeps the game's name and store page, so the library works offline.

const ROOT = "user://games"
const INFO = ".thicket-build"
## Godot's own binary beside the app: release exports refuse --main-pack (packaging/package.sh).
const RUNNER = "godot-runner"

static func name_ok(rdns) -> bool:
	return rdns is String and rdns != "" and rdns.length() <= 200 and !rdns.contains("/") and !rdns.contains("\\") \
		and !rdns.begins_with(".")

static func real(path:String) -> String:
	return ProjectSettings.globalize_path(path)

## [{rdns, config, sha256, version, path, kind}] of the games installed under root.
static func installed(root := ROOT) -> Array:
	var out = []
	if !DirAccess.dir_exists_absolute(root):  # nothing was ever installed
		return out
	for rdns in DirAccess.get_directories_at(root):
		var g = game(rdns, root)
		if !g.is_empty():
			out.append(g)
	return out

## One installed game, or {}.
static func game(rdns:String, root := ROOT) -> Dictionary:
	if !name_ok(rdns) or rdns.ends_with(".installing"):
		return {}
	var dir = root.path_join(rdns)
	var out = {"rdns": rdns, "config": {}, "sha256": "", "version": "", "path": "", "kind": ""}
	if FileAccess.file_exists(dir.path_join("run.sh")):
		out.path = dir.path_join("run.sh")
		out.kind = "exec"
	else:
		for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else []:
			if f.get_extension() == "pck":
				out.path = dir.path_join(f)
				out.kind = "pck"
				break
	if out.kind == "":
		return {}
	var info = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(INFO))) if FileAccess.file_exists(dir.path_join(INFO)) else null
	if info is Dictionary:
		for k in ["sha256", "version"]:
			out[k] = str(info.get(k, ""))
		if info.get("config") is Dictionary:
			out.config = info.config
	out.name = name_of(out)
	return out

## A game's own name, from its config, else its rdns.
static func name_of(g:Dictionary) -> String:
	var project = g.config.get("project")
	var n = str(project.get("name", "")) if project is Dictionary else ""
	return n if n != "" else str(g.rdns)

## What a build's first bytes say it is: "pck", "elf", "zip", "gzip" or "".
static func kind_of(head:PackedByteArray) -> String:
	if head.size() < 4:
		return ""
	if head.slice(0, 4).get_string_from_ascii() == "GDPC":
		return "pck"
	if head.slice(0, 4) == PackedByteArray([0x7f, 0x45, 0x4c, 0x46]):
		return "elf"
	if head[0] == 0x50 and head[1] == 0x4b:
		return "zip"
	return "gzip" if head[0] == 0x1f and head[1] == 0x8b else ""

## Installs the build at path (downloaded and checked) as game rdns, in place of the one there. info: {sha256, version,
## config}. It's put together beside the old one first, so a failed install leaves that as it was. "" or why not.
static func install(rdns:String, path:String, info:Dictionary, root := ROOT) -> String:
	if !name_ok(rdns):
		return "Not a game's name"
	var head = FileAccess.open(path, FileAccess.READ)
	if head == null:
		return "Can't read the download"
	var kind = kind_of(head.get_buffer(4))
	head.close()
	var dest = root.path_join(rdns)
	var tmp = dest + ".installing"
	remove_tree(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	var err = ""
	match kind:
		"pck":
			err = "" if DirAccess.copy_absolute(path, tmp.path_join(rdns + ".pck")) == OK else "Can't copy the game: is the disk full?"
		"elf":
			err = "" if DirAccess.copy_absolute(path, tmp.path_join("run.sh")) == OK else "Can't copy the game: is the disk full?"
		"zip":
			err = _unzip(path, tmp)
		"gzip":
			var out = []
			err = "" if OS.execute("tar", ["-xzf", real(path), "-C", real(tmp), "--no-same-owner"], out, true) == 0 else "Can't unpack the game"
		_:
			err = "This game isn't in a form Thicket knows"
	if err == "" and FileAccess.file_exists(tmp.path_join("run.sh")):
		OS.execute("chmod", ["0755", real(tmp.path_join("run.sh"))])
	if err == "" and !_playable(tmp):
		err = "This build has nothing that runs on Linux"
	if err == "":
		var f = FileAccess.open(tmp.path_join(INFO), FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(info))
			f.close()
		remove_tree(dest)
		if DirAccess.rename_absolute(tmp, dest) != OK:
			err = "Can't put the game in place"
	if err != "":
		remove_tree(tmp)
	return err

static func _playable(dir:String) -> bool:
	return FileAccess.file_exists(dir.path_join("run.sh")) \
		or Array(DirAccess.get_files_at(dir)).any(func(f): return f.get_extension() == "pck")

static func uninstall(rdns:String, root := ROOT) -> void:
	if name_ok(rdns):
		remove_tree(root.path_join(rdns))

static func _unzip(path:String, into:String) -> String:
	var z = ZIPReader.new()
	if z.open(path) != OK:
		return "Can't open the zip"
	var err = ""
	for name in z.get_files():
		if name.begins_with("/") or name.contains("..") or name.contains("\\"):
			err = "Unsafe path in the zip: " + name
			break
		var target = into.path_join(name)
		if name.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(target)
			continue
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var f = FileAccess.open(target, FileAccess.WRITE)
		if f == null or !f.store_buffer(z.read_file(name)):
			err = "Can't write %s: is the disk full?" % name
			break
	z.close()
	return err

## Never follows a link out of the folder: a link itself is removed, not what it points to.
static func remove_tree(path:String) -> void:
	var dir = DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for d in dir.get_directories():
		if dir.is_link(d):
			dir.remove(d)
		else:
			remove_tree(path.path_join(d))
	for f in dir.get_files():
		dir.remove(f)
	DirAccess.remove_absolute(path)

## The program and arguments that start an installed game.
static func command(g:Dictionary) -> Dictionary:
	if g.kind == "exec":
		return {"program": real(g.path), "args": PackedStringArray()}
	var beside = OS.get_executable_path().get_base_dir().path_join(RUNNER)
	return {"program": beside if FileAccess.file_exists(beside) else OS.get_executable_path(),
		"args": PackedStringArray(["--fullscreen", "--main-pack", real(g.path)])}

## The newest of a game's published builds ([method Service.request_files] rows) that passed review, or {}. Its company
## and reviewers also get those that wait (465): with waiting, the newest of these.
static func newest(files:Array, waiting := false) -> Dictionary:
	var best = {}
	for f in files:
		if f is Dictionary and str(f.get("review", "")) in (["waiting"] if waiting else ["", "approved"]) and str(f.get("status", "")) == "published" and str(f.get("type", "")) == "game" \
				and (best.is_empty() or int(f.get("signed_at", 0)) > int(best.get("signed_at", 0))):
			best = f
	return best

static func version_of(file:Dictionary) -> String:
	var meta = file.get("meta")
	return str(meta.get("version", "")) if meta is Dictionary else ""
