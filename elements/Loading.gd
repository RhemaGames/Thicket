extends Control
## The icon that pulses while Thicket connects. It goes once connected, or after WAIT seconds without: the library and
## the music on this computer work without a server.

signal alldone()

const WAIT = 6.0

func start() -> void:
	show()
	$Label.text = "Connecting"
	$AnimationPlayer.play("loop")
	$trackandartist.wait_time = WAIT
	$trackandartist.start()

func finish() -> void:
	if !visible:
		return
	$trackandartist.stop()
	$AnimationPlayer.stop()
	alldone.emit()

func _on_trackandartist_timeout() -> void:
	finish()
