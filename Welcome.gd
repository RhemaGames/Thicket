extends Control
## What someone sees before their first login here (410). After that it goes straight to the login page.

func open() -> void:
	if Thicket.settings.welcomed:
		_login().open()
	else:
		show()
		%Continue.grab_focus()

func _login() -> Control:
	return get_parent().get_node("Login")

func _on_Button_pressed() -> void:
	hide()
	Thicket.set_setting("welcomed", true)
	_login().open()
