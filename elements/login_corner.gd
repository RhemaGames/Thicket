extends PanelContainer
## The kiosk's lower right corner (403): a small code that logs a player in with Thicket Companion on their phone, or,
## once someone is logged in, their name and Log out. The code hides by itself while there's nothing to scan (offline,
## or the service can't do it); this hides with whatever it's on: during setup, while locked, and while a game runs.

func _ready() -> void:
	Service.auth.connect(func(_type, _data): show_who.call_deferred())
	Service.connection_state.connect(func(_state): show_who())
	show_who()

func show_who() -> void:
	var who = str(Service.network_data.get("username", "")) if str(Service.network_data.get("id", "")) != "" else ""
	%Who.visible = who != ""
	%Name.text = who
	_on_code_visibility_changed()

func _on_code_visibility_changed() -> void:
	if is_node_ready():
		self_modulate.a = 1.0 if %Who.visible or %LoginQr.visible else 0.0  # the frame only: the code watches its parent

func _on_log_out_pressed() -> void:
	Service.account_logout(true)
