class_name Compound
extends Outpost
## Muurien ympäröimä talo aavikolla: piha, generaattori ja huoneet, joista yhdessä on panttivanki.
## Ovet avataan E-näppäimellä. Vartijat kulkevat huoneissa reittipisteiden kautta.

const WALL_H := 3.1             ## Pihamuurin korkeus
const ROOM_H := 2.7
const GENERATOR := Vector3(18.6, 0, -11.0)
const CELLS := [Vector2(-6.6, -11.6), Vector2(0.0, -11.6), Vector2(6.6, -11.6)]    ## Pohjoiset huoneet, joista yhdessä on vanki
const ROAD_START := Vector3(330, 0, 74)     ## Vahvistusten auto tulee tätä kautta
const ROAD_END := Vector3(262, 0, 48)

## Reittipisteet: ovien kohdalla on piste kummallakin puolella
const NODES := [
	Vector2(0, 24), Vector2(0, 16.5), Vector2(0, 8), Vector2(-15, 7), Vector2(-15, -7.4), Vector2(-26, -10.5), Vector2(-19.5, -10.5),
	Vector2(-15, -17.3), Vector2(0, -17.3), Vector2(14, -17.3), Vector2(14, -6), Vector2(14, 7), Vector2(0, 0.6), Vector2(0, -4),
	Vector2(0, -7.4), Vector2(-6.6, -7.4), Vector2(6.6, -7.4), Vector2(-8.8, -7.4), Vector2(-11.6, -7.4), Vector2(-3.4, -3.9), Vector2(3.4, -3.9),
	Vector2(-6.6, -10.2), Vector2(0, -10.2), Vector2(6.6, -10.2), Vector2(-7, -3.9), Vector2(7, -3.9),
	Vector2(-28, -25), Vector2(28, -25), Vector2(28, 25), Vector2(-28, 25), Vector2(28, 0), Vector2(-28, 5),
]

var doors: Array[Dictionary] = []
var power := true
var cell := 0                   ## Vangin huone, vaihtuu joka yrityksellä
var truck: Node3D
var _lights: Array[Node3D] = []
var _ways := AStar2D.new()
var _plaster: Material
var _inside: Material
var _wood: Material
var _steel: Material
var _dark: Material


func _plan() -> void:
	center = Vector3(120, 0, -115)
	pickup = Vector3(215, 0, 30)
	target = Vector3(-24.2, 0, -10.5)
	tower = Vector3.INF
	clear_half = Vector2(34, 31)
	sight = 22.0
	alarm_range = 26.0
	routes = [
		[Vector2(-13, 6), Vector2(13, 6), Vector2(13, 13), Vector2(-9, 13)],
		[Vector2(-15, 4), Vector2(-15, -17), Vector2(-15, -7)],
		[Vector2(15, 3), Vector2(15, -17), Vector2(2, -17), Vector2(15, -17)],
		[Vector2(-28, -25), Vector2(28, -25), Vector2(28, 25), Vector2(-28, 25)],
		[Vector2(-7.5, -7.4), Vector2(7.5, -7.4)],
		[Vector2(7.6, -4.0)],
		[Vector2(-7.6, -4.0)],
		[Vector2(0, -12.6)],
		[Vector2(140, 163)], [Vector2(143, 161)], [Vector2(144, 164)], [Vector2(147, 162)],
	]


func _build() -> void:
	_plaster = MeshKit.worn_metal(Color(0.46, 0.39, 0.29), 0.95, 0.0, 0.35)
	_inside = MeshKit.mat(Color(0.42, 0.41, 0.36), 0.92)
	_wood = MeshKit.mat(Color(0.21, 0.13, 0.08), 0.75)
	_steel = MeshKit.mat(Color(0.20, 0.24, 0.24), 0.65, 0.2)
	_dark = MeshKit.mat(Color(0.03, 0.03, 0.03), 0.9)
	_build_walls()
	_build_house()
	_build_props()
	_build_truck()
	for p in NODES.size(): _ways.add_point(p, NODES[p])
	for a in NODES.size():
		for b in a:
			if NODES[a].distance_to(NODES[b]) < 62.0 and _clear(_world(NODES[a]), _world(NODES[b])): _ways.connect_points(a, b)


func _world(p: Vector2) -> Vector3:
	return position + Vector3(p.x, 0, p.y)


# --- Seinät ja ovet --------------------------------------------------------

## Suora seinä pisteestä toiseen. gaps = oviaukot: [etäisyys alusta, leveys].
func _wall(a: Vector2, b: Vector2, height: float, thick: float, m: Material, gaps := []) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var at := 0.0
	var cuts := gaps.duplicate()
	cuts.append([length + 1.0, 2.0])
	for g in cuts:
		var stop: float = minf(length, g[0] - g[1] * 0.5)
		if stop - at > 0.02:
			var mid := a + along * (at + stop) * 0.5
			var size := along.abs() * (stop - at) + Vector2(absf(along.y), absf(along.x)) * thick
			MeshKit.box(self, Vector3(size.x, height, size.y), m, Vector3(mid.x, height * 0.5, mid.y))
			_block(mid.x, mid.y, size.x, size.y, height)
		if g[0] < length:
			# Oven yläpuolinen osa
			var over := a + along * float(g[0])
			var size := along.abs() * float(g[1]) + Vector2(absf(along.y), absf(along.x)) * thick
			MeshKit.box(self, Vector3(size.x, height - 2.12, size.y), m, Vector3(over.x, (height + 2.12) * 0.5, over.y))
		at = g[0] + g[1] * 0.5


## Ovi aukossa. across = true, kun seinä kulkee itä-länsi-suunnassa. swing = kumpaan suuntaan ovi kääntyy.
func _door(id: String, at: Vector2, width: float, across: bool, swing: float, metal := false) -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(at.x - (width * 0.5 if across else 0.0), 0, at.y - (0.0 if across else width * 0.5))
	add_child(pivot)
	var m := _steel if metal else _wood
	var size := Vector3(width, 2.08, 0.06) if across else Vector3(0.06, 2.08, width)
	var mid := Vector3(width * 0.5, 1.05, 0) if across else Vector3(0, 1.05, width * 0.5)
	MeshKit.box(pivot, size, m, mid)
	for y in [0.55, 1.5]: MeshKit.box(pivot, size * Vector3(0.7 if across else 1.4, 0.32, 1.4 if across else 0.7), m, mid + Vector3.UP * (y - 1.05))
	var knob := Vector3(width - 0.09, 1.02, 0) if across else Vector3(0, 1.02, width - 0.09)
	MeshKit.sphere(pivot, 0.035, _dark, knob + (Vector3(0, 0, 0.06) if across else Vector3(0.06, 0, 0)))
	MeshKit.sphere(pivot, 0.035, _dark, knob - (Vector3(0, 0, 0.06) if across else Vector3(0.06, 0, 0)))
	var thick := 0.24
	var block := [Rect2(position.x + at.x - (width * 0.5 if across else thick * 0.5), position.z + at.y - (thick * 0.5 if across else width * 0.5), width if across else thick, thick if across else width), 2.1, _y, true]
	doors.append({id = id, at = at, pivot = pivot, block = block, open = false, swing = swing, angle = 0.0, locked = metal or id.begins_with("huone")})


func _build_walls() -> void:
	_wall(Vector2(-23, -20), Vector2(23, -20), WALL_H, 0.4, _plaster)
	_wall(Vector2(23, -20), Vector2(23, 20), WALL_H, 0.4, _plaster)
	_wall(Vector2(-23, -20), Vector2(-23, 20), WALL_H, 0.4, _plaster, [[9.5, 1.15]])
	_wall(Vector2(-23, 20), Vector2(23, 20), WALL_H, 0.4, _plaster, [[23.0, 3.2]])
	_door("sivuportti", Vector2(-23, -10.5), 1.15, false, -1.0, true)
	_door("portti", Vector2(0, 20), 3.2, true, 1.0, true)
	# Piikkilanka muurin päällä
	var wire := MeshKit.mat(Color(0.30, 0.30, 0.28), 0.5, 0.6)
	for r in [[Vector3(-23, 0, -20), Vector3(23, 0, -20)], [Vector3(23, 0, -20), Vector3(23, 0, 20)], [Vector3(-23, 0, 20), Vector3(23, 0, 20)], [Vector3(-23, 0, -20), Vector3(-23, 0, 20)]]:
		for h in [0.12, 0.30]: MeshKit.rod(self, r[0] + Vector3.UP * (WALL_H + h), r[1] + Vector3.UP * (WALL_H + h), 0.012, wire)


func _build_house() -> void:
	# Ulkoseinät: pääovi etelässä ja takaovi lännessä
	_wall(Vector2(-10, -14), Vector2(10, -14), ROOM_H, 0.3, _plaster)
	_wall(Vector2(10, -14), Vector2(10, -1.5), ROOM_H, 0.3, _plaster)
	_wall(Vector2(-10, -14), Vector2(-10, -1.5), ROOM_H, 0.3, _plaster, [[6.6, 1.15]])
	_wall(Vector2(-10, -1.5), Vector2(10, -1.5), ROOM_H, 0.3, _plaster, [[10.0, 1.25]])
	_door("pääovi", Vector2(0, -1.5), 1.25, true, 1.0)
	_door("takaovi", Vector2(-10, -7.4), 1.15, false, 1.0)
	# Käytävä, eteinen ja huoneet
	_wall(Vector2(-9.85, -8.5), Vector2(9.85, -8.5), ROOM_H, 0.18, _inside, [[3.25, 1.1], [9.85, 1.1], [16.45, 1.1]])
	_wall(Vector2(-9.85, -6.3), Vector2(-2, -6.3), ROOM_H, 0.18, _inside)
	_wall(Vector2(2, -6.3), Vector2(9.85, -6.3), ROOM_H, 0.18, _inside)
	_wall(Vector2(-2, -6.3), Vector2(-2, -1.65), ROOM_H, 0.18, _inside, [[2.4, 1.1]])
	_wall(Vector2(2, -6.3), Vector2(2, -1.65), ROOM_H, 0.18, _inside, [[2.4, 1.1]])
	for x in [-3.3, 3.3]: _wall(Vector2(x, -13.85), Vector2(x, -8.6), ROOM_H, 0.18, _inside)
	for i in 3: _door("huone%d" % i, Vector2(CELLS[i].x, -8.5), 1.1, true, 1.0)
	_door("länsihuone", Vector2(-2, -3.9), 1.1, false, -1.0)
	_door("itähuone", Vector2(2, -3.9), 1.1, false, 1.0)
	# Lattia, katto ja vajaa yläkerta parvekkeineen
	MeshKit.box(self, Vector3(20.2, 0.10, 12.7), MeshKit.worn_metal(Color(0.24, 0.21, 0.17), 0.8, 0.0, 0.6), Vector3(0, 0.0, -7.75))
	MeshKit.box(self, Vector3(19.8, 0.04, 12.4), _inside, Vector3(0, ROOM_H - 0.01, -7.75))
	MeshKit.box(self, Vector3(20.8, 0.22, 13.3), _plaster, Vector3(0, ROOM_H + 0.11, -7.75))
	MeshKit.box(self, Vector3(13.0, 2.9, 9.0), _plaster, Vector3(-2.5, ROOM_H + 1.65, -9.3))
	MeshKit.box(self, Vector3(13.6, 0.18, 9.6), _plaster, Vector3(-2.5, ROOM_H + 3.2, -9.3))
	for r in [[Vector3(-10.2, 0, -1.3), Vector3(10.2, 0, -1.3)], [Vector3(-10.2, 0, -1.3), Vector3(-10.2, 0, -4.6)], [Vector3(10.2, 0, -1.3), Vector3(10.2, 0, -14.2)]]:
		var a: Vector3 = r[0] + Vector3.UP * (ROOM_H + 0.62)
		var b: Vector3 = r[1] + Vector3.UP * (ROOM_H + 0.62)
		MeshKit.box(self, (b - a).abs() + Vector3(0.12, 0.8, 0.12), _plaster, (a + b) * 0.5)
	# Ikkunat: ristikko ja valo sisältä
	var glow := MeshKit.glow_mat(Color(1.0, 0.66, 0.32), 1.1)
	for w in [[Vector3(-6.4, 1.6, -1.32), 0.0], [Vector3(6.4, 1.6, -1.32), 0.0], [Vector3(-5.0, ROOM_H + 1.7, -4.77), 0.0], [Vector3(0.5, ROOM_H + 1.7, -4.77), 0.0], [Vector3(10.17, 1.6, -4.0), 90.0]]:
		MeshKit.box(self, Vector3(1.3, 1.1, 0.04), _dark, w[0], Vector3(0, w[1], 0))
		var pane := MeshKit.box(self, Vector3(1.2, 1.0, 0.05), glow, w[0], Vector3(0, w[1], 0))
		_lights.append(pane)
		for k in 5: MeshKit.box(pane, Vector3(0.025, 1.05, 0.03), _dark, Vector3(-0.48 + k * 0.24, 0, 0.04))
	# Lamput: eteinen, käytävä ja itähuone sisällä, muut pihalla
	for l in [[Vector3(0, 2.45, -4.0), 6.5, 1.1], [Vector3(-5.5, 2.45, -7.4), 6.0, 0.8], [Vector3(6.4, 2.45, -4.0), 5.5, 1.0], [Vector3(0, 2.75, -0.9), 11.0, 1.3], [Vector3(-12.0, 2.9, 19.2), 11.0, 1.1], [Vector3(15.5, 2.9, -13.0), 9.0, 0.9]]:
		var lamp := OmniLight3D.new()
		lamp.position = l[0]
		lamp.omni_range = l[1]
		lamp.light_energy = l[2]
		lamp.light_color = Color(1.0, 0.68, 0.36)
		lamp.shadow_enabled = l[0].z < -1.5 and absf(l[0].x) < 10.0
		add_child(lamp)
		_lights.append(lamp)
		_lights.append(MeshKit.sphere(self, 0.07, MeshKit.glow_mat(Color(1.0, 0.76, 0.45), 5.0), l[0] + Vector3.UP * 0.10))


func _build_props() -> void:
	var cloth := MeshKit.fabric(Color(0.34, 0.16, 0.12), 2.0)
	var mattress := MeshKit.fabric(Color(0.36, 0.33, 0.27), 3.0)
	var wood := MeshKit.worn_metal(Color(0.30, 0.22, 0.13), 0.9, 0.0)
	# Matot, patjat, pöydät ja hyllyt huoneissa
	MeshKit.box(self, Vector3(2.4, 0.02, 3.2), cloth, Vector3(0, 0.06, -4.0))
	MeshKit.box(self, Vector3(3.2, 0.02, 2.2), cloth, Vector3(-6.0, 0.06, -4.2))
	for c in CELLS: MeshKit.box(self, Vector3(0.85, 0.16, 1.9), mattress, Vector3(c.x - 2.4, 0.13, -12.7))
	for q in [[Vector2(6.0, -2.4), Vector2(1.6, 0.7)], [Vector2(-8.9, -5.4), Vector2(0.6, 1.4)], [Vector2(2.6, -13.3), Vector2(1.0, 0.7)]]:
		MeshKit.box(self, Vector3(q[1].x, 0.05, q[1].y), wood, Vector3(q[0].x, 0.76, q[0].y))
		for x in [-0.45, 0.45]: MeshKit.box(self, Vector3(0.06, 0.74, q[1].y * 0.9), wood, Vector3(q[0].x + x * q[1].x, 0.38, q[0].y))
		_block(q[0].x, q[0].y, q[1].x, q[1].y, 0.80)
	MeshKit.box(self, Vector3(0.35, 0.22, 0.25), _dark, Vector3(6.2, 0.90, -2.4))
	MeshKit.box(self, Vector3(1.8, 1.9, 0.4), wood, Vector3(-4.6, 0.95, -2.0))
	_block(-4.6, -2.0, 1.8, 0.4, 1.9)
	# Generaattori ja katkaisin
	MeshKit.box(self, Vector3(1.5, 1.0, 0.9), _steel, Vector3(20.2, 0.55, -11.0))
	MeshKit.cylinder(self, 0.05, 0.05, 1.1, _dark, Vector3(20.7, 1.5, -11.2))
	MeshKit.box(self, Vector3(0.10, 0.30, 0.22), MeshKit.mat(Color(0.55, 0.08, 0.05), 0.6), Vector3(19.40, 0.85, -11.0))
	_block(20.2, -11.0, 1.6, 1.0, 1.2)
	# Pihan suojat: auto, laatikot, vesisäiliö ja matala muuri
	var car := _car(Color(0.38, 0.37, 0.33))
	car.position = Vector3(8.5, 0, 10.5)
	car.rotation_degrees.y = 90.0
	_block(8.5, 10.5, 4.6, 1.9, 1.7)
	for c in [Vector2(-6, 9.5), Vector2(-18.5, -3), Vector2(17.5, -3.5), Vector2(4.5, 3.2), Vector2(-18.8, 14)]:
		MeshKit.box(self, Vector3(1.5, 0.95, 1.1), wood, Vector3(c.x, 0.48, c.y))
		MeshKit.box(self, Vector3(0.9, 0.75, 0.9), wood, Vector3(c.x + 0.2, 1.32, c.y), Vector3(0, 17, 0))
		_block(c.x, c.y, 1.6, 1.2, 1.65)
	MeshKit.cylinder(self, 0.9, 0.9, 1.7, _steel, Vector3(-20.5, 0.9, 5), Vector3.ZERO, 20)
	_block(-20.5, 5, 1.8, 1.8, 1.7)


## Avolava-auto, keula -Z.
func _car(color: Color) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var paint := MeshKit.worn_metal(color, 0.6, 0.1)
	MeshKit.box(n, Vector3(1.75, 0.55, 4.5), paint, Vector3(0, 0.75, 0))
	MeshKit.box(n, Vector3(1.6, 0.65, 1.6), paint, Vector3(0, 1.35, -0.35))
	MeshKit.box(n, Vector3(1.45, 0.42, 1.64), _dark, Vector3(0, 1.40, -0.35))
	MeshKit.box(n, Vector3(1.5, 0.10, 1.75), _dark, Vector3(0, 1.0, 1.3))
	for x in [-0.8, 0.8]:
		MeshKit.box(n, Vector3(0.08, 0.35, 1.85), paint, Vector3(x, 1.18, 1.3))
		for z in [-1.4, 1.4]: MeshKit.cylinder(n, 0.38, 0.38, 0.24, _dark, Vector3(x, 0.38, z), Vector3(0, 0, 90))
	return n


func _build_truck() -> void:
	truck = _car(Color(0.30, 0.30, 0.28))
	for x in [-0.6, 0.6]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(x, 0.8, -2.4)
		beam.rotation_degrees.x = -3.0
		beam.spot_range = 75.0
		beam.spot_angle = 22.0
		beam.spot_attenuation = 0.5
		beam.light_energy = 9.0
		beam.light_color = Color(1.0, 0.93, 0.78)
		truck.add_child(beam)
		MeshKit.sphere(truck, 0.11, MeshKit.glow_mat(Color(1.0, 0.95, 0.8), 9.0), Vector3(x, 0.8, -2.26))
	truck.visible = false


# --- Tilanne ---------------------------------------------------------------

func reset() -> void:
	super()
	cell = _rng.randi_range(0, 2)
	# Yksi vartija on huoneessa, jossa vankia ei ole
	routes[7] = [CELLS[(cell + 1 + _rng.randi_range(0, 1)) % 3] + Vector2(0.6, -0.8)]
	guards[7].pos = _world(routes[7][0])
	for g in guards:
		g.spotted = false
		g.away = int(g.id) >= 8
	guards[5].yaw = 270.0
	guards[6].yaw = 90.0
	guards[7].yaw = 180.0
	for d in doors:
		d.open = false
		if not blocks.has(d.block): blocks.append(d.block)
	set_power(true)
	truck.visible = false


func step_light(_t: float) -> void:
	pass


func lit(_p: Vector3, _height: float) -> bool:
	return false


func set_power(on: bool) -> void:
	power = on
	for l in _lights: l.visible = on


## Pimeässä vartija näkee vain lamppunsa valossa.
func sight_of(g: Dictionary) -> float:
	return sight if power else (19.0 if g.torch.visible else 9.0)


func indoors(p: Vector3) -> bool:
	return absf(p.x - position.x) < 10.0 and p.z > position.z - 14.0 and p.z < position.z - 1.5


func inside_walls(p: Vector3) -> bool:
	return absf(p.x - position.x) < 23.0 and absf(p.z - position.z) < 20.0


## Lähin huone, jota ei ole vielä avattu.
func next_room(p: Vector3) -> Vector3:
	var best := position + Vector3(0, 0, -7.4)
	var near := INF
	for d in doors:
		if d.open or not d.id.begins_with("huone"): continue
		var at := _world(d.at)
		if at.distance_to(p) < near:
			near = at.distance_to(p)
			best = at
	return best


## Lähin suljettu ovi käden ulottuvilla. Tyhjä, jos sellaista ei ole.
func door_near(p: Vector3) -> Dictionary:
	var best := {}
	var near := 1.6
	for d in doors:
		var gap := Vector2(p.x - position.x - d.at.x, p.z - position.z - d.at.y).length() - (0.9 if d.id == "portti" else 0.0)
		if not d.open and gap < near:
			near = gap
			best = d
	return best


func open_door(d: Dictionary) -> void:
	d.open = true
	blocks.erase(d.block)


func step_doors(dt: float) -> void:
	for d in doors:
		d.angle = move_toward(d.angle, 1.0 if d.open else 0.0, dt * 1.6)
		d.pivot.rotation.y = d.swing * smoothstep(0.0, 1.0, d.angle) * deg_to_rad(104.0)
		if d.open: continue
		for g in guards:
			if g.speed < 0.2 or g.away or g.state == "maassa": continue
			if Vector2(g.pos.x - position.x - d.at.x, g.pos.z - position.z - d.at.y).length() < 1.3: open_door(d)


# --- Reitit ----------------------------------------------------------------

## Pääseekö suoraan? Ovet eivät estä, koska vartijat avaavat ne.
func _clear(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	d.y = 0.0
	if d.length() < 0.05: return true
	var side := Vector3(-d.z, 0, d.x).normalized() * 0.34
	for s in [-1.0, 0.0, 1.0]:
		if _hits_wall(a + side * s, b + side * s): return false
	return true


func _hits_wall(a: Vector3, b: Vector3) -> bool:
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	for k in blocks:
		if k.size() > 3: continue
		var r: Rect2 = k[0]
		if r.has_point(p) or r.has_point(q): return true
		var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4: if Geometry2D.segment_intersects_segment(p, q, c[i], c[(i + 1) % 4]) != null: return true
	return false


func next_point(g: Dictionary, to: Vector3) -> Vector3:
	var now := Time.get_ticks_msec()
	# Reitti lasketaan uudestaan, kun määränpää siirtyy tai edellinen piste on saavutettu
	if g.has("way") and g.way_to.distance_to(to) < 1.0 and g.way.distance_to(Vector3(g.pos.x, g.way.y, g.pos.z)) > 0.5 and g.way_steps < 45:
		g.way_steps += 1
		return g.way
	g.way_steps = now % 12
	g.way_to = to
	g.way = to
	if _clear(g.pos, to): return to
	var a := _nearest(g.pos)
	var b := _nearest(to)
	if a < 0 or b < 0: return to
	var path := _ways.get_point_path(a, b)
	for i in range(path.size() - 1, -1, -1):
		# Oikaistaan kauimpaan pisteeseen, johon pääsee suoraan
		if _clear(g.pos, _world(path[i])):
			g.way = _world(path[i])
			break
	return g.way


func _nearest(p: Vector3) -> int:
	var best := -1
	var near := INF
	for i in NODES.size():
		var w := _world(NODES[i])
		var d := Vector2(w.x - p.x, w.z - p.z).length()
		if d < near and _clear(p, w):
			near = d
			best = i
	return best


# --- Vahvistukset ----------------------------------------------------------

## Auto ajaa tietä pitkin kohti noutopaikkaa. k = matka 0..1.
func drive(k: float) -> void:
	truck.visible = true
	var at := ROAD_START.lerp(ROAD_END, 1.0 - pow(1.0 - k, 1.6))
	at.y = TerrainMath.ground(at.x, at.z)
	truck.global_position = at
	truck.look_at(at + (ROAD_END - ROAD_START) * Vector3(1, 0, 1), Vector3.UP)


## Neljä vartijaa nousee autosta.
func deploy(toward: Vector3) -> void:
	for g in guards:
		if int(g.id) < 8: continue
		var i := int(g.id) - 8
		g.away = false
		g.pos = ROAD_END + Vector3(-1.5 + (i % 2) * 3.4, 0, -1.6 + float(i / 2) * 3.0)
		g.state = "jahti"
		g.seen_at = toward
		g.alert = 1.0
		g.blind = 1.3
		g.shot = 1.2 + i * 0.5
