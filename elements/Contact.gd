extends TextureRect
## Someone's picture: their profile's logo, or the plain head until it's here (or without one).

const FALLBACK = preload("res://Img/avatar-default-symbolic.svg")

var user := ""
var _sha := ""

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)

func show_user(uuid:String) -> void:
	if uuid == user and uuid != "":
		return
	user = uuid
	_sha = ""
	texture = FALLBACK
	if user != "" and Service.connection.state == "connected":
		Service.request_images("user", user)

func _on_from_peer(_id, type, data) -> void:
	if user == "":
		return
	if type == "images" and data.kind == "user" and data.owner == user:
		if data.get("logo") is Dictionary:
			_sha = str(data.logo.get("sha256", ""))
			Service.load_image(data.logo)
	elif type == "image" and _sha != "" and str(data.sha256) == _sha:
		texture = data.texture
	elif type == "image_saved" and data.kind == "user" and data.owner == user:
		Service.request_images("user", user)
