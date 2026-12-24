class_name GroundTask
extends Node3D
## Maatehtävä laskeutumisen jälkeen: varjo piiloon, laite radioasemaan ja nouto helikopterilla.
## Vartijat näkevät ja kuulevat. Heidät voi väistää kokonaan tai kaataa aseella, jos pelaaja otti sellaisen.

enum Phase { HIDE, SNEAK, LEAVE, DONE }

const WALK := 1.9
const RUN := 4.8
const CROUCH := 1.35
const HIDE_TIME := 2.5
const DEVICE_TIME := 4.0
const LOW_VIEW := 0.42          ## Kyykyssä näkyy vain näin suurelta osalta matkaa
const VIEW_COS := 0.60          ## Näkökentän puolikas noin 53 astetta
const CATCH := 1.5
const AIM_WALK := 1.3
const SHOT_RANGE := 60.0        ## Vartijat ampuvat tätä lähempää, mutta vain aseistettua pelaajaa
const SHOT_DAMAGE := 0.20
const HEAL_WAIT := 5.0          ## Näin pitkään osumatta, ja kunto alkaa palautua (s)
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
var kit: Arsenal                ## Pelaajan ase ja varusteet
var health := 1.0
var hurt := 0.0                 ## Tuore osuma 0..1, punertaa ruudun reunat
var _healthy := 0.0
var _armor := 1.0
var _rng := RandomNumberGenerator.new()
var _speed := 0.0
var _fade := 0.0
var _faded := Callable()
var _tower_alert := 0.0
var _alarm_time := 0.0          ## Viimeisin havainto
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
	base = _make_base()
	add_child(base)
	base.reset()
	base.view(0.0)
	kit = Arsenal.new(self, game.worn())
	add_child(kit)
	kit.reset()
	_armor = 0.55 if "liivi" in kit.gear else 1.0


func _make_base() -> Outpost:
	return Outpost.new()


## Hypyn aikana vartijat kiertävät asemaa, mutta eivät vielä etsi ketään.
func idle(dt: float) -> void:
	time += dt
	base.step_light(time)
	for g in base.guards: if not g.away: _act(g, Vector3.INF, dt)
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
	kit.reset()
	health = 1.0
	hurt = 0.0


## Paikka, jota kompassi ja kartta näyttävät.
func goal() -> Vector3:
	match phase:
		Phase.HIDE: return _chute_at
		Phase.SNEAK: return base.position + base.target
	return base.pickup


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
	if chased(): return "Ammu takaisin suojasta tai juokse näkymättömiin" if kit.armed() else "Shift: juokse karkuun ja katoa näkyvistä"
	if kit.glasses: return "Z: laske kiikari"
	if kit.armed() and fmod(time, 24.0) > 12.0:
		return "Oikea hiiri: tähtää   Vasen hiiri: ammu   R: lataa" + _gear_hint()
	return "WASD: liiku   C: %s   Shift: juokse, mutta se kuuluu   V: kuvakulma   N: pimeänäkö" % ("nouse ylös" if crouched else "kyykky")


func _gear_hint() -> String:
	var t := ""
	if kit.lures > 0: t += "   G: harhautin"
	if kit.smokes > 0: t += "   H: savu"
	if "kiikari" in kit.gear: t += "   Z: kiikari"
	return t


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
	kit.step(dt, c)
	_heal(dt)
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
	var top := CROUCH if crouched else (RUN * (0.88 if _armor < 1.0 else 1.0) if c.run else WALK)
	if kit.aim > 0.3 or kit.glasses: top = minf(top, AIM_WALK)
	_speed = move_toward(_speed, top * move.length(), dt * 12.0)
	j.vel = move.normalized() * _speed
	var before := j.pos
	j.pos = base.push_out(j.pos + j.vel * dt)
	if _heli.visible and _landed(): j.pos = _around_heli(j.pos)
	j.pos.y = TerrainMath.ground(j.pos.x, j.pos.z) + Soldier.HIP
	if dt > 0.0: _speed = minf(_speed, _flat(j.pos, before) / dt + 0.6)
	# Tähdätessä vartalo osoittaa katseen suuntaan, muuten kulkusuuntaan
	var aiming: bool = kit.aim > 0.05 or kit.glasses or (game.first_person and busy == "")
	if move.length() > 0.1 or aiming:
		j.heading = fposmod(j.heading + JumpPhysics.angle_diff(h if aiming else JumpPhysics.heading_of(move), j.heading) * (1.0 - exp(-dt * (22.0 if aiming else 10.0))), 360.0)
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
	_done_using()


## E pohjassa tehty työ valmistui.
func _done_using() -> void:
	if phase == Phase.HIDE:
		_faded = _begin_sneak
		return
	phase = Phase.LEAVE
	base.device.visible = true
	game.sound.play("beep")
	game.sound.radio("laite")
	game.say("Laite kiinni. Siirry noutopaikalle.", Color(0.5, 1.0, 0.45), 3.0)


func _begin_sneak() -> void:
	phase = Phase.SNEAK
	_clear_landing()
	game.sound.radio("kohde")
	game.say("Varjot piilossa", Color(0.5, 1.0, 0.45), 2.5)


## Varjot katoavat näkyvistä, ja muu ryhmä siirtyy odottamaan noutopaikan laidalle.
func _clear_landing() -> void:
	game.hide_chutes()
	game.player.drop_parachute()
	for t in game._team:
		t.body.drop_parachute()
		var at := base.pickup + Vector3(-15.0 - t.slot * 2.2, 0, 7.0 + (t.slot % 2) * 2.5)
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
		if g.state == "maassa" or g.away: continue
		_sense(g, p, noise, dt)
		_find_downed(g)
		if g.state == "jahti" and _hostile(): _shoot(g, p, dt)
		if game.state != game.State.GROUND: return
		_act(g, p, dt)
		danger = maxf(danger, 1.0 if g.state == "jahti" else g.alert)
		if g.state == "jahti" and not _hostile() and _flat(g.pos, p) < CATCH:
			phase = Phase.DONE
			_faded = Callable()
			game.fail_ground()
			return
	# Valonheittimen keila paljastaa, ellei ole suojan takana
	var lit := base.lit(p, Outpost.COVER if crouched else Outpost.WALL)
	_tower_alert = clampf(_tower_alert + (dt * (0.55 if crouched else 1.1) if lit else -dt * 0.4), 0.0, 1.0)
	danger = maxf(danger, _tower_alert)
	if _tower_alert >= 1.0:
		_tower_alert = 0.0
		_raise(p)


## Näkö ja kuulo: epäily kasvaa sitä nopeammin, mitä lähempänä hyppääjä on.
func _sense(g: Dictionary, p: Vector3, noise: float, dt: float) -> void:
	var d := Vector3(p.x - g.pos.x, 0, p.z - g.pos.z)
	var dist := d.length()
	var view := base.sight_of(g) * (LOW_VIEW if crouched else 1.0) * (1.25 if g.state == "jahti" else 1.0)
	var sees := dist < view and d.normalized().dot(JumpPhysics.heading_vec(g.yaw)) > VIEW_COS
	if dist < (1.6 if crouched else 3.5): sees = true
	if sees: sees = not base.blocked(g.pos, p, Outpost.COVER if crouched else Outpost.WALL) and not kit.smoke_between(g.pos, p)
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
	# Saman tulitaistelun aikana hälytys lasketaan vain kerran
	if alarms == 0 or time - _alarm_time > 25.0:
		alarms += 1
		game.sound.play("horn")
		game.sound.urgent("halytys")
		game.say("Sinut havaittiin!", Color(1, 0.3, 0.2), 2.5)
	_alarm_time = time
	for g in base.guards:
		if g.state != "maassa" and not g.away and _flat(g.pos, p) < base.alarm_range:
			g.state = "jahti"
			g.look = 0.0
			g.alert = 1.0
			g.blind = 0.0
			g.seen_at = p


## Ampuvatko vartijat? Aseettoman pelaajan he yrittävät vain ottaa kiinni.
func _hostile() -> bool:
	return kit.armed()


## Kaatunut toveri paljastaa tunkeutujan: koko vartio alkaa etsiä.
func _find_downed(g: Dictionary) -> void:
	for d in base.guards:
		if d.state != "maassa" or d.found or _flat(g.pos, d.pos) > base.sight_of(g) * 0.6: continue
		var to: Vector3 = d.pos - g.pos
		to.y = 0.0
		if to.length() > 2.0 and to.normalized().dot(JumpPhysics.heading_vec(g.yaw)) < VIEW_COS: continue
		if base.blocked(g.pos, d.pos, Outpost.COVER) or kit.smoke_between(g.pos, d.pos): continue
		d.found = true
		if alarms == 0 or time - _alarm_time > 25.0:
			alarms += 1
			game.sound.play("horn")
		_alarm_time = time
		game.say("Kaatunut vartija löytyi!", Color(1, 0.3, 0.2), 2.5)
		for k in base.guards:
			if k.state == "kierto" or k.state == "etsii":
				_search(k, d.pos)
				k.alert = maxf(k.alert, 0.7)


## Laukaus kuuluu: kova ääni hälyttää, vaimennettu saa lähellä olevat tarkistamaan paikan.
func heard(noise: float) -> void:
	var p: Vector3 = game.jumper.pos
	for g in base.guards:
		if g.away or g.state in ["maassa", "jahti"] or _flat(g.pos, p) > noise: continue
		if noise > 60.0:
			_raise(p)
			return
		_search(g, p)
		g.alert = maxf(g.alert, 0.55)


## Harhautin houkuttelee vartijat, jotka eivät vielä jahtaa.
func lure(at: Vector3, distance: float) -> void:
	for g in base.guards:
		if g.state in ["kierto", "etsii"] and _flat(g.pos, at) < distance:
			if g.state == "etsii" and _flat(g.seen_at, at) < 1.0: continue
			_search(g, at)


## Palauttaa true, jos vartija kaatui. Haavoittunut hälyttää muut.
func hurt_guard(g: Dictionary, damage: float) -> bool:
	# Yllätetty vartija ei ehdi suojautua
	g.health -= damage * (1.6 if g.state == "kierto" else 1.0)
	if g.health > 0.0:
		if g.state != "jahti": _raise(game.jumper.pos)
		return false
	g.state = "maassa"
	g.speed = 0.0
	g.alert = 0.0
	game.sound.play("fall")
	return true


## Vartija ampuu, kun näkee pelaajan. Kyykky, liike ja etäisyys vaikeuttavat osumista.
func _shoot(g: Dictionary, p: Vector3, dt: float) -> void:
	var dist := _flat(g.pos, p)
	if g.blind > 0.25 or dist > SHOT_RANGE:
		g.shot = maxf(g.shot, 0.7)
		return
	g.shot -= dt
	if g.shot > 0.0: return
	g.shot = _rng.randf_range(0.8, 1.5)
	var chance := clampf(0.80 - dist / 75.0, 0.12, 0.7) * (0.6 if crouched else 1.0) * (0.55 if _speed > 3.0 else 1.0)
	var hit := _rng.randf() < chance
	var to := p + Vector3.UP * 0.2 + (Vector3.ZERO if hit else Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.2, 1.0), _rng.randf_range(-1, 1)))
	kit.show_enemy_shot(g.body.muzzle(), to)
	game.sound.play("shot_far")
	if hit: _wound(SHOT_DAMAGE)


func _wound(amount: float) -> void:
	health -= amount * _armor
	hurt = 1.0
	_healthy = 0.0
	game.sound.play("hurt")
	if health > 0.0: return
	health = 0.0
	phase = Phase.DONE
	_faded = Callable()
	game.fail_ground(true)


func _heal(dt: float) -> void:
	_healthy += dt
	hurt = maxf(0.0, hurt - dt * 1.4)
	if _healthy > HEAL_WAIT: health = minf(1.0, health + dt * 0.14)


func _act(g: Dictionary, p: Vector3, dt: float) -> void:
	var speed := 0.0
	var to: Vector3 = g.pos
	match g.state:
		"kierto":
			var route: Array = base.routes[g.id]
			if route.size() == 1 and _flat(g.pos, base.position + Vector3(route[0].x, 0, route[0].y)) < 0.6:
				# Paikallaan seisova vartija katselee ympärilleen
				g.yaw = fposmod(g.yaw + cos(time * 0.45 + g.id * 1.7) * 14.0 * dt, 360.0)
				g.speed = 0.0
				return
			var q: Vector2 = route[g.next % route.size()]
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
			# Aseistettua pelaajaa vartija lähestyy varoen ja ampuu matkan päästä
			if _hostile() and g.blind < 0.3 and _flat(g.pos, p) < 26.0: speed = 0.0
			if g.blind > 5.0 or (g.blind > 1.5 and _flat(g.pos, to) < 1.5):
				_search(g, g.seen_at)
				g.alert = 0.7
	var way := base.next_point(g, to) if speed > 0.0 else to
	var d := Vector3(way.x - g.pos.x, 0, way.z - g.pos.z)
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
	if phase == Phase.LEAVE and _heli_time < 0.0 and _flat(game.jumper.pos, base.pickup) < 60.0:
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
			if g.state == "kierto": _search(g, base.pickup)
	_heli.ramp_open = clampf((_heli_time - HELI_TIME) / 2.0 + 0.55, 0.0, 1.0)
	if phase == Phase.LEAVE and _landed():
		var q: Vector3 = _heli.transform.affine_inverse() * game.jumper.pos
		if absf(q.x) < 1.4 and q.z > 5.2 and q.z < 9.6 and _may_board():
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


## Onko kaikki koossa lähtöä varten?
func _may_board() -> bool:
	return true


## Helikopterin paikka: lähestyminen lounaasta, lasku ja lähtö.
func _place_heli() -> void:
	var g := TerrainMath.ground(base.pickup.x, base.pickup.z)
	var left := maxf(0.0, HELI_TIME - _heli_time)
	var gone := maxf(0.0, _leave_time - 0.8)
	var far := left * left * 1.35 + maxf(0.0, left - 14.0) * 12.0
	var up := 1.9 * smoothstep(0.0, 3.0, left) + pow(left, 1.75) * 0.28 + gone * gone * 1.1
	# Peräramppi osoittaa kohti asemaa, josta hyppääjä tulee
	var yaw := deg_to_rad(28.0)
	var nose := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	_heli.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.13 * smoothstep(1.0, 6.0, left) - 0.10 * smoothstep(0.5, 2.5, gone)),
			Vector3(base.pickup.x, g + 0.75 + up, base.pickup.z) - nose * far + nose * gone * gone * 2.0)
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
	kit.view(dt)
	if phase != Phase.HIDE and busy == "": body.hold_weapon(kit.aim, deg_to_rad(game.view_pitch()), game.first_person)
	else: body.sling()
	if busy != "": body.work(time, 1.0)
	body.look(clampf(wrapf(deg_to_rad(JumpPhysics.angle_diff(j.heading, game.view_heading())), -PI, PI), -0.9, 0.9) if _speed < 0.3 else 0.0)
	_stand(body, j)
	_view_team(dt)


func _view_team(dt: float) -> void:
	if phase != Phase.HIDE:
		for t in game._team:
			if t.jumper == null: continue
			t.body.crouch = 1.0
			t.body.walk_speed = 0.0
			t.body.animate_walk(dt)
			t.body.hold_weapon(0.0)
			t.body.look(0.5 * sin(time * 0.5 + t.slot * 2.0))
			_stand(t.body, t.jumper)


func _stand(body: Soldier, j: JumpPhysics.Jumper) -> void:
	body.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(j.heading)), j.pos + Vector3.UP * (body.hip_height() - Soldier.HIP))


## Pisteet: laite 200, näkymättömyys 200, aika 100.
func score() -> Dictionary:
	var done := phase == Phase.DONE and _leave_time >= 0.0
	var device := 200 if base.device and base.device.visible else 0
	var quiet := maxi(0, 200 - alarms * 80 - kit.downed * 10) if done else 0
	var quick := roundi(100.0 * clampf(1.0 - (time - 240.0) / 360.0, 0.0, 1.0)) if done else 0
	return {device = device, quiet = quiet, quick = quick, total = device + quiet + quick, time = time, alarms = alarms, downed = kit.downed, done = done, goal = "laite kiinni"}
