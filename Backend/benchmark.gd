extends Node
## The arcade's benchmark (0.4.0, 295): how well this machine runs games, as numbers a location's consoles compare.
## run() takes about 6 seconds and emits finished({score_2d, score_3d, sound, network, total, version}):[br]
## - score_2d: frames a second drawing SPRITES moving sprites, offscreen, times SPRITES / 1000.[br]
## - score_3d: frames a second drawing SPHERES lit, shadowed spheres, times SPHERES / 100.[br]
## - sound: how many seconds of an 8-voice mix it works out in one second of time, times 10.[br]
## - network: 10000 / the round trip to its server in ms (0 with no link).[br]
## Higher is better; total is their sum. vsync and the frame cap are off while it runs, and put back after.

const VERSION = "1"
const SPRITES = 2000
const SPHERES = 300
const SECONDS = 2.0
const RATE = 48000

signal finished(scores:Dictionary)

@export var sprite_texture:Texture2D
@export var sphere:Mesh

var running := false

## Runs every part, then emits finished.
func run() -> void:
	if running:
		return
	running = true
	var vsync = DisplayServer.window_get_vsync_mode() if DisplayServer.get_name() != "headless" else -1
	var cap = Engine.max_fps
	if vsync != -1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var fps2 = await _fps_2d()
	var fps3 = await _fps_3d()
	if vsync != -1:
		DisplayServer.window_set_vsync_mode(vsync)
	Engine.max_fps = cap
	var scores = make_scores(fps2, fps3, sound_seconds(), float(Service.connection.get("rtt_ms", 0.0)) if str(Service.connection.state) == "connected" else 0.0)
	running = false
	finished.emit(scores)

## The report, from what was measured.
static func make_scores(fps2:float, fps3:float, mixed:float, rtt_ms:float) -> Dictionary:
	var s = {"score_2d": roundi(fps2 * SPRITES / 1000.0), "score_3d": roundi(fps3 * SPHERES / 100.0),
		"sound": roundi(mixed * 10.0), "network": roundi(10000.0 / rtt_ms) if rtt_ms > 0.0 else 0}
	s.total = s.score_2d + s.score_3d + s.sound + s.network
	s.version = VERSION
	return s

func _fps_2d() -> float:
	var rng = RandomNumberGenerator.new()
	rng.seed = 2
	for i in SPRITES:
		var sp = Sprite2D.new()
		sp.texture = sprite_texture
		sp.scale = Vector2(0.15, 0.15)
		sp.position = Vector2(rng.randf() * 640.0, rng.randf() * 360.0)
		sp.set_meta("v", Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200)))
		%Sprites.add_child(sp)
	%View2D.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var fps = await _count(func(delta):
		for sp in %Sprites.get_children():
			sp.position = (sp.position + sp.get_meta("v") * delta).posmodv(Vector2(640, 360))
			sp.rotation += delta)
	%View2D.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for sp in %Sprites.get_children():
		sp.queue_free()
	return fps

func _fps_3d() -> float:
	for i in SPHERES:
		var m = MeshInstance3D.new()
		m.mesh = sphere
		m.position = Vector3((i % 20) - 9.5, (i / 20) % 15 - 7.0, -float(i / 300) * 2.0)
		%Meshes.add_child(m)
	%View3D.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var fps = await _count(func(delta): %Meshes.rotate_y(delta * 0.5))
	%View3D.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for m in %Meshes.get_children():
		m.queue_free()
	return fps

## Frames a second over SECONDS, calling step(delta) each frame.
func _count(step:Callable) -> float:
	var start = Time.get_ticks_usec()
	var frames = 0
	var last = start
	while Time.get_ticks_usec() - start < int(SECONDS * 1e6):
		await RenderingServer.frame_post_draw
		var now = Time.get_ticks_usec()
		step.call((now - last) / 1e6)
		last = now
		frames += 1
	return frames / ((Time.get_ticks_usec() - start) / 1e6)

## Seconds of an 8-voice mix (sines with an envelope, into stereo frames) worked out per second.
static func sound_seconds() -> float:
	var n = RATE / 2  # half a second of sound
	var buf = PackedVector2Array()
	buf.resize(n)
	var start = Time.get_ticks_usec()
	for v in 8:
		var f = 110.0 * (v + 1)
		var pan = float(v) / 7.0
		for i in n:
			var s = sin(TAU * f * i / RATE) * (1.0 - float(i) / n) * 0.1
			buf[i] += Vector2(s * (1.0 - pan), s * pan)
	var took = (Time.get_ticks_usec() - start) / 1e6
	return 0.5 / maxf(took, 1e-6)
