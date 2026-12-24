extends Node
## Placeholder sound effects, synthesised at startup. Replace with real audio later.

const RATE := 22050
const VOICES := 10

## The vacuum of the other player sounds from where they are.
var hum: AudioStreamWAV

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _suction := AudioStreamPlayer.new()


func _ready() -> void:
	_sounds = {
		"dig": _tone(520.0, 140.0, 0.15, 0.8, 0.42),
		"grind": _tone(1900.0, 1500.0, 0.2, 0.7, 0.22),
		"drill": _tone(75.0, 65.0, 0.18, 0.45, 0.4),
		"hard": _tone(900.0, 700.0, 0.07, 0.25, 0.25),
		"beep": _tone(1250.0, 1250.0, 0.05, 0.0, 0.16),
		"scrap": _tone(300.0, 760.0, 0.07, 0.15, 0.2),
		"pickup": _tone(620.0, 1100.0, 0.14, 0.0, 0.3),
		"treasure": _tone(440.0, 1760.0, 0.7, 0.0, 0.4),
		"sell": _tone(880.0, 1320.0, 0.25, 0.05, 0.35),
		"buy": _tone(330.0, 990.0, 0.35, 0.0, 0.35),
		"boot": _tone(660.0, 1320.0, 0.3, 0.0, 0.2),
		"win": _tone(330.0, 1320.0, 1.4, 0.0, 0.45),
	}
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	hum = _hum(0.5, 0.3)
	_suction.stream = hum
	add_child(_suction)


func play(sound: String, pitch := 1.0, loudness := 1.0) -> void:
	var player := _players[_next]
	_next = (_next + 1) % VOICES
	player.stream = _sounds[sound]
	player.pitch_scale = pitch * randf_range(0.95, 1.05)
	player.volume_linear = loudness
	player.play()


## The running vacuum.
func suction(on: bool) -> void:
	if on != _suction.playing:
		_suction.playing = on


## A steady motor sound that can be repeated without a gap.
func _hum(length: float, volume: float) -> AudioStreamWAV:
	var count := int(RATE * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rough := 0.0
	for i in count:
		var t := float(i) / count
		rough = lerpf(rough, randf_range(-1.0, 1.0), 0.25)
		var motor := sin(TAU * t * 110.0) * 0.35 + sin(TAU * t * 221.0) * 0.2
		data.encode_s16(i * 2, int(clampf((motor + rough) * volume, -1.0, 1.0) * 32767.0))
	var stream := _wave(data)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	return stream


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
	return _wave(data)


func _wave(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
