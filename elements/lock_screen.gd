extends CanvasLayer
## The maintenance lock (0.4.0, 284b): over everything while a console has the arcade locked, with its message and
## the location's logo. No game starts meanwhile.

func show_lock(on:bool, message:String, logo:Texture2D = null) -> void:
	%Message.text = message if message != "" else "Closed for maintenance"
	set_logo(logo)
	visible = on

func set_logo(logo:Texture2D) -> void:
	%Logo.texture = logo
	%Logo.visible = logo != null
