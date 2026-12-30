extends Panel
## The bar at the bottom: what's playing and its progress, and the controls. Music.gd tells it what to show.

signal play_pressed(playing:bool)
signal next_track()
signal previous_track()
## How loud the music is now, 0 to 1: 0 while it's muted.
signal volume_changed(volume:float)

const STOP = preload("res://addons/thicket_design/icons/stop.svg")
const START = preload("res://addons/thicket_design/icons/play.svg")
const VOLUME = preload("res://addons/thicket_design/icons/volume.svg")
const MUTE = preload("res://addons/thicket_design/icons/mute.svg")
const WIDE = 1180    # from here the slider fits beside the page's buttons; below, the volume button opens it
const HEARD = 50.0   # unmuted with the slider at nothing: it goes here

@onready var keep:Timer = %Keep  # reached while the bar goes away too, when names no longer work
var is_playing := false
var volume := 100.0
var muted := false

func _ready() -> void:
	set_playing(false)
	resized.connect(_fit)
	_fit()
	Thicket.settings_changed.connect(_take_volume)
	_take_volume()

func _exit_tree() -> void:
	if !keep.is_stopped():
		_on_keep_timeout()

#### The volume (543): the music's own, kept between starts

func _take_volume() -> void:
	if !keep.is_stopped() or (volume == Thicket.settings.volume and muted == Thicket.settings.muted):
		return
	volume = clampf(Thicket.settings.volume, 0.0, 100.0)
	muted = Thicket.settings.muted
	_show_volume()

func loudness() -> float:
	return 0.0 if muted else volume / 100.0

## Where the controls start, from the bar's right side.
func controls_width() -> float:
	return $PlayerControls.get_combined_minimum_size().x + 16

## The page's buttons start here, from the bar's left side: what plays shows before them.
func leave_room(until:float) -> void:
	$PlayerStatus.anchor_right = 0.0
	$PlayerStatus.offset_right = maxf(until - 12, $PlayerStatus.offset_left)

func _fit() -> void:
	%Slider.visible = size.x >= WIDE
	%VolumeBox.hide()

func _show_volume() -> void:
	var quiet = loudness() == 0.0
	for s in [%Slider, %TallSlider]:
		s.set_value_no_signal(0.0 if muted else volume)
		s.tooltip_text = "Muted" if quiet else "Volume %d" % roundi(volume)
	%Volume.icon = MUTE if quiet else VOLUME
	%Volume.tooltip_text = "Volume" if !%Slider.visible else "Unmute" if quiet else "Mute"
	%MuteTall.icon = %Volume.icon
	%MuteTall.tooltip_text = "Unmute" if quiet else "Mute"
	%Says.text = "Muted" if quiet else str(roundi(volume))
	volume_changed.emit(loudness())

func set_volume(to:float) -> void:
	volume = to
	muted = false
	_show_volume()
	keep.start()

func toggle_mute() -> void:
	if loudness() == 0.0:
		volume = volume if volume > 0.0 else HEARD
		muted = false
	else:
		muted = true
	_show_volume()
	keep.start()

## The volume button: mute, or where there's no room for the slider, the slider in a box above it.
func _on_volume_pressed() -> void:
	if %Slider.visible:
		toggle_mute()
		return
	var at = %Volume.get_global_rect()
	var box = %VolumeBox.get_contents_minimum_size()
	%VolumeBox.popup(Rect2i(Vector2i(minf(at.get_center().x - box.x / 2, size.x - box.x - 8), at.position.y - box.y - 12), box))
	%TallSlider.grab_focus()

## Written once the slider rests, not at every step.
func _on_keep_timeout() -> void:
	keep.stop()
	Thicket.settings.volume = volume
	Thicket.keep_setting("muted", muted)

func set_playing(on:bool) -> void:
	is_playing = on
	%PlayerStatus.visible = on
	%play.icon = STOP if on else START
	%play.tooltip_text = "Stop" if on else "Play"

func show_track(title:String, artist:String, art:Texture2D, length:float) -> void:
	%title.text = title if artist == "" else "%s : %s" % [title, artist]
	%artist.text = artist
	%playing.texture = art
	%playing/None.visible = art == null
	%songProgress.max_value = maxf(length, 0.1)

func show_position(at:float) -> void:
	%songProgress.value = at
	var left = int(maxf(%songProgress.max_value - at, 0.0))
	%left.text = "%d:%02d" % [left / 60, left % 60]

func _on_play_pressed() -> void:
	play_pressed.emit(!is_playing)

func _on_nexttrack_pressed() -> void:
	next_track.emit()

func _on_lasttrack_pressed() -> void:
	previous_track.emit()
