# Laskuvarjo

Sotilaallinen laskuvarjopeli Godotilla. Hypyt lähtevät C-130-tyyppisen kuljetuskoneen perärampilta, ja kuvakulma on kolmannesta tai ensimmäisestä persoonasta.

## Käynnistys

1. Lataa [Godot 4.8](https://godotengine.org/download) (tavallinen versio, ei .NET).
2. Hae tämä repo koneelle: **Code** ja **Download ZIP**, tai `git clone`.
3. Avaa Godot, valitse **Import** ja valitse tiedosto `project.godot`.
4. Paina **F5**.

## Tehtävät

| Tehtävä | Korkeus | Idea |
| --- | --- | --- |
| Koulutushyppy | 4 000 m | Päivähyppy, jossa opetellaan ohjaus |
| HALO: Yön varjo | 9 000 m | Pitkä vapaapudotus yöllä, varjo auki vasta alle 1 500 metrissä |
| HAHO: Pitkä liito | 8 200 m | Varjo auki heti, 17 km liitoa kahden tutkan ohi talviaamuna |

Pisteet: tarkkuus 500, laskeutuminen 200, näkymättömyys 200 ja varjon avaus 100.

## Ohjaus

| Näppäin | Toiminto |
| --- | --- |
| WASD tai nuolet | Kävely koneessa, asento vapaapudotuksessa, varjon ohjaus |
| Välilyönti | Hyppy rampilta, varjon avaus, loppuveto ennen maata |
| Hiiri | Kameran kääntö |
| V | Ensimmäinen tai kolmas persoona |
| O | Happinaamari (tarvitaan yli 4 200 metrissä) |
| N | Pimeänäkölaite |
| T | Ajan nopeutus 1×, 2×, 4×, 8× |
| M, F11, Esc | Mykistys, koko näyttö, tauko |

Peliohjain toimii myös. Äänenvoimakkuudet löytyvät päävalikon ja taukovalikon kohdasta **Asetukset**. Samassa paikassa on grafiikan laatu: Kevyt, Normaali tai Hieno.

## Rakenne

- `scripts/missions.gd`: tehtävät, tuuli, korkeudet ja valaistus. Helpoin paikka aloittaa muokkaus.
- `scripts/jump_physics.gd`: vapaapudotuksen ja varjon fysiikka sekä pisteet.
- `scripts/game.gd`: pelin kulku, kamera ja ryhmän muut hyppääjät.
- `scripts/aircraft.gd`, `soldier.gd`, `parachute.gd`: mallit, jotka rakennetaan koodilla. Ne voi myöhemmin korvata omilla 3D-malleilla.
- `scripts/world.gd` ja `shaders/`: maasto, puut, talot, taivas ja tilavuuspilvet.
- `scripts/texture_kit.gd` ja `mesh_kit.gd`: pintatekstuurit ja materiaalit, jotka luodaan käynnistyksessä.
- `scripts/hud.gd` ja `menu.gd`: mittaristo ja valikot.
- `scripts/sound.gd`: äänet, jotka luodaan käynnistyksessä.

## Testit

```
godot --headless --path . --import
godot --headless --path . -s tests/test_physics.gd
```

Testi tarkistaa fysiikan ja pelaa kaikki tehtävät läpi automaattiohjauksella.

Fontit: Saira Stencil One ja Barlow Condensed (SIL Open Font License, lisenssit kansiossa `fonts/`).
