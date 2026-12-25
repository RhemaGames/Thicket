extends Control
## A number and what it counts, on a half circle that fills up to 180.

func show_number(number:int, title:String) -> void:
	$Info/VBoxContainer/statTitle.text = title
	$Info/VBoxContainer/StatNumber.text = str(number)
	$Indicator.rotation_degrees = -180 + clampi(number, 0, 180)
