# Lezioni guidate — "la musica come lingua"

Percorso ispirato a Steve Rosen, *Give Me 10 Minutes, I'll Save You 30 Years*:
**lettere → parole → 3 B → travel → frasi → orecchio → lento/veloce → freestyle → altre tonalità**.
Stesse lezioni e stessa logica su iOS (`PianoTutor/`) e web/Android (`web/`).

## Come sono fatte

Ogni lezione è un file MIDI generato da `tools/make_lessons.py` (rigenera `Songs/` e `web/static/songs/`):

- traccia **Lezione**: le note da suonare + un marker per step `@modo|etichetta|numero|frase|k=v;k=v`
- testo `@lesson|key=G|goal=…|loop=ramp|mix=n:da:a|end=secondi`
- traccia **Band**: accompagnamento suonato dal dispositivo; canale 10 = metronomo

| Modo | Cosa accetta |
|---|---|
| `exact` | le note esatte |
| `pc` | la lettera, in qualsiasi ottava |
| `seq` | le note una alla volta, in ordine (broken, back and forth) |
| `chord` | l'accordo in qualsiasi ottava e rivolto; opzioni `zone=lo-hi`, `bass=pc`, `unique` (mai lo stesso voicing), `near` (max 3 semitoni per dito) |
| `word` | un accordo qualsiasi della tonalità (dice quale hai suonato) |
| `free` | improvvisazione: non ferma il brano, conta le note in scala |
| `listen` | ascolta: non ferma il brano, suonare è un errore |

Altre opzioni: `nohint` (niente note che scendono né tasti illuminati), `reveal=…` (cosa mostrare quando indovini).
**Allenamento infinito** (∞): la lezione ricomincia finché vuoi; `mix=n:da:a` mescola a ogni giro i gruppi di `n` step
(solo tra `da` e `a`), senza `mix` l'ordine resta fisso. 2 giri puliti → +5% di velocità.

**Guida**: ambra piena = posizione suggerita, ambra tenue e corsie fantasma = altre ottave valide. Dopo la prima nota
la guida si sposta dove stai suonando. Gli esempi delle schede scendono come nell'esercizio (viola).

**Nomi delle note**: Do Re Mi oppure C D E, uno alla volta (impostazioni web, pulsante Do/C su iOS). Nei testi le note sono
segnate `{G}`, `{Am}`; `{Am!}` = forma breve (La m). `make_lessons.py` le segna da solo, tranne nelle schede `raw`.

**Avanti senza schermo**: l'ultimo tasto a destra della tastiera MIDI scorre le schede, avvia la lezione e passa alla successiva.

`loop=ramp`: il brano ricomincia da solo; 2 giri senza errori → +5% di velocità.

A schermo: parola grande + numero colorato (blu maggiori, viola minori, arancio il 5), frase, step, commento,
zona arancione sulla tastiera, numeri della scala sui tasti, pulsante lampadina per spegnere l'aiuto.

## Elenco

### 1 Lettere

- 01 Le 7 lettere
- 02 La scala di G
- 03 Lettere = numeri
- 04 Il tasto nero F♯

### 2 Parole

- 05 Costruisci una parola
- 06 Maggiori e minori
- 07 Trova la parola
- 08 Il 7 diminuito

### 3 Le 3 B

- 09 Block
- 10 Broken
- 11 Back and forth
- 12 Mix delle 3 B

### 4 Travel

- 13 Stesso accordo tre posti
- 14 I rivolti
- 15 Travel a 3 battiti
- 16 Viaggio più breve

### 5 Frasi

- 17 La prima frase
- 18 Pattern 2
- 19 Altre frasi
- 20 Frase e 3 B
- 21 Frase e travel
- 22 Indovina la frase

### 6 Orecchio

- 23 Lascia suonare
- 24 Due accordi a occhi chiusi
- 25 Bill Evans 5 modi

### 7 Lento e veloce

- 26 Allenatore metronomo
- 27 Guarda avanti

### 8 Freestyle

- 28 Freestyle guidato
- 29 Freestyle con i numeri
- 30 Domanda e risposta
- 31 Siediti e suona

### 9 Altre tonalità

- 32 Parole in C
- 33 Frasi in D
- 34 Frasi in F
