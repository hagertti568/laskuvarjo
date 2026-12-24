class_name Loadout
## Hahmon ulkonäkö, ase ja varusteet. Valinnat tehdään päävalikon kohdassa Varusteet.
## rank = sotilasarvo, jolla esine avautuu kampanjassa. Yksittäisissä tehtävissä kaikki on käytössä.

const SECTION := "varusteet"

## Maastokuvion viisi sävyä samassa järjestyksessä kuin mallin kuvassa (BASE)
const BASE := [Color8(65, 68, 46), Color8(52, 46, 32), Color8(33, 33, 24), Color8(101, 96, 74), Color8(84, 82, 60)]
const CAMO := [
	{id = "metsa", name = "Metsä", tones = BASE, gear = Color(0.215, 0.215, 0.145)},
	{id = "aavikko", name = "Aavikko", tones = [Color8(152, 130, 94), Color8(121, 98, 67), Color8(92, 72, 50), Color8(189, 168, 128), Color8(171, 149, 110)], gear = Color(0.42, 0.35, 0.23)},
	{id = "lumi", name = "Lumi", tones = [Color8(196, 201, 204), Color8(150, 158, 164), Color8(104, 112, 118), Color8(224, 228, 230), Color8(210, 214, 217)], gear = Color(0.62, 0.64, 0.65)},
	{id = "musta", name = "Musta", tones = [Color8(34, 36, 38), Color8(28, 29, 31), Color8(20, 21, 23), Color8(46, 48, 51), Color8(40, 42, 44)], gear = Color(0.075, 0.078, 0.082)},
]
const HELMET := [
	{id = "oliivi", name = "Oliivi", color = Color(0.230, 0.215, 0.155)},
	{id = "hiekka", name = "Hiekka", color = Color(0.40, 0.335, 0.225)},
	{id = "musta", name = "Musta", color = Color(0.040, 0.041, 0.043)},
	{id = "valkoinen", name = "Valkoinen", color = Color(0.60, 0.61, 0.60)},
]
const CANOPY := [
	{id = "vihrea", name = "Vihreä", cloth = Color(0.32, 0.35, 0.24), glow = Color(0.66, 0.72, 0.42)},
	{id = "hiekka", name = "Hiekka", cloth = Color(0.52, 0.44, 0.30), glow = Color(0.90, 0.76, 0.50)},
	{id = "musta", name = "Musta", cloth = Color(0.10, 0.105, 0.11), glow = Color(0.20, 0.21, 0.24)},
	{id = "sininen", name = "Sininen", cloth = Color(0.12, 0.20, 0.36), glow = Color(0.26, 0.44, 0.78)},
	{id = "punainen", name = "Punainen", cloth = Color(0.46, 0.09, 0.07), glow = Color(0.95, 0.26, 0.18)},
]
## damage: 1 kaataa kerralla, osuma päähän on kolminkertainen. noise = kuinka kauas laukaus kuuluu (m).
## rate = laukausten väli (s), zoom = kuvakulma tähdätessä, kick = rekyyli (astetta)
const WEAPON := [
	{id = "ei", name = "Ei asetta", note = "Hiivi ohi. Vartijat yrittävät vain ottaa kiinni."},
	{id = "pistooli", name = "Pistooli", note = "Vaimennettu: kuuluu vain lähelle. Kaksi osumaa kaataa.", mag = 12, spare = 4, damage = 0.5, range = 55.0, noise = 9.0, spread = 0.006, rate = 0.24, reload = 1.5, zoom = 46.0, kick = 1.1},
	{id = "karbiini", name = "Karbiini", note = "Sarjatuli ja iso lipas, mutta laukaukset herättävät koko aseman.", mag = 30, spare = 4, damage = 0.55, range = 160.0, noise = 90.0, spread = 0.009, rate = 0.105, reload = 2.1, zoom = 36.0, kick = 0.55, auto = true},
	{id = "konepistooli", name = "Konepistooli", rank = 2, note = "Vaimennettu sarjatuliase lyhyelle matkalle.", mag = 30, spare = 4, damage = 0.36, range = 70.0, noise = 17.0, spread = 0.014, rate = 0.08, reload = 1.9, zoom = 44.0, kick = 0.35, auto = true},
	{id = "tarkkuus", name = "Tarkkuuskivääri", rank = 3, note = "Kiikaritähtäin ja vaimennin. Yksi osuma kaataa, mutta lataus on hidas.", mag = 5, spare = 4, damage = 1.0, range = 400.0, noise = 30.0, spread = 0.0006, rate = 1.25, reload = 2.8, zoom = 11.0, kick = 2.2, scope = true},
]
const GEAR := [
	{id = "kiikari", name = "Kiikari", note = "Z: katso kauas."},
	{id = "harhautin", name = "Harhauttimet", note = "G: heitä piippaava laite, joka houkuttelee vartijat luokseen. 3 kpl."},
	{id = "savu", name = "Savut", rank = 1, note = "H: heitä savu, jonka läpi vartijat eivät näe. 2 kpl."},
	{id = "liivi", name = "Raskas liivi", rank = 2, note = "Kestät enemmän osumia, mutta juokset hitaammin."},
]
const MAX_GEAR := 2
const DEFAULT := {camo = "metsa", helmet = "oliivi", canopy = "vihrea", weapon = "pistooli", gear = ["kiikari", "harhautin"]}

static var _textures := {}


static func find(list: Array, id: String) -> Dictionary:
	for e in list:
		if e.id == id: return e
	return list[0]


static func allowed(item: Dictionary, rank: int) -> bool:
	return item.get("rank", 0) <= rank


## Valinnat sotilasarvon rajoissa: lukittu ase vaihtuu pistooliin ja lukitut varusteet jäävät pois.
static func limited(o: Dictionary, rank: int) -> Dictionary:
	var r := o.duplicate(true)
	if not allowed(find(WEAPON, r.weapon), rank): r.weapon = "pistooli"
	r.gear = r.gear.filter(func(id: String) -> bool: return allowed(find(GEAR, id), rank))
	return r


static func load_from(path: String) -> Dictionary:
	var o := DEFAULT.duplicate(true)
	var f := ConfigFile.new()
	if f.load(path) != OK: return o
	for k in [["camo", CAMO], ["helmet", HELMET], ["canopy", CANOPY], ["weapon", WEAPON]]:
		o[k[0]] = find(k[1], str(f.get_value(SECTION, k[0], o[k[0]]))).id
	var gear: Array = []
	for id in f.get_value(SECTION, "gear", o.gear):
		if GEAR.any(func(g: Dictionary) -> bool: return g.id == id) and gear.size() < MAX_GEAR: gear.append(id)
	o.gear = gear
	return o


static func save_to(path: String, o: Dictionary) -> void:
	var f := ConfigFile.new()
	f.load(path)
	for k in o: f.set_value(SECTION, k, o[k])
	f.save(path)


## Maastokuvio valituilla sävyillä: jokainen kuvapiste vaihtuu lähimmän perussävyn pariin.
static func camo_texture(id: String) -> Texture2D:
	var source: Texture2D = preload("res://models/soldier_camo.png")
	if id == "metsa": return source
	if _textures.has(id): return _textures[id]
	var tones: Array = find(CAMO, id).tones
	var img := source.get_image()
	if img.is_compressed(): img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGB8)
	var data := img.get_data()
	var known := {}
	for i in range(0, data.size(), 3):
		var key := data[i] << 16 | data[i + 1] << 8 | data[i + 2]
		if not known.has(key):
			var c := Vector3(data[i], data[i + 1], data[i + 2])
			var best := 0
			var near := INF
			for k in BASE.size():
				var d := c.distance_squared_to(Vector3(BASE[k].r8, BASE[k].g8, BASE[k].b8))
				if d < near:
					near = d
					best = k
			known[key] = tones[best]
		var t: Color = known[key]
		data[i] = t.r8
		data[i + 1] = t.g8
		data[i + 2] = t.b8
	img = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8, data)
	img.generate_mipmaps()
	_textures[id] = ImageTexture.create_from_image(img)
	return _textures[id]


static func dress(body: Soldier, o: Dictionary) -> void:
	var camo := find(CAMO, o.camo)
	body.set_look(camo_texture(camo.id), camo.gear, find(HELMET, o.helmet).color)


static func paint_canopy(wing: Parachute, o: Dictionary) -> void:
	var c := find(CANOPY, o.canopy)
	wing.set_cloth(c.cloth, c.glow)
