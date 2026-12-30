extends CanvasLayer
## Attract mode (0.4.0, 296): after the kiosk sits idle for kiosk_attract_secs, the backgrounds go on alone with
## the location's name and logo and "Press Start to play". Any input ends it.

const EDGE = 32  # between long words and the screen's sides

func _ready() -> void:
	get_viewport().size_changed.connect(_fit)

## Each line as wide as its words, up to the screen: then they go on below.
func _fit() -> void:
	var room = get_viewport().get_visible_rect().size.x - 2 * EDGE
	for l in [%Name, %Press]:
		var wide = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		l.custom_minimum_size.x = minf(ceilf(wide) + 2, room)

## game: the one game Start opens (536), "" when the player chooses.
func show_attract(name_text:String, logo:Texture2D, game := "") -> void:
	%Press.text = "Press Start to play" + (" " + game if game != "" else "")
	%Name.text = name_text if name_text != "" else "Thicket"
	%Logo.texture = logo
	%Logo.visible = logo != null
	_fit()
	visible = true
	%Pulse.play("pulse")

func hide_attract() -> void:
	visible = false
	%Pulse.stop()
