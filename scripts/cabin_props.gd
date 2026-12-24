class_name CabinProps
extends Node3D
## Ruuman varusteet: istuimet, kuorma, putket, johdot ja kilvet. Keskikäytävä jää vapaaksi.
## Samaa materiaalia olevat osat yhdistetään yhdeksi malliksi, jotta piirtäminen pysyy kevyenä.

const CARGO_END := -5.45        ## Kuorma on tämän etupuolella, istuimet takana
const CARGO_AISLE := 0.36       ## Käytävän puolileveys pelaajalle kuorman kohdalla
const SEAT_END := 3.4
const FRAMES := [-7.0, -5.35, -3.7, -2.05, -0.4, 1.2, 2.85, 4.5]
const FRONT := Aircraft.FLOOR_FRONT

var _parts: Node3D
var _mats := {}


func _ready() -> void:
	_parts = Node3D.new()
	_setup_materials()
	for s in [-1.0, 1.0]:
		_seats(s)
		_gear_on_seats(s)
		_cargo(s)
		_wall(s)
		_overhead(s)
	_floor()
	_bulkhead()
	_merge()


func _setup_materials() -> void:
	_mats = {
		seat = MeshKit.webbing(Color(0.40, 0.055, 0.04)),
		strap = MeshKit.webbing(Color(0.40, 0.36, 0.24)),
		net = MeshKit.webbing(Color(0.22, 0.23, 0.15)),
		pack = MeshKit.webbing(Color(0.21, 0.22, 0.14)),
		canvas = MeshKit.fabric(Color(0.27, 0.26, 0.17)),
		tan = MeshKit.fabric(Color(0.40, 0.33, 0.22)),
		green = MeshKit.worn_metal(Color(0.17, 0.20, 0.12), 0.75, 0.1),
		wood = MeshKit.worn_metal(Color(0.36, 0.26, 0.15), 0.9, 0.0, 2.0),
		steel = MeshKit.worn_metal(Color(0.42, 0.42, 0.40), 0.45, 0.7),
		dark = MeshKit.worn_metal(Color(0.07, 0.072, 0.07), 0.7, 0.2),
		grey = MeshKit.worn_metal(Color(0.36, 0.39, 0.37), 0.7, 0.2),
		duct = MeshKit.quilted(Color(0.42, 0.42, 0.38)),
		wire = MeshKit.mat(Color(0.03, 0.03, 0.032), 0.55),
		wire_tan = MeshKit.mat(Color(0.38, 0.33, 0.24), 0.7),
		red = MeshKit.worn_metal(Color(0.50, 0.035, 0.025), 0.45, 0.1),
		yellow = MeshKit.worn_metal(Color(0.62, 0.44, 0.04), 0.7, 0.0),
		aid = MeshKit.fabric(Color(0.06, 0.27, 0.13)),
		white = MeshKit.mat(Color(0.75, 0.75, 0.70), 0.8),
		glow_red = MeshKit.glow_mat(Color(1.0, 0.10, 0.04), 1.6),
		glow_green = MeshKit.glow_mat(Color(0.2, 1.0, 0.35), 1.2),
	}
	for m: StandardMaterial3D in _mats.values():
		m.disable_ambient_light = true      # kuten muukin matkustamo: valo tulee lampuista ja rampilta


# --- Rakennuspalat ----------------------------------------------------------

func _box(id: String, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	MeshKit.box(_parts, size, _mats[id], pos, rot)


func _rod(id: String, a: Vector3, b: Vector3, r: float) -> void:
	MeshKit.rod(_parts, a, b, r, _mats[id])


func _tube(id: String, r: float, h: float, pos: Vector3, rot := Vector3.ZERO, seg := 14) -> void:
	MeshKit.cylinder(_parts, r, r, h, _mats[id], pos, rot, seg)


## Roikkuva johto tai hihna pisteiden välillä.
func _hang(id: String, a: Vector3, b: Vector3, sag: float, r: float, steps := 6) -> void:
	var last := a
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_rod(id, last, p, r)
		last = p


func _label(text: String, pos: Vector3, side: float, size := 40, color := Color(0.78, 0.76, 0.66)) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = preload("res://fonts/otsikko.woff2")
	l.font_size = size
	l.outline_size = 0
	l.pixel_size = 0.0022
	l.modulate = color * 0.55
	l.shaded = true
	l.double_sided = false
	l.position = pos
	l.rotation_degrees.y = -90.0 * side
	add_child(l)


## Seinän sisäpinnan x-paikka korkeudella y.
static func wall_x(y: float) -> float:
	var ys := [0.1, 0.5, 1.0, 1.4, 1.8, 2.2, 2.6, 2.9, 3.2]
	var xs := [1.07, 1.49, 1.71, 1.78, 1.70, 1.56, 1.29, 0.87, 0.30]
	for i in ys.size() - 1:
		if y <= ys[i + 1]:
			return lerpf(xs[i], xs[i + 1], clampf((y - ys[i]) / (ys[i + 1] - ys[i]), 0.0, 1.0))
	return xs[-1]


# --- Istuimet ja reput -------------------------------------------------------

func _seats(s: float) -> void:
	var from := CARGO_END + 0.25
	var long := SEAT_END - from
	var mid := (SEAT_END + from) * 0.5
	_box("seat", Vector3(0.32, 0.028, long), Vector3(s * 1.28, 0.45, mid), Vector3(0, 0, s * 4))
	_rod("steel", Vector3(s * 1.12, 0.45, from), Vector3(s * 1.12, 0.45, SEAT_END), 0.020)
	_rod("steel", Vector3(s * 1.56, 1.42, from), Vector3(s * 1.56, 1.42, SEAT_END), 0.016)
	# Selkänoja on hihnoista punottu verkko
	for k in 4:
		var y := 0.62 + k * 0.24
		_box("seat", Vector3(0.008, 0.055, long), Vector3(s * lerpf(1.47, 1.55, k / 3.0), y, mid))
	var n := int(long / 0.21)
	for i in n + 1:
		_box("seat", Vector3(0.010, 0.94, 0.05), Vector3(s * 1.505, 0.95, from + long * i / n), Vector3(0, 0, s * -6.5))
	for i in 7:
		var z := from + long * i / 6.0
		_rod("steel", Vector3(s * 1.04, 0.0, z), Vector3(s * 1.12, 0.45, z), 0.014)
		_rod("steel", Vector3(s * 1.12, 0.45, z), Vector3(s * 1.36, 0.42, z), 0.012)
	# Lantiovyöt lojuvat istuimilla tai roikkuvat reunan yli
	for i in 11:
		var z := from + 0.45 + i * 0.75
		if z > SEAT_END - 0.2: break
		var slack := 0.03 * sin(i * 2.7)
		_box("strap", Vector3(0.30, 0.006, 0.04), Vector3(s * 1.27, 0.47, z + slack), Vector3(0, 12.0 * sin(i * 1.9), s * 4))
		_box("strap", Vector3(0.006, 0.18 + 0.05 * sin(i * 3.1), 0.04), Vector3(s * 1.105, 0.37, z + slack))
		_box("steel", Vector3(0.014, 0.05, 0.055), Vector3(s * 1.10, 0.28, z + slack))


func _pack(pos: Vector3, turn: float, id := "pack") -> void:
	var b := Basis(Vector3.UP, deg_to_rad(turn))
	_box(id, Vector3(0.30, 0.46, 0.34), pos + Vector3.UP * 0.23, Vector3(0, turn, 5))
	MeshKit.capsule(_parts, 0.10, 0.36, _mats.canvas, pos + Vector3.UP * 0.50, Vector3(90, turn, 0))
	for z in [-0.10, 0.10]:
		_box("strap", Vector3(0.315, 0.47, 0.03), pos + b * Vector3(0, 0.23, z), Vector3(0, turn, 5))
	_box(id, Vector3(0.07, 0.20, 0.24), pos + b * Vector3(-0.18, 0.16, 0), Vector3(0, turn, 5))


func _helmet(pos: Vector3) -> void:
	MeshKit.sphere(_parts, 0.135, _mats.pack, pos + Vector3.UP * 0.05, Vector3(0.95, 0.85, 1.1))
	_box("dark", Vector3(0.05, 0.05, 0.05), pos + Vector3(0, 0.11, 0.13))


func _gear_on_seats(s: float) -> void:
	if s < 0.0:
		_pack(Vector3(-1.29, 0.47, -4.55), 8.0)
		_pack(Vector3(-1.29, 0.47, -1.25), -6.0, "tan")
		_helmet(Vector3(-1.28, 0.52, -0.80))
		_box("canvas", Vector3(0.32, 0.10, 0.42), Vector3(-1.28, 0.52, 2.1), Vector3(0, 9, 4))
		_box("tan", Vector3(0.30, 0.07, 0.38), Vector3(-1.28, 0.605, 2.1), Vector3(0, -4, 4))
	else:
		_pack(Vector3(1.29, 0.47, -2.95), 172.0, "tan")
		_helmet(Vector3(1.28, 0.52, -4.45))
		_helmet(Vector3(1.28, 0.52, 0.40))
		_pack(Vector3(1.29, 0.47, 2.05), 185.0)
	# Tavaraa istuinten alla
	for i in 4:
		var z := -4.5 + i * 1.65 + (0.5 if s > 0.0 else 0.0)
		if i % 2 == 0:
			_box("green", Vector3(0.18, 0.22, 0.46), Vector3(s * 0.99, 0.12, z))
			_box("steel", Vector3(0.012, 0.05, 0.10), Vector3(s * 0.895, 0.17, z))
		else:
			MeshKit.capsule(_parts, 0.10, 0.58, _mats.canvas, Vector3(s * 0.99, 0.11, z), Vector3(90, 0, 0))


# --- Kuorma ruuman etuosassa ---------------------------------------------------

func _crate(id: String, size: Vector3, pos: Vector3, s: float) -> void:
	_box(id, size, pos)
	var face := pos.x - s * (size.x * 0.5 + 0.006)
	for z in [-1.0, 1.0]:
		_box("dark" if id == "green" else "wood", Vector3(0.02, size.y, 0.05), Vector3(face, pos.y, pos.z + z * (size.z * 0.5 - 0.06)))
		_box("steel", Vector3(0.03, 0.09, 0.05), Vector3(face, pos.y + size.y * 0.22, pos.z + z * size.z * 0.27))
	_box("dark", Vector3(size.x + 0.01, 0.012, size.z + 0.01), pos + Vector3.UP * size.y * 0.26)


func _cargo(s: float) -> void:
	for bay in 2:
		var z0: float = [-8.95, -6.82][bay]
		var z1: float = [-7.18, -5.52][bay]
		var mid := (z0 + z1) * 0.5
		var long := z1 - z0
		# Lava
		_box("wood", Vector3(0.52, 0.03, long), Vector3(s * 0.82, 0.115, mid))
		for k in 3:
			_box("wood", Vector3(0.38, 0.09, 0.09), Vector3(s * 0.75, 0.055, lerpf(z0 + 0.08, z1 - 0.08, k / 2.0)))
		var top := 1.0
		var first := bay == int(s > 0.0)
		if first:
			_crate("green", Vector3(0.50, 0.31, long * 0.96), Vector3(s * 0.85, 0.285, mid), s)
			_crate("green", Vector3(0.76, 0.32, long * 0.96), Vector3(s * 0.99, 0.605, mid), s)
			_crate("green", Vector3(0.74, 0.32, long * 0.48), Vector3(s * 1.00, 0.93, mid - long * 0.22), s)
			_crate("wood", Vector3(0.70, 0.26, long * 0.40), Vector3(s * 1.01, 0.90, mid + long * 0.25), s)
			_label("LASKUVARJOT 4 KPL", Vector3(s * 0.600, 0.60, mid), s, 34)
			top = 1.09
		else:
			for k in 2:
				var z := lerpf(z0, z1, 0.25 + 0.5 * k)
				_tube("green" if k == 0 else "grey", 0.23, 0.86, Vector3(s * 0.82, 0.56, z), Vector3.ZERO, 22)
				for y in [0.18, 0.42, 0.70, 0.96]:
					_tube("dark", 0.237, 0.025, Vector3(s * 0.82, y, z), Vector3.ZERO, 22)
		# Kuormaverkko ja kiristyshihnat
		var inner := s * 0.590
		var outer := s * (1.39 if first else 1.12)
		var bars := int(long / 0.24)
		for i in bars + 1:
			var z := lerpf(z0 + 0.03, z1 - 0.03, float(i) / bars)
			_box("net", Vector3(0.012, top - 0.10, 0.020), Vector3(inner, top * 0.5 + 0.05, z))
			_box("net", Vector3(absf(outer - inner), 0.012, 0.020), Vector3((inner + outer) * 0.5, top + 0.02, z))
		for i in 5:
			_box("net", Vector3(0.012, 0.020, long - 0.06), Vector3(inner, lerpf(0.14, top, i / 4.0), mid))
		for i in 3:
			_box("net", Vector3(0.020, 0.012, long - 0.06), Vector3(lerpf(inner, outer, (i + 0.5) / 3.0), top + 0.02, mid))
		for z in [mid - long * 0.3, mid + long * 0.3]:
			var a := Vector3(s * 0.58, 0.02, z)
			var b := Vector3(s * 0.60, top + 0.04, z)
			MeshKit.place_rod(MeshKit.box(_parts, Vector3(0.012, 1.0, 0.05), _mats.strap, Vector3.ZERO), a, b)
			_box("strap", Vector3(absf(outer) - 0.58, 0.010, 0.05), Vector3((outer + s * 0.58) * 0.5, top + 0.04, z))
			_box("steel", Vector3(0.05, 0.13, 0.07), Vector3(s * 0.585, 0.52, z))
			_box("red", Vector3(0.03, 0.10, 0.045), Vector3(s * 0.560, 0.57, z), Vector3(0, 0, s * 14))


# --- Seinät ---------------------------------------------------------------

func _wall(s: float) -> void:
	# Putket ja johtoniput, jotka notkahtavat kaarien välissä
	for p in [[1.62, 0.018, "steel"], [1.69, 0.012, "wire_tan"], [2.02, 0.020, "grey"], [2.12, 0.014, "red"]]:
		var x: float = wall_x(p[0]) - 0.07
		_rod(p[2], Vector3(s * (x - 0.12), p[0], FRONT + 0.3), Vector3(s * x, p[0], 4.9), p[1])
	for i in FRAMES.size():
		var z: float = FRAMES[i]
		# Kaaren vahvike seinässä
		for y: float in [0.75, 1.25, 1.75, 2.25]:
			var x0 := wall_x(y - 0.25)
			var x1 := wall_x(y + 0.25)
			_rod("grey", Vector3(s * (x0 - 0.01), y - 0.25, z), Vector3(s * (x1 - 0.01), y + 0.25, z), 0.035)
		for y: float in [1.62, 2.02]:
			_box("dark", Vector3(0.05, 0.10, 0.05), Vector3(s * (wall_x(y) - 0.07), y, z))
		if i == 0: continue
		var from: float = FRAMES[i - 1]
		for k in 3:
			var y := 2.32 + k * 0.045
			_hang(["wire", "wire_tan", "wire"][k], Vector3(s * (wall_x(y) - 0.05), y, from), Vector3(s * (wall_x(y) - 0.05), y, z), 0.035 + 0.02 * sin(i * 2.0 + k * 1.7), 0.011)
		# Joka väliin jotain: happipiste, kojerasia, pelastusliivit
		var mid := (from + z) * 0.5
		var kind := (i + (1 if s > 0.0 else 0)) % 3
		if kind == 0:
			_box("grey", Vector3(0.10, 0.24, 0.30), Vector3(s * 1.64, 1.83, mid))
			_tube("dark", 0.045, 0.02, Vector3(s * 1.585, 1.87, mid - 0.07), Vector3(0, 0, 90))
			_tube("white", 0.036, 0.022, Vector3(s * 1.584, 1.87, mid - 0.07), Vector3(0, 0, 90))
			_box("glow_green", Vector3(0.012, 0.018, 0.018), Vector3(s * 1.585, 1.90, mid + 0.08))
			_hang("wire", Vector3(s * 1.60, 1.76, mid + 0.06), Vector3(s * 1.58, 1.50, mid + 0.34), 0.10, 0.014)
			_label("HAPPI", Vector3(s * 1.583, 1.775, mid - 0.02), s, 22)
		elif kind == 1:
			_box("yellow", Vector3(0.10, 0.26, 0.42), Vector3(s * 1.66, 1.80, mid), Vector3(0, 0, s * 9))
			_box("strap", Vector3(0.115, 0.27, 0.035), Vector3(s * 1.655, 1.80, mid - 0.12), Vector3(0, 0, s * 9))
			_box("strap", Vector3(0.115, 0.27, 0.035), Vector3(s * 1.655, 1.80, mid + 0.12), Vector3(0, 0, s * 9))
		else:
			_box("dark", Vector3(0.09, 0.20, 0.16), Vector3(s * 1.65, 1.86, mid + 0.1))
			_box("glow_red", Vector3(0.012, 0.03, 0.05), Vector3(s * 1.602, 1.91, mid + 0.1))
			# Kuulokkeet koukussa
			_hang("wire", Vector3(s * 1.62, 1.78, mid + 0.1), Vector3(s * 1.60, 1.66, mid - 0.22), 0.16, 0.009)
			for d in [-0.07, 0.07]:
				MeshKit.sphere(_parts, 0.045, _mats.dark, Vector3(s * 1.60, 1.64, mid - 0.22 + d), Vector3(0.9, 1.2, 0.6))
	# Sammutin ja ensiapulaukku istuinrivin jälkeen, rampin vieressä
	if s < 0.0:
		_tube("red", 0.075, 0.42, Vector3(-1.44, 0.95, 3.72))
		MeshKit.sphere(_parts, 0.075, _mats.red, Vector3(-1.44, 1.16, 3.72))
		_box("dark", Vector3(0.05, 0.06, 0.12), Vector3(-1.44, 1.25, 3.72))
		_hang("wire", Vector3(-1.42, 1.24, 3.78), Vector3(-1.38, 0.92, 3.80), 0.05, 0.012)
		for y in [0.82, 1.06]:
			_box("steel", Vector3(0.17, 0.03, 0.17), Vector3(-1.45, y, 3.72))
	else:
		_box("aid", Vector3(0.16, 0.34, 0.42), Vector3(1.50, 1.05, 3.72))
		_box("white", Vector3(0.012, 0.18, 0.055), Vector3(1.415, 1.08, 3.72))
		_box("white", Vector3(0.012, 0.055, 0.18), Vector3(1.415, 1.08, 3.72))
		_label("ENSIAPU", Vector3(1.412, 0.93, 3.72), 1.0, 26)


func _overhead(s: float) -> void:
	# Lämmityskanava kangassuojassa ja vanteet
	_rod("duct", Vector3(s * 1.13, 2.60, FRONT + 0.1), Vector3(s * 1.13, 2.60, 4.7), 0.115)
	for i in 19:
		_tube("dark", 0.120, 0.025, Vector3(s * 1.13, 2.60, FRONT + 0.6 + i * 0.75), Vector3(90, 0, 0), 12)
	# Laukaisuvaijeri ja siihen kytketyt hihnat etuosassa
	_rod("steel", Vector3(s * 0.75, 2.42, FRONT), Vector3(s * 0.75, 2.42, 6.4), 0.010)
	for i in 5:
		var z := -4.7 + i * 0.16 + (0.3 if s > 0.0 else 0.0)
		_box("steel", Vector3(0.02, 0.10, 0.035), Vector3(s * 0.75, 2.39, z))
		_box("yellow", Vector3(0.006, 0.42 + 0.08 * sin(i * 2.3), 0.020), Vector3(s * (0.75 + 0.02 * sin(i * 1.3)), 2.14, z), Vector3(4.0 * sin(i * 1.9), 0, 0))
	# Kädensijat
	for i in 4:
		var z := -3.0 + i * 1.65
		_box("strap", Vector3(0.006, 0.26, 0.03), Vector3(s * 0.98, 2.36, z))
		_box("dark", Vector3(0.02, 0.03, 0.12), Vector3(s * 0.98, 2.22, z))


func _floor() -> void:
	for s in [-1.0, 1.0]:
		# Rullaradat ja keltaiset reunaviivat
		_box("steel", Vector3(0.035, 0.022, 13.4), Vector3(s * 0.52, 0.010, -2.2))
		_box("steel", Vector3(0.035, 0.022, 13.4), Vector3(s * 0.34, 0.010, -2.2))
		_box("yellow", Vector3(0.045, 0.006, 10.2), Vector3(s * 0.90, 0.003, -0.2))
		for i in 44:
			_rod("steel", Vector3(s * 0.36, 0.008, -8.7 + i * 0.305), Vector3(s * 0.50, 0.008, -8.7 + i * 0.305), 0.013)
		for i in 8:
			var t := TorusMesh.new()
			t.inner_radius = 0.030
			t.outer_radius = 0.048
			t.rings = 12
			t.ring_segments = 5
			MeshKit.add(_parts, t, _mats.steel, Vector3(s * 0.72, 0.008, -5.0 + i * 1.3))
	# Varoitusraidat rampin saranassa
	for i in 11:
		_box("yellow" if i % 2 == 0 else "dark", Vector3(0.21, 0.008, 0.15), Vector3(-1.05 + i * 0.21, 0.004, 4.86))


func _bulkhead() -> void:
	var z := FRONT + 0.14
	# Väliseinä kapenee rungon muodon mukaan, ettei se työnny kyljistä ulos
	for i in 31:
		var y := i * 0.1 + 0.05
		_box("grey", Vector3(2.0 * minf(wall_x(y - 0.05), wall_x(y + 0.05)), 0.102, 0.04), Vector3(0, y, FRONT + 0.02))
	_box("green", Vector3(0.78, 1.86, 0.05), Vector3(0, 0.95, z))
	for x in [-0.42, 0.42]: _box("grey", Vector3(0.07, 1.98, 0.09), Vector3(x, 0.99, z))
	_box("grey", Vector3(0.91, 0.07, 0.09), Vector3(0, 1.95, z))
	_box("glow_red", Vector3(0.20, 0.20, 0.02), Vector3(0, 1.55, z + 0.03))
	_box("steel", Vector3(0.12, 0.03, 0.05), Vector3(0.28, 0.98, z + 0.05))
	for s in [-1.0, 1.0]:
		_box("dark", Vector3(0.55, 0.60, 0.12), Vector3(s * 0.90, 1.85, z))
		for i in 6:
			_box(["glow_green", "glow_red", "white"][(i + int(s > 0.0)) % 3], Vector3(0.022, 0.022, 0.012), Vector3(s * 0.90 - 0.18 + 0.072 * i, 2.03, z + 0.065))
		for i in 3:
			_box("grey", Vector3(0.40, 0.018, 0.012), Vector3(s * 0.90, 1.66 + i * 0.09, z + 0.065))
	var l := Label3D.new()
	l.text = "OHJAAMO"
	l.font = preload("res://fonts/otsikko.woff2")
	l.font_size = 40
	l.outline_size = 0
	l.pixel_size = 0.0025
	l.modulate = Color(0.45, 0.44, 0.38)
	l.shaded = true
	l.position = Vector3(0, 2.10, z + 0.02)
	add_child(l)


## Kokoaa osat yhteen verkkoon materiaalia kohden.
func _merge() -> void:
	var tools := {}
	for mi: MeshInstance3D in _parts.get_children():
		if not tools.has(mi.material_override):
			tools[mi.material_override] = SurfaceTool.new()
		tools[mi.material_override].append_from(mi.mesh, 0, mi.transform)
	for m in tools:
		MeshKit.add(self, tools[m].commit(), m)
	_parts.free()
