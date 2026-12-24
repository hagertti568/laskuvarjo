class_name GroundTask
extends Node3D
## Maatehtävä laskeutumisen jälkeen: varjo piiloon, laite radioasemaan ja nouto helikopterilla.
## Ei ampumista: vartijat näkevät ja kuulevat, ja heidät pitää väistää.

enum Phase { HIDE, SNEAK, LEAVE, DONE }

const WALK := 1.9
const RUN := 4.8
const CROUCH := 1.35
const HIDE_TIME := 2.5
const DEVICE_TIME := 4.0
const VIEW := 40.0              ## Kuinka kauas vartija näkee seisovan hyppääjän (m)
const LOW_VIEW := 0.42          ## Kyykyssä näkyy vain näin suurelta osalta matkaa
const VIEW_COS := 0.60          ## Näkökentän puolikas noin 53 astetta
const CATCH := 1.5
const HELI_TIME := 24.0         ## Helikopterin lento noutopaikalle (s)
const MAX_DISTANCE := 700.0     ## Tätä kauempana maalista tehtävää ei enää ehdi

var game: Node3D
var phase := Phase.HIDE
var crouched := false
var progress := 0.0             ## Käynnissä oleva tekeminen 0..1
var busy := ""
var danger := 0.0               ## Suurin vartijan epäily 0..1
var alarms := 0
var time := 0.0
var base: Outpost
var _speed := 0.0
var _fade := 0.0
var _faded := Callable()
var _tower_alert := 0.0
var _heli: Helicopter
var _light: SpotLight3D         ## Helikopterin laskeutumisvalo
var _heli_time := -1.0          ## Alle nollan: helikopteria ei ole vielä kutsuttu
var _leave_time := -1.0
var _step_wait := 0.0
var _start := Vector3.ZERO
var _chute_at := Vector3.ZERO


## Voiko tehtävä alkaa tästä laskeutumisesta?
static func possible(m: Dictionary, r: Dictionary) -> bool:
	return m.get("task", false) and not r.dead and r.surface != "vesi" and r.dist < MAX_DISTANCE


func _init(g: Node3D) -> void:
	game = g


func _ready() -> void:
	base = Outpost.new()
	add_child(base)
	base.reset()
	base.view(0.0)


## Hypyn aikana vartijat kiertävät asemaa, mutta eivät vielä etsi ketään.
func idle(dt: float) -> void:
	time += dt
	base.step_light(time)
	for g in base.guards: _act(g, Vector3.INF, dt)
	base.view(dt)


func begin() -> void:
	_heli = game.pickup_helicopter()
	_light = SpotLight3D.new()
	_light.spot_range = 60.0
	_light.spot_angle = 38.0
	_light.spot_attenuation = 0.5
	_light.light_energy = 7.0
	_light.light_color = Color(0.92, 0.96, 1.0)
	add_child(_light)
	game.jumper.pos.y = TerrainMath.ground(game.jumper.pos.x, game.jumper.pos.z) + Soldier.HIP
	_start = game.jumper.pos
	_chute_at = _start - JumpPhysics.heading_vec(game.jumper.heading) * 2.0
	_reset(Phase.HIDE)
	game.sound.radio("piilota")


## Uusi yritys kiinnijäämisen jälkeen: varjo on jo piilossa.
func retry() -> void:
	_reset(Phase.SNEAK)
	_clear_landing()


func _reset(p: Phase) -> void:
	phase = p
	crouched = false
	progress = 0.0
	busy = ""
	danger = 0.0
	alarms = 0
	time = 0.0
	_tower_alert = 0.0
	_heli_time = -1.0
	_leave_time = -1.0
	_speed = 0.0
	_heli.visible = false
	_light.visible = false
	game.jumper.pos = _start
	game.jumper.vel = Vector3.ZERO
	base.reset()


## Paikka, jota kompassi ja kartta näyttävät.
func goal() -> Vector3:
	match phase:
		Phase.HIDE: return _chute_at
		Phase.SNEAK: return base.position + Outpost.TARGET
	return Outpost.PICKUP


func title() -> String:
	match phase:
		Phase.HIDE: return "Piilota laskuvarjo"
		Phase.SNEAK: return "Hiivi radioasemalle ja kiinnitä paikannuslaite"
	if _heli_time < 0.0: return "Siirry noutopaikalle"
	return "Juokse helikopterin rampille" if _landed() else "Odota helikopteria noutopaikalla"


func hint() -> String:
	if phase == Phase.DONE: return ""
	var near := _flat(game.jumper.pos, goal()) < _use_range()
	if phase == Phase.HIDE and near: return "Pidä E pohjassa: piilota varjo"
	if phase == Phase.SNEAK and near: return "Pidä E pohjassa: kiinnitä laite"
	if chased(): return "Shift: juokse karkuun ja katoa näkyvistä"
	return "WASD: liiku   C: %s   Shift: juokse, mutta se kuuluu   V: kuvakulma   N: pimeänäkö" % ("nouse ylös" if crouched else "kyykky")


func chased() -> bool:
	return base.guards.any(func(g: Dictionary) -> bool: return g.state == "jahti")


## Moottorin voimakkuus äänille.
func engine() -> float:
	return clampf(1.0 - game.cam.position.distance_to(_heli.position) / 420.0, 0.0, 1.0) * 0.8 if _heli.visible else 0.0


func leaving() -> bool:
	return phase == Phase.DONE and _leave_time >= 0.0 and not game.player.visible


func helicopter_position() -> Vector3:
	return _heli.position


func fade() -> float:
	return _fade


func _use_range() -> float:
	return 4.0 if phase == Phase.HIDE else 1.7


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Kulku -----------------------------------------------------------------

func step(dt: float, c: JumpPhysics.Controls) -> void:
	time += dt
	if _faded.is_valid():
		_fade = minf(1.0, _fade + dt * 2.2)
		if _fade >= 1.0:
			var done := _faded
			_faded = Callable()
			done.call()
		return
	_fade = maxf(0.0, _fade - dt * 1.6)
	if phase == Phase.DONE:
		_step_heli(dt)
		return
	_move(dt, c)
	_use(dt, c)
	_step_guards(dt)
	if game.state != game.State.GROUND: return
	_step_heli(dt)


func _move(dt: float, c: JumpPhysics.Controls) -> void:
	var j: JumpPhysics.Jumper = game.jumper
	var h: float = game.view_heading()
	var move := JumpPhysics.heading_vec(h) * c.fwd + JumpPhysics.heading_vec(h + 90.0) * c.turn
	if move.length() > 1.0: move = move.normalized()
	if busy != "": move = Vector3.ZERO
	if c.run and move.length() > 0.1: crouched = false
	var top := CROUCH if crouched else (RUN if c.run else WALK)
	_speed = move_toward(_speed, top * move.length(), dt * 12.0)
	j.vel = move.normalized() * _speed
	var before := j.pos
	j.pos = base.push_out(j.pos + j.vel * dt)
	if _heli.visible and _landed(): j.pos = _around_heli(j.pos)
	j.pos.y = TerrainMath.ground(j.pos.x, j.pos.z) + Soldier.HIP
	if dt > 0.0: _speed = minf(_speed, _flat(j.pos, before) / dt + 0.6)
	if move.length() > 0.1:
		j.heading = fposmod(j.heading + JumpPhysics.angle_diff(JumpPhysics.heading_of(move), j.heading) * (1.0 - exp(-dt * 10.0)), 360.0)
	_step_wait -= dt * _speed
	if _step_wait < 0.0 and _speed > 0.4:
		_step_wait = 1.5 if c.run else 0.95
		game.sound.play("step_run" if _speed > 3.0 else "step")


## E pohjassa: tekeminen etenee, ja keskeytys nollaa sen.
func _use(dt: float, c: JumpPhysics.Controls) -> void:
	var can := phase in [Phase.HIDE, Phase.SNEAK] and _flat(game.jumper.pos, goal()) < _use_range()
	if not can or not c.use:
		busy = ""
		progress = 0.0
		return
	busy = "Piilotetaan varjoa" if phase == Phase.HIDE else "Kiinnitetään laitetta"
	var d: Vector3 = goal() - game.jumper.pos
	if phase == Phase.SNEAK: d = Vector3(0, 0, -1)
	game.jumper.heading = fposmod(game.jumper.heading + JumpPhysics.angle_diff(JumpPhysics.heading_of(d), game.jumper.heading) * (1.0 - exp(-dt * 8.0)), 360.0)
	progress += dt / (HIDE_TIME if phase == Phase.HIDE else DEVICE_TIME)
	if progress < 1.0: return
	progress = 0.0
	busy = ""
	if phase == Phase.HIDE:
		_faded = func() -> void:
			phase = Phase.SNEAK
			_clear_landing()
			game.sound.radio("kohde")
			game.say("Varjot piilossa", Color(0.5, 1.0, 0.45), 2.5)
	else:
		phase = Phase.LEAVE
		base.device.visible = true
		game.sound.play("beep")
		game.sound.radio("laite")
		game.say("Laite kiinni. Siirry noutopaikalle.", Color(0.5, 1.0, 0.45), 3.0)


## Varjot katoavat näkyvistä, ja muu ryhmä siirtyy odottamaan noutopaikan laidalle.
func _clear_landing() -> void:
	game.hide_chutes()
	game.player.drop_parachute()
	for t in game._team:
		t.body.drop_parachute()
		var at := Outpost.PICKUP + Vector3(-15.0 - t.slot * 2.2, 0, 7.0 + (t.slot % 2) * 2.5)
		if t.jumper == null: continue
		t.jumper.pos = at + Vector3.UP * (TerrainMath.ground(at.x, at.z) + Soldier.HIP)
		t.jumper.heading = 80.0 + t.slot * 70.0


# --- Vartijat --------------------------------------------------------------

func _step_guards(dt: float) -> void:
	base.step_light(time)
	var p: Vector3 = game.jumper.pos
	var noise := 0.0
	if _speed > 0.5: noise = 2.5 if crouched else (24.0 if _speed > 3.0 else 8.0)
	danger = 0.0
	for g in base.guards:
		_sense(g, p, noise, dt)
		_act(g, p, dt)
		danger = maxf(danger, 1.0 if g.state == "jahti" else g.alert)
		if g.state == "jahti" and _flat(g.pos, p) < CATCH:
			phase = Phase.DONE
			_faded = Callable()
			game.fail_ground()
			return
	# Valonheittimen keila paljastaa, ellei ole suojan takana
	var lit := _flat(base.spot, p) < 5.0 and not base.blocked(base.position + Outpost.TOWER, p, Outpost.COVER if crouched else Outpost.WALL)
	_tower_alert = clampf(_tower_alert + (dt * (0.55 if crouched else 1.1) if lit else -dt * 0.4), 0.0, 1.0)
	danger = maxf(danger, _tower_alert)
	if _tower_alert >= 1.0:
		_tower_alert = 0.0
		_raise(p)


## Näkö ja kuulo: epäily kasvaa sitä nopeammin, mitä lähempänä hyppääjä on.
func _sense(g: Dictionary, p: Vector3, noise: float, dt: float) -> void:
	var d := Vector3(p.x - g.pos.x, 0, p.z - g.pos.z)
	var dist := d.length()
	var view := VIEW * (LOW_VIEW if crouched else 1.0) * (1.25 if g.state == "jahti" else 1.0)
	var sees := dist < view and d.normalized().dot(JumpPhysics.heading_vec(g.yaw)) > VIEW_COS
	if dist < (1.6 if crouched else 3.5): sees = true
	if sees: sees = not base.blocked(g.pos, p, Outpost.COVER if crouched else Outpost.WALL)
	if sees:
		g.alert = minf(1.0, g.alert + dt * (0.22 + 1.9 * pow(1.0 - minf(dist / view, 1.0), 1.5)))
		g.seen_at = p
		g.blind = 0.0
	else:
		g.blind += dt
		g.alert = maxf(0.0, g.alert - dt * 0.14)
	if dist < noise and g.state != "jahti":
		_search(g, p)
		g.alert = maxf(g.alert, 0.45)
	if g.alert >= 1.0 and g.state != "jahti": _raise(p)
	elif g.alert > 0.45 and g.state == "kierto": _search(g, p)


func _search(g: Dictionary, at: Vector3) -> void:
	if g.state != "etsii": g.timer = 0.7
	g.state = "etsii"
	g.look = 0.0
	g.blind = 0.0
	g.seen_at = at


## Hälytys: lähellä olevat vartijat lähtevät perään.
func _raise(p: Vector3) -> void:
	alarms += 1
	game.sound.play("horn")
	game.sound.urgent("halytys")
	game.say("Sinut havaittiin!", Color(1, 0.3, 0.2), 2.5)
	for g in base.guards:
		if _flat(g.pos, p) < 75.0:
			g.state = "jahti"
			g.look = 0.0
			g.alert = 1.0
			g.blind = 0.0
			g.seen_at = p


func _act(g: Dictionary, p: Vector3, dt: float) -> void:
	var speed := 0.0
	var to: Vector3 = g.pos
	match g.state:
		"kierto":
			var route: Array = Outpost.ROUTES[g.id]
			var q: Vector2 = route[g.next]
			to = base.position + Vector3(q.x, 0, q.y)
			g.timer -= dt
			if _flat(g.pos, to) < 0.5:
				g.next = (g.next + 1) % route.size()
				g.timer = 3.0
			speed = 0.0 if g.timer > 0.0 else 1.1
		"etsii":
			# Epäilys: pysähdys, kävely paikalle, katselu ympäri ja paluu kierrokselle
			to = g.seen_at
			g.timer -= dt
			if g.look > 0.0 or _flat(g.pos, to) < 1.5:
				g.look += dt
				g.yaw = fposmod(g.yaw + sin(g.look * 1.1) * 75.0 * dt, 360.0)
			elif g.timer < 0.0: speed = 1.9
			if g.look > 7.0 or g.blind > 45.0:
				g.state = "kierto"
				g.look = 0.0
				g.timer = 0.0
		"jahti":
			if g.blind < 1.2: g.seen_at = p
			to = g.seen_at
			speed = 4.25
			if g.blind > 5.0 or (g.blind > 1.5 and _flat(g.pos, to) < 1.5):
				_search(g, g.seen_at)
				g.alert = 0.7
	var d := Vector3(to.x - g.pos.x, 0, to.z - g.pos.z)
	if d.length() > 0.3 and g.look <= 0.0:
		var turn := JumpPhysics.angle_diff(JumpPhysics.heading_of(d), g.yaw)
		g.yaw = fposmod(g.yaw + clampf(turn, -200.0 * dt, 200.0 * dt), 360.0)
		if absf(turn) > 70.0: speed *= 0.3
	speed = minf(speed, d.length() / maxf(dt, 0.001))
	g.speed = speed
	if speed <= 0.0: return
	var step_to: Vector3 = g.pos + JumpPhysics.heading_vec(g.yaw) * speed * dt
	var free := base.push_out(step_to, 0.4)
	if free != step_to and d.length() > 0.8:
		# Este edessä: kierretään se sivulta sen sijaan, että painettaisiin päin
		var side := Vector3(-d.z, 0, d.x).normalized() * (1.0 if (int(g.id) + int(time / 4.0)) % 2 == 0 else -1.0)
		free = base.push_out(free + side * speed * dt, 0.4)
	g.pos = free


# --- Nouto -----------------------------------------------------------------

func _landed() -> bool:
	return _heli_time >= HELI_TIME


func _step_heli(dt: float) -> void:
	if phase == Phase.LEAVE and _heli_time < 0.0 and _flat(game.jumper.pos, Outpost.PICKUP) < 60.0:
		_heli_time = 0.0
		_heli.visible = true
		game.sound.rotor = true
		game.sound.radio("nouto")
		game.say("Helikopteri tulossa", Color(0.5, 1.0, 0.45), 2.5)
	if _heli_time < 0.0: return
	var was := _heli_time
	_heli_time += dt
	if was < HELI_TIME - 8.0 and _heli_time >= HELI_TIME - 8.0:
		# Roottorin ääni houkuttelee vartijat tarkistamaan noutopaikan
		for g in base.guards:
			if g.state == "kierto": _search(g, Outpost.PICKUP)
	_heli.ramp_open = clampf((_heli_time - HELI_TIME) / 2.0 + 0.55, 0.0, 1.0)
	if phase == Phase.LEAVE and _landed():
		var q: Vector3 = _heli.transform.affine_inverse() * game.jumper.pos
		if absf(q.x) < 1.4 and q.z > 5.2 and q.z < 9.6:
			phase = Phase.DONE
			_leave_time = 0.0
			game.sound.play("tick")
			game.sound.radio("kyydissa")
			_faded = func() -> void:
				game.player.visible = false
				_leave_time = 0.0
				for t in game._team: t.body.visible = false
	if phase == Phase.DONE and _leave_time >= 0.0:
		_leave_time += dt
		if _leave_time > 6.0: game.finish_ground()


## Helikopterin paikka: lähestyminen lounaasta, lasku ja lähtö.
func _place_heli() -> void:
	var g := TerrainMath.ground(Outpost.PICKUP.x, Outpost.PICKUP.z)
	var left := maxf(0.0, HELI_TIME - _heli_time)
	var gone := maxf(0.0, _leave_time - 0.8)
	var far := left * left * 1.35 + maxf(0.0, left - 14.0) * 12.0
	var up := 1.9 * smoothstep(0.0, 3.0, left) + pow(left, 1.75) * 0.28 + gone * gone * 1.1
	# Peräramppi osoittaa kohti asemaa, josta hyppääjä tulee
	var yaw := deg_to_rad(28.0)
	var nose := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	_heli.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.13 * smoothstep(1.0, 6.0, left) - 0.10 * smoothstep(0.5, 2.5, gone)),
			Vector3(Outpost.PICKUP.x, g + 0.75 + up, Outpost.PICKUP.z) - nose * far + nose * gone * gone * 2.0)
	_light.visible = true
	_light.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -1.05), _heli.transform * Vector3(0, -0.2, -8.6))


func _around_heli(p: Vector3) -> Vector3:
	var q := _heli.transform.affine_inverse() * p
	if absf(q.x) < 2.3 and q.z > -10.0 and q.z < 5.0:
		if absf(q.x) > 1.6: q.x = 2.3 * signf(q.x)
		else: q.z = 5.0
		return _heli.transform * q
	return p


# --- Kuva ------------------------------------------------------------------

func view(dt: float) -> void:
	base.view(dt)
	if _heli.visible: _place_heli()
	var j: JumpPhysics.Jumper = game.jumper
	var body: Soldier = game.player
	body.crouch = move_toward(body.crouch, 1.0 if crouched or busy != "" else 0.0, dt * 4.5)
	body.walk_speed = 0.0 if phase == Phase.DONE else _speed
	body.animate_walk(dt)
	if busy != "": body.work(time, 1.0)
	body.look(clampf(wrapf(deg_to_rad(JumpPhysics.angle_diff(j.heading, game.view_heading())), -PI, PI), -0.9, 0.9) if _speed < 0.3 else 0.0)
	_stand(body, j)
	if phase != Phase.HIDE:
		for t in game._team:
			if t.jumper == null: continue
			t.body.crouch = 1.0
			t.body.walk_speed = 0.0
			t.body.animate_walk(dt)
			t.body.look(0.5 * sin(time * 0.5 + t.slot * 2.0))
			_stand(t.body, t.jumper)


func _stand(body: Soldier, j: JumpPhysics.Jumper) -> void:
	body.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(j.heading)), j.pos + Vector3.UP * (body.hip_height() - Soldier.HIP))


## Pisteet: laite 200, näkymättömyys 200, aika 100.
func score() -> Dictionary:
	var done := phase == Phase.DONE and _leave_time >= 0.0
	var device := 200 if base.device.visible else 0
	var quiet := maxi(0, 200 - alarms * 80) if done else 0
	var quick := roundi(100.0 * clampf(1.0 - (time - 240.0) / 360.0, 0.0, 1.0)) if done else 0
	return {device = device, quiet = quiet, quick = quick, total = device + quiet + quick, time = time, alarms = alarms, done = done}
