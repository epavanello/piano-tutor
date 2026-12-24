"""Genera le lezioni guidate in ../Songs (python3 tools/make_lessons.py).
Percorso "la musica come lingua": lettere → parole → 3 B → travel → frasi → orecchio → freestyle.

Ogni lezione è un MIDI con:
  traccia 1 "Lezione": le note da suonare + un marker per step
           "@modo|etichetta|numero|frase|opzioni"  (opzioni: k=v;k=v)
           e un testo "@lesson|key=G|goal=…|loop=ramp"
  traccia 2 "Band":    accompagnamento suonato dal telefono (canale 10 = metronomo)
Modi: exact (note esatte), pc (lettera in qualsiasi ottava), seq (note una alla volta in ordine),
      chord (accordo in qualsiasi ottava/rivolto; opzioni zone=lo-hi, bass=pc, unique, near),
      word (un accordo qualsiasi della tonalità), free (improvvisa: conta le note in scala),
      listen (ascolta, non suonare). mix=n:da:a (in @lesson): in allenamento infinito i gruppi di n step si mescolano a ogni giro
      (solo quelli tra da e a); senza mix l'ordine resta fisso.
      nohint nasconde l'aiuto e le note della band.
"""
import mido, os, random, re

OUT = os.path.join(os.path.dirname(__file__), '..', 'Songs')
SH = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'B♭', 'B']
FL = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B']
KEYS = {'C': 0, 'D': 2, 'F': 5, 'G': 7}
MAJOR = [0, 2, 4, 5, 7, 9, 11]
ZONES = {'bassa': (48, 59), 'media': (60, 71), 'alta': (72, 88)}
CLICK, CLICK1 = 76, 77          # legnetti (General MIDI, canale 10)

IT = dict(C='Do', D='Re', E='Mi', F='Fa', G='Sol', A='La', B='Si')
NOTE = r'[A-G][♯♭]?[m°]?(?![\w’♯♭°])'
NOTES = re.compile(rf'(?<![\w’])(?<!3 )({NOTE}(?:(?:\s*[–→,-]\s*|\s){NOTE})*)')


def ita(text):
    """Aggiunge i nomi italiani la prima volta che compare una nota: "G–B–D" → "G–B–D (Sol–Si–Re)"."""
    seen = set()
    def one(m):
        q = {'m': ' minore', '°': ' diminuito'}
        return re.sub(r'([A-G])([♯♭]?)([m°]?)', lambda n: IT[n[1]] + n[2] + q.get(n[3], ''), m)
    def rep(m):
        s, before, after = m[1], text[:m.start()], text[m.end():]
        # "E ora…", "A te…": parole italiane, non note
        if s in 'AE' and re.search(r'(^|[.!?…:] )$', before) and re.match(r' [a-zà-ù]', after): return s
        if re.search(r'(Prima|Seconda|Terza) $', before) or after.startswith(' (Do'): return s
        new = s not in seen
        seen.update([s, *re.findall(NOTE, s)])
        if not new: return s
        inside = before.count('(') > before.count(')') or after.startswith(' (')   # niente parentesi doppie
        return f'{s} / {one(s)}' if inside else f'{s} ({one(s)})'
    return NOTES.sub(rep, text)


class Lesson:
    def __init__(self, fname, goal, key='G', bpm=72, **info):
        self.fname, self.key, self.bpm = fname, key, bpm
        self.tonic = KEYS[key]
        self.scale = [(self.tonic + i) % 12 for i in MAJOR]
        self.info = dict(key=key, goal=ita(goal), **info)
        self.t = 1.0                     # battiti (1 di attacco)
        self.lesson, self.band, self.cues = [], [], []
        self.last = None                 # ultimo voicing (per "near")
        self.cards, self.recaps = [], []  # spiegazioni prima della lezione, riepilogo alla fine
        random.seed(fname)

    # --- teoria ---
    def name(self, pc):
        return (FL if self.key == 'F' else SH)[pc % 12]

    def triad(self, d):
        s = self.scale
        return [s[(d - 1) % 7], s[(d + 1) % 7], s[(d + 3) % 7]]

    def chord(self, d):
        """(pcs, nome, numero) del grado d (1..7)."""
        q = {1: '', 4: '', 5: '', 2: 'm', 3: 'm', 6: 'm', 7: '°'}[d]
        num = '7°' if d == 7 else f'{d}{q}'
        return self.triad(d), self.name(self.triad(d)[0]) + q, num

    @staticmethod
    def stack(pcs, lo):
        p = lo
        while p % 12 != pcs[0]: p += 1
        out = [p]
        for c in pcs[1:]:
            q = out[-1] + 1
            while q % 12 != c: q += 1
            out.append(q)
        return out

    def voicing(self, pcs, zone=(55, 72), bass=None):
        """Rivolto che sta nella zona (con il basso richiesto, se c'è)."""
        rots = [pcs[r:] + pcs[:r] for r in range(len(pcs))]
        if bass is not None: rots = [r for r in rots if r[0] == bass]
        for r in rots:
            for lo in range(zone[0], zone[1] + 1):
                v = self.stack(r, lo)
                if v[-1] <= zone[1]:
                    return v
        return self.stack(rots[0], zone[0])

    def nearest(self, pcs):
        """Rivolto più vicino all'accordo precedente (voice leading)."""
        if not self.last: return self.voicing(pcs)
        cands = [self.stack(pcs[r:] + pcs[:r], lo) for r in range(3) for lo in range(52, 72)]
        cands = [c for c in cands if c[0] >= 52]
        return min(cands, key=lambda v: sum(min(abs(a - b) for b in self.last) for a in v))

    # --- scrittura ---
    def cue(self, mode, label='', num='', say='', **opts):
        if 'reveal' in opts: opts['reveal'] = ita(opts['reveal'])
        o = ';'.join(f'{k}={v}' for k, v in opts.items())
        self.cues.append((self.t, f'@{mode}|{label}|{num}|{ita(say)}|{o}'))

    def play(self, ps, dur, at=None, band=False, vel=80, ch=0):
        at = self.t if at is None else at
        (self.band if band else self.lesson).extend((p, at, dur * 0.95, vel, ch) for p in ps)

    def bass(self, pcs, beats, vel=55):
        self.play([self.stack(pcs, 36)[0]], beats, band=True, vel=vel)

    def clicks(self, beats, every=1):
        for b in range(0, int(beats), every):
            self.play([CLICK1 if b == 0 else CLICK], 0.2, at=self.t + b, band=True, vel=70, ch=9)

    # --- mattoncini ---
    def pc_step(self, pc, label, num='', say='Trova la lettera', **o):
        self.cue('pc', label, num, say, **o)
        self.play(self.stack([pc], 60), 1)
        self.t += 1.5

    def exact(self, p, say, **o):
        self.cue('exact', self.name(p), str(self.scale.index(p % 12) + 1) if p % 12 in self.scale else '', say, **o)
        self.play([p], 1)
        self.t += 1

    def block(self, d, say='Block: tutte insieme', zone=None, bass_pc=None, beats=2, band=True, near=False, **o):
        pcs, name, num = self.chord(d) if isinstance(d, int) else d
        if near: v = self.nearest(pcs); o['near'] = 1
        else: v = self.voicing(pcs, ZONES[zone] if zone else (55, 72), bass_pc)
        if zone: o['zone'] = '%d-%d' % ZONES[zone]
        if bass_pc is not None: o['bass'] = bass_pc
        self.cue('chord', name, num, say, **o)
        self.play(v, beats)
        if band: self.bass(pcs, beats)
        self.last = v
        self.t += beats

    def broken(self, d, order=(0, 1, 2), say=None, **o):
        pcs, name, num = self.chord(d)
        v = self.voicing(pcs)
        seq = [v[i] for i in order]
        self.cue('seq', name, num, say or 'Una alla volta: ' + ' → '.join(self.name(p) for p in seq), **o)
        for i, p in enumerate(seq): self.play([p], 1, at=self.t + i)
        self.bass(pcs, len(seq))
        self.t += len(seq)

    def back(self, d, **o):
        self.broken(d, (0, 2, 1, 2), say='Avanti e indietro: 1 – 5 – 3 – 5', **o)

    def word(self, say, **o):
        self.cue('word', '?', '', say, nohint=1, **o)
        self.t += 2

    def listen(self, chords, beats=2, say='Ascolta, non suonare', melody=None, label='♪', **o):
        self.cue('listen', label, '', say, **o)
        for d in chords:
            pcs = self.chord(d)[0] if isinstance(d, int) else d
            self.play(self.voicing(pcs, (55, 67)), beats, band=True, vel=70)
            self.bass(pcs, beats, 60)
            self.t += beats
        if melody:
            for p in melody:
                self.play([p], 1, band=True, vel=85); self.t += 1
        self.t += 1

    def free(self, d, beats=4, say='Improvvisa con la destra: solo note della scala', label=None, num=None, band=True):
        pcs, name, n = self.chord(d)
        self.cue('free', name if label is None else label, n if num is None else num, say)
        if band:
            self.play(self.voicing(pcs, (48, 59)), beats, band=True, vel=50)
            self.bass(pcs, beats, 55)
        self.t += beats

    # --- storia: schede di spiegazione ---
    def card(self, title, text, play=(), keys=(), raw=False):
        """Scheda mostrata prima della lezione. play: gruppi suonati uno dopo l'altro
        (una lista = accordo); keys: tasti illuminati mentre la scheda è aperta.
        raw: testo così com'è, senza aggiungere i nomi italiani."""
        enc = lambda g: '+'.join(str(p) for p in (g if isinstance(g, (list, tuple)) else [g]))
        o = []
        if play: o.append('play=' + ','.join(enc(g) for g in play))
        if keys: o.append('keys=' + '+'.join(str(p) for p in keys))
        self.cards.append('@card|%s|%s|%s' % (title, text if raw else ita(text), ';'.join(o)))

    def recap(self, *lines):
        for t in lines: self.recaps.append('@recap|' + ita(t))

    def v(self, d, zone=(55, 72)):
        """Voicing del grado d (per le schede)."""
        return self.voicing(self.chord(d)[0], zone)

    def scale_up(self, start=67):
        p = start
        while p % 12 != self.tonic: p += 1
        return [p + i for i in MAJOR] + [p + 12]

    def save(self):
        m = mido.MidiFile(ticks_per_beat=480, charset='utf-8')
        for name, notes, metas in (('Lezione', self.lesson, True), ('Band', self.band, False)):
            tr = mido.MidiTrack()
            tr.append(mido.MetaMessage('track_name', name=name, time=0))
            ev = []
            if metas:
                ev.append((0, 0, mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(self.bpm))))
                self.info['end'] = round(self.t * 60 / self.bpm, 3)     # fine dell'ultimo step
                info = '|'.join(f'{k}={v}' for k, v in self.info.items())
                ev.append((0, 0, mido.MetaMessage('text', text='@lesson|' + info)))
                for txt in self.cards + self.recaps: ev.append((0, 0, mido.MetaMessage('text', text=txt)))
                for t, txt in self.cues: ev.append((round(t * 480), 1, mido.MetaMessage('marker', text=txt)))
            for p, s, d, v, ch in notes:
                ev.append((round(s * 480), 3, mido.Message('note_on', channel=ch, note=p, velocity=v)))
                ev.append((round((s + d) * 480), 2, mido.Message('note_off', channel=ch, note=p, velocity=0)))
            ev.sort(key=lambda e: (e[0], e[1]))
            last = 0
            for tk, _, msg in ev:
                tr.append(msg.copy(time=tk - last)); last = tk
            m.tracks.append(tr)
        m.save(os.path.join(OUT, self.fname + '.mid'))
        return self


lessons = []
def lesson(fname, goal, **kw):
    def deco(fn):
        L = Lesson(fname, goal, **kw)
        STORY[fname[fname.index(' - ') + 3:][:2]](L)   # spiegazioni (numero della lezione)
        fn(L); lessons.append(L.save()); return fn
    return deco

from lesson_story import STORY


# ───────────── 1 · Lettere ─────────────
@lesson('1 Lettere - 01 Le 7 lettere', "L'alfabeto della musica ha 7 lettere. Trova quella chiesta, in qualsiasi ottava.", mix='1')
def _(L):
    for pc in random.sample(L.scale, 7) + random.sample(L.scale, 4):
        L.pc_step(pc, L.name(pc))

@lesson('1 Lettere - 02 La scala di G', 'G A B C D E F♯ G: le lettere della tonalità di G, in fila. Sotto ogni tasto vedi il suo numero.')
def _(L):
    for p in [67, 69, 71, 72, 74, 76, 78, 79] * 2:
        L.exact(p, 'Sali sulla scala')
    for p in [79, 78, 76, 74, 72, 71, 69, 67]:
        L.exact(p, 'E ora scendi')

@lesson('1 Lettere - 03 Lettere = numeri', 'Ogni lettera ha un numero da 1 a 7. I numeri restano uguali in ogni tonalità.', mix='1')
def _(L):
    for pc in random.sample(L.scale, 7) + random.sample(L.scale, 5):
        n = L.scale.index(pc) + 1
        L.pc_step(pc, str(n), '', 'Suona il numero', reveal=f'{n} = {L.name(pc)}')

@lesson('1 Lettere - 04 Il tasto nero F♯', 'In G il 7 è F♯, un tasto nero: senza, la scala suona sbagliata.')
def _(L):
    L.cue('listen', '♪', '', 'Ascolta: con F (sbagliato)…')
    for i, p in enumerate([67, 69, 71, 72, 74, 76, 77, 79]): L.play([p], 0.6, at=L.t + i * 0.6, band=True, vel=85)
    L.t += 6
    L.cue('listen', '♪', '', '…e con F♯ (giusto)')
    for i, p in enumerate([67, 69, 71, 72, 74, 76, 78, 79]): L.play([p], 0.6, at=L.t + i * 0.6, band=True, vel=85)
    L.t += 6
    for _ in range(3): L.pc_step(6, 'F♯', '7', 'Trova F♯ (il 7)')
    for p in [67, 69, 71, 72, 74, 76, 78, 79]: L.exact(p, 'Scala con F♯')


# ───────────── 2 · Parole ─────────────
@lesson('2 Parole - 05 Costruisci una parola', 'Una parola è una triade: prendi una nota, salta una lettera, prendi la successiva, salta, prendi (1 – 3 – 5).', mix='2')
def _(L):
    for d in range(1, 7):
        L.broken(d, say='Impila 1 – 3 – 5 partendo da ' + L.name(L.triad(d)[0]))
        L.block(d, say='Ora tutte insieme')

@lesson('2 Parole - 06 Maggiori e minori', '1, 4 e 5 sono maggiori (allegri); 2m, 3m e 6m sono minori (malinconici).', mix='1:1')
def _(L):
    L.listen([1, 6], 3, 'Ascolta: maggiore (1) poi minore (6m)')
    for d in [1, 4, 5]: L.block(d, 'Maggiore: suona ' + L.chord(d)[1])
    for d in [2, 3, 6]: L.block(d, 'Minore: suona ' + L.chord(d)[1])
    for d in random.sample([1, 2, 3, 4, 5, 6], 6): L.block(d, 'Maggiore o minore?')

@lesson('2 Parole - 07 Trova la parola', 'Le sei parole che reggono l’80% della musica. Vale qualsiasi rivolto e ottava.', mix='1')
def _(L):
    for d in random.sample(range(1, 7), 6) + random.sample(range(1, 7), 6):
        L.block(d, 'Suona l’accordo (qualsiasi rivolto)')

@lesson('2 Parole - 08 Il 7 diminuito', 'Il 7 (F♯ – A – C) è la parola rara: né maggiore né minore, è “diminuita”.')
def _(L):
    L.listen([7], 3, 'Ascolta il 7°: tensione')
    for _ in range(3): L.block(7, 'Suona F♯° (F♯ – A – C)')
    L.block(7, 'Tensione…'); L.block(1, '…che si risolve sul 1')


# ───────────── 3 · Le 3 B ─────────────
@lesson('3 Le 3 B - 09 Block', 'Prima B: block, tutte e tre le note insieme.', mix='1')
def _(L):
    for d in [1, 4, 5, 1, 6, 4, 5, 1]: L.block(d)

@lesson('3 Le 3 B - 10 Broken', 'Seconda B: broken, una nota alla volta dal basso verso l’alto.', mix='1')
def _(L):
    for d in [1, 4, 5, 6, 2, 1]: L.broken(d)

@lesson('3 Le 3 B - 11 Back and forth', 'Terza B: avanti e indietro tra le note, schema 1 – 5 – 3 – 5.', mix='1')
def _(L):
    for d in [1, 4, 5, 1, 6, 4]: L.back(d)

@lesson('3 Le 3 B - 12 Mix delle 3 B', 'Stessa parola, tre modi di dirla.', mix='3')
def _(L):
    for d in [1, 4, 5, 6]:
        L.block(d); L.broken(d); L.back(d)


# ───────────── 4 · Travel ─────────────
@lesson('4 Travel - 13 Stesso accordo tre posti', 'Travel: stesso significato, voce diversa. Porta la parola nella zona arancione.', mix='1')
def _(L):
    for d, z in [(1, 'bassa'), (1, 'media'), (1, 'alta'), (4, 'alta'), (4, 'media'), (4, 'bassa'), (5, 'media'), (5, 'alta')]:
        L.block(d, f'Suonalo in zona {z}', zone=z)

@lesson('4 Travel - 14 I rivolti', 'Puoi mettere in basso qualsiasi nota della parola: sono i rivolti.', mix='1')
def _(L):
    for d in [1, 4, 5]:
        for i in range(3):
            pc = L.triad(d)[i]
            L.block(d, f'Con {L.name(pc)} in basso', bass_pc=pc)

@lesson('4 Travel - 15 Travel a 3 battiti', 'Cambia zona ogni 3 battiti, come nel video. Ascolta il metronomo.', bpm=60, mix='1')
def _(L):
    zs = ['bassa', 'media', 'alta']
    for d in [1, 1, 1, 4, 4, 4, 5, 5, 5, 1, 1, 1]:
        z = random.choice(zs)
        L.clicks(3)
        L.block(d, f'3 battiti in zona {z}', zone=z, beats=3)

@lesson('4 Travel - 16 Viaggio più breve', 'Passa da una parola all’altra muovendo meno dita possibile.')
def _(L):
    L.block(1, 'Parti da G dove vuoi')
    for d in [4, 5, 1, 6, 4, 5, 1]:
        L.block(d, 'Muovi al massimo di 3 semitoni per dito', near=True)


# ───────────── 5 · Frasi ─────────────
def phrase(L, ds, say, reps=2, **o):
    nums = ' – '.join(L.chord(d)[2] for d in ds)
    for _ in range(reps):
        for d in ds: L.block(d, f'{say}: {nums}', **o)

@lesson('5 Frasi - 17 La prima frase', 'Le parole insieme fanno una frase: 1 – 5 – 2m – 4.')
def _(L):
    L.listen([1, 5, 2, 4], 2, 'Ascolta la frase')
    phrase(L, [1, 5, 2, 4], 'Frase', 3)

@lesson('5 Frasi - 18 Pattern 2', 'La frase pop per eccellenza: 1 – 5 – 6m – 4.')
def _(L):
    L.listen([1, 5, 6, 4], 2, 'Ascolta la frase')
    phrase(L, [1, 5, 6, 4], 'Pattern 2', 3)

@lesson('5 Frasi - 19 Altre frasi', 'Altre frasi famose: 1 – 4 – 5 – 1, 6m – 4 – 1 – 5, 1 – 6m – 4 – 5.', mix='9')
def _(L):
    for ds in ([1, 4, 5, 1], [6, 4, 1, 5], [1, 6, 4, 5]):
        L.listen(ds, 2, 'Ascolta, poi ripeti')
        phrase(L, ds, 'Frase', 2)

@lesson('5 Frasi - 20 Frase e 3 B', 'La stessa frase detta con le 3 B.')
def _(L):
    for d in [1, 5, 6, 4]: L.block(d, 'Block: 1 – 5 – 6m – 4')
    for d in [1, 5, 6, 4]: L.broken(d)
    for d in [1, 5, 6, 4]: L.back(d)

@lesson('5 Frasi - 21 Frase e travel', 'La frase che viaggia sulla tastiera.')
def _(L):
    for (d, z) in [(1, 'bassa'), (5, 'media'), (6, 'alta'), (4, 'media'), (1, 'alta'), (5, 'alta'), (6, 'media'), (4, 'bassa')]:
        L.block(d, f'1 – 5 – 6m – 4 in zona {z}', zone=z)

@lesson('5 Frasi - 22 Indovina la frase', 'Ascolta la frase e ripetila senza aiuti: trova le parole a orecchio.', mix='5')
def _(L):
    for ds in ([1, 5, 6, 4], [1, 4, 5, 1], [6, 4, 1, 5]):
        L.listen(ds, 2, 'Ascolta bene…', nohint=1)
        for i, d in enumerate(ds):
            pcs, name, num = L.chord(d)
            L.block((pcs, '?', ''), f'Parola {i + 1} di 4: quale hai sentito?', nohint=1, reveal=f'{num} = {name}')


# ───────────── 6 · Orecchio ─────────────
@lesson('6 Orecchio - 23 Lascia suonare', 'Un solo accordo, tenuto: ascolta tutto quello che c’è dentro.', bpm=60, mix='2')
def _(L):
    for d in [1, 6, 4]:
        L.listen([d], 8, f'Ascolta {L.chord(d)[1]} respirare, non suonare', label=L.chord(d)[1])
        L.block(d, 'Ora suonalo tu, e lascialo suonare', beats=4)

@lesson('6 Orecchio - 24 Due accordi a occhi chiusi', 'Suona un accordo, poi un altro: cosa è cambiato? Che emozione ti dà?')
def _(L):
    for i in range(4):
        L.word('Primo accordo: uno qualsiasi della tonalità')
        L.word('Secondo: cosa è cambiato?')

@lesson('6 Orecchio - 25 Bill Evans 5 modi', 'Come Bill Evans: un solo accordo in modi sempre diversi (rivolto, zona, ottava).', mix='5')
def _(L):
    for d in [1, 6]:
        L.block(d, 'Primo modo', unique=1)
        for i in range(2, 6):
            L.block(d, f'Modo {i}: diverso da prima', unique=1, nohint=1)


# ───────────── 7 · Lento per andare veloce ─────────────
@lesson('7 Lento e veloce - 26 Allenatore metronomo', 'Scomodamente lento, a tempo. 2 giri puliti e la velocità sale da sola.', bpm=60, loop='ramp')
def _(L):
    for d in [1, 5, 6, 4]:
        L.clicks(4)
        L.block(d, 'Giro pulito → più veloce', beats=4)

@lesson('7 Lento e veloce - 27 Guarda avanti', 'Guarda la parola che sta scendendo: anticipa con gli occhi, suona quando arriva.', bpm=84, mix='4')
def _(L):
    for ds in ([1, 5, 2, 4], [6, 4, 1, 5], [1, 6, 4, 5], [4, 5, 3, 6]):
        for d in ds: L.block(d, 'Guarda già la prossima', beats=2)


# ───────────── 8 · Freestyle ─────────────
@lesson('8 Freestyle - 28 Freestyle guidato', 'La band suona 1 – 5 – 6m – 4. Tu improvvisa con la destra usando solo le note della scala.', bpm=80)
def _(L):
    for _ in range(4):
        for d in [1, 5, 6, 4]: L.free(d)

@lesson('8 Freestyle - 29 Freestyle con i numeri', 'Vedi solo il numero: scegli tu il rivolto, la zona e quale delle 3 B.', mix='4')
def _(L):
    for ds in ([1, 5, 6, 4], [1, 4, 5, 1], [6, 4, 1, 5]):
        for d in ds:
            pcs, name, num = L.chord(d)
            L.block((pcs, num, ''), 'Tocca a te: come vuoi', nohint=1, reveal=f'{num} = {name}')

@lesson('8 Freestyle - 30 Domanda e risposta', 'La band fa una domanda di 4 note, tu rispondi con 4 note tue.', bpm=76, mix='2')
def _(L):
    for d in [1, 4, 5, 1, 6, 4]:
        pcs = L.triad(d)
        mel = [random.choice([p for p in range(67, 80) if p % 12 in L.scale]) for _ in range(3)] + [L.stack([pcs[0]], 67)[0]]
        L.listen([], 0, 'Domanda: ascolta', melody=mel)
        L.free(d, 4, 'Rispondi tu con 4 note')

@lesson('8 Freestyle - 31 Siediti e suona', 'Nessun aiuto: solo tu, la band e le parole che conosci.', bpm=76)
def _(L):
    for _ in range(6):
        for d in [1, 6, 4, 5]: L.free(d, 4, 'Suona quello che senti', label='♪', num='')


# ───────────── 9 · Altre tonalità ─────────────
@lesson('9 Altre tonalità - 32 Parole in C', 'Tonalità di C: tutti tasti bianchi. I numeri non cambiano, cambiano le lettere.', key='C', mix='1')
def _(L):
    for d in random.sample(range(1, 7), 6) + random.sample(range(1, 7), 6):
        L.block(d, 'Suona l’accordo in C')

@lesson('9 Altre tonalità - 33 Frasi in D', 'Tonalità di D (F♯ e C♯): stesse frasi, altre lettere.', key='D', mix='1:0:6')
def _(L):
    for d in random.sample(range(1, 7), 6): L.block(d, 'Le parole in D')
    phrase(L, [1, 5, 6, 4], 'Pattern 2 in D', 2)

@lesson('9 Altre tonalità - 34 Frasi in F', 'Tonalità di F (un B♭): stesse frasi, altre lettere.', key='F', mix='1:0:6')
def _(L):
    for d in random.sample(range(1, 7), 6): L.block(d, 'Le parole in F')
    phrase(L, [1, 4, 5, 1], 'Frase in F', 2)
    phrase(L, [1, 5, 6, 4], 'Pattern 2 in F', 2)


if __name__ == '__main__':
    # Stessi file anche per la web app (web/static/songs), lezioni in cima all'indice
    # Poi: cd web && pnpm build (rigenera docs/)
    import json, shutil
    WEB = os.path.join(os.path.dirname(__file__), '..', 'web', 'static', 'songs')
    idx_path = os.path.join(WEB, 'index.json')
    songs = [f for f in json.load(open(idx_path)) if not f[0].isdigit()]
    names = [L.fname + '.mid' for L in lessons]
    for n in names: shutil.copy(os.path.join(OUT, n), os.path.join(WEB, n))
    json.dump(names + songs, open(idx_path, 'w'), ensure_ascii=False, indent=0)
    for L in lessons:
        print(f'{L.fname}: {len(L.cues)} step, {len(L.band)} note band')
