class_name JumpPhysics
## Hyppääjän fysiikka: vapaapudotus, varjon avautuminen ja liito.
## Ei riipu piirrosta, joten sen voi testata ilman ikkunaa (tests/test_physics.gd).
## Akselit: +X itä, +Y ylös, -Z pohjoinen. Suunta asteina, 0 = pohjoinen, kasvaa myötäpäivään.

const G := 9.81
const FALL_SPEED := 54.0        ## Rajanopeus vatsa-asennossa merenpinnalla (m/s)
const CANOPY_SPEED := 15.0      ## Varjon vaakanopeus ilman jarruja
const CANOPY_SINK := 4.2        ## Varjon vajoama ilman jarruja
const BRAKE_SPEED := 6.0
const BRAKE_SINK := 3.6
const AAD_HEIGHT := 300.0       ## Varalaukaisin avaa varavarjon tässä korkeudessa maasta
const STREAMER_FILL := 0.26      ## Avautumaton varjo täyttyy vain tähän asti
const TWIST := TAU * 2.0        ## Punosten kierre vaaratilanteen alussa (rad)
const ROLL_TIME := 1.05         ## Kierähdyksen kesto maassa (s)
const HARD_SINK := 6.5          ## Tätä kovempaa ei enää pysy pystyssä
const RUN_LIMIT := 9.5          ## Suurin vauhti (m/s), jonka ehtii juosta
const SPIN_RATE := 6.4          ## Voltin ja rollauksen pyörimisnopeus (rad/s)

enum Mode { FALL, CANOPY, DOWN }
enum Pose { BELLY, BACK, HEAD_DOWN, SIT }

## Vapaapudotuksen asennot. pitch ja roll = kääntö vatsa-asennosta (rad), speed = muutos rajanopeuteen (m/s).
const POSES := {
	Pose.BELLY: {name = "Vatsalento", pitch = 0.0, roll = 0.0, speed = 0.0},
	Pose.BACK: {name = "Selkälento", pitch = 0.0, roll = PI, speed = 3.0},
	Pose.HEAD_DOWN: {name = "Pää alaspäin", pitch = -PI * 0.5, roll = PI, speed = 22.0},
	Pose.SIT: {name = "Istumalento", pitch = PI * 0.5, roll = 0.0, speed = 14.0},
}


class Jumper:
	var pos: Vector3
	var vel: Vector3
	var heading: float
	var mode: Mode = Mode.FALL
	var track := 0.0
	var turn := 0.0
	var bank := 0.0
	var inflate := 0.0
	var air := 0.0
	var sink := 0.0
	var brake := 0.0
	var brake_l := 0.0
	var brake_r := 0.0
	var stall := 0.0
	var open_alt := -1.0
	var reserve := false
	var time := 0.0
	var turned := 0.0           ## Hypyn jälkeinen kääntyminen perästä ilmavirtaan 0..1, odottaa voltin ajan
	var pose := Pose.BELLY
	var pose_pitch := 0.0       ## Asennon nykyinen kääntö, seuraa asentoa pehmeästi
	var pose_roll := 0.0
	var pose_speed := 0.0
	var spin := Vector2.ZERO    ## Kesken oleva kierros: x = voltti (+ eteen), y = rollaus (+ oikealle), -TAU..TAU
	var spin_rate := Vector2.ZERO
	var upright := false        ## Sivuvoltti alkoi pystyasennosta rampilta
	var turns: Array[String] = []   ## Valmiit kierrokset järjestyksessä
	var fault := ""             ## Vaaratilanne: "kierre" = punokset kiertyneet, "suikale" = varjo ei aukea
	var trouble := ""           ## Hypyn aikana sattunut vaaratilanne, jää muistiin
	var twist := 0.0            ## Punosten kierre (rad), + = hyppääjä on kiertynyt vasemmalle
	var twist_dir := 1.0
	var cut_at := -1.0          ## Hetki, jolloin päävarjo katkaistiin
	var style := ""             ## Laskeutuminen: "seis", "juoksu", "kierahdys", "kaatuu", "vesi", "puu" tai "kuollut"
	var ground_time := 0.0

	func _init(p: Vector3, v: Vector3, h: float) -> void:
		pos = p
		vel = v
		heading = h


## Pelaajan ohjaus. fwd ja turn -1..1, brake 0..1.
class Controls:
	var fwd := 0.0
	var turn := 0.0
	var brake := 0.0
	var run := false
	var trick := false
	var use := false
	var aim := false
	var fire := false

	func _init(f := 0.0, t := 0.0, b := 0.0) -> void:
		fwd = f
		turn = t
		brake = b


static func air_density(alt: float) -> float:
	return exp(-maxf(0.0, alt) / 9300.0)


static func heading_vec(deg: float) -> Vector3:
	return Vector3(sin(deg_to_rad(deg)), 0.0, -cos(deg_to_rad(deg)))


static func heading_of(v: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(v.x, -v.z)), 360.0)


static func angle_diff(a: float, b: float) -> float:
	return fposmod(a - b + 180.0, 360.0) - 180.0


## Tuuli puhaltaa suuntaan "to", voimistuu ja kääntyy korkeuden mukana.
static func wind_at(wind: Dictionary, alt: float) -> Vector3:
	var k := clampf(alt / 9000.0, 0.0, 1.1)
	return heading_vec(wind.to + wind.veer * k) * lerpf(wind.low, wind.high, k)


## Puuskat: hidas aaltoilu, jonka voima on tuulen "gust" (m/s). Maan lähellä puuska on myös pystysuuntainen.
static func gust_at(wind: Dictionary, t: float) -> Vector3:
	var g: float = wind.get("gust", 0.0)
	if g <= 0.0: return Vector3.ZERO
	return Vector3(sin(t * 0.83) + 0.6 * sin(t * 2.1 + 1.0), 0.40 * sin(t * 1.37 + 2.0) + 0.25 * sin(t * 3.1), sin(t * 0.71 + 4.0) + 0.6 * sin(t * 1.9)) * g * 0.7


static func deploy(j: Jumper, reserve := false, fault := "") -> bool:
	if j.mode != Mode.FALL:
		return false
	j.mode = Mode.CANOPY
	j.inflate = 0.0
	if j.open_alt < 0.0: j.open_alt = j.pos.y
	j.reserve = reserve or j.cut_at >= 0.0
	j.fault = "" if j.reserve else fault
	if j.fault != "": j.trouble = j.fault
	j.twist = 0.0
	j.twist_dir = 1.0 if j.turn >= 0.0 else -1.0
	j.spin = Vector2.ZERO
	j.spin_rate = Vector2.ZERO
	j.pose = Pose.BELLY
	return true


## Päävarjon katkaisu vaaratilanteessa. Sen jälkeen avataan varavarjo.
static func cut_away(j: Jumper) -> bool:
	if j.mode != Mode.CANOPY or j.fault == "" or j.reserve:
		return false
	j.mode = Mode.FALL
	j.cut_at = j.time
	j.fault = ""
	j.inflate = 0.0
	j.twist = 0.0
	j.turn = 0.0
	j.track = 0.0
	return true


static func spinning(j: Jumper) -> bool:
	return j.spin != Vector2.ZERO or j.spin_rate != Vector2.ZERO


## Vatsallaan ja paikallaan, jolloin varjon voi avata.
static func steady(j: Jumper) -> bool:
	return not spinning(j) and j.pose == Pose.BELLY and absf(j.pose_pitch) < 0.25 and absf(j.pose_roll) < 0.3


## Aloittaa kierroksen: dir.x = voltti eteen (+) tai taakse (-), dir.y = rollaus oikealle (+) tai vasemmalle (-).
static func start_spin(j: Jumper, dir: Vector2) -> bool:
	if j.mode != Mode.FALL or dir == Vector2.ZERO:
		return false
	if not spinning(j): j.upright = j.turned < 0.4
	for i in 2:
		if dir[i] != 0.0 and j.spin[i] == 0.0: j.spin_rate[i] = 2.5 * signf(dir[i])
	return true


## Kun c.trick on pohjassa, suunnat pyörittävät hyppääjää vapaasti ja molempia akseleita voi käyttää yhtä aikaa.
## Kun ohjaus loppuu, aloitettu kierros pyörii loppuun ja pysähtyy lähtöasentoon.
static func _step_spin(j: Jumper, c: Controls, dt: float) -> void:
	var drive := Vector2.ZERO
	if c.trick:
		drive = Vector2(c.fwd if absf(c.fwd) > 0.4 else 0.0, c.turn if absf(c.turn) > 0.4 else 0.0).sign()
		# Ilman suuntaa jatketaan samaan suuntaan
		if drive == Vector2.ZERO: drive = j.spin_rate.sign()
	if not spinning(j):
		if drive != Vector2.ZERO: start_spin(j, drive)
		else: j.turned = minf(1.0, j.turned + dt / 1.8)
	for i in 2:
		if drive[i] == 0.0 and j.spin[i] == 0.0 and j.spin_rate[i] == 0.0: continue
		var dir := drive[i]
		if dir == 0.0: dir = signf(j.spin_rate[i]) if j.spin_rate[i] != 0.0 else signf(j.spin[i])
		var left := TAU - j.spin[i] * dir if j.spin[i] * dir >= 0.0 else -j.spin[i] * dir
		var want := SPIN_RATE if drive[i] != 0.0 else clampf(left * 5.0, 1.8, SPIN_RATE)
		j.spin_rate[i] = lerpf(j.spin_rate[i], want * dir, minf(1.0, dt * 9.0))
		var before := j.spin[i]
		j.spin[i] += j.spin_rate[i] * dt
		var full := absf(j.spin[i]) >= TAU
		if full:
			j.turns.append(_turn_name(j, i))
			j.spin[i] -= TAU * signf(j.spin[i])
		if drive[i] == 0.0 and (full or before * j.spin[i] < 0.0):
			j.spin[i] = 0.0
			j.spin_rate[i] = 0.0


static func _turn_name(j: Jumper, axis: int) -> String:
	var other := absf(j.spin_rate[1 - axis]) > 3.0
	if other: return "Kierrevoltti"
	if axis == 0: return "Etuvoltti" if j.spin.x > 0.0 else "Takavoltti"
	if j.upright: return "Sivuvoltti"
	return "Rollaus" if j.pose in [Pose.BELLY, Pose.BACK] else "Piruetti"


## Asento vaihtuu pehmeästi. Vaakalennossa pystyasennot putoavat nopeammin.
static func _step_pose(j: Jumper, dt: float) -> void:
	var p: Dictionary = POSES[j.pose]
	j.pose_pitch = move_toward(j.pose_pitch, p.pitch, dt * (1.2 + 4.0 * minf(1.0, absf(p.pitch - j.pose_pitch))))
	j.pose_roll = move_toward(j.pose_roll, p.roll, dt * (1.2 + 4.8 * minf(1.0, absf(p.roll - j.pose_roll))))
	j.pose_speed += (p.speed - j.pose_speed) * minf(1.0, dt * 0.8)


## Asennon ja pyörimisen kierto vatsa-asennosta, hyppääjän omissa akseleissa.
static func trick_basis(j: Jumper) -> Basis:
	var roll := Basis(Vector3.FORWARD if j.upright and j.spin.y != 0.0 else Vector3.UP, j.spin.y)
	return Basis(Vector3.RIGHT, j.pose_pitch - j.spin.x) * roll * Basis(Vector3.UP, j.pose_roll)


## Sama pyöriminen silmien kuvaan. Asento ei käännä kuvaa, jotta suunnan näkee koko ajan.
static func eye_basis(j: Jumper) -> Basis:
	return Basis(Vector3.RIGHT, -j.spin.x) * Basis(Vector3.FORWARD, j.spin.y)


static func step(j: Jumper, c: Controls, wind: Dictionary, dt: float) -> void:
	j.time += dt
	var w := wind_at(wind, j.pos.y) + gust_at(wind, j.time)
	var rho := air_density(j.pos.y)
	match j.mode:
		Mode.FALL: _step_fall(j, c, w, rho, dt)
		Mode.CANOPY: _step_canopy(j, c, w, rho, dt)
		Mode.DOWN:
			_step_ground(j, c, dt)
			return
	j.pos += j.vel * dt


static func _step_fall(j: Jumper, c: Controls, w: Vector3, rho: float, dt: float) -> void:
	_step_spin(j, c, dt)
	_step_pose(j, dt)
	if spinning(j):
		c = Controls.new()
	elif j.pose in [Pose.HEAD_DOWN, Pose.SIT]:
		c = Controls.new(0.0, c.turn)
	j.track += (c.fwd - j.track) * minf(1.0, dt * 2.5)
	j.turn += (c.turn - j.turn) * minf(1.0, dt * 3.0)
	j.heading = fposmod(j.heading + j.turn * 75.0 * dt, 360.0)
	j.bank = j.turn * 0.35
	var vt := FALL_SPEED + (16.0 if j.track > 0.0 else 5.0) * j.track + j.pose_speed
	var k := G / (vt * vt) * rho
	var rel := j.vel - w
	var sp := rel.length()
	var lift := k * sp * sp * (0.45 if j.track > 0.0 else 0.18) * j.track
	# Vastus lasketaan implisiittisesti, jotta pitkäkin aika-askel pysyy vakaana.
	rel += (heading_vec(j.heading) * lift + Vector3.DOWN * G) * dt
	j.vel = w + rel / (1.0 + k * sp * dt)


static func _step_canopy(j: Jumper, c: Controls, w: Vector3, rho: float, dt: float) -> void:
	var thin := 1.0 / sqrt(rho)
	if j.fault == "suikale":
		# Kangas ei täyty: vauhti jää kovaksi ja hyppääjä pyörii varjon alla.
		j.inflate = minf(STREAMER_FILL, j.inflate + dt / 5.0)
		var part := j.inflate / STREAMER_FILL
		_fall_under(j, w, lerpf(FALL_SPEED, 36.0, part), rho, dt)
		j.heading = fposmod(j.heading + 95.0 * part * dt, 360.0)
		return
	if j.inflate < 1.0:
		if j.fault == "kierre": j.twist = j.twist_dir * TWIST * smoothstep(0.25, 1.0, j.inflate)
		# Avautuminen: jarrutus kasvaa kankaan täyttyessä.
		j.inflate = minf(1.0, j.inflate + dt / (1.8 if j.reserve else 3.0))
		var vt := FALL_SPEED * pow(1.0 - j.inflate, 2.0) + 7.0
		_fall_under(j, w, vt, rho, dt)
		j.turn *= 1.0 - minf(1.0, dt * 2.0)
		return
	if j.fault == "kierre":
		_step_twist(j, c, w, thin, dt)
		return
	var brake := clampf(c.brake, 0.0, 1.0)
	var front := clampf(c.fwd, 0.0, 1.0) * (1.0 - brake)
	j.brake += (brake - j.brake) * minf(1.0, dt * 7.0)
	j.turn += (c.turn - j.turn) * minf(1.0, dt * 2.6)
	j.brake_l = clampf(j.brake + maxf(0.0, -j.turn) * 0.8, 0.0, 1.0)
	j.brake_r = clampf(j.brake + maxf(0.0, j.turn) * 0.8, 0.0, 1.0)
	j.heading = fposmod(j.heading + j.turn * 42.0 * (1.0 - 0.4 * j.brake) * dt, 360.0)
	j.bank = j.turn * 0.6
	# Täysi jarru yli neljä sekuntia sakkaa varjon.
	j.stall = clampf(j.stall + (dt if j.brake > 0.93 else -2.0 * dt), 0.0, 5.0)
	var stalled := j.stall > 4.0
	var u_target := (2.0 if stalled else lerpf(CANOPY_SPEED, BRAKE_SPEED, j.brake) + 5.0 * front) * thin
	var w_target := (9.5 if stalled else lerpf(CANOPY_SINK, BRAKE_SINK, j.brake) + 4.5 * front + 3.2 * j.turn * j.turn) * thin
	# Loppuveto: jarrutus vaihtaa vaakanopeuden hetkeksi nosteeksi.
	var surplus := maxf(0.0, j.air - u_target) * 0.5 * j.brake
	j.air += (u_target - j.air) * minf(1.0, dt / 2.2)
	j.sink += (maxf(0.2, w_target - surplus) - j.sink) * minf(1.0, dt * 3.5)
	j.vel = w + heading_vec(j.heading) * j.air + Vector3.DOWN * j.sink


## Putoaminen osittain auenneen varjon alla, vt = rajanopeus.
static func _fall_under(j: Jumper, w: Vector3, vt: float, rho: float, dt: float) -> void:
	var k := G / (vt * vt) * rho
	var rel := j.vel - w
	rel = (rel + Vector3.DOWN * G * dt) / (1.0 + k * rel.length() * dt)
	j.vel = w + rel
	j.air = maxf(0.0, rel.dot(heading_vec(j.heading)))
	j.sink = -j.vel.y


## Kiertyneet punokset: jarrut eivät toimi ja varjo kaartaa. Kierre aukeaa potkimalla kiertymistä vastaan.
static func _step_twist(j: Jumper, c: Controls, w: Vector3, thin: float, dt: float) -> void:
	var kick := c.turn * j.twist_dir
	var speed := 0.35 + (2.3 * kick if kick > 0.0 else 0.8 * kick)
	j.twist = j.twist_dir * clampf(absf(j.twist) - speed * dt, 0.0, TWIST * 1.4)
	j.brake = 0.0
	j.brake_l = 0.0
	j.brake_r = 0.0
	j.turn = 0.0
	j.bank += (j.twist_dir * 0.22 - j.bank) * minf(1.0, dt * 1.5)
	j.heading = fposmod(j.heading + j.twist_dir * 16.0 * dt, 360.0)
	j.air += (9.0 * thin - j.air) * minf(1.0, dt / 1.5)
	j.sink += (7.4 * thin - j.sink) * minf(1.0, dt * 1.5)
	j.vel = w + heading_vec(j.heading) * j.air + Vector3.DOWN * j.sink
	if j.twist == 0.0: j.fault = ""


## Valitsee, miten hyppääjä tulee maahan. roll = pelaaja pyysi kierähdystä.
static func touch_down(j: Jumper, surface: String, roll := false) -> void:
	var sink := -j.vel.y
	var speed := Vector2(j.vel.x, j.vel.z).length()
	j.mode = Mode.DOWN
	j.ground_time = 0.0
	j.vel.y = 0.0
	j.fault = ""
	if sink > (22.0 if surface in ["puu", "vesi"] else 16.0): j.style = "kuollut"
	elif surface in ["puu", "vesi"]: j.style = surface
	elif roll: j.style = "kierahdys"
	elif surface == "rinne" or sink > HARD_SINK or speed > RUN_LIMIT: j.style = "kaatuu"
	else: j.style = "juoksu" if speed > 1.6 else "seis"
	if j.style in ["puu", "vesi"]: j.vel = Vector3.ZERO


## Maassa: vauhti juostaan pois tai se loppuu kierähdykseen. Korkeuden asettaa kutsuja.
static func _step_ground(j: Jumper, c: Controls, dt: float) -> void:
	j.ground_time += dt
	var speed := j.vel.length()
	var stop := 6.5
	if j.style == "juoksu": stop = 1.6 + speed * 0.45 - 1.2 * maxf(0.0, c.fwd) + 2.5 * maxf(0.0, -c.fwd)
	elif j.style == "kierahdys": stop = 1.5 + speed * 1.1
	speed = maxf(0.0, speed - stop * dt)
	if speed <= 0.0:
		j.vel = Vector3.ZERO
		return
	var way := heading_of(j.vel)
	if j.style == "juoksu":
		way += c.turn * 50.0 * dt
		# Juostessa käännytään menosuuntaan, paitsi jos tuuli työntää takaperin.
		var off := angle_diff(way, j.heading)
		if absf(off) < 100.0: j.heading = fposmod(j.heading + off * minf(1.0, dt * 5.0), 360.0)
	j.vel = heading_vec(way) * speed
	j.pos += j.vel * dt


## Kierähdyksen vaihe 0..1. Kaatuessa kierähdys jää kesken, ja hyppääjä nousee hitaammin.
static func roll_phase(j: Jumper) -> float:
	if j.mode != Mode.DOWN or not j.style in ["kierahdys", "kaatuu"]: return 0.0
	return clampf(j.ground_time / (ROLL_TIME if j.style == "kierahdys" else ROLL_TIME * 1.25), 0.0, 1.0)


## Arvio, minne varjolla ehtii: x ja z = keskikohta tuulen jälkeen, y = liitosäde.
static func glide_reach(pos: Vector3, wind: Dictionary, ground: float) -> Vector3:
	var c := pos
	var r := 0.0
	var dh := maxf(0.0, pos.y - ground) / 12.0
	for i in 12:
		var alt := pos.y - dh * (i + 0.5)
		var thin := 1.0 / sqrt(air_density(alt))
		var t := dh / (CANOPY_SINK * thin)
		c += wind_at(wind, alt) * t
		r += CANOPY_SPEED * thin * t
	return Vector3(c.x, r, c.z)


## Siirtymä vapaapudotuksessa ennen avauskorkeutta.
static func fall_drift(alt: float, open_alt: float, heading: float, speed: float, wind: Dictionary) -> Vector3:
	var j := Jumper.new(Vector3(0, alt, 0), heading_vec(heading) * speed, heading)
	var c := Controls.new()
	while j.pos.y > open_alt:
		step(j, c, wind, 0.05)
	return Vector3(j.pos.x, 0, j.pos.z)


## Ryhmän ohjaus varjolla kohti maalia; loppulähestyminen vastatuuleen.
static func canopy_pilot(j: Jumper, target: Vector3, wind: Dictionary, agl: float) -> Controls:
	var w := wind_at(wind, 50.0)
	var ws := maxf(0.5, w.length())
	var downwind := w / ws
	var high := agl > 240.0
	var aim := target + downwind * 230.0 if high else target
	var d := aim - j.pos
	d.y = 0.0
	var dist := d.length()
	var want := heading_of(d)
	if agl < 45.0 or dist < 12.0:
		want = heading_of(-downwind)
	else:
		var wa := wind_at(wind, j.pos.y)
		var h := heading_vec(want)
		var cross := -wa.x * h.z + wa.z * h.x
		want -= rad_to_deg(asin(clampf(cross / maxf(8.0, j.air), -0.8, 0.8)))
	var turn := 0.75 if high and dist < 160.0 else clampf(angle_diff(want, j.heading) / 35.0, -1.0, 1.0)
	return Controls.new(0.0, turn, 1.0 if agl < 5.0 else 0.0)


## Pisteet: tarkkuus 500, lasku 200, näkymättömyys 200, avaus 100.
static func score(r: Dictionary) -> Dictionary:
	if r.dead:
		return {accuracy = 0, landing = 0, stealth = 0, opening = 0, total = 0}
	var accuracy := roundi(500.0 * pow(clampf(1.0 - (r.dist - 8.0) / 600.0, 0.0, 1.0), 1.6))
	var soft := clampf(1.0 - (r.sink - 1.8) / 6.0, 0.0, 1.0) * clampf(1.25 - r.hspeed / 28.0, 0.0, 1.0)
	match r.get("style", ""):
		"kierahdys": soft = maxf(soft, clampf(1.35 - r.sink / 12.0, 0.0, 0.8))
		"kaatuu": soft *= 0.4
	var landing := roundi((200.0 if r.surface == r.get("goal", "maa") else 60.0) * soft)
	var stealth := roundi(200.0 * (1.0 - clampf(r.detected, 0.0, 1.0)))
	var off := 0.0
	if r.open_agl < r.window[0]:
		off = (r.window[0] - r.open_agl) / 500.0
	elif r.open_agl > r.window[1]:
		off = (r.open_agl - r.window[1]) / 1500.0
	# Oikein hoidettu vaaratilanne antaa avauksesta täydet pisteet
	var opening := (100 if r.get("handled", false) else 0) if r.reserve else roundi(100.0 * clampf(1.0 - off, 0.0, 1.0))
	return {accuracy = accuracy, landing = landing, stealth = stealth, opening = opening,
			total = accuracy + landing + stealth + opening}
