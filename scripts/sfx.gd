extends Node
## Placeholder sound effects, synthesised at startup. Replace with real audio later.

const RATE := 22050
const VOICES := 12

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	_sounds = {
		"shoot": _tone(720.0, 300.0, 0.08, 0.1, 0.25),
		"hit": _tone(260.0, 120.0, 0.07, 0.5, 0.3),
		"kill": _tone(300.0, 60.0, 0.22, 0.6, 0.4),
		"ember": _tone(660.0, 990.0, 0.09, 0.0, 0.2),
		"hurt": _tone(180.0, 50.0, 0.35, 0.4, 0.6),
		"dash": _tone(200.0, 700.0, 0.18, 0.7, 0.3),
		"level": _tone(440.0, 1320.0, 0.45, 0.0, 0.35),
		"boss": _tone(90.0, 40.0, 1.2, 0.3, 0.7),
		"lose": _tone(330.0, 55.0, 1.1, 0.1, 0.5),
		"win": _tone(330.0, 1320.0, 1.1, 0.0, 0.4),
	}
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


func play(sound: String) -> void:
	var player := _players[_next]
	_next = (_next + 1) % VOICES
	player.stream = _sounds[sound]
	player.pitch_scale = randf_range(0.93, 1.07)
	player.play()


## A sweep from one pitch to another, mixed with noise and faded out.
func _tone(from: float, to: float, length: float, noise: float, volume: float) -> AudioStreamWAV:
	var count := int(RATE * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(from, to, t) / RATE
		var value := lerpf(sin(phase), randf_range(-1.0, 1.0), noise)
		value *= volume * pow(1.0 - t, 2.0) * minf(1.0, i / 60.0)
		data.encode_s16(i * 2, int(value * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
