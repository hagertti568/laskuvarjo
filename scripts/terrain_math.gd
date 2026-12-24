class_name TerrainMath
## Maaston muoto. Sama laskenta on tiedostossa shaders/noise.gdshaderinc,
## joten fysiikka ja kartta näkevät saman maan kuin näytönohjain.
## Jos muutat toista, muuta myös toinen.

const DZ_HEIGHT := 14.0  ## Maalialueen korkeus merenpinnasta (m)
static var seed_offset := Vector2.ZERO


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


## Korkeus ilman vedenpintaa: alle nollan oleva maa on järveä.
static func raw_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := (fbm(p / 5200.0 + seed_offset, 5) - 0.43) * 560.0
	return lerpf(DZ_HEIGHT, h, smoothstep(350.0, 1300.0, p.length()))


static func ground(x: float, z: float) -> float:
	return maxf(0.0, raw_height(x, z))


## Metsän peitto 0..1. Maalialueella on aukea.
static func forest(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var f := fbm(p / 1400.0 + Vector2(9.3, 9.3) + seed_offset, 3)
	var edge := p.length() + (vnoise(p / 60.0) - 0.5) * 90.0
	return smoothstep(0.40, 0.46, f) * smoothstep(230.0, 330.0, edge) * smoothstep(1.0, 4.0, raw_height(x, z))
