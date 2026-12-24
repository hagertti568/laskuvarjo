class_name TerrainMath
## Maaston muoto. Sama laskenta on tiedostossa shaders/noise.gdshaderinc,
## joten fysiikka ja kartta näkevät saman maan kuin näytönohjain.
## Jos muutat toista, muuta myös toinen.

static var dz := Vector3(14.0, 350.0, 1300.0)   ## Maalialue: pohjan korkeus, tasaisen alueen säde ja säde, jolla maasto on luonnollinen (m)
static var mountain := 0.0         ## 1 = vuoristo
static var seed_offset := Vector2.ZERO
static var coast := Vector4.ZERO   ## Rannikko: suunta sisämaahan (x, z), maalialueen etäisyys rannasta (m), päällä 0/1


static func hash2(x: int, y: int) -> float:
	var n := ((x * 1597334677) & 0xffffffff) ^ ((y * 3812015801) & 0xffffffff)
	n = ((n ^ (n >> 15)) * 2246822519) & 0xffffffff
	n ^= n >> 13
	return float(n >> 8) / 16777216.0


static func vnoise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	var u := f.x * f.x * f.x * (f.x * (f.x * 6.0 - 15.0) + 10.0)
	var v := f.y * f.y * f.y * (f.y * (f.y * 6.0 - 15.0) + 10.0)
	var x := int(i.x)
	var y := int(i.y)
	return lerpf(lerpf(hash2(x, y), hash2(x + 1, y), u), lerpf(hash2(x, y + 1), hash2(x + 1, y + 1), u), v)


static func fbm(p: Vector2, octaves: int) -> float:
	var sum := 0.0
	var amp := 0.5
	for i in octaves:
		sum += amp * vnoise(p)
		p = Vector2(0.8 * p.x + 0.6 * p.y, -0.6 * p.x + 0.8 * p.y) * 2.03 + Vector2(17.1, 17.1)
		amp *= 0.5
	return sum


## Maalialueen korkeus merenpinnasta (m). Merellä pinta on nollassa.
static func dz_height() -> float:
	return maxf(dz.x, 0.0)


## Ottaa tehtävän maaston käyttöön.
static func set_place(m: Dictionary) -> void:
	seed_offset = m.seed
	mountain = 1.0 if m.get("mountain", false) else 0.0
	var clearing: Vector2 = m.get("clearing", Vector2(350.0, 1300.0))
	dz = Vector3(m.get("ground", 14.0), clearing.x, clearing.y)
	coast = Vector4.ZERO
	if m.has("coast"): set_coast(m.coast.inland, m.coast.distance)


## Aavikkorannikko maalialueen vieressä. inland = suunta sisämaahan asteina.
static func set_coast(inland: float, distance: float) -> void:
	var d := JumpPhysics.heading_vec(inland)
	# Rantaviiva mutkittelee, joten mutkan osuus origossa vähennetään etäisyydestä
	coast = Vector4(d.x, d.z, distance - (fbm(seed_offset, 4) - 0.43) * 9000.0, 1.0)


static func _coast_height(p: Vector2) -> float:
	var e := p.x * coast.x + p.y * coast.y + coast.z + (fbm(p / 7000.0 + seed_offset, 4) - 0.43) * 9000.0
	var h := 45.0 * e / (e + 9000.0) if e > 0.0 else maxf(e * 0.007, -60.0)
	h += (fbm(p / 1900.0 + seed_offset + Vector2(5, 5), 4) - 0.46) * 34.0 * smoothstep(-5000.0, 400.0, e)
	var q := p / 2900.0 + (Vector2(vnoise(p / 1500.0), vnoise(p / 1500.0 + Vector2(30, 30))) - Vector2(0.5, 0.5)) * 0.9
	var arm := 1.0 - smoothstep(0.012, 0.075, absf(vnoise(q + seed_offset + Vector2(60, 60)) - 0.5))
	return h - arm * 15.0 * smoothstep(-3500.0, -500.0, e) * (1.0 - smoothstep(2500.0, 7000.0, e))


## Terävät harjanteet, joiden väliin jää syviä laaksoja.
static func _mountain_height(p: Vector2) -> float:
	var q := p / 7200.0 + seed_offset + (Vector2(vnoise(p / 4100.0), vnoise(p / 4100.0 + Vector2(30, 30))) - Vector2(0.5, 0.5)) * 0.35
	var sum := 0.0
	var amp := 0.5
	var w := 1.0
	for i in 7:
		var n := 1.0 - absf(vnoise(q) * 2.0 - 1.0)
		n *= n * w
		sum += n * amp
		w = clampf(n * 1.8, 0.0, 1.0)
		q = Vector2(0.8 * q.x + 0.6 * q.y, -0.6 * q.x + 0.8 * q.y) * 2.03 + Vector2(17.1, 17.1)
		amp *= 0.5
	return sum * 3600.0 - 650.0


## Maaston jyrkkyys (nousu metriä kohti).
static func slope(x: float, z: float) -> float:
	var e := 6.0
	return Vector2(raw_height(x + e, z) - raw_height(x - e, z), raw_height(x, z + e) - raw_height(x, z - e)).length() / (2.0 * e)


## Korkeus ilman vedenpintaa: alle nollan oleva maa on järveä.
static func raw_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h: float
	if mountain > 0.5: h = _mountain_height(p)
	elif coast.w > 0.5: h = _coast_height(p)
	else: h = (fbm(p / 5200.0 + seed_offset, 5) - 0.43) * 560.0
	return lerpf(dz.x, h, smoothstep(dz.y, dz.z, p.length()))


static func ground(x: float, z: float) -> float:
	return maxf(0.0, raw_height(x, z))


## Metsän peitto 0..1. Maalialueella on aukea.
static func forest(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var f := fbm(p / 1400.0 + Vector2(9.3, 9.3) + seed_offset, 3) - coast.w * 0.17
	var edge := p.length() + (vnoise(p / 60.0) - 0.5) * 90.0
	return smoothstep(0.40, 0.46, f) * smoothstep(230.0, 330.0, edge) * _tree_line(raw_height(x, z))


## Puut kasvavat rannan yläpuolella ja vuoristossa puurajan alapuolella.
static func _tree_line(h: float) -> float:
	return smoothstep(1.0, 4.0, h) * (1.0 - mountain * smoothstep(850.0, 1150.0, h))
