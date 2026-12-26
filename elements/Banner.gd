extends PanelContainer
## The strip over an artist's songs: their name and picture.

func show_artist(artist:String, songs:int) -> void:
	%Name.text = artist
	%About.text = "%d song%s" % [songs, "" if songs == 1 else "s"]
	set_picture(null)

func set_picture(art:Texture2D) -> void:
	%TextureRect.texture = art
	%TextureRect.visible = art != null
