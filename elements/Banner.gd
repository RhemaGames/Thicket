extends Control
## The strip over an artist's songs: their name and picture.

func show_artist(artist:String, songs:int) -> void:
	$About/Name.text = artist
	$About.text = "%d song%s" % [songs, "" if songs == 1 else "s"]
	$TextureRect.texture = null

func set_picture(art:Texture2D) -> void:
	$TextureRect.texture = art
