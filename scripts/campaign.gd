class_name Campaign
## Kampanja: luvut järjestyksessä, tehtävänannot, sotilasarvot ja tallennus.
## Uuden luvun voi lisätä kopioimalla yhden lohkon. mission = tehtävän tunnus tiedostossa missions.gd,
## weather = sää (tyhjä = tehtävän oma), need = pisteraja, jolla seuraava luku avautuu.

const NAME := "Operaatio Hiljainen yö"
const SECTION := "kampanja"

const CHAPTERS := [
	{mission = "koulutus", name = "Kelpoisuuskoe", weather = "", need = 500,
		text = "Sinut on kutsuttu ryhmään, joka hyppää sinne, minne muut eivät pääse. Ensin pitää näyttää, että hallitset varjon.\n\nHyppää aavikkorannikolle, avaa varjo ajoissa ja laskeudu merkille.",
		done = "Hyväksytty. Tervetuloa ryhmään."},
	{mission = "kopteri", name = "Tyhjä auto", weather = "", need = 550,
		text = "Insinööri Kallio on kadonnut vesihankkeen työmaalta. Auto löytyi tien varresta ovet auki, eikä kukaan ole ottanut kadonneesta vastuuta.\n\nHyppää helikopterista löytöpaikalle ennen pimeää ja tutki jäljet ryhmän kanssa.",
		done = "Renkaanjäljet vievät rannikolle. Kalliota kuljetetaan meritse."},
	{mission = "meri", name = "Jäljet vedessä", weather = "pilvinen", need = 550,
		text = "Kalastajat näkivät yöllä veneen, joka kulki ilman valoja. Oma alus odottaa avomerellä ja tarvitsee teidät mukaansa.\n\nLaskeudu veneiden viereen. Mitä lähemmäs pääset, sitä nopeammin takaa-ajo alkaa.",
		done = "Vene löytyi tyhjänä. Lokikirjassa on koordinaatit vuoristoon."},
	{mission = "vuori", name = "Tähystyspaikka", weather = "sivutuuli", need = 500,
		text = "Koordinaatit osoittavat laaksoon, jota vartioidaan ympäri vuorokauden. Kapealta tasanteelta näkee koko laakson.\n\nTasanteella tuulee sivusta. Jos ajaudut rinteeseen, tähystys jää tekemättä.",
		done = "Laaksosta lähetetään radioviestejä joka yö. Lähetin on siirrettävä."},
	{mission = "halo", name = "Kuuntelijat", weather = "", need = 550,
		text = "Radioviestit pitää kuunnella läheltä, mutta tutka valvoo kaikkea yli 1 500 metrissä.\n\nPutoa pimeässä yhdeksästä kilometristä ja avaa varjo vasta tutkan alla. Muista happinaamari.",
		done = "Viestit tulevat metsän keskellä olevalta radioasemalta."},
	{mission = "maa", name = "Radioasema", weather = "", need = 650, task = true,
		text = "Radioasema välittää käskyt sinne, missä Kalliota pidetään. Paikannuslaite sen kyljessä paljastaa, minne viestit menevät.\n\nHiivi asemalle, kiinnitä laite ja poistu. Jos kukaan ei huomaa sinua, he eivät ehdi siirtää panttivankia.",
		done = "Laite lähettää. Viestit menevät aavikolle, yksinäiseen taloon."},
	{mission = "haho", name = "Tutkien ohi", weather = "", need = 550,
		text = "Ennen iskua ryhmän varusteet on vietävä rajan yli. Kone ei saa lähestyä, joten matka tehdään varjolla.\n\nAvaa varjo heti ja liidä 17 kilometriä kahden tutkan välistä.",
		done = "Varusteet ovat perillä. Talossa palaa valo, ja Kallio on nähty ikkunassa."},
	{mission = "vanki", name = "Pimeä talo", weather = "", need = 700, task = true,
		text = "Tänä yönä ei ole kuuta. Kallio on yhdessä talon kolmesta takahuoneesta, ja vartijoita on ainakin kahdeksan.\n\nMenkää sivuportista. Generaattori on pihan itäreunalla: kun virta katkeaa, vain te näette. Tutkikaa huoneet yksi kerrallaan ja tuokaa Kallio kotiin.",
		done = "Kallio on kotona. Operaatio on päättynyt."},
]

## Sotilasarvot ja kokonaispisteet, joilla ne saa.
const RANKS := [["Korpraali", 0], ["Alikersantti", 1200], ["Kersantti", 2600], ["Ylikersantti", 4200], ["Vääpeli", 6000]]

var points: Array[int] = []     ## Paras tulos jokaisesta läpäistystä luvusta järjestyksessä


static func chapter_mission(i: int) -> int:
	for k in Missions.LIST.size(): if Missions.LIST[k].id == CHAPTERS[i].mission: return k
	return 0


## Ensimmäinen läpäisemätön luku.
func next() -> int:
	return mini(points.size(), CHAPTERS.size() - 1)


func finished() -> bool:
	return points.size() == CHAPTERS.size()


func total() -> int:
	var sum := 0
	for p in points: sum += p
	return sum


func rank() -> int:
	return rank_for(total())


static func rank_for(sum: int) -> int:
	var r := 0
	for i in RANKS.size(): if sum >= RANKS[i][1]: r = i
	return r


## Kirjaa luvun tuloksen. Palauttaa {passed, why, promoted, unlocked} arviosivua varten.
func record(i: int, r: Dictionary, s: Dictionary) -> Dictionary:
	var c: Dictionary = CHAPTERS[i]
	var before := rank()
	if r.is_empty() or s.is_empty(): return {passed = false, why = "Hyppy jäi kesken."}
	if r.dead: return {passed = false, why = "Yritä uudestaan."}
	if c.get("task", false) and not r.get("task", {}).get("done", false): return {passed = false, why = "Maatehtävä pitää viedä loppuun."}
	if s.total < c.need: return {passed = false, why = "Tarvitset vähintään %d pistettä." % c.need}
	if i < points.size(): points[i] = maxi(points[i], s.total)
	elif i == points.size(): points.append(int(s.total))
	var now := rank()
	var news := []
	for e in Loadout.WEAPON + Loadout.GEAR:
		if e.get("rank", 0) > before and e.get("rank", 0) <= now: news.append(e.name.to_lower())
	return {passed = true, why = c.done, promoted = RANKS[now][0] if now > before else "", unlocked = news}


func load_from(path: String) -> void:
	points.clear()
	var f := ConfigFile.new()
	if f.load(path) != OK: return
	for p in f.get_value(SECTION, "pisteet", []): if points.size() < CHAPTERS.size(): points.append(int(p))


func save_to(path: String) -> void:
	var f := ConfigFile.new()
	f.load(path)
	f.set_value(SECTION, "pisteet", points)
	f.save(path)
