class_name FreeJump
## Vapaa hyppy: pelaaja valitsee korkeuden, paikan, sään ja ajan. Ei tehtävää eikä pisteitä.

const INDEX := -1               ## Vapaan hypyn numero tehtävälistan rinnalla
const SECTION := "vapaa"

const HEIGHTS := [{id = "2000", name = "2 000 m"}, {id = "4000", name = "4 000 m"}, {id = "6000", name = "6 000 m"}, {id = "9000", name = "9 000 m"}]
const PLACES := [
	{id = "rannikko", name = "Aavikkoranta"},
	{id = "metsa", name = "Metsämaa"},
	{id = "talvi", name = "Lumimaa"},
]

## Valikon rivit: [avain, otsikko, vaihtoehdot]
const ROWS := [["alt", "Korkeus", HEIGHTS], ["place", "Paikka", PLACES], ["weather", "Sää", Weather.LIST], ["time", "Aika", Weather.TIMES]]
const DEFAULT := {alt = "4000", place = "rannikko", weather = "selkea", time = "paiva"}


static func mission(o: Dictionary) -> Dictionary:
	var m := {
		id = "vapaa", type = "Vapaa hyppy", name = "Oma hyppy", free = true,
		alt = float(o.alt), heading = 20.0, distance = 0.0, open_window = [800.0, 1600.0], open_call = 1200.0,
		wind = {low = 3.0, high = 12.0, to = 60.0, veer = 25.0}, seed = Vector2(3.2, 11.7),
		light = "day", snow = 0.0, cloud_alt = 2400.0, cover = 0.3, cloud_thick = 450.0, radars = [], radar_floor = 0.0,
	}
	match o.place:
		"rannikko": m.coast = {inland = 285.0, distance = 1900.0}
		"metsa": m.seed = Vector2(21.4, 5.1)
		"talvi":
			m.seed = Vector2(40.7, 33.3)
			m.snow = 1.0
	return Weather.apply(m, o.weather, o.time)


static func load_options(path: String) -> Dictionary:
	var o := DEFAULT.duplicate()
	var f := ConfigFile.new()
	if f.load(path) != OK: return o
	for row in ROWS:
		var id := str(f.get_value(SECTION, row[0], o[row[0]]))
		if not Weather.find(row[2], id).is_empty(): o[row[0]] = id
	return o


static func save_options(path: String, o: Dictionary) -> void:
	var f := ConfigFile.new()
	f.load(path)
	for k in o: f.set_value(SECTION, k, o[k])
	f.save(path)
