class_name GameAudio
extends Node
## Sound playback: one-shots, positional sounds and loops.

var _streams := {}
var ambience: AudioStreamPlayer
var heart: AudioStreamPlayer
var chase: AudioStreamPlayer
var _chase := 0.0
var _heart_t := 0.0

func stream(snd: String) -> AudioStreamWAV:
	if not _streams.has(snd):
		var s: AudioStreamWAV = load("res://assets/audio/%s.wav" % snd)
		if snd in ["ambience", "breath", "buzz", "chase"]:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		_streams[snd] = s
	return _streams[snd]

func _ready() -> void:
	ambience = AudioStreamPlayer.new()
	ambience.stream = stream("ambience")
	ambience.volume_db = -11.0
	add_child(ambience)
	ambience.play()
	heart = AudioStreamPlayer.new()
	heart.stream = stream("heartbeat")
	add_child(heart)
	chase = AudioStreamPlayer.new()
	chase.stream = stream("chase")
	add_child(chase)

func play(snd: String, db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream(snd)
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func play_at(snd: String, pos: Vector3, db := 0.0, pitch := 1.0, distance := 18.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(snd)
	p.volume_db = db
	p.pitch_scale = pitch
	p.max_distance = distance
	p.unit_size = 4.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()

func attach(parent: Node3D, snd: String, db: float, distance: float, autoplay := true) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(snd)
	p.volume_db = db
	p.max_distance = distance
	p.unit_size = 3.5
	parent.add_child(p)
	if autoplay:
		p.play()
	return p

## True on the frames where a beat is heard.
func heartbeat(danger: float, delta: float) -> bool:
	_heart_t -= delta
	if danger > 0.12 and _heart_t <= 0.0:
		_heart_t = lerpf(1.15, 0.46, danger)
		heart.volume_db = lerpf(-18.0, -1.0, danger)
		heart.pitch_scale = 1.0
		heart.play()
		return true
	return false

## Music that rushes in while the hunter is after you and drains away afterwards.
func chase_music(on: bool, delta: float) -> void:
	_chase = move_toward(_chase, 1.0 if on else 0.0, delta * (2.5 if on else 0.35))
	if _chase <= 0.0:
		if chase.playing:
			chase.stop()
		return
	chase.volume_db = linear_to_db(_chase) - 8.0
	if not chase.playing:
		chase.play()
