extends VBoxContainer
## A number and what it counts.

func show_number(number:int, title:String) -> void:
	%statTitle.text = title
	%StatNumber.text = str(number)
