"""The original soundtrack of Harbor Hook (#108), written as code.

Writes MIDI, renders each stem (melody, bed, percussion) with FluidSynth, mixes
and encodes them. Loops are rendered twice and the second pass is kept, so the
tail of the last bar already rings under the first one: the seam is clean.

  python tools/soundtrack/compose.py            all tracks
  python tools/soundtrack/compose.py night      one track

Needs numpy, ffmpeg, FluidSynth 2 (FLUIDSYNTH=path) and the GeneralUser GS sound
bank (SOUNDFONT=path). Writes to exports/soundtrack/ (git-ignored); copy the mixes
you want to game/assets/audio/music/ or stingers/. All tracks share one theme.
"""
import concurrent.futures as cf
import os
import random
import re
import struct
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parents[2] / "exports" / "soundtrack"
SYNTH = os.environ.get("FLUIDSYNTH", "fluidsynth")
FONT = os.environ.get("SOUNDFONT", "GeneralUser-GS.sf2")
RATE = 44100
TPQ = 480
STEMS = ("melody", "bed", "percussion")

PIANO, GLOCK, DULCIMER, HARMONIUM, ACCORDION, NYLON, STEEL = 0, 9, 15, 20, 21, 24, 25
BASS, CELLO, STRINGS, WHISTLE, FIDDLE, HARP, TAIKO = 32, 42, 48, 74, 110, 46, 116  # recorder: closest to a tin whistle
DRUMS = -1

NOTE = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
CHORDS = {
    "D": "d f# a", "G": "g b d", "A": "a c# e", "Bm": "b d f#", "Em": "e g b", "F#m": "f# a c#", "C": "c e g",
    "Dm": "d f a", "Bb": "bb d f", "Cm": "c eb g", "F": "f a c", "Gm": "g bb d", "Am": "a c e",
}


def pitch(name):
    m = re.fullmatch(r"([a-g])([#b]?)(-?\d)", name.lower())
    return NOTE[m[1]] + {"#": 1, "b": -1, "": 0}[m[2]] + 12 * (int(m[3]) + 1)


def pcs(chord):
    return [pitch(n + "4") % 12 for n in CHORDS[chord].split()]


def near(pc, low):
    """The first note of that pitch class at or above low."""
    return low + (pc - low) % 12


class Part:
    def __init__(self, stem, program, vol=100, pan=64, reverb=50, bend=0.0):
        self.stem, self.program, self.vol, self.pan, self.reverb = stem, program, vol, pan, reverb
        self.notes = []   # beat, length, pitch, velocity
        self.swells = []  # beat, length, from, to

    def add(self, at, length, p, vel):
        self.notes.append((at, length, p, vel))

    def tune(self, at, text, unit=1.0, vel=88, shift=0, legato=0.96, swell=False, accent=0):
        """'d5:1.5 e5:.5 r:1' in units of beats. Returns the end."""
        for tok in text.replace("|", " ").split():
            name, _, length = tok.partition(":")
            length = float(length or 1) * unit
            if name != "r":
                strong = accent if abs((at / (unit * 4)) % 1) < 1e-6 else 0
                self.add(at, length * legato, pitch(name) + shift, vel + strong)
                if swell and length >= 1.5:
                    self.swells.append((at, length, 92, 116))
            at += length
        return at


class Song:
    def __init__(self, name, title, bpm, beats, bar, loop=True, lufs=-16.5, seed="", tail=2.0, rate="112k"):
        self.name, self.title, self.bpm, self.beats, self.bar, self.loop, self.lufs = name, title, bpm, beats, bar, loop, lufs
        self.parts, self.chords, self.seed = [], [], seed or name
        self.tail, self.rate = tail, rate if loop else "64k"  # stingers ship in the web .pck

    def part(self, *a, **k):
        self.parts.append(Part(*a, **k))
        return self.parts[-1]

    def seconds(self):
        return self.beats * 60 / self.bpm


# ------------------------------------------------------------------ midi ----

def vlq(n):
    out = [n & 0x7F]
    while n := n >> 7:
        out.append((n & 0x7F) | 0x80)
    return bytes(reversed(out))


def midi(song, stem):
    passes = 2 if song.loop else 1
    ev = [(0, 0, b"\xff\x51\x03" + int(60e6 / song.bpm).to_bytes(3, "big"))]
    chans = [c for c in range(16) if c != 9]
    for i, part in enumerate(p for p in song.parts if p.stem == stem):
        ch = 9 if part.program == DRUMS else chans[i]
        if ch != 9:
            ev.append((0, 1, bytes([0xC0 | ch, part.program])))
        for cc, v in ((7, part.vol), (10, part.pan), (91, part.reverb), (93, 0), (11, 112)):
            ev.append((0, 1, bytes([0xB0 | ch, cc, v])))
        rng = random.Random(song.seed + stem + str(i))
        human = [(rng.gauss(0, 0.006) * song.bpm / 60, rng.gauss(0, 4)) for _ in part.notes]
        for n in range(passes):
            off = n * song.beats
            for (at, ln, p, vel), (dt, dv) in zip(part.notes, human):
                on = max(0, round((off + at + dt) * TPQ))
                end = max(on + 20, round((off + at + ln + dt) * TPQ))
                ev.append((on, 3, bytes([0x90 | ch, p, int(np.clip(vel + dv, 12, 126))])))
                ev.append((end, 2, bytes([0x80 | ch, p, 0])))
            for at, ln, a, b in part.swells:
                for s in range(9):
                    x = s / 8
                    v = a + (b - a) * np.sin(np.pi * min(1.0, x * 1.15) * 0.86)
                    ev.append((round((off + at + ln * x) * TPQ), 1, bytes([0xB0 | ch, 11, int(np.clip(v, 1, 127))])))
    ev.sort(key=lambda e: (e[0], e[1]))
    data, last = b"", 0
    for t, _, msg in ev:
        data += vlq(t - last) + msg
        last = t
    data += vlq(TPQ * 8) + b"\xff\x2f\x00"
    return b"MThd" + struct.pack(">IHHH", 6, 0, 1, TPQ) + b"MTrk" + struct.pack(">I", len(data)) + data


def render(song, stem, work):
    mid, wav = work / f"{song.name}_{stem}.mid", work / f"{song.name}_{stem}.wav"
    mid.write_bytes(midi(song, stem))
    subprocess.run([SYNTH, "-ni", "-q", "-g", "0.55", "-r", str(RATE), "-O", "s16", "-T", "wav",
                    "-o", "synth.reverb.room-size=0.62", "-o", "synth.reverb.damp=0.35", "-o", "synth.reverb.level=0.55",
                    "-F", str(wav), FONT, str(mid)], check=True, capture_output=True)
    with wave.open(str(wav)) as w:
        a = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").reshape(-1, 2).astype(np.float64) / 32768
    n = round(song.seconds() * RATE)
    if song.loop:
        # The first pass runs straight into the second: its last 40 ms lead back to the start.
        k, join = RATE // 25, a[n - RATE // 25:n].copy()
        a = a[n:2 * n].copy()
        if len(a) == n:
            w = np.linspace(0, 1, k)[:, None]
            a[-k:] = a[-k:] * np.cos(w * np.pi / 2) ** 2 + join * np.sin(w * np.pi / 2) ** 2
    else:
        n += round(RATE * song.tail)
    out = np.zeros((n, 2))
    out[:min(n, len(a))] = a[:n]
    return out


def loudness(a):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-f", "f64le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-af", "ebur128=peak=true", "-f", "null", "-"],
                       input=a.astype("<f8").tobytes(), capture_output=True)
    text = r.stderr.decode(errors="replace").split("Summary:")[-1]
    return float(re.search(r"I:\s+(-?[\d.]+)", text)[1])


def encode(a, path, rate="112k"):
    subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-f", "f64le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-b:a", rate, str(path)], input=a.astype("<f8").tobytes(), check=True)


def soft_limit(a, top=0.89):
    knee = top * 0.8
    m = np.abs(a)
    return np.where(m > knee, np.sign(a) * (knee + (top - knee) * np.tanh((m - knee) / (top - knee))), a)


# dB on whole stems, so the tune sits on top of the band.
TRIM = {
    "storm": {"bed": 2, "percussion": 1}, "story": {"bed": 4}, "ending": {"percussion": 8, "bed": 1},
    "menu": {"melody": 3},
    "harbor_day": {"melody": 4, "percussion": 10}, "festival": {"melody": 3.5}, "festival_spring": {"melody": 3}, "festival_summer": {"melody": 3},
    "festival_winter": {"melody": 3}, "fishing_legendary": {"bed": 1.5}, "fishing_fight": {"melody": 2, "percussion": 2},
    "cooking": {"melody": 2, "percussion": 15}, "quest_complete": {"melody": 5}, "first_catch": {"melody": 4}, "chapter_complete": {"melody": 3, "percussion": 4},
}


def make(song):
    work = HERE / "work"
    work.mkdir(parents=True, exist_ok=True)
    (HERE / "stems").mkdir(exist_ok=True)
    stems = {s: render(song, s, work) for s in STEMS if any(p.stem == s for p in song.parts)}
    for s, db in TRIM.get(song.name, {}).items():
        stems[s] = stems[s] * 10 ** (db / 20)
    mix = sum(stems.values())
    gain = 10 ** ((song.lufs - loudness(mix)) / 20)
    encode(soft_limit(mix * gain), HERE / f"{song.name}.ogg", song.rate)
    for s, a in stems.items():
        encode(soft_limit(a * gain), HERE / "stems" / f"{song.name}_{s}.ogg")
    # Is the join as smooth as the music around it?
    seam = float(np.abs(mix[0] - mix[-1]).max() * gain)
    step = float(np.percentile(np.abs(np.diff(mix, axis=0)).max(axis=1), 99.9) * gain)
    parts = "  ".join(f"{k} {loudness(v * gain):.1f}" for k, v in stems.items())
    return (f"{song.name:16} {len(mix) / RATE:5.1f} s  gain {20 * np.log10(gain):+5.1f} dB  peak {np.abs(mix).max() * gain:.2f}  "
            f"seam {seam:.4f} (99.9% step {step:.4f})  clash {clashes(song)}  LUFS {parts}")


def clashes(song):
    """Long melody notes a semitone away from a chord tone, in percent of long notes."""
    bad = total = 0
    for part in song.parts:
        if part.stem != "melody":
            continue
        for at, ln, p, _ in part.notes:
            if ln < 0.9:
                continue
            chord = song.chords[int(at // song.bar)] if song.chords else None
            if chord is None:
                continue
            if isinstance(chord, tuple):
                chord = chord[int((at % song.bar) // (song.bar / len(chord)))]
            total += 1
            tones = pcs(chord)
            if p % 12 not in tones and any((p - t) % 12 in (1, 11) for t in tones):
                bad += 1
    return f"{bad}/{total}"


# ----------------------------------------------------------------- tunes ----

# "Skarra": the theme every track shares. 3/4, one line per four bars.
THEME_A = """d5:1.5 e5:.5 f#5:1 | a5:2 f#5:1 | b5:1.5 a5:.5 g5:1 | f#5:2 d5:1
             f#5:1 e5:.5 d5:.5 b4:1 | d5:1.5 e5:.5 g5:1 | e5:2 f#5:.5 g5:.5 | e5:2 a4:1"""
THEME_A2 = """d5:1.5 e5:.5 f#5:1 | a5:2 f#5:1 | b5:1.5 a5:.5 g5:1 | f#5:2 d5:1
              f#5:1 a5:1 b5:1 | b5:1.5 a5:.5 g5:1 | f#5:.5 e5:.5 c#5:1 e5:1 | d5:3"""
THEME_B = """b5:1.5 c#6:.5 d6:1 | c#6:1 a5:2 | b5:1 g5:1 d5:1 | f#5:2 a5:1
             g5:1.5 f#5:.5 e5:1 | d5:1 g5:1 b5:1 | g5:1.5 e5:.5 c5:1 | e5:2 a4:1"""
CH_A = "D D G D Bm G Em A".split()
CH_A2 = "D D G D Bm G A D".split()
CH_B = "Bm F#m G D Em G C A".split()
CH_I = "G D Em A G Bm Em A".split()


def below(song, at, p, step=3):
    """A second voice: the nearest chord tone at least `step` semitones under p."""
    chord = song.chords[int(at // song.bar)]
    if isinstance(chord, tuple):
        chord = chord[int((at % song.bar) // (song.bar / len(chord)))]
    return max(q for q in range(p - 11, p - step + 1) if q % 12 in pcs(chord))


def second_voice(song, lead, to, start, end, vel=66, swell=True):
    for at, ln, p, _ in list(lead.notes):
        if start <= at < end and ln >= 0.7:
            to.add(at, ln, below(song, at, p), vel)
            if swell and ln >= 1.4:
                to.swells.append((at, ln, 84, 112))


def menu():
    # The theme told once, slowly: one guitar, then the whole harbor joins in.
    s = Song("menu", "The Heir Comes Home", 84, 40 * 3, 3, lufs=-17.0)
    s.chords = "D G D A".split() + CH_A + CH_A2 + CH_B + CH_A2 + "G D Em A".split()
    nyl = s.part("melody", NYLON, 112, 58, 60)
    acc = s.part("melody", ACCORDION, 74, 50, 65)
    fid = s.part("melody", FIDDLE, 78, 78, 80)
    whi = s.part("melody", WHISTLE, 48, 70, 90)
    hrp = s.part("bed", HARP, 84, 44, 80)
    stg = s.part("bed", STRINGS, 58, 64, 100)
    cel = s.part("bed", CELLO, 60, 82, 80)
    bas = s.part("bed", BASS, 80, 64, 30)
    prc = s.part("percussion", TAIKO, 60, 64, 80)
    drm = s.part("percussion", DRUMS, 60, 70, 70)
    nyl.tune(12, THEME_A, vel=92, legato=1.2)
    acc.tune(36, THEME_A2, vel=80, swell=True)
    fid.tune(60, THEME_B, vel=84, swell=True)
    second_voice(s, fid, acc, 60, 84, 58)
    fid.tune(84, THEME_A2, vel=90, swell=True)
    second_voice(s, fid, acc, 84, 108, 74)
    whi.tune(84, THEME_A2, vel=78, shift=12, swell=True)
    nyl.tune(108, "b4:1 d5:1 g5:1 | f#5:2 d5:1 | e5:1 g5:1 b5:1 | a5:3", vel=74, legato=1.4)
    for b, c in enumerate(s.chords):
        at, tones = b * 3, pcs(c)
        root = near(tones[0], 38)
        base = near(tones[0], 50)
        shape = [base, near(tones[2], base), near(tones[0], base + 8), near(tones[1], base + 12), near(tones[2], base + 14), near(tones[1], base + 12)]
        for i, p in enumerate(shape):
            hrp.add(at + i * 0.5, 1.8, p, (74, 54, 60, 66, 58, 50)[i])
        if b >= 4:
            bas.add(at, 2.7, root, 70 if b < 20 else 86)
        if b >= 12:
            for t in tones:
                stg.add(at, 2.95, near(t, 57), 56 if b < 20 else 70)
                if 28 <= b < 36:
                    stg.add(at, 2.95, near(t, 69), 56)
            stg.swells.append((at, 3, 80, 112))
        if 20 <= b < 36:
            cel.add(at, 1.95, near(tones[2], 43), 72)
            cel.add(at + 2, 0.95, near(tones[1], 43), 62)
            cel.swells.append((at, 2, 84, 112))
        if 28 <= b < 36:
            prc.add(at, 1.0, 43, 70)
            prc.add(at + 2, 0.8, 50, 40)
        if b == 27:
            for i in range(6):
                prc.add(at + i * 0.5, 0.6, 43 + i % 2 * 5, 36 + i * 8)
        if b in (28, 32):
            drm.add(at, 3, 49, 40)  # a soft cymbal, like a wave
    return s


def harbor_day():
    s = Song("harbor_day", "Nets Out at Skarra", 104, 40 * 3, 3)
    s.chords = CH_A + CH_A2 + CH_B + CH_A2 + CH_I
    acc = s.part("melody", ACCORDION, 84, 54, 55)
    fid = s.part("melody", FIDDLE, 74, 80, 70)
    whi = s.part("melody", WHISTLE, 50, 70, 85)
    gtr = s.part("bed", NYLON, 104, 44, 40)
    bas = s.part("bed", BASS, 88, 64, 20)
    pad = s.part("bed", ACCORDION, 42, 84, 70)
    dul = s.part("bed", DULCIMER, 50, 92, 70)
    drm = s.part("percussion", DRUMS, 74, 64, 40)
    acc.tune(0, THEME_A, vel=84, swell=True)
    acc.tune(24, THEME_A2, vel=88, swell=True)
    fid.tune(48, THEME_B, vel=82, swell=True)
    acc.tune(72, THEME_A2, vel=90, swell=True)
    second_voice(s, acc, fid, 24, 48)
    second_voice(s, acc, fid, 72, 96, 74)
    second_voice(s, fid, acc, 48, 72, 58)
    whi.tune(96, "r:3 | r:1 f#5:1 a5:1 | g5:2 b5:1 | a5:3 | r:3 | r:1 f#5:1 b5:1 | g5:1.5 f#5:.5 e5:1 | e5:3", vel=80, shift=12, swell=True)
    for b, c in enumerate(s.chords):
        at, tones = b * 3, pcs(c)
        root = near(tones[0], 38)
        five = near(tones[2], root)
        bas.add(at, 1.7, root, 84)
        if b % 2:
            bas.add(at + 2, 0.9, five if five < 52 else five - 12, 66)
        low = near(tones[0], 45)
        shape = [low, near(tones[2], low), near(tones[0], low + 8), near(tones[1], low + 12), near(tones[0], low + 8), near(tones[2], low + 3)]
        for i, p in enumerate(shape):
            gtr.add(at + i * 0.5, 1.4, p, (82, 58, 66, 74, 62, 56)[i])
        if 8 <= b < 32:
            for beat in (1, 2):
                for t in tones[:3]:
                    pad.add(at + beat, 0.42, near(t, 59), 54 if beat == 1 else 46)
        if b >= 32 or 16 <= b < 24:
            for i, t in enumerate((tones[0], tones[1], tones[2])):
                dul.add(at + i, 1.2, near(t, 69), 52 - i * 4)
        if b >= 8 and b < 32:
            for i in range(6):
                drm.add(at + i * 0.5, 0.2, 70, 46 if i in (2, 4) else 30)  # maracas
            drm.add(at, 0.3, 64, 52)  # low conga, like a hand on the guitar
            drm.add(at + 2, 0.3, 62, 34)
        elif b < 8 and b >= 4:
            for i in (2, 4):
                drm.add(at + i * 0.5, 0.2, 70, 34)
    return s


def harbor_night():
    s = Song("harbor_night", "Lamps Along the Quay", 68, 32 * 3, 3, lufs=-18.0)
    a = "Bm D G Bm G Em A A".split()
    a2 = "Bm D G Bm D G A Bm".split()
    s.chords = a + a2 + CH_B[:6] + ["Em", "A"] + "G D Em Bm G D Em A".split()
    pno = s.part("melody", PIANO, 100, 58, 85)
    cel = s.part("melody", CELLO, 66, 78, 90)
    hrp = s.part("bed", HARP, 72, 46, 90)
    pad = s.part("bed", STRINGS, 40, 64, 100)
    low = s.part("bed", BASS, 60, 64, 40)
    pno.tune(0, THEME_A, vel=62, shift=-12, legato=1.3)
    cel.tune(24, THEME_A2.rsplit("|", 1)[0] + "| d5:3", vel=70, shift=-24, swell=True)
    pno.tune(48, THEME_B.rsplit("|", 2)[0] + "| g5:1.5 f#5:.5 e5:1 | e5:3", vel=60, shift=-12, legato=1.3)
    pno.tune(72, "r:1 b4:1 d5:1 | f#5:3 | r:1 b4:1 e5:1 | d5:3 | r:1 b4:1 d5:1 | f#5:2 a5:1 | g5:2 e5:1 | e5:3", vel=54, legato=1.4)
    for b, c in enumerate(s.chords):
        at, tones = b * 3, pcs(c)
        root = near(tones[0], 38)
        low.add(at, 2.8, root, 56)
        for t in tones:
            pad.add(at, 2.95, near(t, 55), 52)
        pad.swells.append((at, 3, 78, 104))
        base = near(tones[0], 50)
        run = [base, near(tones[2], base), near(tones[0], base + 8), near(tones[1], base + 12), near(tones[2], base + 14)]
        for i, p in enumerate(run if b % 2 == 0 else run[:4]):
            hrp.add(at + i * 0.5, 2.0, p, 56 - i * 3)
        if b in range(8, 16):
            pno.add(at + 2, 1.5, near(tones[1], 72), 36)
    return s


REEL_A = """f#5 a5 a5 b5 a5 f#5 d5 e5 | f#5 a5 d6 a5 f#5 e5 d5 f#5 | g5 b5 b5 a5 g5 e5 d5 b4 | c#5 e5 a5 g5 e5 c#5 a4 c#5
            f#5 a5 a5 b5 a5 f#5 d5 e5 | d6 c#6 d6 a5 f#5 a5 d5 f#5 | g5 b5 a5 g5 e5 g5 f#5 e5 | d5 f#5 e5 c#5 d5:2 a4 d5"""
REEL_B = """b5 f#5 d6 f#5 b5 c#6 d6 b5 | c#6 d6 b5 f#5 d5 f#5 b5 f#5 | g5 d5 b5 d5 g5 a5 b5 g5 | a5 e5 c#6 e5 a5 b5 a5 g5
            f#5 b5 b5 c#6 d6 c#6 b5 a5 | f#5 a5 d6 a5 f#5 e5 d5 f#5 | g5 f#5 g5 b5 a5 g5 f#5 e5 | d5 f#5 e5 c#5 d5:3 a4"""
REEL_C = """d5:3 e5 f#5:4 | a5:6 f#5:2 | b5:3 a5 g5:4 | f#5:6 d5:2 | f#5:2 a5:2 b5:4 | b5:3 a5 g5:4 | f#5:2 e5:2 c#5:2 e5:2 | d5:8"""


def festival():
    s = Song("festival", "Herring Night Reel", 204, 48 * 4, 4, lufs=-16.0)
    a, b, c = ["D", "D", "G", "A", "D", "D", ("G", "A"), "D"], ["Bm", "Bm", "G", "A", "Bm", "D", ("G", "A"), "D"], ["D", "D", "G", "D", "Bm", "G", "A", "D"]
    s.chords = a + a + b + b + c + c
    fid = s.part("melody", FIDDLE, 96, 74, 45)
    acc = s.part("melody", ACCORDION, 84, 50, 40)
    whi = s.part("melody", WHISTLE, 50, 84, 60)
    gtr = s.part("bed", STEEL, 84, 40, 30)
    bas = s.part("bed", BASS, 94, 64, 15)
    pad = s.part("bed", ACCORDION, 46, 90, 40)
    bod = s.part("percussion", TAIKO, 74, 58, 30)
    drm = s.part("percussion", DRUMS, 78, 64, 30)
    quick = dict(unit=0.5, legato=0.9, accent=14)
    fid.tune(0, REEL_A, vel=88, **quick)
    fid.tune(32, REEL_A, vel=94, **quick)
    acc.tune(32, REEL_A, vel=74, **quick)
    acc.tune(64, REEL_B, vel=90, **quick)
    fid.tune(96, REEL_B, vel=94, **quick)
    acc.tune(96, REEL_B, vel=78, **quick)
    acc.tune(128, REEL_C, unit=0.5, vel=92, swell=True)
    fid.tune(160, REEL_C, unit=0.5, vel=96, swell=True)
    whi.tune(160, REEL_C, unit=0.5, vel=84, shift=12, swell=True)
    second_voice(s, fid, acc, 160, 192, 76)
    for n, chord in enumerate(s.chords):
        halves = chord if isinstance(chord, tuple) else (chord, chord)
        for h, ch in enumerate(halves):
            at, tones = n * 4 + h * 2, pcs(ch)
            root = near(tones[0], 38)
            p = root if h == 0 or isinstance(chord, tuple) else near(tones[2], 33)
            bas.add(at, 0.95, p, 92)
            low = near(tones[0], 50)
            for i, q in enumerate((low, near(tones[2], low), near(tones[0], low + 8), near(tones[1], low + 12))):
                gtr.add(at + 1 + i * 0.012, 0.5, q, 78)
            gtr.add(at, 0.9, near(tones[0], 45), 70)
            if n >= 16:
                for t in tones:
                    pad.add(at + 1, 0.35, near(t, 60), 62)
            if n >= 8:
                bod.add(at, 0.4, 45, 92 if h == 0 else 72)
                for i in (0.5, 1.0, 1.5):
                    bod.add(at + i, 0.2, 57, 58 if i == 1.0 else 38)
            if n >= 24:
                drm.add(at + 1, 0.2, 39, 60)  # clap
            for i in range(4):
                drm.add(at + i * 0.5, 0.1, 54, 50 if i == 2 else 26)  # tambourine
    return s


JIG_A = """d5 g5 b5 d6:2 b5 | c6:2 a5 g5 e5 g5 | d5 g5 b5 d6:2 b5 | a5:3 f#5 g5 a5
           b5:2 g5 d6:2 b5 | c6:2 b5 a5 g5 e5 | d5 f#5 a5 c6 b5 a5 | g5:3 g5:2 r"""
JIG_B = """e6:2 b5 g5 a5 b5 | d6:2 b5 f#5:2 b5 | c6:2 g5 e5 g5 c6 | b5:3 d5:3
           e5 g5 b5 e6:2 d6 | c6:2 b5 a5 g5 e5 | f#5 a5 d6 c6 b5 a5 | g5:3 g5:3"""


def festival_spring():
    """A light jig for small boats: beats are eighths, six to the bar."""
    s = Song("festival_spring", "Petals on the Water", 296, 32 * 6, 6, lufs=-16.5, rate="72k")
    s.chords = "G C G D G C D G".split() * 2 + "Em Bm C G Em C D G".split() * 2
    whi = s.part("melody", WHISTLE, 92, 72, 55)
    acc = s.part("melody", ACCORDION, 78, 50, 40)
    hrp = s.part("bed", HARP, 86, 44, 55)
    gtr = s.part("bed", NYLON, 88, 84, 40)
    bas = s.part("bed", BASS, 88, 64, 15)
    bod = s.part("percussion", TAIKO, 66, 60, 30)
    drm = s.part("percussion", DRUMS, 70, 66, 30)
    quick = dict(legato=0.88, accent=10)
    whi.tune(0, JIG_A, vel=88, **quick)
    acc.tune(48, JIG_A, vel=82, **quick)
    second_voice(s, acc, whi, 48, 96, 52, swell=False)
    whi.tune(96, JIG_B, vel=92, **quick)
    whi.tune(144, JIG_B, vel=94, **quick)
    acc.tune(144, JIG_B, vel=74, shift=-12, **quick)
    for n, ch in enumerate(s.chords):
        at, tones = n * 6, pcs(ch)
        bas.add(at, 2.6, near(tones[0], 38), 88)
        bas.add(at + 3, 2.6, near(tones[2], 36), 76)
        low = near(tones[0], 55)
        notes = [low, near(tones[1], low), near(tones[2], low), near(tones[0], low + 1), near(tones[2], low), near(tones[1], low)]
        for i, q in enumerate(notes):
            hrp.add(at + i, 1.6, q, 70 if i % 3 == 0 else 52)
        if n >= 8:
            for h in (2, 5):
                for t in tones:
                    gtr.add(at + h, 0.8, near(t, 57), 62)
            bod.add(at, 0.5, 45, 80)
            bod.add(at + 3, 0.5, 45, 62)
            for i in (1, 2, 4, 5):
                bod.add(at + i, 0.3, 57, 34 if i in (1, 4) else 46)
        for i in range(6):
            drm.add(at + i, 0.1, 54, 44 if i in (0, 3) else 20)
    return s


POLSKA_A = """d5:.5 f5:.5 a5:1 a5:1 | g5:.5 e5:.5 g5:1 c6:1 | a5:.5 f5:.5 a5:1 c6:1 | a5:1.5 g5:.5 f5:1
              b5:1 g5:.5 b5:.5 d6:1 | c6:.5 b5:.5 a5:.5 g5:.5 e5:1 | f5:1 a5:.5 g5:.5 e5:1 | d5:2 a4:1"""
POLSKA_B = """c6:1.5 a5:.5 f5:1 | g5:1 c6:1 e6:1 | d6:1.5 a5:.5 f5:1 | g5:2 b5:1
              c6:1 a5:1 c6:1 | e6:1 d6:.5 c6:.5 g5:1 | b5:.5 d6:.5 c6:.5 b5:.5 g5:1 | a5:3"""


def festival_summer():
    """A ring dance around a fire: fiddle over a drone, feet and hands."""
    s = Song("festival_summer", "Round the Fire", 142, 32 * 3, 3, lufs=-16.0, rate="72k")
    s.chords = "Dm C F Dm G C F Dm".split() * 2 + "F C Dm G F C G Dm".split() * 2
    fid = s.part("melody", FIDDLE, 98, 70, 45)
    sec = s.part("melody", FIDDLE, 66, 44, 50)
    acc = s.part("melody", ACCORDION, 74, 52, 40)
    dro = s.part("bed", HARMONIUM, 62, 64, 50)
    dul = s.part("bed", DULCIMER, 84, 88, 45)
    bas = s.part("bed", BASS, 96, 64, 15)
    bod = s.part("percussion", TAIKO, 92, 58, 40)
    drm = s.part("percussion", DRUMS, 80, 66, 30)
    fid.tune(0, POLSKA_A, vel=90, legato=0.9, accent=12)
    fid.tune(24, POLSKA_A, vel=94, legato=0.9, accent=12)
    second_voice(s, fid, sec, 24, 48, 74, swell=False)
    acc.tune(48, POLSKA_B, vel=90, swell=True)
    fid.tune(72, POLSKA_B, vel=98, legato=0.92, accent=10, swell=True)
    acc.tune(72, POLSKA_B, vel=76, shift=-12)
    second_voice(s, fid, sec, 72, 96, 78)
    for n, ch in enumerate(s.chords):
        at, tones = n * 3, pcs(ch)
        dro.add(at, 2.95, near(2, 50), 60)
        dro.add(at, 2.95, near(9, 50) if ch != "C" else near(7, 50), 54)
        bas.add(at, 0.9, near(tones[0], 38), 96)
        bas.add(at + 2, 0.8, near(tones[2], 33), 78)
        for i, h in enumerate((0, 1, 1.5, 2)):
            dul.add(at + h, 0.8, near(tones[i % 3], 62), 72 if h else 82)
        if n >= 4:
            bod.add(at, 0.5, 41, 100)
            bod.add(at + 2, 0.4, 45, 78)
            for i in (1, 1.5, 2.5):
                bod.add(at + i, 0.3, 57, 44)
        if n >= 16:
            drm.add(at + 1, 0.2, 39, 58)
            drm.add(at + 2, 0.2, 39, 70)
        for i in range(6):
            drm.add(at + i * 0.5, 0.1, 54, 40 if i % 2 == 0 else 18)
    return s


def festival_winter():
    """The shared theme as a lullaby for lanterns on dark water."""
    s = Song("festival_winter", "Lights for the Far Ones", 74, 16 * 3, 3, lufs=-17.5, rate="72k")
    s.chords = CH_A + CH_B
    glo = s.part("melody", GLOCK, 78, 78, 80)
    vio = s.part("melody", CELLO, 92, 54, 70)
    hrp = s.part("bed", HARP, 90, 46, 70)
    pad = s.part("bed", STRINGS, 66, 64, 80)
    bas = s.part("bed", CELLO, 60, 70, 60)
    glo.tune(0, THEME_A, vel=70, shift=12)
    vio.tune(0, THEME_A, vel=74, shift=-12, swell=True)
    vio.tune(24, THEME_B, vel=84, shift=-12, swell=True)
    second_voice(s, vio, glo, 24, 48, 40, swell=False)
    for n, ch in enumerate(s.chords):
        at, tones = n * 3, pcs(ch)
        low = near(tones[0], 50)
        for i, q in enumerate((low, near(tones[2], low), near(tones[0], low + 1), near(tones[1], low + 12), near(tones[0], low + 1), near(tones[2], low))):
            hrp.add(at + i * 0.5, 1.4, q, 64 if i == 0 else 48)
        for t in tones:
            pad.add(at, 2.98, near(t, 57), 46)
        bas.add(at, 2.95, near(tones[0], 38), 58)
    return s


LEGEND = """d5:3 e5 f5:2 a5:6 | a5:3 g5 f5:2 e5:3 d5:3 | bb5:3 a5 g5:2 f5:6 | g5:3 f5 e5:2 c5:6
           d5:3 e5 f5:2 a5:6 | c6:3 a5:3 f5:6 | bb5:3 a5 g5:2 d5:3 g5:3 | a5:6 c#5:3 e5:3"""


def fishing_legendary():
    # 12/8: a beat here is an eighth note.
    s = Song("fishing_legendary", "She Runs Deep", 402, 32 * 12, 12, lufs=-16.0, seed="fishing_fight")
    a = "Dm Dm Bb C Dm F Gm A".split()
    b = "Dm C Bb A Dm C Bb A".split()
    s.chords = ["Dm"] * 4 + a + b + a + "Dm Dm Bb A".split()
    fid = s.part("melody", FIDDLE, 94, 74, 45)
    acc = s.part("melody", ACCORDION, 82, 52, 45)
    cel = s.part("bed", CELLO, 92, 50, 40)
    vln = s.part("bed", STRINGS, 66, 80, 60)
    bas = s.part("bed", BASS, 92, 64, 15)
    gtr = s.part("bed", STEEL, 70, 38, 30)
    bod = s.part("percussion", TAIKO, 92, 60, 40)
    drm = s.part("percussion", DRUMS, 66, 64, 30)
    fid.tune(48, LEGEND, vel=92, swell=True)
    fid.tune(240, LEGEND, vel=98, swell=True)
    second_voice(s, fid, acc, 240, 336, 82)
    for n, c in enumerate(s.chords):
        at, tones = n * 12, pcs(c)
        root = near(tones[0], 36)
        for i in range(12):  # the pull of the line
            p = root + (12 if i % 6 == 5 else 0) if i % 3 == 0 or i % 6 == 5 else near(tones[2], root)
            cel.add(at + i, 0.7, p, 92 if i % 6 == 0 else 74 if i % 3 == 0 else 56)
        for i in (0, 6):
            bas.add(at + i, 4.5, near(tones[0], 33), 92)
        if n >= 4:
            for i in (3, 9):
                for j, t in enumerate(tones):
                    gtr.add(at + i + j * 0.05, 1.6, near(t, 55), 74)
        if 12 <= n < 20:
            up = [near(tones[k % 3], 62 + 4 * k) for k in range(4)]
            for i in range(12):
                acc.add(at + i, 0.85, up[(0, 1, 2, 3, 2, 1)[i % 6]], 86 if i % 3 == 0 else 66)
            for t in tones:
                vln.add(at, 11.6, near(t, 67), 78)
            vln.swells.append((at, 12, 76, 122))
        elif n >= 20:
            for t in tones:
                vln.add(at, 11.6, near(t, 62), 64)
        for i in range(12):
            v = (104, 0, 40, 72, 0, 48, 92, 0, 40, 72, 44, 54)[i]
            if v:
                bod.add(at + i, 0.6, 43 if i in (0, 6) else 52, v if n >= 4 else int(v * 0.75))
        if n >= 4:
            for i in range(0, 12, 1):
                drm.add(at + i, 0.3, 70, 48 if i % 3 == 0 else 28)
        if n % 8 == 3 or n == 31:
            for i in range(6):
                bod.add(at + 6 + i, 0.5, 48 + i % 2 * 3, 70 + i * 6)
    return s


# A jig on the theme's first four steps: a tug, a laugh, another tug.
FIGHT_A = """e5:2 f#5 g5:3 b5:3 a5:2 g5 | b5:2 a5 g5:3 e5:6 | d5:2 e5 f#5:3 a5:3 g5:2 f#5 | a5:2 g5 f#5:3 d5:6
             g5:2 a5 b5:3 d6:3 b5:2 g5 | a5:2 b5 c#6:3 a5:3 e5:3 | g5:2 f#5 e5:3 f#5:2 e5 d5:3 | e5:6 r:3 b4:2 d5"""
FIGHT_B = """b5 a5 g5 b5 a5 g5 d6:3 b5:3 | a5 g5 f#5 a5 g5 f#5 d6:3 a5:3 | c#6 b5 a5 c#6 b5 a5 e6:3 c#6:3 | b5:3 g5:3 e5:6
             b5 a5 g5 b5 a5 g5 d6:3 b5:3 | a5:2 b5 a5 g5 f#5 d5:6 | g5:2 e5 c5:3 f#5:2 d5 a5:3 | e5:6 r:3 b4:2 d5"""


def fishing_fight():
    # Every fish but a legend: a jig in E dorian, 12/8, no strings and no drone.
    s = Song("fishing_fight", "Fish On!", 354, 34 * 12, 12, lufs=-16.0, seed="fish_on")
    a = ["Em", "Em", "D", "D", "G", "A", ("Em", "D"), "Em"]
    b = ["G", "D", "A", "Em", "G", "D", ("C", "D"), "Em"]
    s.chords = ["Em", "Em"] + a + a + b + a
    acc = s.part("melody", ACCORDION, 92, 54, 40)
    fid = s.part("melody", FIDDLE, 84, 78, 45)
    whi = s.part("melody", WHISTLE, 54, 88, 60)
    gtr = s.part("bed", STEEL, 86, 42, 30)
    nyl = s.part("bed", NYLON, 78, 84, 35)
    bas = s.part("bed", BASS, 90, 64, 15)
    bod = s.part("percussion", TAIKO, 72, 60, 30)
    drm = s.part("percussion", DRUMS, 74, 66, 30)
    acc.tune(24, FIGHT_A, vel=88, legato=0.88)
    fid.tune(120, FIGHT_A, vel=88, legato=0.9, swell=True)
    second_voice(s, fid, acc, 120, 216, 68, swell=False)
    fid.tune(216, FIGHT_B, vel=90, legato=0.88, swell=True)
    acc.tune(216, FIGHT_B, vel=72, legato=0.8, shift=-12)
    acc.tune(312, FIGHT_A, vel=92, legato=0.88)
    fid.tune(312, FIGHT_A, vel=78, legato=0.88)
    whi.tune(312, FIGHT_A, vel=80, legato=0.9, shift=12)
    for n, chord in enumerate(s.chords):
        halves = chord if isinstance(chord, tuple) else (chord, chord)
        for h, c in enumerate(halves):
            at, tones = n * 12 + h * 6, pcs(c)
            root = near(tones[0], 38)
            five = near(tones[2], root)
            bas.add(at, 2.4, root, 90)
            bas.add(at + 3, 2.0, five if five < 50 else five - 12, 74)
            low = near(tones[0], 50)
            for i, v in ((0, 78), (2, 46), (3, 68), (5, 50)):  # long-short, long-short
                for j, q in enumerate((low, near(tones[2], low), near(tones[0], low + 8), near(tones[1], low + 12))):
                    gtr.add(at + i + j * 0.04, 1.3 if i in (0, 3) else 0.7, q, v)
            top = near(tones[0], 64)
            for i, q in enumerate((top, near(tones[1], top), near(tones[2], top), near(tones[1], top), near(tones[2], top), near(tones[1], top))):
                if 18 <= n < 26 or n < 2:
                    nyl.add(at + i, 0.9, q, 70 if i % 3 == 0 else 52)
            for i, v in enumerate((88, 0, 44, 66, 0, 50)):
                if v:
                    bod.add(at + i, 0.4, 48 if i == 0 else 57, v)
            for i in range(6):
                if n >= 2:
                    drm.add(at + i, 0.1, 54, 50 if i == 3 else 26 if i % 3 else 34)  # tambourine
            if n >= 10 and h == 1:
                drm.add(at + 3, 0.2, 39, 48)  # one clap a bar
        if n in (1, 9, 17, 25):
            for i in range(3):
                bod.add(n * 12 + 9 + i, 0.3, 55 + i * 2, 66 + i * 8)
    return s


def fishing_calm():
    # Reading the water: a few notes, then room to look.
    s = Song("fishing_calm", "Reading the Water", 72, 24 * 3, 3, lufs=-18.5, rate="96k")
    s.chords = "G D G D Em Bm G A D G D G Bm G Em A G D Em Bm G D G A".split()
    whi = s.part("melody", WHISTLE, 66, 72, 95)
    pno = s.part("melody", PIANO, 84, 52, 90)
    cel = s.part("melody", CELLO, 56, 82, 90)
    nyl = s.part("bed", NYLON, 92, 44, 70)
    pad = s.part("bed", STRINGS, 38, 64, 105)
    low = s.part("bed", BASS, 58, 64, 40)
    whi.tune(0, "r:3 | a5:2 f#5:1 | b5:1.5 a5:.5 g5:1 | f#5:3 | r:3 | f#5:1 e5:.5 d5:.5 b4:1 | d5:3 | e5:3", vel=74, swell=True)
    pno.tune(24, "r:1 d5:1 f#5:1 | b5:3 | r:1 a5:1 f#5:1 | d5:3 | r:1 d5:1 f#5:1 | g5:2 b5:1 | g5:1.5 f#5:.5 e5:1 | e5:3", vel=58, legato=1.5)
    whi.tune(48, "d5:1.5 e5:.5 g5:1 | a5:2 f#5:1 | g5:1.5 f#5:.5 e5:1 | d5:3 | b4:1 d5:1 g5:1 | f#5:3 | g5:2 d5:1 | e5:3", vel=72, swell=True)
    second_voice(s, whi, cel, 48, 72, 62)
    for b, c in enumerate(s.chords):
        at, tones = b * 3, pcs(c)
        low.add(at, 2.8, near(tones[0], 38), 54)
        base = near(tones[0], 45)
        run = [base, near(tones[2], base), near(tones[1], base + 12), near(tones[0], base + 12), near(tones[2], base + 12)]
        for i, p in enumerate(run if b % 2 == 0 else run[:3]):
            nyl.add(at + i * 0.5, 2.4, p, 64 - i * 4)
        for t in tones:
            pad.add(at, 2.95, near(t, 57), 48)
        pad.swells.append((at, 3, 74, 100))
    return s


STORM_A = """b4:1.5 c#5:.5 d5:1 | f#5:2 d5:1 | g5:1.5 f#5:.5 e5:1 | d5:2 b4:1
             d5:1 c#5:.5 b4:.5 g4:1 | b4:1.5 c#5:.5 e5:1 | c#5:2 d5:.5 e5:.5 | c#5:2 f#4:1"""


def storm():
    # The theme turned to minor, under a drone and slow drums like swell on the wall.
    s = Song("storm", "Weather Over the Wall", 94, 32 * 3, 3, lufs=-17.0, rate="96k")
    a = "Bm D Em Bm G Em F#m F#m".split()
    s.chords = ["Bm"] * 4 + ["G", "Em", "Bm", "F#m"] + a + a + "G A Bm Bm G Em F#m F#m".split()
    cel = s.part("melody", CELLO, 98, 56, 70)
    fid = s.part("melody", FIDDLE, 80, 78, 85)
    org = s.part("bed", HARMONIUM, 52, 64, 80)
    stg = s.part("bed", STRINGS, 62, 72, 90)
    low = s.part("bed", BASS, 84, 64, 30)
    gtr = s.part("bed", STEEL, 60, 40, 50)
    drm = s.part("percussion", TAIKO, 96, 60, 80)
    kit = s.part("percussion", DRUMS, 58, 70, 90)
    cel.tune(24, STORM_A, vel=88, shift=-12, swell=True)
    fid.tune(48, STORM_A, vel=86, swell=True)
    second_voice(s, fid, cel, 48, 72, 72)
    fid.tune(72, "b5:3 | a5:2 e5:1 | f#5:3 | d5:3 | b4:1 d5:1 g5:1 | g5:1.5 f#5:.5 e5:1 | c#5:3 | c#5:3", vel=80, swell=True)
    for b, c in enumerate(s.chords):
        at, tones = b * 3, pcs(c)
        root = near(tones[0], 35)
        low.add(at, 2.8, root, 82)
        org.add(at, 2.98, near(tones[0], 47), 66)
        org.add(at, 2.98, near(tones[2], 47), 56)
        for t in tones:
            stg.add(at, 2.95, near(t, 54), 54 if b < 16 else 70)
        stg.swells.append((at, 3, 70, 118) if b % 2 == 0 else (at, 3, 90, 104))
        for i in range(6):  # wind in the rigging
            gtr.add(at + i * 0.5, 0.6, near(tones[(0, 2, 0, 1, 0, 2)[i]], 50 if i % 2 == 0 else 57), (66, 42, 50, 56, 44, 48)[i])
        for i, v in enumerate((96, 0, 0, 44, 70, 52) if b % 2 == 0 else (80, 0, 40, 0, 62, 0)):
            if v:
                drm.add(at + i * 0.5, 1.0, 41 if i == 0 else 48, v)
        if b % 8 == 7:
            for i in range(8):
                drm.add(at + 1 + i * 0.25, 0.5, 44 + i % 2 * 3, 44 + i * 6)
        if b % 8 == 0:
            kit.add(at, 3, 49, 46)  # a wave breaks
    return s


def story():
    # Cutscenes: close and quiet, it must leave room for the words.
    s = Song("story", "Solveig's Letter", 66, 24 * 3, 3, lufs=-18.5, rate="96k")
    s.chords = "Bm G D A G Bm G A G A F#m Bm Em G A A D G Bm F#m G Em A D".split()
    pno = s.part("melody", PIANO, 100, 58, 85)
    cel = s.part("melody", CELLO, 74, 76, 90)
    lft = s.part("bed", PIANO, 78, 56, 85)
    pad = s.part("bed", STRINGS, 42, 64, 105)
    pno.tune(0, "f#5:2 e5:1 | d5:3 | a5:2 f#5:1 | e5:3 | g5:2 f#5:1 | d5:1 c#5:1 b4:1 | b4:1.5 c#5:.5 d5:1 | c#5:3", vel=62, legato=1.2)
    cel.tune(24, "b5:2 a5:1 | c#6:1 b5:1 a5:1 | a5:2 f#5:1 | f#5:1 d5:1 b4:1 | g5:2 b5:1 | d6:1.5 b5:.5 g5:1 | e5:2 c#5:1 | e5:3", vel=78, shift=-12, swell=True)
    pno.tune(48, "d5:1.5 e5:.5 f#5:1 | b5:2 g5:1 | f#5:1 e5:.5 d5:.5 b4:1 | c#5:2 a4:1 | d5:1.5 e5:.5 g5:1 | g5:1 f#5:1 e5:1 | e5:2 c#5:1 | d5:3", vel=66, legato=1.2)
    second_voice(s, pno, cel, 48, 72, 56)
    for b, c in enumerate(s.chords):
        at, tones = b * 3, pcs(c)
        base = near(tones[0], 40)
        for i, p in enumerate((base, near(tones[2], base), near(tones[1], base + 12))):
            lft.add(at + i, 3 - i * 0.6, p, 56 - i * 6)
        if b >= 8:
            for t in tones:
                pad.add(at, 2.95, near(t, 55), 50)
            pad.swells.append((at, 3, 76, 104))
    return s


THEME_B4 = """b5:3 c#6 d6:4 | c#6:2 a5:6 | b5:2 g5:2 d5:4 | f#5:6 a5:2
              g5:3 f#5 e5:4 | d5:2 g5:2 b5:4 | g5:3 e5 c5:4 | e5:4 a4:4"""


def ending():
    # The theme in four: no longer a waltz, a walk home with everyone.
    s = Song("ending", "Everyone Home", 92, 24 * 4, 4, lufs=-16.5)
    s.chords = CH_A2[:6] + ["A", "D"] + CH_B + CH_A2[:6] + ["A", "D"]
    pno = s.part("melody", PIANO, 100, 56, 75)
    fid = s.part("melody", FIDDLE, 84, 78, 75)
    acc = s.part("melody", ACCORDION, 80, 50, 60)
    whi = s.part("melody", WHISTLE, 52, 70, 85)
    gtr = s.part("bed", STEEL, 78, 42, 50)
    stg = s.part("bed", STRINGS, 60, 64, 100)
    bas = s.part("bed", BASS, 86, 64, 30)
    drm = s.part("percussion", TAIKO, 72, 62, 60)
    kit = s.part("percussion", DRUMS, 66, 68, 60)
    pno.tune(0, REEL_C, unit=0.5, vel=76, legato=1.15)
    fid.tune(32, THEME_B4, unit=0.5, vel=84, swell=True)
    second_voice(s, fid, acc, 32, 64, 64)
    fid.tune(64, REEL_C, unit=0.5, vel=92, swell=True)
    whi.tune(64, REEL_C, unit=0.5, vel=80, shift=12, swell=True)
    second_voice(s, fid, acc, 64, 96, 80)
    for b, c in enumerate(s.chords):
        at, tones = b * 4, pcs(c)
        root = near(tones[0], 38)
        five = near(tones[2], 33)
        bas.add(at, 1.9, root, 76 if b < 8 else 90)
        bas.add(at + 2, 1.9, root if b < 8 else five, 70 if b < 8 else 80)
        low = near(tones[0], 45)
        shape = [low, near(tones[2], low), near(tones[0], low + 8), near(tones[1], low + 12), near(tones[2], low + 14), near(tones[1], low + 12), near(tones[0], low + 8), near(tones[2], low)]
        for i, p in enumerate(shape):
            gtr.add(at + i * 0.5, 1.4, p, (78, 52, 58, 62, 70, 54, 58, 50)[i])
        if b >= 4:
            for t in tones:
                stg.add(at, 3.95, near(t, 57), 54 if b < 16 else 72)
                if b >= 16:
                    stg.add(at, 3.95, near(t, 69), 54)
            stg.swells.append((at, 4, 82, 114))
        if b >= 8:
            for i, v in ((0, 78), (2, 58), (3.5, 36)):
                drm.add(at + i, 0.8, 43 if i == 0 else 50, v if b >= 16 else int(v * 0.7))
        if b >= 16:
            for i in range(8):
                kit.add(at + i * 0.5, 0.1, 54, 50 if i in (2, 6) else 26)
        if b in (8, 16):
            kit.add(at, 3, 49, 50)
    return s


KITCHEN_A = """g5:.5 b5:.5 d6:1 b5:1 | c6:.5 b5:.5 a5:.5 g5:.5 e5:1 | d5:.5 g5:.5 b5:1 g5:1 | a5:2 r:1
               g5:.5 b5:.5 d6:1 b5:1 | c6:.5 d6:.5 e6:1 c6:1 | b5:.5 a5:.5 f#5:1 a5:1 | g5:2 r:1"""
KITCHEN_B = """e5:.5 g5:.5 b5:1 g5:1 | f#5:1.5 e5:.5 d5:1 | e5:.5 g5:.5 c6:1 b5:1 | d6:1.5 b5:.5 g5:1
               a5:.5 c6:.5 e6:1 c6:1 | d6:.5 c6:.5 a5:1 f#5:1 | g5:.5 a5:.5 b5:.5 a5:.5 g5:1 | a5:2 d5:1"""


def cooking():
    """Pella's stove: a small waltz in an apron, with a knife on the board for a drum."""
    s = Song("cooking", "Steam on the Window", 128, 24 * 3, 3, lufs=-17.5, rate="72k")
    s.chords = "G C G D G C D G".split() * 2 + "Em Bm C G Am D Em D".split()
    nyl = s.part("melody", NYLON, 104, 58, 40)
    whi = s.part("melody", WHISTLE, 84, 74, 55)
    acc = s.part("melody", ACCORDION, 76, 50, 45)
    gtr = s.part("bed", STEEL, 74, 84, 35)
    hrp = s.part("bed", HARP, 70, 40, 55)
    bas = s.part("bed", BASS, 90, 64, 15)
    kit = s.part("percussion", DRUMS, 78, 70, 25)
    nyl.tune(0, KITCHEN_A, vel=88, legato=0.9, accent=8)
    whi.tune(24, KITCHEN_A, vel=82, legato=0.9, accent=6)
    acc.tune(48, KITCHEN_B, vel=82, legato=0.92, swell=True)
    second_voice(s, acc, nyl, 48, 72, 60, swell=False)
    for b, ch in enumerate(s.chords):
        at, tones = b * 3, pcs(ch)
        low = near(tones[0], 38)
        bas.add(at, 1.1, low, 88)
        if b % 2:
            bas.add(at + 2, 0.8, near(tones[2], 36), 70)
        for beat in (1, 2):
            for t in tones:
                gtr.add(at + beat, 0.45, near(t, 57), 62 if beat == 1 else 54)
        if b >= 8:
            for i, t in enumerate((tones[0], tones[1], tones[2], tones[1])):
                hrp.add(at + i * 0.5, 1.2, near(t, 67), 50 - i * 3)
        # The knife: a quick chop that stops to scrape the board.
        for i, v in enumerate((58, 30, 44, 26, 44, 30)):
            if b % 4 != 3 or i < 3:
                kit.add(at + i * 0.5, 0.1, 76 if i % 2 == 0 else 77, v)
        if b % 4 == 3:
            kit.add(at + 2, 0.5, 70, 52)
        if b % 8 == 0:
            kit.add(at, 1.5, 81, 34)
    return s


def record():
    s = Song("record", "Biggest Yet", 138, 3.5, 4, loop=False, lufs=-17.0, tail=0.9)
    dul = s.part("melody", DULCIMER, 104, 60, 55)
    glo = s.part("melody", GLOCK, 60, 74, 70)
    acc = s.part("bed", ACCORDION, 70, 54, 50)
    dul.tune(0, "a4:.25 d5:.25 f#5:.25 a5:.25 b5:.5 a5:.5 d6:1.5", vel=100)
    glo.tune(2, "d6:1.5", vel=84)
    for t in ("d4", "f#4", "a4"):
        acc.add(2, 1.3, pitch(t), 78)
    return s


def legendary():
    # Open fifths, no third: it leads into the minor fight and crowns a landing in major.
    s = Song("legendary", "The Old Name", 100, 2.5, 4, loop=False, lufs=-16.0, tail=0.9)
    fid = s.part("melody", FIDDLE, 92, 74, 80)
    cel = s.part("melody", CELLO, 96, 54, 70)
    drm = s.part("percussion", TAIKO, 104, 64, 70)
    for part, low in ((cel, 0), (fid, 12)):
        part.tune(0, "d3:.5 a3:.5 d4:1.5", vel=104, shift=low, swell=True)
        part.add(1, 1.45, pitch("a3") + low, 88)
    for at, v in ((0, 104), (0.5, 72), (0.75, 84), (1, 118)):
        drm.add(at, 1, 41, v)
    return s


def level_up():
    s = Song("level_up", "One Rung Up", 132, 2, 4, loop=False, lufs=-18.0, tail=0.9)
    glo = s.part("melody", GLOCK, 74, 70, 60)
    nyl = s.part("melody", NYLON, 104, 56, 45)
    glo.tune(0.5, "a5:.25 d6:1", vel=86)
    nyl.tune(0, "d4:.25 a4:.25 d5:.25 f#5:1.2", vel=94)
    nyl.add(0.75, 1.2, pitch("a4"), 74)
    return s


def first_catch():
    s = Song("first_catch", "First Catch", 132, 5, 5, loop=False, lufs=-17.0)
    dul = s.part("melody", DULCIMER, 100, 60, 60)
    glo = s.part("melody", GLOCK, 56, 72, 80)
    acc = s.part("bed", ACCORDION, 74, 54, 60)
    gtr = s.part("bed", NYLON, 92, 48, 40)
    dul.tune(0, "d5:.75 e5:.25 f#5:.5 a5:.5 d6:3", vel=98)
    glo.tune(0, "r:2 d6:3", vel=80)
    for t in ("d4", "f#4", "a4", "d5"):
        acc.add(2, 2.4, pitch(t), 78)
    for i, t in enumerate(("d3", "a3", "d4", "f#4", "a4")):
        gtr.add(2 + i * 0.04, 3, pitch(t), 88)
    return s


def quest_complete():
    """Every quest ends on this, so it says yes and is gone (the chapter has the fanfare)."""
    s = Song("quest_complete", "Well Done", 132, 3, 4, loop=False, lufs=-18.0, tail=0.8)
    dul = s.part("melody", DULCIMER, 100, 58, 50)
    glo = s.part("melody", GLOCK, 58, 72, 65)
    acc = s.part("bed", ACCORDION, 62, 54, 50)
    nyl = s.part("bed", NYLON, 92, 48, 40)
    dul.tune(0, "f#5:.5 a5:.25 b5:.25 d6:1.6", vel=96)
    glo.tune(1, "d6:1.5", vel=78)
    for i, t in enumerate(("d3", "a3", "d4", "f#4")):
        nyl.add(1 + i * 0.03, 1.6, pitch(t), 84)
    for t in ("f#4", "a4", "d5"):
        acc.add(1, 1.3, pitch(t), 72)
    return s


def chapter_complete():
    s = Song("chapter_complete", "Chapter Closed", 112, 6, 3, loop=False, lufs=-17.0, tail=1.2)
    s.chords = ["A", "D"]
    fid = s.part("melody", FIDDLE, 84, 76, 70)
    acc = s.part("melody", ACCORDION, 88, 52, 60)
    gtr = s.part("bed", NYLON, 100, 44, 50)
    stg = s.part("bed", STRINGS, 64, 64, 90)
    bas = s.part("bed", BASS, 90, 64, 20)
    bod = s.part("percussion", TAIKO, 70, 64, 60)
    acc.tune(0, "f#5:.5 e5:.5 c#5:1 e5:1 | d5:2.6", vel=94, swell=True)
    second_voice(s, acc, fid, 0, 6, 80)
    for n, c in enumerate(s.chords):
        at, tones = n * 3, pcs(c)
        bas.add(at, 2.4, near(tones[0], 38), 90)
        for t in tones:
            stg.add(at, 2.6, near(t, 57), 70 + n * 8)
        low = near(tones[0], 45)
        for i, p in enumerate((low, near(tones[2], low), near(tones[0], low + 8), near(tones[1], low + 12), near(tones[2], low + 14))):
            gtr.add(at + (i * 0.5 if n == 0 else i * 0.06), 1.5 if n == 0 else 2.5, p, 80)
    for at, v in ((2, 50), (2.5, 62), (3, 96)):
        bod.add(at, 1, 43, v)
    return s


def dish_done():
    """The bell on the counter, and a plate that came out well."""
    s = Song("dish_done", "Order Up", 138, 4, 3, loop=False, lufs=-17.5, tail=0.7)
    nyl = s.part("melody", NYLON, 100, 56, 40)
    whi = s.part("melody", WHISTLE, 80, 70, 55)
    glo = s.part("melody", GLOCK, 70, 76, 70)
    acc = s.part("bed", ACCORDION, 64, 50, 45)
    nyl.tune(0, "d5:.5 g5:.25 b5:.25 a5:.5 b5:.5 g5:2", vel=92)
    whi.tune(1, "a5:.5 b5:.5 d6:1.8", vel=80)
    for at in (2, 2.5):
        glo.add(at, 1.4, pitch("g6"), 86)
    for t in ("g4", "b4", "d5"):
        acc.add(2, 1.7, pitch(t), 76)
    return s


def dish_rough():
    """A shrug: it is still dinner."""
    s = Song("dish_rough", "Still Dinner", 120, 2.5, 3, loop=False, lufs=-19.0, tail=0.6)
    nyl = s.part("melody", NYLON, 98, 60, 40)
    acc = s.part("bed", ACCORDION, 60, 52, 45)
    nyl.tune(0, "b4:.5 a4:.5 f#4:.5 g4:1", vel=82)
    for t in ("b3", "d4"):
        acc.add(1.5, 0.8, pitch(t), 62)
    return s


SONGS = [menu, harbor_day, harbor_night, fishing_calm, fishing_fight, fishing_legendary, festival,
         festival_spring, festival_summer, festival_winter, storm, story, ending, cooking,
         first_catch, record, legendary, quest_complete, chapter_complete, level_up, dish_done, dish_rough]

if __name__ == "__main__":
    pick = [f() for f in SONGS if len(sys.argv) < 2 or any(a in f.__name__ for a in sys.argv[1:])]
    with cf.ThreadPoolExecutor(3) as pool:
        for line in pool.map(make, pick):
            print(line, flush=True)
