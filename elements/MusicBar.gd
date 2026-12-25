extends Panel
## The bar at the bottom: what's playing and its progress, and the controls. Music.gd tells it what to show.

signal play_pressed(playing:bool)
signal next_track()
signal previous_track()

const STOP = preload("res://Img/media-playback-stop-symbolic.svg")
const START = preload("res://Img/media-playback-start-symbolic.svg")
const NO_ART = preload("res://Img/folder-music-symbolic.svg")

var is_playing := false

func _ready() -> void:
	set_playing(false)

func set_playing(on:bool) -> void:
	is_playing = on
	$songProgress.visible = on
	$PlayerStatus.visible = on
	for slot in ["texture_normal", "texture_hover", "texture_pressed", "texture_focused"]:
		$PlayerControls/HBoxContainer/play.set(slot, STOP if on else START)

func show_track(title:String, artist:String, art:Texture2D, length:float) -> void:
	$PlayerStatus/playing/title.text = title if artist == "" else "%s : %s" % [title, artist]
	$PlayerStatus/playing/artist.text = artist
	$PlayerStatus/playing.texture = art if art else NO_ART
	$songProgress.max_value = maxf(length, 0.1)

func show_position(at:float) -> void:
	$songProgress.value = at
	var left = int(maxf($songProgress.max_value - at, 0.0))
	$songProgress/left.text = "%d:%02d" % [left / 60, left % 60]

func _on_play_pressed() -> void:
	play_pressed.emit(!is_playing)

func _on_nexttrack_pressed() -> void:
	next_track.emit()

func _on_lasttrack_pressed() -> void:
	previous_track.emit()
