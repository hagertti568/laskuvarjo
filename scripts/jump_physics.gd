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
const FLIP_RATE := 6.4          ## Voltin pyörimisnopeus (rad/s)
const FLIP_POINTS := 25
const FLIP_MAX_POINTS := 100

enum Mode { FALL, CANOPY, DOWN }
enum Flip { NONE, FRONT, BACK, LEFT, RIGHT }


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
	var flip := Flip.NONE
	var flip_angle := 0.0
	var flip_rate := 0.0
	var flip_upright := false   ## Voltti alkoi pystyasennosta rampilta
	var flips := 0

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
	var flip := false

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


static func deploy(j: Jumper, reserve := false) -> bool:
	if j.mode != Mode.FALL:
		return false
	j.mode = Mode.CANOPY
	j.inflate = 0.0
	j.open_alt = j.pos.y
	j.reserve = reserve
	j.flip = Flip.NONE
	j.flip_angle = 0.0
	return true


static func start_flip(j: Jumper, kind: Flip) -> bool:
	if j.mode != Mode.FALL or j.flip != Flip.NONE:
		return false
	j.flip = kind
	j.flip_angle = 0.0
	j.flip_rate = 2.5
	j.flip_upright = j.turned < 0.4
	return true


## Voltti kiihtyy, pyörii ja hidastuu niin, että se päättyy lähtöasentoon.
## Kun c.flip on pohjassa, seuraava kierros jatkuu ilman pysähdystä.
static func _step_flip(j: Jumper, c: Controls, dt: float) -> void:
	if j.flip == Flip.NONE:
		j.turned = minf(1.0, j.turned + dt / 1.8)
		return
	var want := FLIP_RATE if c.flip else clampf((TAU - j.flip_angle) * 5.0, 1.8, FLIP_RATE)
	j.flip_rate += (want - j.flip_rate) * minf(1.0, dt * 9.0)
	j.flip_angle += j.flip_rate * dt
	if j.flip_angle >= TAU:
		j.flips += 1
		if c.flip:
			j.flip_angle -= TAU
		else:
			j.flip = Flip.NONE
			j.flip_angle = 0.0


## Voltin kierto hyppääjän omissa akseleissa, tai kameran akseleissa silmien kuvaa varten.
static func flip_basis(j: Jumper, eyes := false) -> Basis:
	match j.flip:
		Flip.FRONT: return Basis(Vector3.RIGHT, -j.flip_angle)
		Flip.BACK: return Basis(Vector3.RIGHT, j.flip_angle)
		Flip.LEFT, Flip.RIGHT:
			var s := -1.0 if j.flip == Flip.LEFT else 1.0
			return Basis(Vector3.FORWARD if j.flip_upright or eyes else Vector3.UP, s * j.flip_angle)
	return Basis.IDENTITY


static func flip_score(flips: int) -> int:
	return mini(FLIP_MAX_POINTS, flips * FLIP_POINTS)


static func step(j: Jumper, c: Controls, wind: Dictionary, dt: float) -> void:
	j.time += dt
	var w := wind_at(wind, j.pos.y)
	var rho := air_density(j.pos.y)
	match j.mode:
		Mode.FALL: _step_fall(j, c, w, rho, dt)
		Mode.CANOPY: _step_canopy(j, c, w, rho, dt)
		Mode.DOWN: return
	j.pos += j.vel * dt


static func _step_fall(j: Jumper, c: Controls, w: Vector3, rho: float, dt: float) -> void:
	_step_flip(j, c, dt)
	if j.flip != Flip.NONE:
		c = Controls.new()
	j.track += (c.fwd - j.track) * minf(1.0, dt * 2.5)
	j.turn += (c.turn - j.turn) * minf(1.0, dt * 3.0)
	j.heading = fposmod(j.heading + j.turn * 75.0 * dt, 360.0)
	j.bank = j.turn * 0.35
	var vt := FALL_SPEED + (16.0 if j.track > 0.0 else 5.0) * j.track
	var k := G / (vt * vt) * rho
	var rel := j.vel - w
	var sp := rel.length()
	var lift := k * sp * sp * (0.45 if j.track > 0.0 else 0.18) * j.track
	# Vastus lasketaan implisiittisesti, jotta pitkäkin aika-askel pysyy vakaana.
	rel += (heading_vec(j.heading) * lift + Vector3.DOWN * G) * dt
	j.vel = w + rel / (1.0 + k * sp * dt)


static func _step_canopy(j: Jumper, c: Controls, w: Vector3, rho: float, dt: float) -> void:
	var thin := 1.0 / sqrt(rho)
	if j.inflate < 1.0:
		# Avautuminen: jarrutus kasvaa kankaan täyttyessä.
		j.inflate = minf(1.0, j.inflate + dt / (1.8 if j.reserve else 3.0))
		var vt := FALL_SPEED * pow(1.0 - j.inflate, 2.0) + 7.0
		var k := G / (vt * vt) * rho
		var rel := j.vel - w
		var sp := rel.length()
		rel = (rel + Vector3.DOWN * G * dt) / (1.0 + k * sp * dt)
		j.vel = w + rel
		j.air = maxf(0.0, rel.dot(heading_vec(j.heading)))
		j.sink = -j.vel.y
		j.turn *= 1.0 - minf(1.0, dt * 2.0)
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


## Pisteet: tarkkuus 500, lasku 200, näkymättömyys 200, avaus 100. Volteista saa lisää enintään 100.
static func score(r: Dictionary) -> Dictionary:
	if r.dead:
		return {accuracy = 0, landing = 0, stealth = 0, opening = 0, flips = 0, total = 0}
	var accuracy := roundi(500.0 * pow(clampf(1.0 - (r.dist - 8.0) / 600.0, 0.0, 1.0), 1.6))
	var soft := clampf(1.0 - (r.sink - 1.8) / 6.0, 0.0, 1.0) * clampf(1.25 - r.hspeed / 28.0, 0.0, 1.0)
	var landing := roundi((200.0 if r.surface == "maa" else 60.0) * soft)
	var stealth := roundi(200.0 * (1.0 - clampf(r.detected, 0.0, 1.0)))
	var off := 0.0
	if r.open_agl < r.window[0]:
		off = (r.window[0] - r.open_agl) / 500.0
	elif r.open_agl > r.window[1]:
		off = (r.open_agl - r.window[1]) / 1500.0
	var opening := 0 if r.reserve else roundi(100.0 * clampf(1.0 - off, 0.0, 1.0))
	var flips := flip_score(r.get("flips", 0))
	return {accuracy = accuracy, landing = landing, stealth = stealth, opening = opening, flips = flips,
			total = accuracy + landing + stealth + opening + flips}
