# Laskuvarjo

Sotilaallinen laskuvarjopeli Godotilla. Hypyt lähtevät C-130-tyyppisen kuljetuskoneen perärampilta, ja kuvakulma on kolmannesta tai ensimmäisestä persoonasta.

## Käynnistys Windowsissa

Valmis peli on yksi tiedosto, `Laskuvarjo.exe`. Kaksoisnapsauta sitä: mitään ei tarvitse asentaa. Windows voi varoittaa tuntemattomasta julkaisijasta, koska peliä ei ole allekirjoitettu. Valitse silloin **Lisätietoja** ja **Suorita joka tapauksessa**.

Oman `.exe`-tiedoston saa Godotista: **Editor > Manage Export Templates** lataa vientipohjat, ja sen jälkeen **Project > Export > Windows > Export Project**. Asetukset ovat valmiina tiedostossa `export_presets.cfg`.

## Avaaminen Godotissa

1. Lataa [Godot 4.8](https://godotengine.org/download) (tavallinen versio, ei .NET).
2. Hae tämä repo koneelle: **Code** ja **Download ZIP**, tai `git clone`.
3. Avaa Godot, valitse **Import** ja valitse tiedosto `project.godot`.
4. Paina **F5**.

## Kampanja

**Operaatio Hiljainen yö** kertoo kadonneen insinöörin etsinnästä kahdeksassa luvussa. Jokaisen lennon edellä on tehtävänanto, ja pisteraja avaa seuraavan luvun. Pisteistä kertyy sotilasarvoja, jotka avaavat savut, raskaan liivin, konepistoolin ja tarkkuuskiväärin. Yksittäisissä tehtävissä kaikki varusteet ovat käytössä heti.

## Tehtävät

| Tehtävä | Korkeus | Idea |
| --- | --- | --- |
| Koulutushyppy | 4 000 m | Päivähyppy aavikkorannikolla, jossa opetellaan ohjaus |
| HALO: Yön varjo | 9 000 m | Pitkä vapaapudotus yöllä, varjo auki vasta alle 1 500 metrissä |
| HAHO: Pitkä liito | 8 200 m | Varjo auki heti, 17 km liitoa kahden tutkan ohi talviaamuna |
| Vesihyppy: Veneiden luo | 3 000 m | Laskeutuminen mereen poijujen keskelle, vene noutaa hyppääjän |
| Helikopteri: Iltahyppy | 3 500 m | Hyppy helikopterin rampilta auringonlaskussa |
| Vuoristo: Kapea tasanne | 4 000 m | Pieni laskeutumispaikka 1 700 metrin korkeudella jyrkkien rinteiden välissä |
| Pelastus: Pimeä talo | 6 000 m | Kuuton yö: panttivanki etsitään talosta pimeänäkölaitteella ryhmän kanssa ja saatetaan helikopterille |
| Maatehtävä: Hiljainen vieras | 4 000 m | Yöhyppy vartioidun radioaseman lähelle, hiipiminen kohteelle ja nouto helikopterilla |

Tehtävä alkaa lyhyellä alkukohtauksella ruumassa. Ohjaus siirtyy sinulle, kun hahmo on noussut penkiltä ja vihreä valo palaa. **Välilyönti** ohittaa kohtauksen.

Pisteet: tarkkuus 500, laskeutuminen 200, näkymättömyys 200 ja varjon avaus 100. Maatehtävästä saa lisäksi enintään 500.

## Ohjaus

| Näppäin | Toiminto |
| --- | --- |
| WASD tai nuolet | Kävely koneessa, asento vapaapudotuksessa, varjon ohjaus |
| Shift | Juoksu koneessa ja maassa |
| Välilyönti | Hyppy rampilta, varjon avaus, loppuveto ennen maata |
| F + W tai S | Voltti eteen tai taakse, rampilta tai vapaapudotuksessa. Pohjassa pyörii niin kauan kuin haluat |
| F + A tai D | Rollaus vasemmalle tai oikealle. Voltin ja rollauksen voi yhdistää |
| C | Viallisen päävarjon katkaisu. Sen jälkeen välilyönti avaa varavarjon |
| F pohjassa maahan tullessa | Kierähdys |
| C maassa | Kyykky päälle ja pois |
| E pohjassa | Maatehtävän teot: varjon piilotus ja laitteen kiinnitys |
| Oikea ja vasen hiiren nappi | Tähtäys ja laukaus maatehtävässä |
| R | Lataus |
| Q | Pelastustehtävässä ryhmä odottaa tai seuraa |
| G, H, Z | Harhautin, savu ja kiikari, jos otit ne mukaan |
| 1, 2, 3, 4 | Asento: vatsallaan, selällään, pää alaspäin, istuen |
| Hiiri | Kameran kääntö |
| V | Ensimmäinen tai kolmas persoona |
| O | Happinaamari (tarvitaan yli 4 200 metrissä) |
| N | Pimeänäkölaite |
| T | Ajan nopeutus 1×, 2×, 4×, 8× |
| M, F11, Esc | Mykistys, koko näyttö, tauko |

Peliohjain toimii myös. Äänenvoimakkuudet löytyvät päävalikon ja taukovalikon kohdasta **Asetukset**. Samassa paikassa on grafiikan laatu: Kevyt, Normaali tai Hieno.

## Vaaratilanteet ja laskeutuminen

Tehtävissä päävarjo pettää joskus koulutushyppyä lukuun ottamatta. Vaaratilanteet saa pois asetuksista. Vapaassa hypyssä niitä voi harjoitella rivin **Varjo** valinnoilla.

- **Punokset kiertyvät:** pidä ruudulla näkyvää näppäintä (A tai D) pohjassa, kunnes kierre aukeaa. Varjon voi myös katkaista.
- **Varjo ei aukea:** katkaise päävarjo C-näppäimellä ja avaa varavarjo välilyönnillä. Varalaukaisin tekee saman 300 metrissä, jos et ehdi.

Aloita loppuveto noin neljässä metrissä. Hyvän loppuvedon jälkeen hyppääjä juoksee vauhdin pois: W jatkaa juoksua ja S pysäyttää. Kovassa vauhdissa kierähdys (F) pelastaa laskun, muuten hyppääjä kaatuu.

## Maatehtävä

Tehtävä **Hiljainen vieras** jatkuu laskeutumisen jälkeen, kunhan laskeudut alle 700 metrin päähän maalista:

1. Kävele varjon luo ja piilota se (E).
2. Hiivi aidatulle radioasemalle ja kiinnitä paikannuslaite kontin seinään (E). Aukot ovat aidan länsi-, etelä- ja itäsivulla.
3. Siirry noutopaikalle, odota helikopteria ja juokse perärampille.

Vartijat näkevät eteensä lampun suuntaan, ja kartta näyttää heidän näkökenttänsä. Kyykyssä sinut näkee vain läheltä, ja kivet, laatikot ja säkit peittävät kokonaan. Juoksu kuuluu kauas. Hälytyksestä pääsee eroon juoksemalla pois näkyvistä. Jos jäät kiinni, maatehtävää voi yrittää uudestaan ilman uutta hyppyä.

Vartijat voi myös kaataa, jos otit aseen. Vaimennettu pistooli kuuluu vain lähelle, mutta karbiini herättää koko aseman. Aseistettua hyppääjää vartijat ampuvat. Aseetonta he yrittävät vain ottaa kiinni. Kunto palautuu, kun pysyt hetken osumatta. Eniten pisteitä saa hiipimällä kenenkään huomaamatta.

## Panttivangin pelastus

**Pimeä talo** kuvataan ensimmäisestä persoonasta, ja pimeänäkölaite menee päälle maassa. Laserit näkyvät vain laitteen läpi, eivätkä vartijat näe niitä.

1. Piilota varjo (E) ja hiivi muurin länsisivun portille. Kaksi ryhmäläistä kulkee jäljessäsi. **Q** käskee heidät odottamaan tai seuraamaan.
2. Pidä E pohjassa: lukot tiirikoidaan, muut ovet aukeavat heti.
3. Pihan itäreunalla on generaattori. Kun katkaiset virran, vartijat näkevät huonosti.
4. Panttivanki on yhdessä kolmesta takahuoneesta. Huone vaihtuu joka yrityksellä.
5. Vapauta panttivanki (E) ja saata hänet noutopaikalle. Helikopterin ääni houkuttelee paikalle auton ja neljä vartijaa, joten puolusta paikkaa laskeutumiseen asti.

Ryhmä ampuu, kun sinä ammut tai kun teidät huomataan.

## Varusteet

Päävalikon **Varusteet** näyttää hahmon ruumassa. Valitse maastopuku, kypärä, varjon väri, ase ja enintään kaksi varustetta:

- **Kiikari** (Z) näyttää kauas.
- **Harhauttimet** (G) piippaavat ja houkuttelevat vartijat luokseen.
- **Savut** (H) peittävät vartijoiden näkyvyyden.
- **Raskas liivi** suojaa osumilta, mutta hidastaa juoksua.

## Vapaa hyppy ja sää

Päävalikon **Vapaa hyppy** on hyppy ilman tehtävää ja pisteitä. Valitse korkeus (2 000, 4 000, 6 000 tai 9 000 m), kuljetuskone tai helikopteri, paikka, sää ja vuorokaudenaika. Lisäksi voit valita, aukeaako varjo normaalisti. Säät ovat selkeä, pilvinen, sivutuuli, lumisade ja ukkonen.

Tehtäviin voi vaihtaa sään tehtävälistan oikean alakulman napista **Tehtävien sää**.

## Rakenne

- `scripts/missions.gd`: tehtävät, tuuli, korkeudet ja valaistus. Helpoin paikka aloittaa muokkaus.
- `scripts/campaign.gd`: kampanjan luvut, tekstit, pisterajat ja sotilasarvot.
- `scripts/rescue.gd` ja `scripts/compound.gd`: panttivangin pelastus sekä talo, ovet ja reitit.
- `scripts/loadout.gd`: maastopuvut, aseet ja varusteet. `scripts/weapon_kit.gd` piirtää aseet ja `scripts/arsenal.gd` hoitaa ampumisen.
- `scripts/weather.gd`: säät ja vuorokaudenajat. Uusi sää syntyy lisäämällä rivi listaan.
- `scripts/free_jump.gd`: vapaan hypyn korkeudet ja paikat.
- `scripts/jump_physics.gd`: vapaapudotuksen ja varjon fysiikka sekä pisteet.
- `scripts/game.gd`: pelin kulku, kamera ja ryhmän muut hyppääjät.
- `scripts/ground_task.gd`: maatehtävän kulku, vartijoiden aistit ja nouto. Vaikeutta säätävät tiedoston alun luvut.
- `scripts/outpost.gd`: radioasema, esteet ja vartijoiden reitit.
- `scripts/intro.gd`: alkukohtauksen ajoitus, kuvakulmat, istumapaikat ja käsimerkit.
- `scripts/aircraft.gd`, `helicopter.gd`, `soldier.gd`, `parachute.gd`: koneet, hyppääjät ja varjo. Liikkeet lasketaan koodissa.
- `tools/build_cabin.py`: ruuman istuimet, kuorma, putket ja muut varusteet. Skripti rakentaa mallin `models/cabin.glb` ja laskee siihen valot valmiiksi.
- `tools/build_vehicles.py`: helikopteri ruumineen, pelastusvene ja partiolaiva. Ne on mallinnettu kokonaan tällä skriptillä.
- `models/`: koneen ja hyppääjän 3D-mallit pelin muodossa. `tools/` sisältää skriptit, joilla ne on tehty alkuperäisistä Blender-tiedostoista.
- `scripts/world.gd` ja `shaders/`: maasto, puut, talot, taivas ja tilavuuspilvet.
- `scripts/texture_kit.gd` ja `mesh_kit.gd`: pintatekstuurit ja materiaalit, jotka luodaan käynnistyksessä.
- `scripts/hud.gd` ja `menu.gd`: mittaristo ja valikot.
- `scripts/sound.gd`: äänet ja radioviestit. Merkkiäänet luodaan käynnistyksessä, muut ovat kansiossa `sounds/`.
- `tools/build_audio.py`: tekee kansion `sounds/` äänet. Radion puhe on tehty Festival-puhesynteesin suomenkielisillä Suopuhe-äänillä.

## Testit

```
godot --headless --path . --import
godot --headless --path . -s tests/test_physics.gd
```

Testi tarkistaa fysiikan ja pelaa kaikki tehtävät läpi automaattiohjauksella.

## Tekijät

3D-malleja on muokattu peliä varten. Lisenssit ja muutokset: `models/TEKIJAT.md`.

- [C-130 Transport](https://blendswap.com/blend/8504), hjmediastudios, CC BY
- [military_character_kit_1.1](https://blendswap.com/blend/27959), Britdawgmasterfunk, CC0
- [Human box model](https://blendswap.com/blend/10222), Galleon, CC0

Fontit: Saira Stencil One ja Barlow Condensed (SIL Open Font License, lisenssit kansiossa `fonts/`).
