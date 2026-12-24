extends Node
## Kaikki äänet syntetisoidaan käynnistyksessä, joten projekti ei tarvitse äänitiedostoja.

const RATE := 22050
const SETTINGS_PATH := "user://asetukset.cfg"

## Äänenvoimakkuudet 0..1: kaikki, kone ja tuuli, merkkiäänet ja tehosteet.
var volumes := {all = 0.8, ambient = 0.8, effects = 0.8}
var _loops := {}
var _shots := {}
var muted := false:
	set(v):
		muted = v
		AudioServer.set_bus_mute(0, v)


func _ready() -> void:
	seed(4)
	for id in ["ambient", "effects"]:
		if AudioServer.get_bus_index(id) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, id)
	var f := ConfigFile.new()
	if f.load(SETTINGS_PATH) == OK:
		for id in volumes: volumes[id] = clampf(float(f.get_value("aani", id, volumes[id])), 0.0, 1.0)
	for id in volumes: set_volume(id, volumes[id])
	_loop("engine", _engine(2.0))
	_loop("wind", _noise(3.0, 0.10, 0.02))
	_loop("rustle", _noise(2.5, 0.35, 0.0, 7.0))
	_shot("horn", _tone(0.9, func(t: float) -> float: return signf(sin(t * TAU * 420.0)) * 0.25 + signf(sin(t * TAU * 317.0)) * 0.18))
	_shot("go", _tone(1.1, func(t: float) -> float: return signf(sin(t * TAU * 640.0)) * 0.3 * float(fmod(t, 0.22) < 0.15)))
	_shot("beep", _tone(0.6, func(t: float) -> float: return sin(t * TAU * 2650.0) * 0.4 * float(fmod(t, 0.2) < 0.11)))
	_shot("tick", _tone(0.05, func(t: float) -> float: return sin(t * TAU * 900.0) * 0.3 * (1.0 - t / 0.05)))
	_shot("open", _burst(1.1, 0.30, 3.0, 0.9))
	_shot("thud", _burst(0.5, 0.05, 9.0, 1.6))


## Asetusvalikon liukusäätimet. Säädin on neliöllinen, jolloin muutos kuulostaa tasaiselta.
func set_volume(id: String, value: float) -> void:
	volumes[id] = clampf(value, 0.0, 1.0)
	var bus := 0 if id == "all" else AudioServer.get_bus_index(id)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volumes[id] * volumes[id], 0.00001)))


func save_volumes() -> void:
	var f := ConfigFile.new()
	f.load(SETTINGS_PATH)
	for id in volumes: f.set_value("aani", id, volumes[id])
	f.save(SETTINGS_PATH)


## Tauolla kone ja tuuli ovat hiljaa, mutta asetuksissa ne kuuluvat säätämisen ajan.
func preview(on: bool) -> void:
	for id in _loops:
		_loops[id].process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT


## Voimakkuudet 0..1, tuulen sävel nousee nopeuden mukana.
func set_levels(engine: float, wind: float, rustle: float, pitch := 1.0) -> void:
	for p in [["engine", engine], ["wind", wind], ["rustle", rustle]]:
		var a: AudioStreamPlayer = _loops[p[0]]
		a.volume_db = lerpf(a.volume_db, linear_to_db(maxf(p[1], 0.0001)), 0.12)
	_loops.wind.pitch_scale = clampf(pitch, 0.5, 2.0)


func play(id: String) -> void:
	_shots[id].play()


func _player(samples: PackedFloat32Array, loop: bool) -> AudioStreamPlayer:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = samples.size()
	var p := AudioStreamPlayer.new()
	p.stream = s
	add_child(p)
	return p


func _loop(id: String, samples: PackedFloat32Array) -> void:
	var p := _player(samples, true)
	p.volume_db = -80.0
	p.bus = "ambient"
	p.play()
	_loops[id] = p


func _shot(id: String, samples: PackedFloat32Array) -> void:
	_shots[id] = _player(samples, false)
	_shots[id].volume_db = -6.0
	_shots[id].bus = "effects"
	_shots[id].process_mode = Node.PROCESS_MODE_ALWAYS


## Alipäästetty kohina; häntä häivytetään alkuun, jotta silmukka ei naksu.
func _noise(sec: float, k: float, k2: float, tremble := 0.0) -> PackedFloat32Array:
	var n := int(sec * RATE)
	var tail := RATE / 4
	var raw := PackedFloat32Array()
	raw.resize(n + tail)
	var a := 0.0
	var b := 0.0
	for i in n + tail:
		a += (randf_range(-1, 1) - a) * k
		b += (a - b) * k2 if k2 > 0.0 else 0.0
		var g := 1.0
		if tremble > 0.0: g = 0.55 + 0.45 * sin(float(i) / RATE * TAU * tremble) * sin(float(i) / RATE * TAU * 1.2)
		raw[i] = (a - b) * g
	var out := raw.slice(0, n)
	var peak := 0.001
	for i in tail:
		var f := float(i) / tail
		out[i] = raw[i] * f + raw[n + i] * (1.0 - f)
	for v in out: peak = maxf(peak, absf(v))
	for i in n: out[i] *= 0.8 / peak
	return out


func _engine(sec: float) -> PackedFloat32Array:
	var out := _noise(sec, 0.05, 0.0)
	for i in out.size():
		var t := float(i) / RATE
		var v := 0.0
		for h in [[68.0, 0.42], [136.0, 0.24], [204.0, 0.13], [69.0, 0.30], [34.0, 0.18]]:
			v += sin(t * TAU * h[0]) * h[1]
		out[i] = out[i] * 0.45 + v * 0.45
	return out


func _tone(sec: float, f: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	for i in out.size():
		var edge := minf(1.0, minf(i, out.size() - i) / 120.0)
		out[i] = f.call(float(i) / RATE) * edge
	return out


func _burst(sec: float, k: float, decay: float, gain: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	var a := 0.0
	for i in out.size():
		var t := float(i) / RATE
		a += (randf_range(-1, 1) - a) * k
		out[i] = a * exp(-t * decay) * minf(1.0, t * 60.0) * gain
	return out
