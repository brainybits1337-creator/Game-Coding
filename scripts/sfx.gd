extends Node
## Placeholder sound effects, synthesised at startup. Replace with real audio later.

const RATE := 22050
const VOICES := 10

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	_sounds = {
		"dig": _tone(130.0, 60.0, 0.16, 0.75, 0.45),
		"drill": _tone(75.0, 65.0, 0.18, 0.45, 0.4),
		"hard": _tone(900.0, 700.0, 0.07, 0.25, 0.25),
		"beep": _tone(1250.0, 1250.0, 0.05, 0.0, 0.16),
		"pickup": _tone(620.0, 1100.0, 0.14, 0.0, 0.3),
		"treasure": _tone(440.0, 1760.0, 0.7, 0.0, 0.4),
		"sell": _tone(880.0, 1320.0, 0.25, 0.05, 0.35),
		"buy": _tone(330.0, 990.0, 0.35, 0.0, 0.35),
		"win": _tone(330.0, 1320.0, 1.4, 0.0, 0.45),
	}
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


func play(sound: String, pitch := 1.0) -> void:
	var player := _players[_next]
	_next = (_next + 1) % VOICES
	player.stream = _sounds[sound]
	player.pitch_scale = pitch * randf_range(0.95, 1.05)
	player.play()


## A sweep from one pitch to another, mixed with noise and faded out.
func _tone(from: float, to: float, length: float, noise: float, volume: float) -> AudioStreamWAV:
	var count := int(RATE * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var rough := 0.0
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(from, to, t) / RATE
		rough = lerpf(rough, randf_range(-1.0, 1.0), 0.35)
		var value := lerpf(sin(phase), rough * 1.6, noise)
		value *= volume * pow(1.0 - t, 2.0) * minf(1.0, i / 60.0)
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
