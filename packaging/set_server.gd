extends SceneTree
## Writes server.cfg's server into a thicket_config.dat, for a release build. Run from an empty project, so none of
## the app's autoloads start:
##   godot --headless --path EMPTY -s /abs/packaging/set_server.gd -- /abs/packaging/server.cfg /abs/thicket_config.dat
## auto_connect is off: the app connects by itself once it knows it should (an arcade talks to its own service).

func _init():
	quit(_run(OS.get_cmdline_user_args()))

func _run(args:PackedStringArray) -> int:
	var cfg = ConfigFile.new()
	if args.size() != 2 or cfg.load(args[0]) != OK:
		return _fail("Usage: -- server.cfg thicket_config.dat")
	var host = str(cfg.get_value("server", "host", ""))
	var fingerprint = str(cfg.get_value("server", "fingerprint", ""))
	if host == "" or fingerprint.length() != 64:
		return _fail("%s has no host, or its fingerprint isn't 64 characters" % args[0])
	var file = FileAccess.open(args[1], FileAccess.READ)
	var data = file.get_var(true) if file != null else null
	if !(data is Dictionary):
		return _fail("%s isn't a Thicket config" % args[1])
	file.close()
	if !(data.get("network") is Dictionary):
		data["network"] = {}
	data.network.merge({"server": host, "port": int(cfg.get_value("server", "port", 63000)), "fingerprint": fingerprint,
		"auto_connect": false}, true)
	file = FileAccess.open(args[1], FileAccess.WRITE)
	if file == null:
		return _fail("Can't write %s" % args[1])
	file.store_var(data, true)
	print("server: %s" % host)
	return 0

func _fail(why:String) -> int:
	printerr(why)
	return 1
