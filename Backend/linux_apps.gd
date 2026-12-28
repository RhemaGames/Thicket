extends RefCounted
## The programs installed on this Linux computer, from their .desktop files (G10). Everything is static.

const FOLDERS = ["/usr/share/applications", "/usr/local/share/applications", "/var/lib/flatpak/exports/share/applications", "/var/lib/snapd/desktop/applications"]
const ICONS = ["/usr/share/icons/hicolor/scalable/apps", "/usr/share/icons/hicolor/256x256/apps", "/usr/share/icons/hicolor/128x128/apps",
	"/usr/share/icons/hicolor/64x64/apps", "/usr/share/icons/hicolor/48x48/apps", "/usr/share/pixmaps", "/var/lib/flatpak/exports/share/icons/hicolor/scalable/apps",
	"/var/lib/flatpak/exports/share/icons/hicolor/128x128/apps"]
## Kinds the original left out.
const LEFT_OUT = ["Office", "Utility", "Settings", "System", "AudioVideo", "Screensaver", "Graphics"]

## Whether programs can be started from here: a Flatpak can't reach the ones outside it.
static func possible() -> bool:
	return why_not() == ""

## Why programs can't be started from here, in words for Settings (489), or "".
static func why_not(system := OS.get_name(), in_flatpak := FileAccess.file_exists("/.flatpak-info")) -> String:
	if system != "Linux":
		return "This works on Linux only for now."
	if in_flatpak:
		return "This copy of Thicket came from Flatpak, which keeps it apart from your other programs, so it can't show them."
	return ""

static func _home(path:String) -> String:
	return OS.get_environment("HOME").path_join(".local/share").path_join(path)

## [{id, name, icon, program, args}] by name. One in the person's own folder replaces the system's.
static func list(folders := FOLDERS + [_home("applications")]) -> Array:
	var by = {}
	for dir in folders:
		if !DirAccess.dir_exists_absolute(dir):
			continue
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() == "desktop":
				by[f] = read(FileAccess.get_file_as_string(dir.path_join(f)))
				by[f].id = f.get_basename()
	var out = by.values().filter(func(a): return a.has("program"))
	out.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
	return out

## What a .desktop file says, {} for one that isn't to be shown.
static func read(text:String) -> Dictionary:
	var v = {}
	var ours = false
	for line in text.split("\n"):
		line = line.strip_edges()
		if line.begins_with("["):
			ours = line == "[Desktop Entry]"
		elif ours and line.contains("=") and !line.begins_with("#"):
			var key = line.get_slice("=", 0).strip_edges()
			if !v.has(key):
				v[key] = line.substr(line.find("=") + 1).strip_edges()
	if v.get("Type", "Application") != "Application" or v.get("NoDisplay", "") == "true" or v.get("Hidden", "") == "true" \
			or v.get("Terminal", "") == "true" or v.has("NotShowIn") or v.get("Name", "") == "":
		return {}
	for c in v.get("Categories", "").split(";"):
		if c in LEFT_OUT:
			return {}
	var words = split(v.get("Exec", ""))
	if words.is_empty():
		return {}
	return {"name": v.Name, "icon": v.get("Icon", ""), "program": words[0], "args": PackedStringArray(words.slice(1))}

## An Exec line's words: quotes kept together, and its %f, %U and the like taken out.
static func split(line:String) -> Array:
	var out = []
	var word = ""
	var quoted = false
	var any = false
	var i = 0
	while i < line.length():
		var c = line[i]
		if quoted and c == "\\" and i + 1 < line.length():
			i += 1
			word += line[i]
		elif c == "\"":
			quoted = !quoted
			any = true
		elif c == " " and !quoted:
			if word != "" or any:
				out.append(word)
			word = ""
			any = false
		elif c == "%" and i + 1 < line.length():
			i += 1
			if line[i] == "%":
				word += "%"
		else:
			word += c
		i += 1
	if word != "" or any:
		out.append(word)
	return out

## A program's icon as an image, or null.
static func icon(name:String) -> Image:
	var paths = [name] if name.begins_with("/") else []
	if paths.is_empty() and name != "" and !name.contains("/"):
		for dir in ICONS + [_home("icons/hicolor/scalable/apps"), _home("icons/hicolor/128x128/apps")]:
			for ext in ["svg", "png"]:
				paths.append(dir.path_join(name + "." + ext))
	for p in paths:
		if FileAccess.file_exists(p) and p.get_extension().to_lower() in ["svg", "png", "jpg"]:
			var img = Image.new()
			if img.load(p) == OK:
				return img
	return null
