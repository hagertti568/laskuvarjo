class_name Missions
## Tehtävät ja valaistus. Lisää uusi tehtävä kopioimalla yksi lohko listaan.
## coast = aavikkorannikko: suunta sisämaahan ja maalialueen etäisyys rannasta.
## sea = maali on meressä, mountain = vuoristo, ground = maalialueen korkeus merenpinnasta, clearing = tasanteen säde ja reunan loppu.
## task = laskeutumisen jälkeen alkaa maatehtävä: true = radioasema (ground_task.gd), "vanki" = panttivangin pelastus (rescue.gd).
## craft = "helikopteri" vaihtaa koneen.
## Korkeudet ja etäisyydet metreinä, tuuli m/s, suunnat asteina.

const LIST: Array[Dictionary] = [
	{
		id = "koulutus", type = "Peruskurssi", name = "Koulutushyppy",
		brief = "Päivähyppy 4 000 metristä aavikkorannikolla. Opettele poistuminen, vapaapudotus ja laskeutuminen.",
		alt = 4000.0, heading = 20.0, distance = 0.0, open_window = [800.0, 1600.0], open_call = 1300.0,
		wind = {low = 3.0, high = 12.0, to = 60.0, veer = 25.0}, seed = Vector2(3.2, 11.7),
		coast = {inland = 285.0, distance = 1900.0},
		light = "coast", snow = 0.0, cloud_alt = 2300.0, cover = 0.27, cloud_thick = 450.0, radars = [], radar_floor = 0.0,
	},
	{
		id = "halo", type = "HALO", name = "Yön varjo",
		brief = "Yöhyppy 9 000 metristä. Putoa vapaasti ja avaa varjo vasta matalalla: tutka näkee sen yli 1 500 metrissä.",
		alt = 9000.0, heading = 305.0, distance = 0.0, open_window = [700.0, 1500.0], open_call = 1200.0,
		wind = {low = 4.0, high = 24.0, to = 250.0, veer = 40.0}, seed = Vector2(21.4, 5.1),
		light = "night", snow = 0.0, cloud_alt = 3300.0, cover = 0.62, cloud_thick = 900.0, radars = [], radar_floor = 1500.0,
	},
	{
		id = "haho", type = "HAHO", name = "Pitkä liito",
		brief = "Hyppy 8 200 metristä talviaamuna. Avaa varjo heti ja liidä 17 kilometriä maaliin kahden tutkan ohi.",
		alt = 8200.0, heading = 70.0, distance = 17000.0, open_window = [6800.0, 8200.0], open_call = 7800.0,
		wind = {low = 4.0, high = 17.0, to = 75.0, veer = -20.0}, seed = Vector2(40.7, 33.3),
		light = "dawn", snow = 1.0, cloud_alt = 2500.0, cover = 0.58, cloud_thick = 700.0,
		radars = [{along = 11200.0, side = 500.0, r = 2100.0}, {along = 5200.0, side = -900.0, r = 1900.0}],
		radar_floor = 0.0,
	},
	{
		id = "meri", type = "Vesihyppy", name = "Veneiden luo",
		brief = "Päivähyppy 3 000 metristä avomerelle. Laskeudu poijujen keskelle, niin pelastusvene noutaa sinut.",
		alt = 3000.0, heading = 325.0, distance = 0.0, open_window = [800.0, 1600.0], open_call = 1300.0,
		wind = {low = 4.0, high = 13.0, to = 20.0, veer = 20.0}, seed = Vector2(12.6, 3.3),
		coast = {inland = 80.0, distance = -2600.0}, ground = -25.0, sea = true,
		light = "coast", snow = 0.0, cloud_alt = 1900.0, cover = 0.24, cloud_thick = 420.0, radars = [], radar_floor = 0.0,
	},
	{
		id = "kopteri", type = "Helikopteri", name = "Iltahyppy",
		brief = "Hyppy helikopterin rampilta 3 500 metristä auringonlaskussa. Vauhti on pieni, joten putoat melkein suoraan alas.",
		alt = 3500.0, heading = 250.0, distance = 0.0, open_window = [800.0, 1600.0], open_call = 1300.0, craft = "helikopteri",
		wind = {low = 3.0, high = 11.0, to = 200.0, veer = 25.0}, seed = Vector2(7.7, 22.4),
		light = "sunset", snow = 0.0, cloud_alt = 2100.0, cover = 0.30, cloud_thick = 450.0, radars = [], radar_floor = 0.0,
	},
	{
		id = "vuori", type = "Vuoristo", name = "Kapea tasanne",
		brief = "Maali on pieni tasanne 1 700 metrin korkeudella jyrkkien rinteiden välissä. Pidä varjo tasanteen yllä.",
		alt = 4000.0, heading = 140.0, distance = 0.0, open_window = [800.0, 1700.0], open_call = 1400.0,
		wind = {low = 2.5, high = 13.0, to = 100.0, veer = 25.0}, seed = Vector2(0.5, 37.0),
		mountain = true, ground = 1727.0, clearing = Vector2(60.0, 180.0),
		light = "coast", snow = 0.0, cloud_alt = 3700.0, cover = 0.20, cloud_thick = 420.0, radars = [], radar_floor = 0.0,
	},
	{
		id = "maa", type = "Maatehtävä", name = "Hiljainen vieras", task = true,
		brief = "Kuutamohyppy vartioidun radioaseman lähelle. Piilota varjo, hiivi asemalle ja lähde helikopterilla.",
		alt = 4000.0, heading = 215.0, distance = 0.0, open_window = [700.0, 1500.0], open_call = 1200.0,
		wind = {low = 2.5, high = 12.0, to = 330.0, veer = 25.0}, seed = Vector2(21.4, 5.1), clearing = Vector2(420.0, 1300.0),
		light = "moon", snow = 0.0, cloud_alt = 2600.0, cover = 0.20, cloud_thick = 450.0, radars = [], radar_floor = 0.0,
	},
	{
		id = "vanki", type = "Pelastus", name = "Pimeä talo", task = "vanki",
		brief = "Kuuton yö aavikolla. Etsi panttivanki muurien ympäröimästä talosta pimeänäkölaitteella ja saata hänet kotiin.",
		alt = 6000.0, heading = 330.0, distance = 0.0, open_window = [700.0, 1500.0], open_call = 1200.0,
		wind = {low = 2.0, high = 14.0, to = 80.0, veer = 25.0}, seed = Vector2(3.2, 11.7), clearing = Vector2(430.0, 1300.0),
		coast = {inland = 285.0, distance = 9000.0},
		light = "dark", snow = 0.0, cloud_alt = 3600.0, cover = 0.10, cloud_thick = 450.0, radars = [], radar_floor = 0.0,
	},
]

## sun_side = auringon suunta koneen perän suhteen, jotta ramppi avautuu vastavaloon.
## haze = kaukaisen maan sininen utu (oletus sama kuin horizon), saturation = värikylläisyys.
const LIGHTS := {
	coast = {sun_side = 38.0, sun_height = 40.0, sun = Color(1.0, 0.95, 0.86), sun_energy = 2.3,
		ambient = Color(0.52, 0.66, 0.88), ambient_energy = 0.55, zenith = Color(0.09, 0.25, 0.52), horizon = Color(0.62, 0.76, 0.88),
		haze = Color(0.42, 0.58, 0.76), saturation = 0.95,
		fog = 0.000046, mist = 0.00008, exposure = 1.0, night = 0.0, stars = 0.0, glow = 0.35, disc = 14.0,
		cloud_lit = Color(1.0, 0.98, 0.95), cloud_shade = Color(0.52, 0.62, 0.74), lamp = Color(1.0, 0.98, 0.945), lamp_energy = 0.9},
	day = {sun_side = 20.0, sun_height = 21.0, sun = Color(1.0, 0.89, 0.72), sun_energy = 2.0,
		ambient = Color(0.58, 0.68, 0.84), ambient_energy = 0.60, zenith = Color(0.19, 0.34, 0.56), horizon = Color(0.76, 0.79, 0.80),
		fog = 0.000036, mist = 0.00022, exposure = 1.0, night = 0.0, stars = 0.0, glow = 0.50, disc = 14.0,
		cloud_lit = Color(1.0, 0.96, 0.89), cloud_shade = Color(0.50, 0.56, 0.65), lamp = Color(1.0, 0.98, 0.945), lamp_energy = 0.9},
	night = {sun_side = -24.0, sun_height = 25.0, sun = Color(0.62, 0.74, 1.0), sun_energy = 0.20,
		ambient = Color(0.30, 0.42, 0.66), ambient_energy = 0.13, zenith = Color(0.026, 0.042, 0.085), horizon = Color(0.13, 0.17, 0.25),
		fog = 0.000040, mist = 0.00050, exposure = 1.25, night = 1.0, stars = 0.9, glow = 0.16, disc = 3.0,
		cloud_lit = Color(0.36, 0.42, 0.54), cloud_shade = Color(0.075, 0.10, 0.16), lamp = Color(1.0, 0.30, 0.20), lamp_energy = 0.62},
	moon = {sun_side = 150.0, sun_height = 32.0, sun = Color(0.62, 0.74, 1.0), sun_energy = 0.62,
		ambient = Color(0.30, 0.42, 0.66), ambient_energy = 0.36, zenith = Color(0.026, 0.042, 0.085), horizon = Color(0.13, 0.17, 0.25),
		fog = 0.000040, mist = 0.00040, exposure = 1.45, night = 1.0, stars = 0.9, glow = 0.16, disc = 3.0,
		cloud_lit = Color(0.36, 0.42, 0.54), cloud_shade = Color(0.075, 0.10, 0.16), lamp = Color(1.0, 0.30, 0.20), lamp_energy = 0.62},
	dark = {sun_side = 150.0, sun_height = 32.0, sun = Color(0.60, 0.72, 1.0), sun_energy = 0.10,
		ambient = Color(0.30, 0.40, 0.62), ambient_energy = 0.085, zenith = Color(0.012, 0.018, 0.036), horizon = Color(0.045, 0.058, 0.085),
		fog = 0.000040, mist = 0.00040, exposure = 1.2, night = 1.0, stars = 1.0, glow = 0.04, disc = 0.0,
		cloud_lit = Color(0.10, 0.12, 0.17), cloud_shade = Color(0.03, 0.04, 0.06), lamp = Color(1.0, 0.30, 0.20), lamp_energy = 0.62},
	sunset = {sun_side = 12.0, sun_height = 5.5, sun = Color(1.0, 0.54, 0.26), sun_energy = 2.2,
		ambient = Color(0.52, 0.52, 0.62), ambient_energy = 0.50, zenith = Color(0.13, 0.20, 0.42), horizon = Color(0.98, 0.60, 0.38),
		haze = Color(0.66, 0.46, 0.44), saturation = 0.96,
		fog = 0.000038, mist = 0.00035, exposure = 1.0, night = 0.5, stars = 0.0, glow = 0.70, disc = 14.0,
		cloud_lit = Color(1.0, 0.70, 0.50), cloud_shade = Color(0.36, 0.33, 0.48), lamp = Color(1.0, 0.98, 0.945), lamp_energy = 0.85},
	dawn = {sun_side = 15.0, sun_height = 8.0, sun = Color(1.0, 0.68, 0.40), sun_energy = 2.0,
		ambient = Color(0.50, 0.58, 0.80), ambient_energy = 0.50, zenith = Color(0.20, 0.31, 0.50), horizon = Color(0.88, 0.71, 0.60),
		fog = 0.000034, mist = 0.00075, exposure = 1.0, night = 0.35, stars = 0.0, glow = 0.55, disc = 14.0,
		cloud_lit = Color(1.0, 0.83, 0.67), cloud_shade = Color(0.40, 0.44, 0.58), lamp = Color(1.0, 0.36, 0.24), lamp_energy = 0.62},
}


## Tehtävän valaistus: sää voi antaa oman muunnelman.
static func look(m: Dictionary) -> Dictionary:
	return m.get("look", LIGHTS[m.light])
