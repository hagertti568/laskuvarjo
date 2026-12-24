"""Tekee äänitiedostot kansioon sounds/: valikkomusiikki, radioliikenne, hengitys, ilmavirta, sade ja ukkonen.

    python build_audio.py ../sounds [viesti ...]

Vaatii: numpy, ffmpeg sekä puhetta varten festival ja äänet festvox-suopuhe-mv ja festvox-suopuhe-lj.
"""
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np

OUT = Path(sys.argv[1])
RATE = 32000
rng = np.random.default_rng(7)
TAU = 2 * np.pi

MASTER, SECOND, THIRD = ("hy_fi_mv_diphone", 0.97), ("suo_fi_lj_diphone", 1.0), ("hy_fi_mv_diphone", 1.13)
RADIO = {
    "minuutti": (MASTER, "Minuutti hyppyyn."),
    "naamarit": (MASTER, "Tarkistakaa happinaamarit."),
    "ramppi": (MASTER, "Ramppi aukeaa. Kaikki valmiina?"),
    "valmis_2": (SECOND, "Kakkonen valmis."),
    "valmis_3": (THIRD, "Kolmonen valmis."),
    "ylos": (MASTER, "Nouskaa ylös."),
    "hyppaa": (MASTER, "Vihreä valo. Hyppää!"),
    "ulkona_2": (SECOND, "Kakkonen ulkona."),
    "ulkona_3": (THIRD, "Kolmonen ulkona."),
    "avaa": (MASTER, "Avaa varjo!"),
    "auki_2": (SECOND, "Kakkosella varjo auki."),
    "auki_3": (THIRD, "Kolmosella varjo auki."),
    "maali": (SECOND, "Maali näkyvissä. Kääntykää vastatuuleen."),
    "maassa_2": (SECOND, "Kakkonen maassa. Kaikki kunnossa."),
    "maassa_3": (THIRD, "Kolmonen maassa."),
    "koossa": (MASTER, "Ryhmä koossa. Hyvä hyppy."),
    "tutka": (MASTER, "Varoitus. Tutka havaitsi teidät."),
    "ukkonen": (MASTER, "Huomio. Ukkosrintama hyppyalueella."),
    "lumisade": (MASTER, "Lumisadetta. Näkyvyys on heikko."),
    "vedessa_2": (SECOND, "Kakkonen vedessä. Kaikki kunnossa."),
    "vedessa_3": (THIRD, "Kolmonen vedessä."),
    "veneet": (SECOND, "Veneet näkyvissä. Kääntykää vastatuuleen."),
    "vene": (("suo_fi_lj_diphone", 0.93), "Näemme teidät. Vene on tulossa."),
    "vuori": (MASTER, "Tiukka laskeutumispaikka. Varokaa rinteitä."),
    "kierre": (MASTER, "Punokset kiertyivät. Potki kierre auki."),
    "suikale": (MASTER, "Päävarjo ei aukea. Katkaise päävarjo."),
    "perassa": (SECOND, "Olemme perässäsi. Mennään hiljaa."),
    "sisalla": (THIRD, "Olemme sisällä. Tutkitaan huoneet."),
    "virta": (THIRD, "Virrat poikki. Nyt on pimeää."),
    "loytyi": (SECOND, "Panttivanki löytyi."),
    "vapaa": (THIRD, "Panttivanki on kunnossa. Pois täältä."),
    "ajoneuvo": (THIRD, "Ajoneuvo lähestyy. Pitäkää asemat."),
    "odotamme": (SECOND, "Odotamme tässä."),
    "seuraamme": (SECOND, "Seuraamme."),
    "piilota": (SECOND, "Piilottakaa varjot."),
    "kohde": (MASTER, "Edetkää radioasemalle. Varokaa vartijoita."),
    "laite": (MASTER, "Laite toimii. Siirtykää noutopaikalle."),
    "nouto": (("suo_fi_lj_diphone", 0.93), "Olemme tulossa. Laskeudumme pian."),
    "halytys": (SECOND, "Teidät havaittiin. Juokse suojaan!"),
    "kyydissa": (("suo_fi_lj_diphone", 0.93), "Kaikki kyydissä. Lähdemme."),
    "vara": (SECOND, "Varavarjo auki. Hyvin hoidettu."),
    "sivutuuli": (MASTER, "Kova sivutuuli. Varokaa laskeutumista."),
}


def save(name, x, quality=4, channels=1, rate=RATE):
    x = np.clip(x, -1, 1)
    raw = (x * 32000).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(rate), "-ac", str(channels), "-i", "-",
                    "-map_metadata", "-1", "-fflags", "+bitexact", "-c:a", "libvorbis", "-q:a", str(quality), str(OUT / f"{name}.ogg")], input=raw, check=True)
    print(name, round(len(x) / rate, 1), "s", "huippu %.2f" % np.abs(x).max(), "taso %.3f" % np.sqrt((x ** 2).mean()))


def band(x, low, high, soft=0.25, rate=RATE):
    """Kaistanpäästö taajuustasossa. Tulos on saumaton silmukka."""
    f = np.fft.rfftfreq(len(x), 1 / rate)
    f[0] = 1e-3
    g = 1 / (1 + (low / f) ** (2 / soft)) / (1 + (f / high) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(x, axis=0) * (g if x.ndim == 1 else g[:, None]), len(x), axis=0)


def noise(sec, low, high, soft=0.25):
    x = band(rng.normal(size=int(sec * RATE)), low, high, soft)
    return x / np.abs(x).max()


def smooth(a, b, t):
    t = np.clip((t - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- Radio -------------------------------------------------------------------------

def speech(voice, text):
    with tempfile.TemporaryDirectory() as d:
        (Path(d) / "t.txt").write_text(text, "latin-1")
        subprocess.run(["text2wave", "-eval", f"(voice_{voice[0]})", f"{d}/t.txt", "-o", f"{d}/t.wav"], check=True, capture_output=True)
        with wave.open(f"{d}/t.wav") as w:
            x = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768
            rate = w.getframerate()
    n = int(len(x) / rate * RATE / voice[1] / 1.06)
    return np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x)


def radio(voice, text):
    x = speech(voice, text)
    x = x / np.abs(x).max()
    n = len(x) + int(0.42 * RATE)
    y = np.zeros(n)
    y[int(0.16 * RATE):int(0.16 * RATE) + len(x)] = x
    y = band(y, 380, 2700, 0.18)
    y = np.tanh(y / np.abs(y).max() * 3.2) * 0.62
    t = np.arange(n) / RATE
    hiss = noise(n / RATE + 0.01, 500, 3400)[:n] * 0.10
    hiss *= 1 + 0.5 * np.sin(t * TAU * 1.3)
    # Kantoaallon avaus ja sulkeutuva kohina
    click = noise(n / RATE + 0.01, 700, 3800)[:n]
    hiss += click * 0.40 * (np.exp(-t * 60) + np.exp(-np.maximum(t - (t[-1] - 0.13), 0) * 26) * (t > t[-1] - 0.13))
    y = band(y + hiss, 300, 3000, 0.2)
    edge = np.minimum(1, np.minimum(t, t[-1] - t) / 0.004)
    return y / np.abs(y).max() * 0.80 * edge


# --- Luonto ja varusteet --------------------------------------------------------------

def breath():
    """Yksi hengitys naamarin läpi: venttiilin naksahdus, sisään ja pehmeämpi ulos."""
    n = int(3.6 * RATE)
    t = np.arange(n) / RATE
    inhale = smooth(0.05, 0.45, t) * (1 - smooth(1.05, 1.40, t))
    exhale = smooth(1.62, 1.85, t) * (1 - smooth(2.2, 3.35, t))
    x = noise(3.6, 900, 3600) * inhale * 0.55 + noise(3.6, 260, 1100) * exhale * 0.75
    x += noise(3.6, 90, 240) * exhale * 0.25
    for at, g in [(0.04, 0.35), (1.44, 0.28), (1.60, 0.40)]:
        x += noise(3.6, 1200, 5000) * g * np.where(t > at, np.exp(-np.maximum(t - at, 0) * 170), 0)
    return x * 0.8


def air():
    """Ilmavirran korkea suhina kypärän ympärillä, puuskainen."""
    n = 6 * RATE
    t = np.arange(n) / n
    slow = 1 + 0.35 * np.sin(TAU * 7 * t) * np.sin(TAU * 3 * t + 1) + 0.20 * np.sin(TAU * 31 * t + np.sin(TAU * 5 * t) * 2)
    x = noise(6, 700, 5200, 0.6) * 0.55 * slow + noise(6, 60, 260, 0.4) * 0.45 * (1 + 0.5 * np.sin(TAU * 23 * t + 2))
    return x / np.abs(x).max() * 0.85


def rain():
    x = noise(5, 900, 9000, 0.7) * 0.35
    for _ in range(900):
        i, l = rng.integers(0, len(x) - 900), rng.integers(120, 700)
        k = np.arange(l) / RATE
        x[i:i + l] += np.sin(TAU * rng.uniform(900, 3200) * k) * np.exp(-k * rng.uniform(150, 420)) * rng.uniform(0.02, 0.22)
    return x / np.abs(x).max() * 0.7


def thunder(near):
    sec = 6.5 if near else 8.0
    n = int(sec * RATE)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    if near:
        x += noise(sec, 250, 6000, 0.6) * np.exp(-t * 7) * 1.1 * (1 + 0.8 * np.sin(TAU * 23 * t) * np.exp(-t * 3))
    for _ in range(9 if near else 12):
        at, w = rng.uniform(0.0, sec * 0.55), rng.uniform(0.25, 1.1)
        x += noise(sec, 28, rng.uniform(90, 260), 0.5) * rng.uniform(0.3, 1.0) * np.where(t > at, (1 - np.exp(-(t - at).clip(0) * 14)) * np.exp(-(t - at).clip(0) / w), 0)
    x *= smooth(0, 0.01 if near else 0.6, t) * (1 - smooth(sec - 1.8, sec, t))
    return np.tanh(x / np.abs(x).max() * 1.6) * 0.92


# --- Valikkomusiikki -----------------------------------------------------------------

BEAT = 60 / 76
BARS = 16
CHORDS = [(38, 50, 53, 57), (34, 50, 53, 58), (41, 48, 53, 57), (36, 48, 52, 55), (38, 50, 53, 57), (34, 50, 53, 58), (43, 50, 55, 58), (45, 49, 52, 57)]
MELODY = [(8, 0, 2.5, 62), (8, 2.5, 0.5, 64), (8, 3, 1, 65), (9, 0, 3, 62), (9, 3, 1, 58), (10, 0, 2, 60), (10, 2, 2, 65), (11, 0, 3.6, 64),
          (12, 0, 2, 65), (12, 2, 1, 67), (12, 3, 1, 69), (13, 0, 3, 70), (13, 3, 1, 69), (14, 0, 2, 67), (14, 2, 2, 62), (15, 0, 3.8, 61)]
hz = lambda m: 440 * 2 ** ((m - 69) / 12)


def music():
    rate = 44100
    n = int(BARS * 4 * BEAT * rate)
    mix = np.zeros((n, 2))

    def put(at, x, pan=0.0, gain=1.0):
        i = (int(at * rate) + np.arange(len(x))) % n            # häntä kiertää alkuun: silmukka on saumaton
        mix[i, 0] += x * gain * np.sqrt((1 - pan) / 2)
        mix[i, 1] += x * gain * np.sqrt((1 + pan) / 2)

    def tone(m, sec, partials, attack, release, detune=0.0, vib=0.0):
        t = np.arange(int((sec + release) * rate)) / rate
        f = hz(m) * (1 + detune)
        ph = TAU * f * t + vib * np.sin(TAU * 4.8 * t) * np.minimum(1, t / 0.7)
        x = sum(a * np.sin(ph * (k + 1) + k * 1.3) for k, a in enumerate(partials) if f * (k + 1) < 9000)
        return x * np.minimum(1, t / attack) * np.where(t > sec, np.exp(-(t - sec).clip(0) / release * 4), 1)

    strings = [1 / (k + 1) ** 1.5 for k in range(12)]
    short = [1 / (k + 1) ** 1.15 for k in range(14)]
    horn = [1.0, 0.75, 0.55, 0.30, 0.16, 0.08, 0.04]
    drum = lambda sec, f0, f1, d: (lambda t: np.sin(TAU * (f1 * t + (f0 - f1) / 18 * (1 - np.exp(-18 * t)))) * np.exp(-t * d))(np.arange(int(sec * rate)) / rate)
    for bar in range(BARS):
        chord, at = CHORDS[bar % 8], bar * 4 * BEAT
        full = bar >= 8
        for v, m in enumerate(chord):
            for d in (-0.0022, 0.0017):
                put(at, tone(m, 4 * BEAT, strings, 0.7, 1.1, d, 0.12), pan=(-0.6, 0.5, -0.2, 0.7)[v], gain=0.075 if v else 0.12)
        put(at, tone(chord[0] - 12, 4 * BEAT, [1, 0.35, 0.12], 0.2, 0.8), gain=0.16)
        # Jousien sykkivä kuvio, joka vahvistuu toisella kierroksella
        for k in range(8):
            m = chord[[1, 1, 2, 1, 3, 1, 2, 1][k]]
            put(at + k * BEAT / 2, tone(m, 0.10, short, 0.008, 0.22), pan=0.35 if k % 2 else -0.35, gain=(0.11 if full else 0.065) * (1.25 if k % 4 == 0 else 0.85))
        hits = [(0, 1.0), (2.5, 0.55), (3, 0.7)] if full else ([(0, 0.7)] if bar >= 4 else [(0, 0.4)] if bar % 2 == 0 else [])
        for b, g in hits:
            put(at + b * BEAT, drum(1.1, 120, 46, 5.0), gain=0.55 * g)
            put(at + b * BEAT, band(rng.normal(size=int(0.12 * rate)), 200, 1800, 0.5, rate) * np.exp(-np.arange(int(0.12 * rate)) / rate * 45), gain=0.45 * g)
        if full:
            for b, g in [(1, 0.5), (1.75, 0.18), (3.5, 0.24), (3.75, 0.4)]:
                l = int(0.22 * rate)
                put(at + b * BEAT, band(rng.normal(size=l), 900, 7000, 0.5, rate) * np.exp(-np.arange(l) / rate * 24), pan=0.15, gain=0.20 * g)
    for bar, b, sec, m in MELODY:
        for shift, g in ((0, 0.17), (-12, 0.09)):
            put((bar * 4 + b) * BEAT, tone(m + shift, sec * BEAT * 0.94, horn, 0.09, 0.35, 0, 0.10), pan=-0.1, gain=g)
    # Suuri tila: hiipuva kohina, joka kiertää silmukan ympäri
    l = int(2.8 * rate)
    t = np.arange(l) / rate
    for c in range(2):
        ir = np.zeros(n)
        ir[:l] = band(rng.normal(size=l), 150, 4200, 0.6, rate) * np.exp(-t * 2.3) * np.minimum(1, t / 0.012)
        ir /= np.sqrt((ir ** 2).sum())
        wet = np.fft.irfft(np.fft.rfft(mix[:, c]) * np.fft.rfft(ir), n)
        mix[:, c] = mix[:, c] * 0.8 + wet * 0.42
    return np.tanh(mix / np.abs(mix).max() * 1.5) * 0.85


if len(sys.argv) > 2:      # vain nimetyt radioviestit
    RADIO = {k: RADIO[k] for k in sys.argv[2:]}
for name, (voice, text) in RADIO.items():
    save("radio_" + name, radio(voice, text), 2)
if len(sys.argv) > 2:
    sys.exit()
save("breath", breath(), 3)
save("air", air(), 3)
save("rain", rain(), 3)
save("thunder_near", thunder(True), 3)
save("thunder_far", thunder(False), 3)
save("music", music(), 4, 2, 44100)
