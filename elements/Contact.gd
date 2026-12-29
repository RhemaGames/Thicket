extends TextureRect
## Someone's picture, round, or their initials (507). A plain head for nobody, and a group's sign for a group.

const ACCOUNT = preload("res://addons/thicket_design/icons/account.svg")

var user := ""

func _ready() -> void:
	Service.avatars.changed.connect(func(who): if who == user and user != "": _load())
	resized.connect(_fit_head)
	_fit_head()

## person: the name shown beside it, for the initials.
func show_user(uuid:String, person := "") -> void:
	%Face.person = person
	%Face.visible = uuid != ""
	%Head.visible = uuid == ""
	%Head.texture = ACCOUNT
	$from_image.show()
	if uuid == user:
		return
	user = uuid
	%Face.texture = null
	if user != "":
		_load()

func _load() -> void:
	var of = user
	var face = %Face
	Service.avatars.show(of, func(picture):
		if is_instance_valid(self) and of == user:
			face.texture = picture)

## A group's picture.
func show_group() -> void:
	show_user("")
	%Head.texture = preload("res://addons/thicket_design/icons/groups.svg")
	$from_image.hide()

func _fit_head() -> void:
	%Head.icon_size = int(minf(size.x, size.y) * 0.85)
	%Face.avatar_size = int(minf(size.x, size.y))
