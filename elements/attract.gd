extends CanvasLayer
## Attract mode (0.4.0, 296): after the kiosk sits idle for kiosk_attract_secs, the backgrounds go on alone with
## the location's name and logo and "Press Start to play". Any input ends it.

## game: the one game Start opens (536), "" when the player chooses.
func show_attract(name_text:String, logo:Texture2D, game := "") -> void:
	%Press.text = "Press Start to play" + (" " + game if game != "" else "")
	%Name.text = name_text if name_text != "" else "Thicket"
	%Logo.texture = logo
	%Logo.visible = logo != null
	visible = true
	%Pulse.play("pulse")

func hide_attract() -> void:
	visible = false
	%Pulse.stop()
