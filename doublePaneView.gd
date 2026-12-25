extends HSplitContainer
## Songs at the left, the chosen one at the right.

func show_songs(songs:Array, empty := "No songs here.") -> void:
	$Panel/listView/list.show_songs(songs, empty)
	$MusicInfo.show_song(songs[0] if !songs.is_empty() else {})

func _on_list_chosen(song:Dictionary) -> void:
	$MusicInfo.show_song(song)
