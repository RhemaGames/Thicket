extends Control
## A song in a list: one click chooses it, two play it. "+" puts it on a playlist, and its artist opens theirs.

signal chosen(num:int)
signal play_now(num:int)
signal search(artist:String)
signal add(song:Dictionary)

var song := {}
var tracknum := 0

func show_song(s:Dictionary, num:int) -> void:
	song = s
	tracknum = num
	%title.text = s.title
	%artist.text = s.artist
	%duration.text = preload("res://Backend/music_library.gd").time(s.length)

func mark(on:bool) -> void:
	%highlight.visible = on

func _on_songListing_gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			play_now.emit(tracknum)
		else:
			chosen.emit(tracknum)
	elif event.is_action_pressed("ui_accept"):
		accept_event()
		play_now.emit(tracknum)

func _on_artist_pressed() -> void:
	search.emit(song.artist)

func _on_playlist_pressed() -> void:
	add.emit(song)
