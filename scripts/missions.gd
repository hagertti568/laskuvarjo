class_name Missions
## Tehtävät ja valaistus. Lisää uusi tehtävä kopioimalla yksi lohko listaan.
## Korkeudet ja etäisyydet metreinä, tuuli m/s, suunnat asteina.

const LIST: Array[Dictionary] = [
	{
		id = "koulutus", type = "Peruskurssi", name = "Koulutushyppy",
		brief = "Päivähyppy 4 000 metristä. Opettele poistuminen rampilta, vapaapudotus ja laskeutuminen maalimerkille.",
		alt = 4000.0, heading = 20.0, distance = 0.0, open_window = [800.0, 1600.0], open_call = 1300.0,
		wind = {low = 3.0, high = 12.0, to = 60.0, veer = 25.0}, seed = Vector2(3.2, 11.7),
		light = "day", snow = 0.0, cloud_alt = 2300.0, cover = 0.34, radars = [], radar_floor = 0.0,
	},
	{
		id = "halo", type = "HALO", name = "Yön varjo",
		brief = "Yöhyppy 9 000 metristä. Putoa vapaasti ja avaa varjo vasta matalalla: tutka näkee sen yli 1 500 metrissä.",
		alt = 9000.0, heading = 305.0, distance = 0.0, open_window = [700.0, 1500.0], open_call = 1200.0,
		wind = {low = 4.0, high = 24.0, to = 250.0, veer = 40.0}, seed = Vector2(21.4, 5.1),
		light = "night", snow = 0.0, cloud_alt = 3300.0, cover = 0.62, radars = [], radar_floor = 1500.0,
	},
	{
		id = "haho", type = "HAHO", name = "Pitkä liito",
		brief = "Hyppy 8 200 metristä talviaamuna. Avaa varjo heti ja liidä 17 kilometriä maaliin kahden tutkan ohi.",
		alt = 8200.0, heading = 70.0, distance = 17000.0, open_window = [6800.0, 8200.0], open_call = 7800.0,
		wind = {low = 4.0, high = 17.0, to = 75.0, veer = -20.0}, seed = Vector2(40.7, 33.3),
		light = "dawn", snow = 1.0, cloud_alt = 2500.0, cover = 0.50,
		radars = [{along = 11200.0, side = 500.0, r = 2100.0}, {along = 5200.0, side = -900.0, r = 1900.0}],
		radar_floor = 0.0,
	},
]

## sun_side = auringon suunta koneen perän suhteen, jotta ramppi avautuu vastavaloon.
const LIGHTS := {
	day = {sun_side = 24.0, sun_height = 34.0, sun = Color(1.0, 0.95, 0.86), sun_energy = 1.7,
		ambient = Color(0.62, 0.74, 0.92), ambient_energy = 0.75, zenith = Color(0.16, 0.36, 0.68), horizon = Color(0.74, 0.83, 0.90),
		fog = 0.000030, exposure = 1.0, night = 0.0, stars = 0.0, glow = 0.45, disc = 14.0,
		cloud_lit = Color(1.0, 0.99, 0.96), cloud_shade = Color(0.66, 0.72, 0.80), lamp = Color(1.0, 0.93, 0.78), lamp_energy = 0.35},
	night = {sun_side = -28.0, sun_height = 26.0, sun = Color(0.62, 0.74, 1.0), sun_energy = 0.16,
		ambient = Color(0.30, 0.42, 0.68), ambient_energy = 0.14, zenith = Color(0.030, 0.048, 0.10), horizon = Color(0.13, 0.18, 0.27),
		fog = 0.000034, exposure = 1.25, night = 1.0, stars = 0.9, glow = 0.20, disc = 3.0,
		cloud_lit = Color(0.27, 0.33, 0.44), cloud_shade = Color(0.09, 0.12, 0.18), lamp = Color(1.0, 0.10, 0.05), lamp_energy = 0.7},
	dawn = {sun_side = 18.0, sun_height = 9.0, sun = Color(1.0, 0.74, 0.48), sun_energy = 1.7,
		ambient = Color(0.55, 0.62, 0.82), ambient_energy = 0.5, zenith = Color(0.19, 0.31, 0.54), horizon = Color(0.92, 0.76, 0.66),
		fog = 0.000030, exposure = 1.0, night = 0.2, stars = 0.0, glow = 0.55, disc = 14.0,
		cloud_lit = Color(1.0, 0.86, 0.74), cloud_shade = Color(0.50, 0.52, 0.64), lamp = Color(1.0, 0.16, 0.08), lamp_energy = 0.6},
}
