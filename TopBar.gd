extends Panel
## The bar on top: Thicket (home), the time, and who's logged in.

func _ready() -> void:
	Service.auth.connect(func(_type, _data): _show_name())
	Service.from_peer.connect(func(_id, type, _data): if type in ["profile", "profile_saved"]: _show_name())
	_show_name()

func _show_name() -> void:
	var shown = str(Service.profile.get("displayname", ""))
	$HBoxContainer2/Main.text = shown if shown != "" else Thicket.username()
