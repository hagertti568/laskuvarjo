class_name Rescue
extends GroundTask
## Panttivangin pelastus pimeässä: ryhmä kulkee pelaajan jäljessä, huoneet tutkitaan yksi kerrallaan,
## ja vanki saatetaan helikopterille. Kuva on ensimmäisestä persoonasta, V vaihtaa sen.

enum Stage { APPROACH, SEARCH, FOUND, ESCORT }

const OPEN_TIME := 0.5
const PICK_TIME := 2.4          ## Lukitun oven tiirikointi
const POWER_TIME := 1.5
const FREE_TIME := 3.0
const GAP := 1.55               ## Jonossa kulkevien väli (m)
const TEAM_RANGE := 28.0
const TRUCK_TIME := 9.0

var stage := Stage.APPROACH
var waiting := false            ## Ryhmä odottaa paikallaan
var hostage: Soldier
var _site: Compound
var _trail: Array[Vector3] = [] ## Pelaajan jäljet, joita ryhmä seuraa ovien läpi
var _mates: Array[Dictionary] = []
var _captive := {}
var _engage := 0.0              ## Ryhmä saa ampua, kun pelaaja on avannut tulen tai ryhmä on havaittu
var _truck_time := -1.0
var _using := {}                ## Mitä E tekee juuri nyt
var _reached := false


func _make_base() -> Outpost:
	_site = Compound.new()
	return _site


func _ready() -> void:
	super()
	_armor *= 0.7       # huoneissa ammutaan läheltä, joten osumat ovat lievempiä
	hostage = Soldier.new()
	add_child(hostage)
	hostage.top_level = true
	hostage.make_captive()
	hostage.visible = false
	game.world.keep_bare(Rect2(base.position.x - 10.2, base.position.z - 14.2, 20.4, 12.8))


func begin() -> void:
	super()
	game.first_person = true
	game._nvg = true


func _reset(p: Phase) -> void:
	# Uusi yritys alkaa sivuportilta, jos ryhmä ehti jo muurin sisään
	if _reached: _start = _on_ground(base.position + Vector3(-30, 0, -10.5))
	super(p)
	stage = Stage.APPROACH
	waiting = false
	_engage = 0.0
	_truck_time = -1.0
	hostage.visible = true
	var c: Vector2 = Compound.CELLS[_site.cell]
	_captive = {pos = _on_ground(base.position + Vector3(c.x - 2.0, 0, c.y - 1.0)), yaw = 140.0, speed = 0.0}
	_trail.clear()
	_mates.clear()
	var back := -JumpPhysics.heading_vec(game.jumper.heading)
	for i in 12: _trail.append(_start + back * (11 - i) * 0.4)
	for i in 2: _mates.append({body = game._team[i].body, pos = _on_ground(_start + back * GAP * (i + 1)), yaw = game.jumper.heading, speed = 0.0, aim = 0.0, shot = 0.0, target = {}})


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, TerrainMath.ground(p.x, p.z) + Soldier.HIP, p.z)


func _clear_landing() -> void:
	super()
	# Kaksi seuraa pelaajaa, kolmas varmistaa noutopaikan
	for i in 2: game._team[i].jumper = null


func _begin_sneak() -> void:
	super()
	game.sound.clear_radio()
	game.sound.radio("perassa")


# --- Tavoitteet ------------------------------------------------------------

func goal() -> Vector3:
	match phase:
		Phase.HIDE: return _chute_at
		Phase.SNEAK:
			if stage == Stage.APPROACH: return base.position + base.target
			if stage == Stage.FOUND: return _captive.pos
			return _site.next_room(game.jumper.pos) if _site.indoors(game.jumper.pos) else base.position + Vector3(-10.0, 0, -7.4)
	return base.pickup


func title() -> String:
	match phase:
		Phase.HIDE: return "Piilota laskuvarjo"
		Phase.SNEAK:
			match stage:
				Stage.APPROACH: return "Hiivi muurin sivuportille"
				Stage.SEARCH: return "Etsi panttivanki huone kerrallaan"
			return "Vapauta panttivanki"
	if _truck_time >= 0.0 and not _landed(): return "Puolusta noutopaikkaa"
	if _heli_time < 0.0: return "Saata panttivanki noutopaikalle"
	return "Panttivanki ja ryhmä kyytiin" if _landed() else "Odota helikopteria"


func hint() -> String:
	if phase == Phase.DONE: return ""
	var u := _usable()
	if not u.is_empty(): return "Pidä E pohjassa: " + str(u.text)
	if chased(): return "Ammu suojasta. Ryhmä ampuu mukana."
	if phase == Phase.LEAVE and _landed() and not _may_board(): return "Odota, että panttivanki ehtii mukaan"
	if kit.glasses: return "Z: laske kiikari"
	if fmod(time, 26.0) > 13.0: return "Q: ryhmä %s   Oikea hiiri: tähtää   Vasen hiiri: ammu   R: lataa" % ("seuraa" if waiting else "odottaa") + _gear_hint()
	return "WASD: liiku   C: %s   N: pimeänäkö   Q: ryhmä %s" % ["nouse ylös" if crouched else "kyykky", "seuraa" if waiting else "odottaa"] + _gear_hint()


func toggle_wait() -> void:
	if phase == Phase.HIDE or phase == Phase.DONE: return
	waiting = not waiting
	game.sound.radio("odotamme" if waiting else "seuraamme")
	if not waiting: _trail.append(game.jumper.pos)


# --- Tekeminen -------------------------------------------------------------

## Mitä E tekisi tässä kohdassa: {id, text, time, busy, at}
func _usable() -> Dictionary:
	var p: Vector3 = game.jumper.pos
	if phase == Phase.HIDE:
		return {id = "varjo", text = "piilota varjo", time = HIDE_TIME, busy = "Piilotetaan varjoa", at = _chute_at} if _flat(p, _chute_at) < 4.0 else {}
	if phase == Phase.DONE: return {}
	if stage < Stage.ESCORT and _flat(p, _captive.pos) < 1.7 and not base.blocked(p, _captive.pos, Outpost.WALL):
		return {id = "vanki", text = "vapauta panttivanki", time = FREE_TIME, busy = "Leikataan siteitä", at = _captive.pos}
	var switch := base.position + Compound.GENERATOR
	if _site.power and _flat(p, switch) < 1.5: return {id = "virta", text = "katkaise virta", time = POWER_TIME, busy = "Katkaistaan virtaa", at = switch}
	var d := _site.door_near(p)
	if d.is_empty(): return {}
	var at := base.position + Vector3(d.at.x, 0, d.at.y)
	return {id = "ovi", door = d, at = at, text = "tiirikoi lukko" if d.locked else "avaa ovi", time = PICK_TIME if d.locked else OPEN_TIME, busy = "Tiirikoidaan lukkoa" if d.locked else "Avataan ovea"}


func _use(dt: float, c: JumpPhysics.Controls) -> void:
	var u := _usable() if c.use else {}
	if u.is_empty():
		busy = ""
		progress = 0.0
		_using = {}
		return
	if _using.get("id", "") != u.id: progress = 0.0
	_using = u
	busy = u.busy
	if u.id != "ovi":
		var j: JumpPhysics.Jumper = game.jumper
		j.heading = fposmod(j.heading + JumpPhysics.angle_diff(JumpPhysics.heading_of(u.at - j.pos), j.heading) * (1.0 - exp(-dt * 8.0)), 360.0)
	progress += dt / float(u.time)
	if progress < 1.0: return
	progress = 0.0
	busy = ""
	_using = {}
	match u.id:
		"varjo": _faded = _begin_sneak
		"ovi":
			_site.open_door(u.door)
			game.sound.play("bolt")
			_knock(u.at)
		"virta":
			_site.set_power(false)
			game.sound.play("cut")
			game.sound.radio("virta")
			game.say("Virrat poikki. Vartijat näkevät huonosti.", Color(0.5, 1.0, 0.45), 3.0)
		"vanki":
			stage = Stage.ESCORT
			phase = Phase.LEAVE
			game.sound.radio("vapaa")
			game.say("Panttivanki seuraa sinua", Color(0.5, 1.0, 0.45), 3.0)


## Oven ääni saa huoneessa olevan vartijan kääntymään.
func _knock(at: Vector3) -> void:
	for g in base.guards:
		if g.away or g.state != "kierto" or _flat(g.pos, at) > 5.0 or base.blocked(g.pos, at, Outpost.WALL): continue
		g.yaw = JumpPhysics.heading_of(at - g.pos)
		g.alert = maxf(g.alert, 0.2)


func _hostile() -> bool:
	return true


# --- Kulku -----------------------------------------------------------------

func step(dt: float, c: JumpPhysics.Controls) -> void:
	super(dt, c)
	if _faded.is_valid() or game.state != game.State.GROUND: return
	_site.step_doors(dt)
	if phase == Phase.HIDE: return
	_step_stage()
	_step_trail(dt)
	_step_truck(dt)


func idle(dt: float) -> void:
	super(dt)
	_site.step_doors(dt)


func _step_stage() -> void:
	var p: Vector3 = game.jumper.pos
	if stage == Stage.APPROACH and _site.inside_walls(p):
		stage = Stage.SEARCH
		_reached = true
		game.sound.radio("sisalla")
	if stage == Stage.SEARCH and _flat(p, _captive.pos) < 7.0 and not base.blocked(p, _captive.pos, Outpost.WALL):
		stage = Stage.FOUND
		game.sound.radio("loytyi")
		game.say("Panttivanki löytyi", Color(0.5, 1.0, 0.45), 2.5)
	# Kartta näyttää vain vartijat, jotka ryhmä on nähnyt
	var far := 160.0 if kit.glasses or game._nvg else 70.0
	for g in base.guards:
		if not g.spotted and not g.away and _flat(p, g.pos) < far and not base.blocked(p, g.pos, Outpost.WALL): g.spotted = true


## Ryhmä kulkee pelaajan jälkiä, joten se osaa ovista ja huoneisiin.
func _step_trail(dt: float) -> void:
	var p: Vector3 = game.jumper.pos
	if _trail.is_empty() or _flat(_trail[-1], p) > 0.3: _trail.append(p)
	if _trail.size() > 90: _trail.pop_front()
	var place := 1
	if stage == Stage.ESCORT:
		_follow(_captive, place, 3.3, dt)
		place = 2
	for i in _mates.size():
		var m := _mates[i]
		if waiting: m.speed = 0.0
		else: _follow(m, place + i, 5.0, dt)
		_step_mate(m, i, dt)


func _follow(m: Dictionary, place: int, top: float, dt: float) -> void:
	# Kohta jäljillä, joka on place väliä pelaajan takana
	var left := GAP * place
	var at: Vector3 = _trail[-1]
	left -= _flat(at, game.jumper.pos)
	var i := _trail.size() - 1
	while left > 0.0 and i > 0:
		left -= _flat(_trail[i], _trail[i - 1])
		i -= 1
		at = _trail[i]
	# Kaukana jäljistä kuljetaan ensin lähimpään jälkeen, johon pääsee suoraan
	var d := Vector3(at.x - m.pos.x, 0, at.z - m.pos.z)
	if d.length() > 1.2 and base.blocked(m.pos, at, -1.0):
		for k in range(i, -1, -1):
			if not base.blocked(m.pos, _trail[k], -1.0):
				d = Vector3(_trail[k].x - m.pos.x, 0, _trail[k].z - m.pos.z)
				break
	var want := clampf((d.length() - 0.15) * 2.4, 0.0, top)
	m.speed = move_toward(m.speed, want, dt * 10.0)
	if m.speed > 0.05 and d.length() > 0.01:
		m.pos = base.push_out(m.pos + d.normalized() * minf(m.speed * dt, d.length()), 0.3)
		m.yaw = fposmod(m.yaw + JumpPhysics.angle_diff(JumpPhysics.heading_of(d), m.yaw) * (1.0 - exp(-dt * 8.0)), 360.0)
	# Väistetään, kun pelaaja kääntyy takaisin ahtaassa käytävässä
	var gap := Vector3(m.pos.x - game.jumper.pos.x, 0, m.pos.z - game.jumper.pos.z)
	if gap.length() < 0.75:
		var side := gap.normalized() if gap.length() > 0.05 else JumpPhysics.heading_vec(game.jumper.heading + 90.0)
		m.pos = base.push_out(m.pos + side * (0.75 - gap.length()) * minf(1.0, dt * 8.0), 0.3)
	m.pos = _on_ground(m.pos)


## Ryhmäläinen tähtää näkemäänsä vartijaa ja ampuu, kun pelaaja on aloittanut tai heidät on havaittu.
func _step_mate(m: Dictionary, i: int, dt: float) -> void:
	_engage = maxf(0.0, _engage - dt * 0.5)
	if chased() or danger > 0.75: _engage = 1.5
	var best := {}
	var near := TEAM_RANGE if _truck_time < 0.0 else 60.0
	for g in base.guards:
		if g.away or g.state == "maassa": continue
		var dist := _flat(m.pos, g.pos)
		if dist < near and not base.blocked(m.pos, g.pos, Outpost.WALL) and not kit.smoke_between(m.pos, g.pos):
			near = dist
			best = g
	m.target = best
	m.aim = move_toward(m.aim, 0.0 if best.is_empty() or m.speed > 3.0 else 1.0, dt * 3.5)
	if best.is_empty():
		m.shot = 0.5 + i * 0.35
		if m.speed < 0.2: m.yaw = fposmod(m.yaw + cos(time * 0.6 + i * 2.5) * 16.0 * dt, 360.0)
		return
	if m.speed < 3.0: m.yaw = fposmod(m.yaw + JumpPhysics.angle_diff(JumpPhysics.heading_of(best.pos - m.pos), m.yaw) * (1.0 - exp(-dt * 9.0)), 360.0)
	m.shot -= dt
	if _engage <= 0.0 or m.shot > 0.0 or m.aim < 0.9: return
	m.shot = _rng.randf_range(0.7, 1.2)
	game.sound.play("shot_quiet")
	var hit := _rng.randf() < clampf(0.85 - near / 80.0, 0.25, 0.75)
	kit.show_ally_shot(m.body.muzzle(), best.pos + Vector3.UP * (TerrainMath.ground(best.pos.x, best.pos.z) - best.pos.y + 1.15))
	if hit: hurt_guard(best, 0.7)


## Noutopaikan taistelu on odotettu, joten siellä ei lasketa hälytyksiä.
func _raise(p: Vector3) -> void:
	if _truck_time >= 0.0: _alarm_time = time
	super(p)


func heard(noise: float) -> void:
	_engage = 1.6
	super(noise)


func _step_truck(dt: float) -> void:
	if _heli_time < 5.0 or phase != Phase.LEAVE: return
	if _truck_time < 0.0:
		_truck_time = 0.0
		game.sound.radio("ajoneuvo")
		game.say("Ajoneuvo lähestyy!", Color(1, 0.55, 0.2), 3.0)
	var was := _truck_time
	_truck_time += dt
	_site.drive(clampf(_truck_time / TRUCK_TIME, 0.0, 1.0))
	if was < TRUCK_TIME and _truck_time >= TRUCK_TIME: _site.deploy(game.jumper.pos)


func _may_board() -> bool:
	return _flat(_captive.pos, game.jumper.pos) < 4.5


# --- Kuva ------------------------------------------------------------------

func view(dt: float) -> void:
	super(dt)
	hostage.crouch = move_toward(hostage.crouch, 1.0 if stage < Stage.ESCORT else (0.75 if crouched else 0.12), dt * 3.0)
	hostage.walk_speed = _captive.speed
	hostage.animate_walk(dt)
	if stage < Stage.ESCORT: hostage.tied()
	hostage.look(0.0, -0.45 if stage < Stage.ESCORT else -0.1)
	hostage.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(_captive.yaw)), _captive.pos + Vector3.UP * (hostage.hip_height() - Soldier.HIP))
	if leaving(): hostage.visible = false


func _view_team(dt: float) -> void:
	if phase == Phase.HIDE: return
	super(dt)
	for m in _mates:
		var b: Soldier = m.body
		b.crouch = move_toward(b.crouch, 1.0 if (crouched and not waiting) or (m.speed < 0.2 and stage != Stage.SEARCH) else 0.0, dt * 4.0)
		b.walk_speed = m.speed
		b.animate_walk(dt)
		b.look(0.0)
		b.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(m.yaw)), m.pos + Vector3.UP * (b.hip_height() - Soldier.HIP))
		var pitch := 0.0
		if not m.target.is_empty():
			var to: Vector3 = m.target.pos
			pitch = atan2(TerrainMath.ground(to.x, to.z) + 1.1 - m.pos.y - 0.5, maxf(1.0, _flat(to, m.pos)))
		b.hold_weapon(lerpf(0.25, 1.0, m.aim), pitch)
		kit.laser(m, b, base, game._nvg)


func score() -> Dictionary:
	var s := super()
	s.device = 200 if stage == Stage.ESCORT else 0
	# Taistelu kuuluu tähän tehtävään, joten kaatuneet eivät vähennä pisteitä
	s.quiet = maxi(0, 200 - alarms * 60) if s.done else 0
	s.total = s.device + s.quiet + s.quick
	s.goal = "vanki vapaana"
	return s
