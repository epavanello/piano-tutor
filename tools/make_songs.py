"""Genera i brani della libreria in ../Songs (python3 tools/make_songs.py).
Ogni brano: traccia 1 = melodia da suonare (una nota alla volta),
            traccia 2 = accompagnamento suonato dal telefono."""
import mido, os
OUT = os.path.join(os.path.dirname(__file__), '..', 'Songs')
NAMES = {'C':0,'C#':1,'Db':1,'D':2,'D#':3,'Eb':3,'E':4,'F':5,'F#':6,'Gb':6,'G':7,'G#':8,'Ab':8,'A':9,'A#':10,'Bb':10,'B':11}
CHORDS = {'C': (0, 4, 7), 'F': (5, 9, 12), 'G': (7, 11, 14)}   # semitoni da Do2

def pitch(n):
    return 12 * (int(n[-1]) + 1) + NAMES[n[:-1]]

def write(fname, tracks):
    """tracks: liste di (pitch, inizio_s, durata_s, velocity). 1 s = 960 tick."""
    m = mido.MidiFile(ticks_per_beat=480)
    for i, notes in enumerate(tracks):
        tr = mido.MidiTrack()
        if i == 0: tr.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(120)))
        ev = []
        for p, s, d, v in notes:
            ev.append((round(s * 960), 1, p, v)); ev.append((round((s + d) * 960), 0, p, 0))
        ev.sort(key=lambda e: (e[0], e[1]))
        last = 0
        for tk, on, p, v in ev:
            tr.append(mido.Message('note_on' if on else 'note_off', note=p, velocity=v, time=tk - last)); last = tk
        m.tracks.append(tr)
    m.save(os.path.join(OUT, fname + '.mid'))

def tune(fname, melody, chords, bpm=100):
    """melody: 'C4 D4:2 -' (durata in battiti, default 1; '-' pausa). chords: 'C:4 F:2 G:2'."""
    beat = 60 / bpm
    mel, t = [], 0.0
    for tok in melody.split():
        n, _, d = tok.partition(':'); d = float(d or 1)
        if n != '-': mel.append((pitch(n), t * beat, d * beat * 0.9, 85))
        t += d
    acc, t = [], 0.0
    for tok in chords.split():
        c, _, d = tok.partition(':'); d = float(d or 1)
        if c != '-':
            r, th, fi = (36 + x for x in CHORDS[c])
            for b in range(int(d)):                      # um-pa-pa
                notes = [r] if b == 0 else [th, fi]
                for p in notes: acc.append((p, (t + b) * beat, beat * 0.9, 50 if b else 60))
        t += d
    write(fname, [mel, acc])

# --- Bambini (pubblico dominio): mano destra vicino al Do centrale ---
tune('Bambini - 1 Brilla brilla la stellina',
 'C4 C4 G4 G4 A4 A4 G4:2 F4 F4 E4 E4 D4 D4 C4:2 '
 'G4 G4 F4 F4 E4 E4 D4:2 G4 G4 F4 F4 E4 E4 D4:2 '
 'C4 C4 G4 G4 A4 A4 G4:2 F4 F4 E4 E4 D4 D4 C4:2',
 'C:2 C:2 F:2 C:2 F:2 C:2 G:2 C:2 C:2 F:2 C:2 G:2 C:2 F:2 C:2 G:2 '
 'C:2 C:2 F:2 C:2 F:2 C:2 G:2 C:2', 100)
tune('Bambini - 2 Fra Martino',
 'C4 D4 E4 C4 C4 D4 E4 C4 E4 F4 G4:2 E4 F4 G4:2 '
 'G4:0.5 A4:0.5 G4:0.5 F4:0.5 E4 C4 G4:0.5 A4:0.5 G4:0.5 F4:0.5 E4 C4 '
 'C4 G3 C4:2 C4 G3 C4:2', 'C:32', 100)
tune('Bambini - 3 Tanti auguri',
 'G3:0.75 G3:0.25 A3 G3 C4 B3:2 G3:0.75 G3:0.25 A3 G3 D4 C4:2 '
 'G3:0.75 G3:0.25 G4 E4 C4 B3 A3:2 F4:0.75 F4:0.25 E4 C4 D4 C4:2',
 '-:1 C:3 G:3 G:3 C:3 C:3 F:3 C:3 G:1 C:2', 100)
tune('Bambini - 4 Inno alla gioia',
 'E4 E4 F4 G4 G4 F4 E4 D4 C4 C4 D4 E4 E4:1.5 D4:0.5 D4:2 '
 'E4 E4 F4 G4 G4 F4 E4 D4 C4 C4 D4 E4 D4:1.5 C4:0.5 C4:2',
 'C:4 G:4 C:4 C:2 G:2 C:4 G:4 C:4 G:2 C:2', 110)
tune('Bambini - 5 Jingle Bells',
 'E4 E4 E4:2 E4 E4 E4:2 E4 G4 C4:1.5 D4:0.5 E4:4 '
 'F4 F4 F4:1.5 F4:0.5 F4 E4 E4 E4:0.5 E4:0.5 E4 D4 D4 E4 D4:2 G4:2 '
 'E4 E4 E4:2 E4 E4 E4:2 E4 G4 C4:1.5 D4:0.5 E4:4 '
 'F4 F4 F4:1.5 F4:0.5 F4 E4 E4 E4:0.5 E4:0.5 G4 G4 F4 D4 C4:4',
 'C:16 F:4 C:4 G:8 C:16 F:4 C:4 G:4 C:4', 120)
tune('Bambini - 6 Nella vecchia fattoria',
 'C4 C4 C4 G3 A3 A3 G3:2 E4 E4 D4 D4 C4:3 '
 'G3 C4 C4 C4 G3 A3 A3 G3:2 E4 E4 D4 D4 C4:4',
 'C:4 F:2 C:2 G:4 C:4 C:4 F:2 C:2 G:4 C:4', 110)


# --- Pop: versioni facili (numeri: 1=Do4 2=Re 3=Mi 4=Fa 5=Sol 6=La) ---
golden_a = ('E4:0.5 E4:0.5 A4:0.5 A4:0.5 A4:1 A4:0.5 E4:0.5 E4:0.5 G4:0.5 G4:1 '
            'G4:0.5 G4:0.5 G4:1 G4:0.5 F4:0.5 F4:0.5 F4:0.5 E4:1 -:1 ')
tune('Pop - Golden (parte 1, facile)', golden_a * 2 + 'D4:0.5 E4:0.5 C4:3', '-:1', 120)
