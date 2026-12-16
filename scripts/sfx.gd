class_name Sfx
extends Node
## Sons provisórios, sintetizados em código (chiado + pancada grave). Para trocar por
## gravações, carregue o arquivo em `sounds[nome]` no lugar do _make correspondente.

const RATE := 22050
const VOICES := 12

var sounds := {}
var voices: Array[AudioStreamPlayer] = []
var next := 0


func _ready() -> void:
	#                    duração grave(Hz) pancada  chiado  queda do chiado  brilho
	sounds["shot"] = _make(0.22, 110.0, 0.7, 1.0, 26.0, 0.75)
	sounds["enemy_shot"] = _make(0.20, 150.0, 0.5, 0.8, 30.0, 0.5)
	sounds["kick"] = _make(0.16, 95.0, 1.0, 0.5, 45.0, 0.35)
	sounds["flip"] = _make(0.30, 60.0, 1.0, 0.6, 22.0, 0.2)
	sounds["hit"] = _make(0.18, 75.0, 1.0, 0.7, 35.0, 0.15)
	sounds["wood"] = _make(0.20, 130.0, 0.7, 0.8, 28.0, 0.4)
	sounds["glass"] = _make(0.35, 0.0, 0.0, 0.7, 14.0, 1.0)
	sounds["blade"] = _make(0.25, 1800.0, 0.5, 0.4, 40.0, 0.9)
	sounds["clear"] = _make(0.45, 520.0, 0.5, 0.0, 10.0, 0.0)
	sounds["crash"] = _make(0.40, 55.0, 1.0, 1.0, 14.0, 0.6)
	sounds["car_door"] = _make(0.16, 120.0, 0.8, 0.4, 40.0, 0.25)
	sounds["horn"] = _make(0.35, 310.0, 0.8, 0.0, 10.0, 0.0)
	sounds["splash"] = _make(0.40, 70.0, 0.5, 0.7, 9.0, 0.3)
	sounds["throw"] = _make(0.12, 0.0, 0.0, 0.35, 18.0, 0.2)
	sounds["jump"] = _make(0.14, 80.0, 0.4, 0.25, 20.0, 0.15)
	for i in VOICES:
		var v := AudioStreamPlayer.new()
		add_child(v)
		voices.append(v)


func play(sound: String, volume_db := -8.0) -> void:
	var v := voices[next]
	next = (next + 1) % VOICES
	v.stream = sounds[sound]
	v.volume_db = volume_db
	# cada vez um pouco diferente; na câmera lenta sai mais grave
	v.pitch_scale = randf_range(0.92, 1.08) * (0.7 if Game.slow else 1.0)
	v.play()


## Ronco do motor, em laço; quem toca muda a altura conforme a velocidade.
func engine_loop() -> AudioStreamWAV:
	if sounds.has("engine"):
		return sounds["engine"]
	var n := RATE / 10  # 5 voltas de 50 Hz: emenda sem estalo
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var p := TAU * 50.0 * i / RATE
		var x := sin(p) * 0.6 + sin(p * 2.0 + 0.6) * 0.35 + sin(p * 3.0) * 0.2 + sin(p * 0.2 * 5.0 * 7.0) * 0.08
		data.encode_s16(i * 2, int(tanh(x * 1.5) * 22000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = n
	wav.data = data
	sounds["engine"] = wav
	return wav


## Sirene, em laço: sobe e desce uma vez a cada volta.
func siren_loop() -> AudioStreamWAV:
	if sounds.has("siren"):
		return sounds["siren"]
	var dur := 1.6
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var x := float(i) / n
		# 850 Hz em média e número inteiro de voltas: emenda sem estalo
		var phase := TAU * 850.0 * dur * x - 230.0 * dur * cos(TAU * x)
		data.encode_s16(i * 2, int((sin(phase) * 0.7 + sin(phase * 2.0) * 0.15) * 20000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = n
	wav.data = data
	sounds["siren"] = wav
	return wav


func _make(dur: float, thump_hz: float, thump: float, noise: float, noise_decay: float, bright: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dur, thump_hz, bright])
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var low := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		low = lerpf(low, rng.randf_range(-1.0, 1.0), bright)
		phase += TAU * thump_hz * (1.0 + 2.5 * exp(-t * 60.0)) / RATE  # o grave cai de afinação: "pá"
		var s := low * noise * exp(-t * noise_decay) + sin(phase) * thump * exp(-t * 18.0)
		s = tanh(s * 1.6) * minf((dur - t) * 60.0, 1.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
