extends Control
## Someone, or a group, in the Social page's lists.

signal view(kind:String, id:String)

const GROUP = preload("res://Img/network-workgroup-symbolic.svg")
const SOUND = preload("res://sound/piano01.ogg")

var kind := ""
var id := ""
var title := ""

func show_info(kind_:String, id_:String, title_:String, below:String) -> void:
	kind = kind_
	id = id_
	title = title_
	$UserName.text = title_
	$Activity.text = below

func group_picture() -> void:
	$Contact.texture = GROUP
	$Contact/from_image.hide()

## Something new is there: a mark, and a note that's higher for each one further down the list.
func new_message() -> void:
	$newMessage.show()
	$AudioStreamPlayer.stream = SOUND
	$AudioStreamPlayer.pitch_scale = 0.5 + 0.1 * minf(get_index(), 15.0)
	$AudioStreamPlayer.play()

func _on_Contact_info_gui_input(event:InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		accept_event()
		$newMessage.hide()
		view.emit(kind, id)
