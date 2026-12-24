class_name Weather
## Sää ja vuorokaudenaika: muuttavat tehtävän tuulta, pilviä ja valoa.
## Uuden sään voi lisätä kopioimalla yhden rivin listaan.

## cover = pilvien määrä 0..1, thick = pilvien paksuus (m), grey = harmauden määrä 0..1, dim = harmaan kirkkaus,
## fog = udun kerroin, low ja high = tuuli maassa ja ylhäällä (m/s), gust = puuskat (m/s), side = tuulee kulkusuunnan poikki.
const LIST := [
	{id = "selkea", name = "Selkeä", cover = 0.14, thick = 350.0},
	{id = "pilvinen", name = "Pilvinen", cover = 0.60, thick = 800.0, grey = 0.25, dim = 0.95, fog = 1.3},
	{id = "sivutuuli", name = "Sivutuuli", cover = 0.34, thick = 450.0, low = 7.5, high = 25.0, gust = 1.4, side = true},
	{id = "lumisade", name = "Lumisade", cover = 0.80, thick = 1100.0, grey = 0.85, dim = 0.95, fog = 4.0, low = 4.5, high = 15.0, gust = 0.8, snow = true, rain = "lumi"},
	{id = "ukkonen", name = "Ukkonen", cover = 0.84, thick = 1500.0, grey = 0.92, dim = 0.42, fog = 2.6, low = 5.5, high = 22.0, gust = 2.6, rain = "vesi", storm = true},
]
const TIMES := [
	{id = "paiva", name = "Päivä", light = "day"},
	{id = "ilta", name = "Auringonlasku", light = "sunset"},
	{id = "yo", name = "Yö", light = "night"},
]


static func find(list: Array, id: String) -> Dictionary:
	for e in list:
		if e.id == id: return e
	return {}


## Kopio tehtävästä valitulla säällä. Tyhjä tunnus jättää tehtävän oman sään tai ajan.
static func apply(source: Dictionary, weather: String, time := "") -> Dictionary:
	var m := source.duplicate(true)
	var t := find(TIMES, time)
	if not t.is_empty(): m.light = "coast" if t.light == "day" and (m.has("coast") or m.has("mountain")) else t.light
	var w := find(LIST, weather)
	if w.is_empty(): return m
	m.weather = w.id
	m.cover = w.cover
	m.cloud_thick = w.thick
	m.wind.low = w.get("low", m.wind.low)
	m.wind.high = w.get("high", m.wind.high)
	m.wind.gust = w.get("gust", 0.0)
	if w.get("side", false):
		m.wind.to = fposmod(m.heading + 90.0, 360.0)
		m.wind.veer = 10.0
	if w.get("snow", false): m.snow = 1.0
	m.rain = w.get("rain", "")
	m.storm = w.get("storm", false)
	# Kone ei lennä pilven sisällä: matalalla hypätessä pilvet jäävät koneen yläpuolelle
	var height: float = m.alt + m.get("ground", 0.0)
	if absf(height - m.cloud_alt) < w.thick * 0.5 + 250.0: m.cloud_alt = height + w.thick * 0.5 + 300.0
	m.look = _look(Missions.LIGHTS[m.light], w)
	return m


static func _look(base: Dictionary, w: Dictionary) -> Dictionary:
	var l := base.duplicate()
	var k: float = w.get("grey", 0.0)
	# Yöllä valoa on jo vähän, joten sää ei saa enää pimentää sitä paljon
	var night: float = base.night
	var dim := lerpf(w.get("dim", 1.0), 1.35, night)
	l.haze = l.get("haze", l.horizon)
	for id in ["zenith", "horizon", "haze", "cloud_lit", "cloud_shade", "ambient"]:
		var c: Color = l[id]
		var v := c.get_luminance() * dim
		l[id] = c.lerp(Color(v * 0.94, v * 1.0, v * 1.07), k)
	l.sun_energy *= 1.0 - lerpf(0.72, 0.30, night) * k
	l.glow *= 1.0 - 0.85 * k
	l.disc *= 1.0 - smoothstep(0.3, 0.8, k)
	l.stars *= 1.0 - smoothstep(0.3, 0.8, k)
	l.fog *= w.get("fog", 1.0)
	l.mist *= minf(3.0, w.get("fog", 1.0))
	return l
