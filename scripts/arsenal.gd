class_name Arsenal
extends Node3D
## Pelaajan ase ja käsivarusteet maatehtävässä: tähtäys, laukaukset, lataus, harhauttimet ja savut.

const LURE_TIME := 8.0          ## Harhautin piippaa näin kauan (s)
const LURE_RANGE := 32.0
const CLOUD_TIME := 16.0
const CLOUD_RADIUS := 4.2
const THROW_TIME := 0.9

var task: GroundTask
var item: Dictionary
var gear: Array
var mag := 0
var spare := 0                  ## Patruunoita taskuissa
var aim := 0.0                  ## 0 = piippu alhaalla, 1 = tähtäys
var reloading := 0.0
var glasses := false            ## Kiikari silmillä
var lures := 0
var smokes := 0
var hit_time := 0.0             ## Osumamerkki tähtäimessä
var downed := 0
var _wait := 0.0
var _pressed := false
var _raised := 0.0              # laukauksen jälkeen ase pysyy hetken ylhäällä
var _thrown: Array[Dictionary] = []     # lentävät ja maassa olevat laitteet
var _flash: OmniLight3D
var _spark: MeshInstance3D
var _dust: MeshInstance3D
var _dust_mat: StandardMaterial3D
var _trail: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _beam := {}                 # pelaajan laser
static var _ir: StandardMaterial3D
static var _puff: StandardMaterial3D


func _init(t: GroundTask, o: Dictionary) -> void:
	task = t
	item = Loadout.find(Loadout.WEAPON, o.weapon)
	gear = o.gear


func _ready() -> void:
	_flash = OmniLight3D.new()
	_flash.omni_range = 9.0
	_flash.light_color = Color(1.0, 0.75, 0.4)
	_flash.visible = false
	add_child(_flash)
	_spark = MeshKit.sphere(_flash, 0.045, MeshKit.glow_mat(Color(1.0, 0.7, 0.3), 10.0), Vector3.ZERO)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.45, 0.42, 0.35, 0.0)
	_dust = MeshKit.sphere(self, 1.0, _dust_mat, Vector3.ZERO)
	_dust.visible = false
	_trail = MeshKit.cylinder(self, 0.006, 0.006, 1.0, MeshKit.glow_mat(Color(1.0, 0.8, 0.5), 3.0), Vector3.ZERO, Vector3.ZERO, 5)
	_trail.visible = false


func reset() -> void:
	mag = item.get("mag", 0)
	spare = mag * int(item.get("spare", 0))
	reloading = 0.0
	aim = 0.0
	glasses = false
	lures = 3 if "harhautin" in gear else 0
	smokes = 2 if "savu" in gear else 0
	downed = 0
	_wait = 0.0
	for t in _thrown: t.node.queue_free()
	_thrown.clear()


func armed() -> bool:
	return item.id != "ei"


func automatic() -> bool:
	return item.get("auto", false)


## Kiikaritähtäin tai kiikari: kuva silmistä ja pyöreä näkymä.
func scoped() -> bool:
	return glasses or (item.get("scope", false) and aim > 0.85 and reloading <= 0.0)


## Kuvakulma tähdätessä, 0 = tavallinen.
func zoom() -> float:
	if glasses: return 9.0
	return item.zoom if armed() and aim > 0.5 and reloading <= 0.0 else 0.0


## Kuinka paljon laukaus voi poiketa tähtäyspisteestä (radiaania).
func spread() -> float:
	var s: float = item.get("spread", 0.0)
	return s * lerpf(1.0, 0.6, task.crouched as float) + (1.0 - aim) * 0.035 + task._speed * 0.004


func step(dt: float, c: JumpPhysics.Controls) -> void:
	_wait = maxf(0.0, _wait - dt)
	hit_time = maxf(0.0, hit_time - dt)
	_raised = maxf(0.0, _raised - dt)
	_step_thrown(dt)
	var free := task.busy == "" and not c.run
	if c.aim and glasses: glasses = false
	if reloading > 0.0:
		reloading -= dt
		if reloading <= 0.0:
			var n: int = mini(item.mag - mag, spare)
			mag += n
			spare -= n
			task.game.sound.play("bolt")
	var up := armed() and free and (c.aim or _raised > 0.0) and reloading <= 0.0
	aim = move_toward(aim, 1.0 if up else 0.0, dt * 5.5)
	if not c.fire: _pressed = false
	if not armed() or not free or glasses or not c.fire: return
	if _wait > 0.0 or reloading > 0.0 or (_pressed and not automatic()): return
	_pressed = true
	if mag == 0:
		if not reload():
			_wait = 0.4
			task.game.sound.play("tick")
		return
	_raised = 0.8
	fire()


func reload() -> bool:
	if not armed() or reloading > 0.0 or mag == item.mag or spare == 0: return false
	reloading = item.reload
	task.game.sound.play("bolt")
	return true


func fire() -> void:
	mag -= 1
	_wait = item.rate
	var ray: Array = task.game.aim_ray()
	var from: Vector3 = ray[0]
	var dir: Vector3 = ray[1]
	var s := spread()
	var side := dir.cross(Vector3.UP).normalized()
	dir = (dir + side * _rng.randfn(0.0, 0.5) * s + side.cross(dir) * _rng.randfn(0.0, 0.5) * s).normalized()
	var reach: float = task.base.ray(from, dir, item.range)
	var hit: Dictionary = task.base.hit_guard(from, dir, reach)
	if not hit.is_empty():
		hit_time = 0.18
		if task.hurt_guard(hit.guard, item.damage * (3.0 if hit.head else 1.0)): downed += 1
	task.heard(item.noise)
	task.game.sound.play("shot" if item.noise > 40.0 else "shot_quiet")
	task.game.kick(item.kick * _rng.randf_range(0.8, 1.2), item.kick * _rng.randf_range(-0.3, 0.3))
	_show_shot(task.game.player.muzzle(), from + dir * hit.get("distance", reach), hit.is_empty() and reach < item.range, item.noise > 40.0)
	if mag == 0: reload()


## Suuliekki, valojuova ja pölähdys osumakohdassa.
func _show_shot(from: Vector3, to: Vector3, dust: bool, loud: bool) -> void:
	_flash.position = from
	_flash.light_energy = 5.0 if loud else 0.7
	_spark.scale = Vector3.ONE * (1.0 if loud else 0.35)
	_flash.visible = true
	MeshKit.place_rod(_trail, from.lerp(to, 0.15), to)
	_trail.visible = true
	_dust.visible = dust
	_dust.position = to
	_dust.scale = Vector3.ONE * 0.05
	_dust_mat.albedo_color.a = 0.55


## Ryhmäläisen vaimennettu laukaus.
func show_ally_shot(from: Vector3, to: Vector3) -> void:
	_show_shot(from, to, false, false)


## Infrapunalaser, jonka näkee vain pimeänäkölaitteella. owner = sanakirja, johon säde tallennetaan.
func laser(owner: Dictionary, body: Soldier, base: Outpost, on: bool) -> void:
	if not owner.has("beam"):
		if _ir == null:
			_ir = MeshKit.glow_mat(Color(0.55, 1.0, 0.65), 0.5)
			_ir.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ir.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_ir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_ir.albedo_color = Color(0.10, 0.18, 0.11)
		owner.beam = MeshKit.cylinder(self, 0.0035, 0.0035, 1.0, _ir, Vector3.ZERO, Vector3.ZERO, 5)
		owner.dot = MeshKit.sphere(self, 0.022, MeshKit.glow_mat(Color(0.7, 1.0, 0.8), 2.0), Vector3.ZERO)
	var show := on and body.weapon != null and body.visible
	owner.beam.visible = show
	owner.dot.visible = show
	if not show: return
	var from := body.muzzle()
	var dir := -body.weapon.global_basis.z.normalized()
	var far := base.ray(from, dir, 90.0)
	var hit := base.hit_guard(from, dir, far)
	far = maxf(0.3, hit.get("distance", far) - 0.02)
	MeshKit.place_rod(owner.beam, from, from + dir * far)
	owner.dot.position = from + dir * far
	owner.dot.visible = far < 89.0
	owner.dot.scale = Vector3.ONE * clampf(far / 9.0, 0.5, 4.0)


## Laukaus vartijan aseesta.
func show_enemy_shot(from: Vector3, to: Vector3) -> void:
	_show_shot(from, to, false, true)


# --- Heitettävät -----------------------------------------------------------

func throw(kind: String) -> void:
	if task.busy != "" or (lures if kind == "harhautin" else smokes) <= 0: return
	if kind == "harhautin": lures -= 1
	else: smokes -= 1
	var ray: Array = task.game.aim_ray()
	var flat := Vector3(ray[1].x, 0, ray[1].z).normalized()
	# Katseen korkeus säätää matkaa: ylemmäs katsoen laite lentää kauemmas
	var far := clampf(17.0 + rad_to_deg(asin(ray[1].y)) * 0.7, 5.0, 30.0)
	var from: Vector3 = task.game.jumper.pos + Vector3.UP * 0.5
	var to := from + flat * minf(far, maxf(1.0, task.base.ray(from + Vector3.UP * 1.0, flat, far) - 0.5))
	to.y = TerrainMath.ground(to.x, to.z) + 0.04
	var node := Node3D.new()
	add_child(node)
	MeshKit.cylinder(node, 0.035, 0.035, 0.12, MeshKit.mat(Color(0.10, 0.12, 0.08), 0.6), Vector3.ZERO, Vector3(90, 0, 0))
	if kind == "harhautin": MeshKit.sphere(node, 0.022, MeshKit.glow_mat(Color(1.0, 0.15, 0.05), 8.0), Vector3(0, 0.035, 0))
	_thrown.append({kind = kind, from = from, to = to, age = 0.0, node = node, beep = 0.0, cloud = null})
	task.game.sound.play("step")


func _step_thrown(dt: float) -> void:
	for t in _thrown.duplicate():
		t.age += dt
		var k := minf(1.0, t.age / THROW_TIME)
		t.node.position = t.from.lerp(t.to, k) + Vector3.UP * sin(k * PI) * 3.0
		t.node.rotation.x = (1.0 - k) * 9.0
		if k < 1.0: continue
		var on: float = t.age - THROW_TIME
		if t.kind == "harhautin":
			t.beep -= dt
			if t.beep <= 0.0 and on < LURE_TIME:
				t.beep = 1.1
				task.game.sound.play("beep")
				task.lure(t.to, LURE_RANGE)
			if on > LURE_TIME + 4.0: _remove(t)
		else:
			if t.cloud == null:
				t.cloud = _cloud()
				t.node.add_child(t.cloud)
				task.game.sound.play("collapse")
			t.cloud.emitting = on < CLOUD_TIME - 5.0
			if on > CLOUD_TIME + 3.0: _remove(t)


func _remove(t: Dictionary) -> void:
	t.node.queue_free()
	_thrown.erase(t)


## Onko savua pisteiden välissä?
func smoke_between(a: Vector3, b: Vector3) -> bool:
	for t in _thrown:
		var on: float = t.age - THROW_TIME
		if t.kind != "savu" or on < 1.0 or on > CLOUD_TIME: continue
		var p := Vector2(t.to.x, t.to.z)
		if Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p) < CLOUD_RADIUS: return true
	return false


func _cloud() -> GPUParticles3D:
	if _puff == null:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0.55))
		ramp.set_color(1, Color(1, 1, 1, 0.0))
		var tex := GradientTexture2D.new()
		tex.gradient = ramp
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		_puff = StandardMaterial3D.new()
		_puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_puff.billboard_keep_scale = true
		_puff.albedo_texture = tex
		_puff.albedo_color = Color(0.42, 0.43, 0.44)
		_puff.vertex_color_use_as_albedo = true
		_puff.proximity_fade_enabled = true
		_puff.proximity_fade_distance = 0.8
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.4
	m.direction = Vector3.UP
	m.spread = 85.0
	m.initial_velocity_min = 1.2
	m.initial_velocity_max = 2.8
	m.damping_min = 0.7
	m.damping_max = 1.1
	m.gravity = Vector3(0.15, 0.10, 0)
	m.scale_min = 0.7
	m.scale_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(0.4, 0.9))
	grow.add_point(Vector2(1, 1))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	m.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.6, Color(1, 1, 1, 0.75))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	m.color_ramp = fade_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(4.2, 4.2)
	quad.material = _puff
	var p := GPUParticles3D.new()
	p.amount = 44
	p.lifetime = 6.0
	p.process_material = m
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(Vector3(-10, -3, -10), Vector3(20, 12, 20))
	return p


# --- Kuva ------------------------------------------------------------------

func view(dt: float) -> void:
	laser(_beam, task.game.player, task.base, task.game._nvg and task.busy == "" and task.phase != GroundTask.Phase.HIDE and not scoped())
	if _wait < item.get("rate", 1.0) - 0.05 or _flash.light_energy <= 0.0:
		_flash.visible = false
		_trail.visible = false
	else: _flash.visible = true
	_flash.light_energy = move_toward(_flash.light_energy, 0.0, dt * 90.0)
	if _dust.visible:
		_dust.scale += Vector3.ONE * dt * 0.9
		_dust_mat.albedo_color.a -= dt * 1.4
		if _dust_mat.albedo_color.a <= 0.0: _dust.visible = false
