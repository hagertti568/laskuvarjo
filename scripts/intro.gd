class_name Intro
## Tehtävän alkukohtaus: kuvakulmat, käsimerkit ja aikataulu. Ajat sekunteina tehtävän alusta,
## paikat koneen koordinaateissa (perä +Z, lattia y = 0).

const RAMP_TIME := 8.0          ## Ramppi alkaa aueta
const GREEN_TIME := 16.4        ## Vihreä valo syttyy
const CONTROL_TIME := 17.4      ## Pelaaja saa ohjauksen
const RISE_LENGTH := 1.7

## Istumapaikat: pelaaja ja kolme ryhmäläistä kaksi ja kaksi vastakkain. x = istuin, aisle = paikka käytävällä.
const PLAYER_SEAT := {x = -1.10, z = -1.2, aisle = 0.0, rise = 15.0}
const TEAM_SEATS := [
	{x = -1.10, z = 0.4, aisle = -0.55, rise = 14.6},
	{x = 1.10, z = 0.4, aisle = 0.50, rise = 14.9},
	{x = 1.10, z = -1.2, aisle = 0.55, rise = 15.3},
]
const MASTER := Vector3(0.72, 0, 3.3)

## Kuvat: [alku, kamera alussa, kamera lopussa, kohde alussa, kohde lopussa, kuvakulma]
const SHOTS := [
	[0.0, Vector3(23, 1.0, -21), Vector3(26, 4.0, -8), Vector3(0, 1.5, -1), Vector3(0, 1.5, 0), 48.0],
	[3.6, Vector3(0.10, 1.75, -4.9), Vector3(0.0, 1.60, -3.9), Vector3(0, 1.05, 1.5), Vector3(0.1, 1.05, 1.5), 62.0],
	[7.4, Vector3(-0.45, 1.30, 0.75), Vector3(-0.38, 1.34, 0.95), Vector3(0.66, 1.32, 3.3), Vector3(0.62, 1.34, 3.3), 46.0],
	[10.6, Vector3(0.62, 1.25, -2.5), Vector3(0.52, 1.20, -2.25), Vector3(-0.95, 0.92, -0.7), Vector3(-0.95, 0.94, -0.6), 58.0],
	[13.6, Vector3(0.25, 0.75, -4.6), Vector3(0.05, 1.35, -4.2), Vector3(0.0, 1.1, 2.0), Vector3(0.0, 1.2, 2.0), 64.0],
]


static func shot_index(t: float) -> int:
	var k := 0
	for i in SHOTS.size():
		if t >= SHOTS[i][0]: k = i
	return k


## Kamera hetkellä t: {pos, at, fov}
static func camera(t: float) -> Dictionary:
	var i := shot_index(t)
	var s: Array = SHOTS[i]
	var end: float = SHOTS[i + 1][0] if i + 1 < SHOTS.size() else CONTROL_TIME
	var k := smoothstep(-0.25, 1.25, (t - s[0]) / (end - s[0]))
	return {pos = s[1].lerp(s[2], k), at = s[3].lerp(s[4], k), fov = s[5]}


## Käsimerkki näkyy pehmeästi alkaen ja päättyen välillä a..b.
static func _window(t: float, a: float, b: float) -> float:
	return smoothstep(a, a + 0.45, t) * (1.0 - smoothstep(b - 0.4, b, t))


## Hyppymestarin merkit: yksi sormi, peukalo, nouskaa ylös, osoitus rampille.
static func master_signs(body: Soldier, t: float) -> void:
	body.gesture("one", _window(t, 4.6, 7.2))
	body.gesture("thumb", _window(t, 8.6, 10.6))
	body.gesture("rise", _window(t, 13.7, 15.9), sin((t - 13.7) * 5.0) * 0.5 + 0.5)
	body.gesture("point", smoothstep(GREEN_TIME - 0.1, GREEN_TIME + 0.4, t))


## Ryhmä kuittaa peukalolla, kukin hieman eri aikaan. order 0 = pelaaja.
static func reply(body: Soldier, t: float, order: int) -> void:
	body.gesture("thumb", _window(t, 11.1 + order * 0.35, 13.3 + order * 0.12))


## 0 = istuu, 1 = seisoo käytävällä
static func risen(t: float, seat: Dictionary) -> float:
	return clampf((t - seat.rise) / RISE_LENGTH, 0.0, 1.0)


## Asettaa hyppääjän istumaan tai nousemaan. Palauttaa paikan ja suunnan (0 = kohti perää).
static func seat_pose(body: Soldier, t: float, seat: Dictionary) -> Dictionary:
	var k := risen(t, seat)
	if k < 0.5: body.pose("bench", 1.0, "rise", smoothstep(0.0, 0.5, k))
	else: body.pose("rise", 1.0, "stand", smoothstep(0.5, 1.0, k))
	body.show_toggles(false)
	body.sitting = k < 0.4
	var out := smoothstep(0.35, 1.0, k)
	var side := -PI * 0.5 if seat.x < 0.0 else PI * 0.5
	return {local = Vector3(lerpf(seat.x, seat.aisle, out), 0, seat.z), face = lerpf(side, 0.0, smoothstep(0.45, 1.0, k))}
