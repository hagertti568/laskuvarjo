class_name TextureKit
## Pintatekstuurit luodaan käynnistyksessä kohinasta, joten kuvatiedostoja ei tarvita.

static var _cache := {}


## Saumaton harmaasävykohina.
static func noise(id: String, type: int, frequency: float, octaves: int, size := 512, invert := false) -> ImageTexture:
	if not _cache.has(id):
		_cache[id] = ImageTexture.create_from_image(_noise_image(type, frequency, octaves, size, invert))
	return _cache[id]


static func _noise_image(type: int, frequency: float, octaves: int, size: int, invert: bool) -> Image:
	var n := FastNoiseLite.new()
	n.seed = 11
	n.noise_type = type
	n.frequency = frequency
	n.fractal_octaves = octaves
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	if type == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var img := n.get_seamless_image(size, size, invert, false, 0.15, true)
	img.generate_mipmaps()
	return img


static func clouds_low() -> ImageTexture:
	return noise("low", FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.010, 4)


static func clouds_puff() -> ImageTexture:
	return noise("puff", FastNoiseLite.TYPE_CELLULAR, 0.022, 4, 512, true)


static func grunge() -> ImageTexture:
	return noise("grunge", FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.020, 6)


## Vaimea lika ja kuluma pintojen väriin: vaihtelu 0.62..1.
static func grime() -> ImageTexture:
	if not _cache.has("grime"):
		var img := _noise_image(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.020, 6, 256, false)
		img.convert(Image.FORMAT_L8)
		var data := img.get_data()
		for i in data.size(): data[i] = 158 + int(data[i] * 0.38)
		_cache.grime = ImageTexture.create_from_image(Image.create_from_data(256, 256, img.has_mipmaps(), Image.FORMAT_L8, data))
	return _cache.grime


## Normaalikartta funktiosta height(x, y), missä x ja y ovat 0..1.
static func _normal(id: String, size: int, strength: float, height: Callable) -> ImageTexture:
	if not _cache.has(id):
		var h := PackedFloat32Array()
		h.resize(size * size)
		for y in size:
			for x in size:
				h[y * size + x] = height.call(float(x) / size, float(y) / size)
		var img := Image.create(size, size, true, Image.FORMAT_RGB8)
		for y in size:
			for x in size:
				var dx := h[y * size + (x + 1) % size] - h[y * size + (x + size - 1) % size]
				var dy := h[((y + 1) % size) * size + x] - h[((y + size - 1) % size) * size + x]
				var n := Vector3(-dx * strength, dy * strength, 1.0).normalized()
				img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
		img.generate_mipmaps()
		_cache[id] = ImageTexture.create_from_image(img)
	return _cache[id]


## Kudottu kangas ja loivat rypyt.
static func weave() -> ImageTexture:
	return _normal("weave", 128, 1.5, func(x: float, y: float) -> float:
		return 0.10 * sin(x * TAU * 32.0) * sin(y * TAU * 32.0) + 0.9 * TerrainMath.vnoise(Vector2(sin(x * TAU), sin(y * TAU + 1.0)) * 1.7 + Vector2(9, 9)))


## Varusteiden nauharivit ja tikkaukset.
static func webbing() -> ImageTexture:
	return _normal("webbing", 128, 1.6, func(x: float, y: float) -> float:
		var row := fposmod(y * 4.0, 1.0)
		var band := smoothstep(0.18, 0.24, row) * (1.0 - smoothstep(0.76, 0.82, row))
		var stitch := 1.0 - 0.8 * float(fposmod(x * 4.0, 1.0) < 0.05) * band
		return band * stitch + 0.10 * sin(y * TAU * 40.0) * sin(x * TAU * 40.0))


## Matkustamon tikattu eristematto.
static func quilt() -> ImageTexture:
	return _normal("quilt", 128, 7.0, func(x: float, y: float) -> float:
		var a := absf(sin((x + y) * PI * 3.0))
		var b := absf(sin((x - y) * PI * 3.0))
		return pow(minf(a, b), 0.45))


## Karhea liukueste ja metallin pienet kolhut.
static func grit() -> ImageTexture:
	return _normal("grit", 128, 1.2, func(x: float, y: float) -> float:
		return TerrainMath.hash2(int(x * 64.0), int(y * 64.0)) * 0.8 + 0.4 * TerrainMath.hash2(int(x * 128.0) + 500, int(y * 128.0)))


## Ohuen varjokankaan laskokset.
static func folds() -> ImageTexture:
	if not _cache.has("folds"):
		var img := _noise_image(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.022, 3, 256, false)
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		img.bump_map_to_normal_map(5.0)
		img.generate_mipmaps()
		_cache.folds = ImageTexture.create_from_image(img)
	return _cache.folds
