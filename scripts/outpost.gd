class_name Outpost
extends Node3D
## Vartioitu radioasema: rakennukset, suojat, valot ja vartijat. Rakennetaan kokonaan koodissa.
## Kaikki esteet ovat akselien suuntaisia laatikoita, joten törmäys ja näköeste ovat samaa laskentaa.

const WALL := 1.55                          ## Tätä korkeampi este peittää seisovan, matalampi vain kyykyssä olevan
const COVER := 0.75

var center := Vector3(120, 0, -115)         ## Aseman keskikohta maalialueelta katsoen
var pickup := Vector3(205, 0, 42)           ## Helikopterin laskeutumispaikka
var target := Vector3(16, 0, 10.2)          ## Kohta radioaseman vieressä, johon laite kiinnitetään
var tower := Vector3(-22, 0, -17)
var clear_half := Vector2(39, 33)           ## Tällä alueella aseman ympärillä ei ole kiviä
var alarm_range := 75.0                     ## Näin kaukaa vartijat juoksevat hälytykseen
var sight := 40.0                           ## Kuinka kauas vartija näkee seisovan hyppääjän (m)

## Vartijoiden kiertoreitit aseman omissa koordinaateissa. Yhden pisteen reitillä vartija seisoo paikallaan.
var routes: Array = [
	[Vector2(12, 3), Vector2(22.5, 3), Vector2(22.5, 13), Vector2(11.5, 13)],
	[Vector2(-25, 0), Vector2(-6, 0), Vector2(-6, 5), Vector2(-24, 4)],
	[Vector2(-34, -28), Vector2(34, -28), Vector2(34, 28), Vector2(-34, 28)],
	[Vector2(1, -14), Vector2(14.5, -14), Vector2(14.5, -2), Vector2(1, -2)],
]

var blocks: Array = []          ## [Rect2, korkeus, maan korkeus] maailman koordinaateissa
var guards: Array[Dictionary] = []
var spot := Vector3.ZERO        ## Valonheittimen osuma maassa
var device: MeshInstance3D
var _beam: SpotLight3D
var _lamp: Node3D
var _blink: MeshInstance3D
var _y := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 11
	_plan()
	_y = TerrainMath.ground(center.x, center.z)
	position = Vector3(center.x, _y, center.z)
	_build()
	_build_cover()
	for i in routes.size(): _add_guard(i)


## Aliluokka vaihtaa tässä paikat ja reitit.
func _plan() -> void:
	pass


func _build() -> void:
	_build_fence()
	_build_yard()
	_build_tower()


## Osuuko valonheitin pisteeseen?
func lit(p: Vector3, height: float) -> bool:
	return Vector2(spot.x - p.x, spot.z - p.z).length() < 5.0 and not blocked(position + tower, p, height)


## Seuraava kohta matkalla määränpäähän. Avoimella asemalla kuljetaan suoraan.
func next_point(_g: Dictionary, to: Vector3) -> Vector3:
	return to


## Näkeekö tämä vartija kauas? Aliluokka lyhentää matkaa pimeässä.
func sight_of(_g: Dictionary) -> float:
	return sight


func reset() -> void:
	if device: device.visible = false
	for g in guards:
		var p: Vector2 = routes[g.id][0]
		g.merge({pos = position + Vector3(p.x, 0, p.y), next = 1, state = "kierto", alert = 0.0, seen_at = Vector3.ZERO, timer = 1.0, look = 0.0, yaw = 0.0, speed = 0.0, blind = 0.0,
			health = 1.0, fall = 0.0, aim = 0.0, shot = 0.0, found = false, spotted = true, away = false}, true)
		g.torch.visible = true


# --- Esteet ----------------------------------------------------------------

func _block(x: float, z: float, w: float, d: float, h: float) -> void:
	blocks.append([Rect2(position.x + x - w * 0.5, position.z + z - d * 0.5, w, d), h, TerrainMath.ground(position.x + x, position.z + z)])


## Työntää liikkujan ulos esteistä.
func push_out(p: Vector3, radius := 0.35) -> Vector3:
	for b in blocks:
		var r: Rect2 = b[0].grow(radius)
		if not r.has_point(Vector2(p.x, p.z)): continue
		var gaps := [p.x - r.position.x, r.end.x - p.x, p.z - r.position.y, r.end.y - p.z]
		match gaps.find(gaps.min()):
			0: p.x = r.position.x
			1: p.x = r.end.x
			2: p.z = r.position.y
			3: p.z = r.end.y
	return p


## Onko pisteiden välissä vähintään näin korkea este?
func blocked(a: Vector3, b: Vector3, height: float) -> bool:
	return reach(a, b, height) < 1.0


## Kuinka pitkälle janaa pitkin pääsee ennen estettä, 0..1.
func reach(a: Vector3, b: Vector3, height: float) -> float:
	var best := 1.0
	var from := Vector2(a.x, a.z)
	var d := Vector2(b.x, b.z) - from
	for k in blocks:
		if k[1] < height: continue
		var r: Rect2 = k[0]
		var t0 := 0.0
		var t1 := 1.0
		for axis in 2:
			if absf(d[axis]) < 0.0001:
				if from[axis] < r.position[axis] or from[axis] > r.end[axis]: t0 = 2.0
				continue
			var u: float = (r.position[axis] - from[axis]) / d[axis]
			var v: float = (r.end[axis] - from[axis]) / d[axis]
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
		if t0 <= t1: best = minf(best, t0)
	return best


## Luodin matka esteeseen tai maahan. Aidat, masto ja tornin jalat (korkeus 0) eivät pysäytä.
func ray(from: Vector3, dir: Vector3, length: float) -> float:
	var best := length
	for k in blocks:
		if k[1] <= 0.0: continue
		var r: Rect2 = k[0]
		var box := AABB(Vector3(r.position.x, k[2] - 1.0, r.position.y), Vector3(r.size.x, k[1] + 1.0, r.size.y))
		if box.has_point(from): continue
		var hit: Variant = box.intersects_ray(from, dir)
		if hit != null: best = minf(best, from.distance_to(hit))
	var t := 0.0
	while t < best:
		var p := from + dir * t
		if p.y < TerrainMath.ground(p.x, p.z): return t
		t += 0.5 + t * 0.02
	return best


## Lähin vartija, johon säde osuu ennen matkaa length: {guard, distance, head}. Tyhjä, jos ohi.
func hit_guard(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var best := {}
	var flat := Vector2(dir.x, dir.z)
	for g in guards:
		if g.state == "maassa" or g.away: continue
		var to := Vector2(g.pos.x - from.x, g.pos.z - from.z)
		var t := to.dot(flat) / maxf(flat.length_squared(), 0.0001)
		if t <= 0.0 or t > best.get("distance", length): continue
		if (to - flat * t).length() > 0.27: continue
		var y := from.y + dir.y * t - TerrainMath.ground(g.pos.x, g.pos.z)
		if y < 0.0 or y > 1.80: continue
		best = {guard = g, distance = t, head = y > 1.50}
	return best


# --- Rakennelmat -----------------------------------------------------------

func _build_fence() -> void:
	var post := MeshKit.worn_metal(Color(0.24, 0.25, 0.23), 0.6, 0.5)
	var wire := MeshKit.mat(Color(0.32, 0.33, 0.31), 0.5, 0.6)
	# Portti lännessä, aukot etelässä ja idässä
	var runs := [[Vector2(-28, -22), Vector2(28, -22)], [Vector2(-28, -22), Vector2(-28, -4)], [Vector2(-28, 4), Vector2(-28, 22)],
			[Vector2(-28, 22), Vector2(9, 22)], [Vector2(13, 22), Vector2(28, 22)], [Vector2(28, -22), Vector2(28, -14)], [Vector2(28, -9), Vector2(28, 22)]]
	for r in runs:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var size := (b - a).abs()
		_block((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, maxf(size.x, 0.2), maxf(size.y, 0.2), 0.0)
		var n := maxi(1, roundi(a.distance_to(b) / 3.5))
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			MeshKit.cylinder(self, 0.045, 0.045, 2.3, post, Vector3(p.x, 1.15, p.y), Vector3.ZERO, 7)
		for h in [0.25, 0.6, 0.95, 1.3, 1.65, 2.0, 2.25]:
			MeshKit.rod(self, Vector3(a.x, h, a.y), Vector3(b.x, h, b.y), 0.009, wire)


func _build_yard() -> void:
	var wall := MeshKit.worn_metal(Color(0.27, 0.28, 0.22), 0.85, 0.05)
	var roof := MeshKit.worn_metal(Color(0.16, 0.17, 0.14), 0.8, 0.2)
	var dark := MeshKit.mat(Color(0.03, 0.03, 0.03), 0.9)
	var steel := MeshKit.worn_metal(Color(0.36, 0.36, 0.33), 0.5, 0.6)
	var canvas := MeshKit.camo_mat(1.0)
	var window := MeshKit.glow_mat(Color(1.0, 0.72, 0.38), 1.6)
	# Komentoparakki
	MeshKit.box(self, Vector3(8, 2.9, 6), wall, Vector3(8, 1.45, -8))
	MeshKit.box(self, Vector3(8.6, 0.18, 6.6), roof, Vector3(8, 2.98, -8))
	for z in [-10.95, -4.98]:
		for x in [5.6, 10.4]: MeshKit.box(self, Vector3(1.3, 0.8, 0.06), window, Vector3(x, 1.75, z - 0.03 if z < -8 else z))
		MeshKit.box(self, Vector3(1.0, 2.1, 0.08), dark, Vector3(8, 1.05, z - 0.03 if z < -8 else z))
	_block(8, -8, 8, 6, 2.9)
	# Radioasema: kontti ja sen vieressä masto
	MeshKit.box(self, Vector3(4, 2.5, 2.4), MeshKit.worn_metal(Color(0.20, 0.23, 0.17), 0.7, 0.2), Vector3(16, 1.35, 8))
	for x in range(-9, 10, 2): MeshKit.box(self, Vector3(0.07, 2.3, 0.06), roof, Vector3(16 + x * 0.21, 1.35, 9.22))
	MeshKit.box(self, Vector3(1.1, 0.8, 0.3), steel, Vector3(16, 1.2, 9.32))
	MeshKit.box(self, Vector3(0.16, 0.05, 0.03), MeshKit.glow_mat(Color(0.2, 1.0, 0.3), 3.0), Vector3(15.7, 1.45, 9.48))
	device = MeshKit.box(self, Vector3(0.30, 0.20, 0.10), MeshKit.mat(Color(0.05, 0.05, 0.05), 0.6), Vector3(16.25, 1.25, 9.52))
	MeshKit.sphere(device, 0.018, MeshKit.glow_mat(Color(1.0, 0.1, 0.05), 6.0), Vector3(0.09, 0.05, 0.055))
	_block(16, 8, 4.2, 2.7, 2.6)
	_mast(Vector3(19.4, 0, 8), steel)
	_block(19.4, 8, 0.9, 0.9, 0.0)
	# Teltat
	for z in [-12.0, 12.0]:
		var prism := PrismMesh.new()
		prism.size = Vector3(6.0, 3.0, 8.5)
		MeshKit.add(self, prism, canvas, Vector3(-15, 1.5, z))
		_block(-15, z, 5.0, 8.5, 2.2)
	# Kuorma-auto
	MeshKit.box(self, Vector3(2.4, 0.35, 7.2), dark, Vector3(-2, 0.85, 12))
	MeshKit.box(self, Vector3(2.4, 1.7, 1.9), roof, Vector3(-2, 1.85, 9.4))
	MeshKit.box(self, Vector3(2.1, 0.65, 0.05), MeshKit.mat(Color(0.03, 0.04, 0.05), 0.1, 0.5), Vector3(-2, 2.25, 8.44))
	MeshKit.box(self, Vector3(2.5, 1.9, 4.9), canvas, Vector3(-2, 2.05, 13.1))
	for z in [9.5, 13.2, 14.6]:
		for s in [-1.0, 1.0]: MeshKit.cylinder(self, 0.55, 0.55, 0.35, dark, Vector3(-2 + s * 1.1, 0.55, z), Vector3(0, 0, 90))
	_block(-2, 12, 2.6, 7.3, 2.8)
	# Laatikkopinot ja hiekkasäkit antavat suojaa
	var wood := MeshKit.worn_metal(Color(0.30, 0.25, 0.15), 0.95, 0.0)
	for c in [Vector2(4, 3), Vector2(-4, -14), Vector2(23.5, -6), Vector2(8, 17), Vector2(-8, -6)]:
		MeshKit.box(self, Vector3(1.9, 0.95, 1.2), wood, Vector3(c.x, 0.48, c.y))
		MeshKit.box(self, Vector3(1.0, 0.85, 1.0), wood, Vector3(c.x + 0.3, 1.38, c.y), Vector3(0, 14, 0))
		_block(c.x, c.y, 2.0, 1.3, 1.6)
	var bag := MeshKit.fabric(Color(0.36, 0.33, 0.24), 5.0)
	for c in [Vector2(-21, 7), Vector2(11, 20), Vector2(24, -11.5), Vector2(3, 9)]:
		for row in 3:
			for i in 5 - row % 2:
				MeshKit.capsule(self, 0.17, 0.62, bag, Vector3(c.x + (i - 2 + (row % 2) * 0.5) * 0.56, 0.16 + row * 0.28, c.y), Vector3(0, _rng.randf_range(-6, 6), 90)).scale.z = 1.25
		_block(c.x, c.y, 2.9, 0.5, 0.95)
	for l in [[Vector3(8, 3.0, -4.4), Vector3(8, 2.7, -4.7)], [Vector3(16, 3.0, 10.6), Vector3(16, 2.75, 9.4)], [Vector3(-27, 3.3, -4.6), Vector3(-27.8, 3.2, -4.6)]]:
		var lamp := OmniLight3D.new()
		lamp.position = l[0]
		lamp.omni_range = 13.0
		lamp.light_energy = 1.5
		lamp.light_color = Color(1.0, 0.72, 0.40)
		add_child(lamp)
		MeshKit.sphere(self, 0.12, MeshKit.glow_mat(Color(1.0, 0.76, 0.45), 5.0), l[1])
	MeshKit.cylinder(self, 0.05, 0.05, 3.2, steel, Vector3(-27.8, 1.6, -4.6))


## Ristikkomasto, jonka huipussa vilkkuu punainen valo.
func _mast(at: Vector3, steel: Material) -> void:
	var h := 26.0
	var legs := []
	for i in 3: legs.append(at + Vector3(cos(TAU * i / 3.0), 0, sin(TAU * i / 3.0)) * 0.42)
	for i in 3:
		MeshKit.rod(self, legs[i], legs[i] + Vector3.UP * h, 0.035, steel)
		for k in 13:
			MeshKit.rod(self, legs[i] + Vector3.UP * k * 2.0, legs[(i + 1) % 3] + Vector3.UP * (k + 1) * 2.0, 0.014, steel)
	for y in [15.0, 21.0]: MeshKit.cylinder(self, 0.75, 0.75, 0.22, steel, at + Vector3(-0.75, y, 0), Vector3(0, 0, 90))
	_blink = MeshKit.sphere(self, 0.22, MeshKit.glow_mat(Color(1, 0.06, 0.03), 9.0), at + Vector3.UP * (h + 0.3))


func _build_tower() -> void:
	var wood := MeshKit.worn_metal(Color(0.26, 0.22, 0.15), 0.95, 0.0)
	var h := 6.5
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			MeshKit.rod(self, tower + Vector3(x * 1.5, 0, z * 1.5), tower + Vector3(x * 1.15, h + 2.3, z * 1.15), 0.09, wood)
		MeshKit.rod(self, tower + Vector3(x * 1.45, 0.4, -1.45), tower + Vector3(x * 1.2, h, 1.2), 0.05, wood)
		MeshKit.rod(self, tower + Vector3(-1.45, 0.4, x * 1.45), tower + Vector3(1.2, h, x * 1.2), 0.05, wood)
		MeshKit.box(self, Vector3(0.06, 0.95, 2.4), wood, tower + Vector3(x * 1.2, h + 0.5, 0))
		MeshKit.box(self, Vector3(2.4, 0.95, 0.06), wood, tower + Vector3(0, h + 0.5, x * 1.2))
	MeshKit.box(self, Vector3(2.6, 0.12, 2.6), wood, tower + Vector3(0, h, 0))
	MeshKit.box(self, Vector3(3.1, 0.12, 3.1), MeshKit.worn_metal(Color(0.16, 0.17, 0.14), 0.8, 0.2), tower + Vector3(0, h + 2.35, 0))
	_block(tower.x, tower.z, 3.1, 3.1, 0.0)
	_lamp = Node3D.new()
	_lamp.position = tower + Vector3(0, h + 1.25, 0)
	add_child(_lamp)
	MeshKit.cylinder(_lamp, 0.30, 0.22, 0.5, MeshKit.worn_metal(Color(0.15, 0.15, 0.14), 0.5, 0.6), Vector3(0, 0, -1.1), Vector3(-90, 0, 0))
	MeshKit.cylinder(_lamp, 0.27, 0.27, 0.02, MeshKit.glow_mat(Color(1.0, 0.95, 0.82), 10.0), Vector3(0, 0, -1.36), Vector3(-90, 0, 0))
	_beam = SpotLight3D.new()
	_beam.position.z = -1.4
	_beam.spot_range = 90.0
	_beam.spot_angle = 6.5
	_beam.spot_attenuation = 0.35
	_beam.light_energy = 16.0
	_beam.light_color = Color(1.0, 0.95, 0.84)
	_beam.light_volumetric_fog_energy = 6.0
	_beam.shadow_enabled = true
	_lamp.add_child(_beam)


## Kivet ja olkipaalit maalialueen, aseman ja noutopaikan välissä.
func _build_cover() -> void:
	var stone := MeshKit.worn_metal(Color(0.27, 0.27, 0.25), 1.0, 0.0, 0.5)
	var hay := MeshKit.fabric(Color(0.42, 0.35, 0.18), 1.2)
	var hay_share := 4 if TerrainMath.coast.w < 0.5 else 1000
	# Noutopaikan reunoilla on neljä himmeää vihreää valotikkua
	for q in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14), Vector2(-14, 14)]:
		var y := TerrainMath.ground(pickup.x + q.x, pickup.z + q.y) - position.y
		MeshKit.capsule(self, 0.035, 0.30, MeshKit.glow_mat(Color(0.25, 1.0, 0.35), 5.0), pickup - Vector3(center.x, 0, center.z) + Vector3(q.x, y + 0.18, q.y))
	var spots: Array[Vector2] = []
	for n in 400:
		if spots.size() >= 46: break
		var p := Vector2(_rng.randf_range(30, 225), _rng.randf_range(-185, 75))
		var c := p - Vector2(center.x, center.z)
		if absf(c.x) < clear_half.x and absf(c.y) < clear_half.y: continue
		if p.distance_to(Vector2(pickup.x, pickup.z)) < 24.0 or p.length() < 45.0: continue
		if spots.any(func(q: Vector2) -> bool: return q.distance_to(p) < 11.0): continue
		spots.append(p)
		var y := TerrainMath.ground(p.x, p.y) - position.y
		var at := Vector3(p.x - position.x, y, p.y - position.z)
		if spots.size() % hay_share == 0:
			MeshKit.cylinder(self, 0.78, 0.78, 1.5, hay, at + Vector3(0, 0.72, 0), Vector3(0, 0, 90), 20)
			_block(at.x, at.z, 1.5, 1.45, 1.4)
			continue
		var s := _rng.randf_range(0.9, 2.1)
		var h := s * _rng.randf_range(0.65, 0.95)
		var rock := MeshKit.organic([[-0.3, 0, 0, s * 0.9, s * 0.75], [h * 0.35, _rng.randf_range(-0.1, 0.1), 0, s * 0.95, s * 0.8], [h * 0.75, _rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.15, 0.15), s * 0.62, s * 0.55], [h, 0, 0, s * 0.15, s * 0.15]], 11, 2, 2.6, 0.16)
		MeshKit.add(self, rock, stone, at)
		_block(at.x, at.z, s * 1.7, s * 1.4, h * 0.92)


# --- Vartijat --------------------------------------------------------------

func _add_guard(i: int) -> void:
	var body := Soldier.new()
	add_child(body)
	body.top_level = true
	body.make_guard()
	var torch := SpotLight3D.new()
	torch.spot_range = 24.0
	torch.spot_angle = 24.0
	torch.spot_attenuation = 0.8
	torch.light_energy = 5.0
	torch.light_color = Color(1.0, 0.93, 0.78)
	body.add_child(torch)
	torch.position = Vector3(0.10, 0.25, -0.75)
	torch.rotation_degrees = Vector3(-7, 0, 0)
	var mark := Label3D.new()
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.font = preload("res://fonts/teksti_lihava.woff2")
	mark.font_size = 96
	mark.outline_size = 22
	mark.pixel_size = 0.006
	mark.position.y = 1.35
	body.add_child(mark)
	guards.append({id = i, body = body, torch = torch, mark = mark})


## Valonheitin pyyhkii edestakaisin aseman länsi- ja eteläpuolta.
func step_light(t: float) -> void:
	var a := deg_to_rad(205.0 + 80.0 * sin(t * 0.17))
	var r := 34.0 + 13.0 * sin(t * 0.29 + 1.0)
	spot = position + tower + Vector3(cos(a) * r, 0, -sin(a) * r)
	spot.y = TerrainMath.ground(spot.x, spot.z)
	_blink.visible = fmod(t, 1.6) < 0.8


func view(dt: float) -> void:
	if _lamp: _lamp.look_at(spot, Vector3.UP)
	for g in guards:
		g.body.visible = not g.away
		if g.away: continue
		var b: Soldier = g.body
		b.walk_speed = g.speed
		b.animate_walk(dt)
		if g.state == "maassa":
			_lie_down(g, dt)
			continue
		g.aim = move_toward(g.aim, 1.0 if g.state == "jahti" and g.speed < 1.0 else (0.45 if g.state != "kierto" else 0.15), dt * 3.0)
		b.hold_weapon(g.aim)
		var q := Vector3(g.pos.x, TerrainMath.ground(g.pos.x, g.pos.z) + b.hip_height(), g.pos.z)
		b.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(g.yaw)), q)
		b.look(0.5 * sin(g.look * 1.6) if g.state == "etsii" and g.speed < 0.1 else 0.0)
		g.mark.text = "!" if g.state == "jahti" else ("?" if g.state == "etsii" or g.alert > 0.25 else "")
		g.mark.modulate = Color(1.0, 0.25, 0.15) if g.state == "jahti" else Color(1.0, 0.75, 0.2)


## Kaatunut vartija jää selälleen, ja lamppu sammuu.
func _lie_down(g: Dictionary, dt: float) -> void:
	var b: Soldier = g.body
	var y := TerrainMath.ground(g.pos.x, g.pos.z)
	g.fall = minf(1.0, g.fall + dt * 1.9)
	var k: float = g.fall * g.fall
	b.pose("stand", 1.0 - exp(-dt * 10.0))
	var facing := Basis(Vector3.UP, -deg_to_rad(g.yaw))
	b.transform = Transform3D(facing * Basis(Vector3.RIGHT, PI * 0.5 * k), Vector3(g.pos.x, y + lerpf(Soldier.HIP, 0.17, k), g.pos.z) + facing.z * 0.75 * k)
	b.look(0.35 * k)
	b.drop_weapon(Transform3D(facing * Basis(Vector3.UP, 0.9) * Basis(Vector3.BACK, PI * 0.5), Vector3(g.pos.x, y + 0.05 + 0.8 * (1.0 - k), g.pos.z) + facing.x * 0.65))
	g.torch.visible = false
	g.mark.text = ""
