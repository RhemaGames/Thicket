extends RefCounted

## Thicket-OS's settings helper, from the arcade app (0.4.0). On Thicket-OS the app (user arcade, group
## thicket-os-settings) asks root's helper to change the server, the screen's rotation or the Wi-Fi: it writes
## KEY=VALUE lines to REQUESTS/<name>.req, and the helper checks them, applies them and answers "ok" or
## "error: why" in RESULTS/<name>.result. Elsewhere (a tarball or the Flatpak) there is no helper: available()
## is false and those changes need root.

const DIR = "/var/lib/thicket-os"
const REQUESTS = DIR + "/requests"
const RESULTS = DIR + "/results"
const SETTINGS = "/etc/thicket-os/settings.env"
const KEYS = "/etc/thicket-os/authorized_keys"
## Seconds to wait for the helper's answer: a new server restarts the service, Wi-Fi may take a while to join.
const WAIT = 60.0
## Where MEDIA=mount puts the USB sticks, read-only (235).
const MEDIA = "/run/thicket-os/media"
## The rotations DISPLAY_ROTATION takes, and how they're named here.
const ROTATIONS = {"normal": "Landscape", "right": "Portrait (turned right)", "left": "Portrait (turned left)",
	"inverted": "Upside down"}

## True on Thicket-OS, where this app may ask the helper.
static func available() -> bool:
	if !DirAccess.dir_exists_absolute(REQUESTS):
		return false
	var probe = REQUESTS.path_join(".probe-%d" % randi())  # not *.req, so the helper never sees it
	var f = FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true

## The request file's text for [param values] ({KEY: VALUE}), or "" if a value can't go in one (a line break).
static func request_text(values:Dictionary) -> String:
	var out = ""
	for k in values:
		var v = str(values[k])
		if v.contains("\n") or v.contains("\r") or !RegEx.create_from_string("^[A-Z_]+$").search(str(k)):
			return ""
		out += "%s=%s\n" % [k, v]
	return out

## Asks the helper to set [param values] ({KEY: VALUE}: SERVER_HOST, SERVER_PORT, SERVER_FINGERPRINT,
## SERVER_HOST_LAN, SITE_SHARE, DISPLAY_ROTATION, WIFI_SSID, WIFI_PSK). [param done] gets "" once it's done, or why
## not.
static func ask(values:Dictionary, done:Callable) -> void:
	var text = request_text(values)
	if text == "":
		done.call("A setting can't hold a line break")
		return
	var name = "app-%d-%08x" % [int(Time.get_unix_time_from_system()), randi()]
	var tmp = REQUESTS.path_join(name + ".tmp")  # written whole, then renamed, so the helper never reads half of it
	var f = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		done.call("Can't ask Thicket-OS's settings helper (%s)" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(text)
	f.close()
	if DirAccess.rename_absolute(tmp, REQUESTS.path_join(name + ".req")) != OK:
		DirAccess.remove_absolute(tmp)
		done.call("Can't ask Thicket-OS's settings helper")
		return
	_wait(RESULTS.path_join(name + ".result"), Time.get_ticks_msec() + int(WAIT * 1000), done)

static func _wait(path:String, until:int, done:Callable) -> void:
	if FileAccess.file_exists(path):
		done.call(answer(FileAccess.get_file_as_string(path)))
		return
	if Time.get_ticks_msec() > until:
		done.call("Thicket-OS's settings helper didn't answer")
		return
	(Engine.get_main_loop() as SceneTree).create_timer(0.25).timeout.connect(func(): _wait(path, until, done))

## "" for the helper's "ok", else its reason.
static func answer(result:String) -> String:
	var r = result.strip_edges()
	if r == "ok":
		return ""
	return r.trim_prefix("error: ") if r != "" else "Thicket-OS's settings helper gave no answer"

## settings.env as {KEY: VALUE} ({} if it can't be read; the app's user is in group thicket, which may).
static func settings(path:String = SETTINGS) -> Dictionary:
	var out = {}
	if !FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l = line.strip_edges()
		if l == "" or l.begins_with("#") or !l.contains("="):
			continue
		out[l.get_slice("=", 0)] = l.substr(l.find("=") + 1)
	return out

## True if SSH is on: authorized_keys holds a key (Thicket-OS starts SSH only then).
static func ssh_on(path:String = KEYS) -> bool:
	if !FileAccess.file_exists(path):
		return false
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l = line.strip_edges()
		if l != "" and !l.begins_with("#"):
			return true
	return false

## This machine's addresses, without loopback and link-local ones.
static func addresses() -> PackedStringArray:
	var out = PackedStringArray()
	for a in IP.get_local_addresses():
		if a.begins_with("127.") or a in ["::1", "0:0:0:0:0:0:0:1"] or a.begins_with("fe80:") or a.begins_with("169.254."):
			continue
		out.append(a)
	return out

## The claim code in text: the code itself, or the path of a file holding it (235). Returns {code} or {error}.
static func claim_code_from(text:String) -> Dictionary:
	var t = text.strip_edges()
	if t.begins_with("/"):
		if !FileAccess.file_exists(t):
			return {"error": "There's no file %s" % t}
		var f = FileAccess.open(t, FileAccess.READ)
		if f == null or f.get_length() > 16384:
			return {"error": "Can't read %s" % t}
		t = f.get_as_text().strip_edges()
	t = t.replace("\n", "").replace("\r", "").replace(" ", "")
	return {"code": t}

## This machine's hostname, lower case ("" if it can't be read). 243: setup offers it as the arcade's name unless it's
## one every machine of a kind has.
static func machine_hostname() -> String:
	for f in ["/proc/sys/kernel/hostname", "/etc/hostname"]:
		if FileAccess.file_exists(f):
			var h = FileAccess.get_file_as_string(f).strip_edges().to_lower()
			if h != "":
				return h
	return ""

## Hostnames that name nothing in particular (Thicket-OS's own before it's named, and distributions' defaults).
const GENERIC_HOSTNAMES = ["thicket-arcade", "localhost", "nixos", "debian", "ubuntu", "fedora"]
