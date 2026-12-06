extends CheckBox

## One server on the setup's Server step (256): its name, one of a group so only one is picked.

var option:Dictionary  # {label, server: {host, port, fingerprint, lan}}, from setup.gd's server_options()

func load_option(o:Dictionary, group:ButtonGroup) -> void:
	option = o
	text = str(o.get("label", ""))
	button_group = group
