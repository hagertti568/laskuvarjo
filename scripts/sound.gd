extends Node
## Lyhyet merkkiäänet syntetisoidaan käynnistyksessä. Musiikki, radio, hengitys ja sää ovat kansiossa sounds/ (tools/build_audio.py).

const RATE := 22050
const SETTINGS_PATH := "user://asetukset.cfg"

## Radioliikenteen tekstit, jotka näkyvät myös ruudulla.
const RADIO := {
	minuutti = "Hyppymestari: Minuutti hyppyyn.", naamarit = "Hyppymestari: Tarkistakaa happinaamarit.",
	ramppi = "Hyppymestari: Ramppi aukeaa. Kaikki valmiina?", valmis_2 = "Kakkonen valmis.", valmis_3 = "Kolmonen valmis.",
	ylos = "Hyppymestari: Nouskaa ylös.", hyppaa = "Hyppymestari: Vihreä valo. Hyppää!",
	ulkona_2 = "Kakkonen ulkona.", ulkona_3 = "Kolmonen ulkona.", avaa = "Hyppymestari: Avaa varjo!",
	auki_2 = "Kakkosella varjo auki.", auki_3 = "Kolmosella varjo auki.",
	maali = "Kakkonen: Maali näkyvissä. Kääntykää vastatuuleen.", maassa_2 = "Kakkonen maassa. Kaikki kunnossa.", maassa_3 = "Kolmonen maassa.",
	koossa = "Hyppymestari: Ryhmä koossa. Hyvä hyppy.", tutka = "Hyppymestari: Varoitus. Tutka havaitsi teidät.",
	ukkonen = "Hyppymestari: Huomio. Ukkosrintama hyppyalueella.", lumisade = "Hyppymestari: Lumisadetta. Näkyvyys on heikko.",
	vedessa_2 = "Kakkonen vedessä. Kaikki kunnossa.", vedessa_3 = "Kolmonen vedessä.",
	veneet = "Kakkonen: Veneet näkyvissä. Kääntykää vastatuuleen.", vene = "Pelastusvene: Näemme teidät. Vene on tulossa.",
	vuori = "Hyppymestari: Tiukka laskeutumispaikka. Varokaa rinteitä.",
	kierre = "Hyppymestari: Punokset kiertyivät. Potki kierre auki.", suikale = "Hyppymestari: Päävarjo ei aukea. Katkaise päävarjo.",
	piilota = "Kakkonen: Piilottakaa varjot.", kohde = "Hyppymestari: Edetkää radioasemalle. Varokaa vartijoita.",
	laite = "Hyppymestari: Laite toimii. Siirtykää noutopaikalle.", nouto = "Helikopteri: Olemme tulossa. Laskeudumme pian.",
	halytys = "Kakkonen: Teidät havaittiin. Juokse suojaan!", kyydissa = "Helikopteri: Kaikki kyydissä. Lähdemme.",
	perassa = "Kakkonen: Olemme perässäsi. Mennään hiljaa.", sisalla = "Kolmonen: Olemme sisällä. Tutkitaan huoneet.",
	virta = "Kolmonen: Virrat poikki. Nyt on pimeää.", loytyi = "Kakkonen: Panttivanki löytyi.",
	vapaa = "Kolmonen: Panttivanki on kunnossa. Pois täältä.", ajoneuvo = "Kolmonen: Ajoneuvo lähestyy. Pitäkää asemat.",
	odotamme = "Kakkonen: Odotamme tässä.", seuraamme = "Kakkonen: Seuraamme.",
	vara = "Kakkonen: Varavarjo auki. Hyvin hoidettu.",
	sivutuuli = "Hyppymestari: Kova sivutuuli. Varokaa laskeutumista.",
}

## Äänenvoimakkuudet 0..1: kaikki, kone ja tuuli, merkkiäänet ja tehosteet, radio, musiikki.
var volumes := {all = 0.8, ambient = 0.8, effects = 0.8, radio = 0.8, music = 0.7}
var rotor := false              ## Helikopterin ääni potkurikoneen sijaan
var subtitle := ""              ## Käynnissä oleva radioviesti
var _radio: AudioStreamPlayer
var _queue: Array[String] = []
var _silence := 0.0
var _thunder: Array = []        ## Tulossa olevat jyrähdykset: [viive, voimakkuus, lähellä]
var _loops := {}
var _shots := {}
var muted := false:
	set(v):
		muted = v
		AudioServer.set_bus_mute(0, v)


func _ready() -> void:
	seed(4)
	for id in ["ambient", "effects", "radio", "music"]:
		if AudioServer.get_bus_index(id) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, id)
	var f := ConfigFile.new()
	if f.load(SETTINGS_PATH) == OK:
		for id in volumes: volumes[id] = clampf(float(f.get_value("aani", id, volumes[id])), 0.0, 1.0)
	for id in volumes: set_volume(id, volumes[id])
	_loop("engine", _engine(2.0))
	_loop("rotor", _rotor(2.0))
	_loop("wind", _noise(3.0, 0.10, 0.02))
	_loop("rustle", _noise(2.5, 0.35, 0.0, 7.0))
	for k in [["air", "ambient"], ["rain", "ambient"], ["breath", "effects"], ["music", "music"]]: _file_loop(k[0], k[1])
	_loops.music.process_mode = Node.PROCESS_MODE_ALWAYS
	_radio = AudioStreamPlayer.new()
	_radio.bus = "radio"
	add_child(_radio)
	for id in ["thunder_near", "thunder_far"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://sounds/%s.ogg" % id)
		p.bus = "ambient"
		add_child(p)
		_shots[id] = p
	_shot("horn", _tone(0.9, func(t: float) -> float: return signf(sin(t * TAU * 420.0)) * 0.25 + signf(sin(t * TAU * 317.0)) * 0.18))
	_shot("go", _tone(1.1, func(t: float) -> float: return signf(sin(t * TAU * 640.0)) * 0.3 * float(fmod(t, 0.22) < 0.15)))
	_shot("beep", _tone(0.6, func(t: float) -> float: return sin(t * TAU * 2650.0) * 0.4 * float(fmod(t, 0.2) < 0.11)))
	_shot("tick", _tone(0.05, func(t: float) -> float: return sin(t * TAU * 900.0) * 0.3 * (1.0 - t / 0.05)))
	_shot("open", _burst(1.1, 0.30, 3.0, 0.9))
	_shot("step", _burst(0.12, 0.10, 30.0, 0.22))
	_shot("step_run", _burst(0.16, 0.14, 24.0, 0.5))
	_shot("cut", _burst(0.35, 0.60, 12.0, 1.2))
	_shot("flap", _burst(1.6, 0.18, 1.6, 1.0))
	_shot("collapse", _burst(1.5, 0.12, 2.4, 0.5))
	_shot("shot", _bang(0.55, 0.62, 13.0, 1.5))
	_shot("shot_far", _bang(0.7, 0.28, 9.0, 0.9))
	_shot("shot_quiet", _bang(0.16, 0.35, 42.0, 0.55))
	_shot("bolt", _tone(0.24, func(t: float) -> float: return randf_range(-1, 1) * 0.30 * (exp(-t * 130.0) + exp(-absf(t - 0.14) * 130.0))))
	_shot("fall", _burst(0.45, 0.08, 10.0, 1.1))
	_shot("hurt", _burst(0.25, 0.05, 16.0, 1.9))
	_shot("thud", _burst(0.5, 0.05, 9.0, 1.6))
	_shot("splash", _burst(1.3, 0.45, 3.2, 1.4))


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
		if id == "music": continue
		_loops[id].process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT


## Voimakkuudet 0..1, tuulen sävel nousee nopeuden mukana.
func set_levels(engine: float, wind: float, rustle: float, pitch := 1.0) -> void:
	for p in [["engine", 0.0 if rotor else engine], ["rotor", engine if rotor else 0.0], ["wind", wind], ["rustle", rustle], ["air", wind * wind * 0.8]]:
		var a: AudioStreamPlayer = _loops[p[0]]
		a.volume_db = lerpf(a.volume_db, linear_to_db(maxf(p[1], 0.0001)), 0.12)
	_loops.wind.pitch_scale = clampf(pitch, 0.5, 2.0)
	_loops.air.pitch_scale = clampf(0.55 + pitch * 0.35, 0.6, 1.5)


## Musiikki, hengitys naamarissa ja sade: voimakkuudet 0..1. breath_rate = hengityksen nopeus.
func set_mood(music: float, breath: float, rain: float, breath_rate := 1.0) -> void:
	for p in [["music", music, 0.02], ["breath", breath, 0.10], ["rain", rain, 0.05]]:
		var a: AudioStreamPlayer = _loops[p[0]]
		a.volume_db = lerpf(a.volume_db, linear_to_db(maxf(p[1], 0.0005)), p[2])
	_loops.breath.pitch_scale = breath_rate


## Lisää viestin radioon. Viestit soivat vuorotellen.
func radio(id: String) -> void:
	if _queue.size() < 4 and not _queue.has(id): _queue.append(id)


## Kiireellinen viesti keskeyttää muun radioliikenteen.
func urgent(id: String) -> void:
	_queue.assign([id])
	_radio.stop()


func clear_radio() -> void:
	_queue.clear()
	_thunder.clear()
	_radio.stop()
	subtitle = ""


## Jyrähdys kuuluu sitä myöhemmin ja vaimeampana, mitä kauempana salama iski.
func thunder(distance: float) -> void:
	_thunder.append([distance / 340.0, clampf(1900.0 / distance, 0.25, 1.0), distance < 2600.0])


func _process(dt: float) -> void:
	if get_tree().paused: return
	for t in _thunder: t[0] -= dt
	if not _thunder.is_empty() and _thunder[0][0] <= 0.0:
		var t: Array = _thunder.pop_front()
		var p: AudioStreamPlayer = _shots["thunder_near" if t[2] else "thunder_far"]
		p.volume_db = linear_to_db(t[1])
		p.play()
	if _radio.playing: return
	_silence += dt
	if _silence > 0.9: subtitle = ""
	if _queue.is_empty(): return
	var id: String = _queue.pop_front()
	subtitle = RADIO[id]
	_silence = 0.0
	_radio.stream = load("res://sounds/radio_%s.ogg" % id)
	_radio.play()


func _file_loop(id: String, bus: String) -> void:
	var s: AudioStreamOggVorbis = load("res://sounds/%s.ogg" % id)
	s.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	p.play()
	_loops[id] = p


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


## Helikopteri: roottorin läpsytys ja vaihteiston ulina.
func _rotor(sec: float) -> PackedFloat32Array:
	var out := _noise(sec, 0.10, 0.0)
	for i in out.size():
		var t := float(i) / RATE
		var beat := fmod(t * 11.5, 1.0) / 11.5
		var slap := exp(-beat * 38.0)
		var thump := sin(TAU * 62.0 * beat) * exp(-beat * 26.0)
		out[i] = out[i] * (0.18 + 0.75 * slap) + thump * 0.62 + sin(t * TAU * 610.0) * 0.022 + sin(t * TAU * 92.0) * 0.10
	return out


func _tone(sec: float, f: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	for i in out.size():
		var edge := minf(1.0, minf(i, out.size() - i) / 120.0)
		out[i] = f.call(float(i) / RATE) * edge
	return out


## Laukaus: terävä alku ja matala jyrähdys.
func _bang(sec: float, k: float, decay: float, gain: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	var a := 0.0
	for i in out.size():
		var t := float(i) / RATE
		a += (randf_range(-1, 1) - a) * k
		out[i] = (a * exp(-t * decay) + sin(TAU * 95.0 * t) * exp(-t * decay * 1.6) * 0.5) * gain * minf(1.0, t * 900.0)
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
