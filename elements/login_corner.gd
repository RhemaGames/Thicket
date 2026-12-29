extends PanelContainer
## The kiosk's lower right corner (403): a small code that logs a player in with Thicket Companion on their phone, or,
## once someone is logged in, their name and Log out. The code hides by itself while there's nothing to scan (offline,
## or the service can't do it); this hides with whatever it's on: during setup, while locked, and while a game runs.

const FamilyWords = preload("res://addons/thicket_design/components/family/family_words.gd")

func _ready() -> void:
	Service.family.watch()
	Service.family.changed.connect(show_who)
	Service.family.time.connect(func(_left, _why, _again): show_who())
	Service.auth.connect(func(_type, _data): show_who.call_deferred())
	Service.connection_state.connect(func(_state): show_who())
	show_who()

func show_who() -> void:
	var who = str(Service.network_data.get("username", "")) if str(Service.network_data.get("id", "")) != "" else ""
	%Who.visible = who != ""
	%Name.text = who
	var me = Service.family.me()  # a child's time today (510)
	%Time.visible = !me.is_empty() and int(me.left) >= 0
	if %Time.visible:
		%Time.text = FamilyWords.left_text(Service.family.left(me), str(me.why))
	_on_code_visibility_changed()

func _on_code_visibility_changed() -> void:
	if is_node_ready():
		self_modulate.a = 1.0 if %Who.visible or %LoginQr.visible else 0.0  # the frame only: the code watches its parent

func _on_log_out_pressed() -> void:
	Service.account_logout(true)
