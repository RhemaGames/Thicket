extends TextureRect
## Someone's picture: their profile's logo, or a plain head until it's here (or without one).

var user := ""
var _sha := ""

func _ready() -> void:
	Service.from_peer.connect(_on_from_peer)
	resized.connect(_fit_head)
	_fit_head()

func show_user(uuid:String) -> void:
	if uuid == user and uuid != "":
		return
	user = uuid
	_sha = ""
	_show(null)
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
		_show(data.texture)
	elif type == "image_saved" and data.kind == "user" and data.owner == user:
		Service.request_images("user", user)

func _show(picture:Texture2D) -> void:
	texture = picture
	%Head.visible = picture == null

## A group's picture.
func show_group() -> void:
	_show(null)
	%Head.texture = preload("res://addons/thicket_design/icons/groups.svg")
	$from_image.hide()

func _fit_head() -> void:
	%Head.icon_size = int(minf(size.x, size.y) * 0.85)
