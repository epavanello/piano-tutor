"""La "storia" delle lezioni: schede di spiegazione mostrate prima di suonare e riepilogo finale.
Ogni scheda: titolo, testo breve, cosa far ascoltare (play) e quali tasti illuminare (keys).
Il filo è quello del video di Steve Rosen: la musica è una lingua.
lettere → parole (accordi) → come dirle (3 B) → dove dirle (travel) → frasi → orecchio → parlare liberi.
"""
STORY = {}


def story(n):
    def deco(fn):
        def run(L):
            fn(L)
            if n in PILLS:                          # pillola di teoria, sempre come ultima scheda
                title, text, play = PILLS[n]
                L.card('Pillola · ' + title, text, play=play(L) if play else (), raw=n == '01')
        STORY[n] = run
        return fn
    return deco


# Pillole: un fatto in più, curioso o pratico, per capire un po' più a fondo.
PILLS = {
    '01': ('Perché proprio A B C', 'I nomi a lettere vengono dal Medioevo: si partiva dalla A, la nota più grave che si cantava. '
           'In Italia usiamo Do Re Mi, dalle prime sillabe di un inno latino. Sono gli stessi tasti.', None),
    '02': ('Intero e mezzo', 'Un “mezzo passo” (semitono) è il tasto subito accanto, bianco o nero. Un “passo intero” sono due semitoni. '
           'Tra E e F e tra B e C non c’è il nero: lì il passo è solo mezzo.', lambda L: [64, 65, 71, 72]),
    '03': ('Il sistema Nashville', 'I musicisti di Nashville scrivono le canzoni solo coi numeri (1, 4, 5…): così la band può cambiare tonalità '
           'al volo per adattarsi alla voce del cantante.', None),
    '04': ('Diesis e bemolle', '♯ (diesis) alza di mezzo passo, ♭ (bemolle) abbassa di mezzo passo. Lo stesso tasto nero può chiamarsi '
           'F♯ o G♭: dipende dalla famiglia in cui sei.', lambda L: [65, 66, 67]),
    '05': ('Perché suonano bene insieme', 'Le note di una triade hanno vibrazioni che “si incastrano” (rapporti semplici, come 4:5:6). '
           'Per questo l’orecchio le sente come un’unica parola.', lambda L: [L.v(1)]),
    '06': ('Terza maggiore e minore', 'Dal 1 al 3 ci sono 4 semitoni nel maggiore e 3 nel minore. Conta i tasti, neri compresi: '
           'G→B sono 4, A→C sono 3.', lambda L: [[55, 59], [57, 60]]),
    '07': ('Le tre funzioni', 'Le 6 parole hanno 3 ruoli: casa (1, 6m, 3m), partenza (4, 2m), tensione (5, 7°). '
           'Le canzoni passano da un ruolo all’altro come una storia: inizio, viaggio, suspense, ritorno.', None),
    '08': ('La sensibile', 'Il 7 si chiama anche “sensibile”: è così vicino a casa che si sente attratto. '
           'Nel 7° quella spinta è ancora più forte.', lambda L: [66, 67]),
    '09': ('Il pollice è il basso', 'Nel block a destra il pollice sta sulla nota più bassa. Tieni il polso morbido: '
           'il suono viene dal peso del braccio, non dalla forza delle dita.', None),
    '10': ('Arpeggio = arpa', 'La parola arpeggio viene dall’arpa, che suona le note di un accordo una dopo l’altra. '
           'Al piano, tieni il pedale per farle sommare come su un’arpa.', lambda L: L.v(1) + [L.v(1)[0] + 12]),
    '11': ('Alberti', 'Questo rimbalzo ha un nome: basso albertino, da Domenico Alberti. Mozart lo usava di continuo, '
           'ed è ancora ovunque nel pop.', lambda L: [55, 62, 59, 62, 55, 62, 59, 62]),
    '12': ('Mescolare è stile', 'Molti pianisti fanno block sul primo battito e broken sugli altri: '
           'il primo dà il peso, gli altri il movimento.', None),
    '13': ('Registri', 'Le zone si chiamano registri: grave, medio, acuto. Le orchestre li dividono fra strumenti '
           '(contrabbasso, viola, violino): al piano li hai tutti sotto le dita.', None),
    '14': ('Il basso comanda', 'La nota più bassa decide il colore dell’accordo: un rivolto suona meno “seduto” della posizione base. '
           'Per questo le canzoni spesso finiscono in posizione base.', lambda L: [[59, 62, 67], [55, 59, 62]]),
    '15': ('Il tempo forte', 'Il primo battito di ogni gruppo è il “tempo forte”: è lì che l’orecchio si aspetta i cambi. '
           'Cambiare zona proprio lì suona naturale.', None),
    '16': ('Note comuni', 'Due accordi vicini nella famiglia hanno spesso una nota in comune (G e C condividono G). '
           'Tienila ferma e muovi le altre: è il trucco più semplice per suonare legato.', lambda L: [[55, 59, 62], [55, 60, 64]]),
    '17': ('Il II–V–I', 'Il 2m che va al 5 e poi al 1 è il movimento più famoso del jazz: si chiama II–V–I. '
           'Qui l’hai già sentito, solo in un altro ordine.', lambda L: [L.v(2), L.v(5), L.v(1)]),
    '18': ('Le quattro parole', 'Esiste un famoso medley comico che suona decine di hit con solo questi 4 accordi. '
           'Prova: canta la tua canzone pop preferita sopra 1-5-6m-4.', None),
    '19': ('Il blues in 12', 'Il blues usa 1-4-5 in uno schema di 12 battute: 4 di 1, 2 di 4, 2 di 1, poi 5, 4, 1, 5. '
           'È la base del rock’n’roll.', None),
    '20': ('Ritmo e carattere', 'La stessa frase in block sembra un inno, in broken una ninna nanna, in back and forth una canzone pop. '
           'Il ritmo cambia il genere più degli accordi.', None),
    '21': ('Orchestrare', 'Distribuire gli accordi nelle zone si chiama orchestrare: il pianista “fa l’orchestra” da solo.', None),
    '22': ('Ascolta il basso', 'Quando ascolti una canzone vera, segui il basso: è quasi sempre la nota del nome dell’accordo. '
           'Da lì capisci il numero.', None),
    '23': ('Gli armonici', 'Ogni nota del piano contiene altre note più acute, deboli, chiamate armonici. '
           'Quando tieni l’accordo li senti fiorire: è il “respiro” di cui parla Steve.', lambda L: [[43, 55, 59, 62]]),
    '24': ('Colore e direzione', 'Passare a un minore scurisce, a un maggiore illumina. Andare verso il 5 crea attesa, '
           'verso il 1 dà riposo. Sono le due domande da farsi.', None),
    '25': ('Voicing', 'Il modo esatto in cui disponi le note si chiama voicing. Due pianisti possono suonare “G” '
           'in modo completamente diverso: è lì che si sente la personalità.', None),
    '26': ('Perché funziona', 'Ripetere giusto rinforza i collegamenti tra cervello e dita. Gli studenti che seguono questo metodo '
           'spesso superano del 20-30% la velocità che volevano.', None),
    '27': ('Leggere avanti', 'I bravi lettori a prima vista guardano una battuta avanti rispetto a quella che suonano. '
           'Qui fai lo stesso con le note che scendono.', None),
    '28': ('La pentatonica', 'Se togli 4 e 7 dalla famiglia restano 5 note (1-2-3-5-6) che suonano bene su quasi tutto: '
           'è la scala pentatonica, la preferita di chi improvvisa.', lambda L: [67, 69, 71, 74, 76, 79]),
    '29': ('Comping', 'Accompagnare scegliendo come suonare gli accordi si chiama comping. È quello che fa un pianista in una band.', None),
    '30': ('Domanda e risposta', 'Si chiama “call and response”: viene dai canti di lavoro e dal gospel, ed è alla base del blues e del jazz.', None),
    '31': ('Perché suoni', 'Steve chiude il video così: le tecniche si insegnano, il motivo per cui suoni no. Quello è già tuo.', None),
    '32': ('{C} è la famiglia di partenza', 'In C non ci sono neri: per questo i libri iniziano da qui. '
           'Ma la forma (intero, intero, mezzo…) è identica a quella di G.', None),
    '33': ('Il circolo delle quinte', 'C (nessun ♯), G (1 ♯), D (2 ♯), A (3 ♯)…: ogni volta che sali di 5 note '
           'aggiungi un diesis. Si chiama circolo delle quinte.', None),
    '34': ('Dall’altra parte del circolo', 'Scendendo di 5 note si aggiungono bemolle: F ha 1 ♭, B♭ ne ha 2… '
           'Con i numeri, però, è sempre la stessa musica.', None),
}


def ch(L, d, zone=(55, 72)):
    return [L.v(d, zone)]                      # un accordo come gruppo unico da suonare


def arp(L, d):
    return L.v(d)                              # stesse note una alla volta


# ───────────── 1 · Lettere ─────────────
@story('01')
def _(L):
    white = [60, 62, 64, 65, 67, 69, 71]
    L.card('La musica ha un alfabeto',
           'L’italiano usa 21 lettere, la musica solo 7: C D E F G A B. '
           'Dopo il B si ricomincia dal C, un po’ più in alto. Tutta la musica che conosci è fatta con queste 7.',
           play=white + [72], keys=white)
    L.card('Come leggere i tasti',
           'Su ogni tasto c’è il nome della nota. Puoi vederlo in italiano (Do Re Mi Fa Sol La Si) o in lettere '
           '(C D E F G A B): sono le stesse note nello stesso ordine, e lo cambi dalle impostazioni. '
           'Il numero blu è il posto della nota nella scala che stai studiando: '
           'nella scala di {G}, {G} è 1, {A} è 2, {B} è 3. In un’altra scala i numeri si spostano.',
           play=[67, 69, 71], keys=[67, 69, 71], raw=True)
    L.card('Come trovarle senza leggere',
           'Guarda i tasti neri: sono a gruppi di 2 e di 3. Il C è il bianco subito a sinistra dei 2 neri, '
           'il F subito a sinistra dei 3 neri. Da lì conti le altre note verso destra.',
           play=[60, 65, 72, 77], keys=[48, 53, 60, 65, 72, 77, 84])
    L.card('Stessa nota, tante altezze',
           'Ogni nota si ripete in ogni gruppo di 7 tasti bianchi (un’ottava). Tutti i G “suonano uguali”, '
           'solo più gravi o più acuti: per questo qui va bene qualsiasi G.',
           play=[55, 67, 79], keys=[55, 67, 79])
    L.recap('Il nome della nota non cambia mai, il numero dipende dalla scala',
            '7 note che si ripetono in ogni ottava',
            'C = a sinistra dei 2 neri, F = a sinistra dei 3 neri')


@story('02')
def _(L):
    sc = L.scale_up(67)
    L.card('Una famiglia di 7 note',
           'Una tonalità è una famiglia di 7 note che stanno bene insieme. Cominciamo dalla famiglia di G: '
           'parte da G e sale fino al G successivo. Le note che non fanno parte della famiglia suonano “stonate”.',
           play=sc, keys=sc)
    L.card('Perché proprio queste',
           'Ogni scala maggiore ha la stessa forma di passi: intero, intero, mezzo, intero, intero, intero, mezzo '
           '(mezzo = il tasto accanto, anche nero). Partendo da G, per rispettare la forma serve F♯ al posto di F.',
           play=sc, keys=[66, 78])
    L.card('Il 1 è casa',
           'La prima nota (G) è casa: le melodie della famiglia vogliono tornarci. Ascolta: la prima volta la scala '
           'si ferma su F♯ e resta sospesa, la seconda arriva al G e si “siede”.',
           play=sc[:7] + [sc[6], sc[7]], keys=[67, 79])
    L.recap('La scala di G: G A B C D E F♯ G', 'Il 1 (G) è casa: lì la musica si riposa')


@story('03')
def _(L):
    sc = L.scale_up(67)
    L.card('Numeri al posto dei nomi',
           'I musicisti chiamano le note col loro posto nella famiglia: 1 è casa, 2 la seconda… fino a 7. '
           'Sulla tastiera sono i numeri blu.',
           play=sc[:7], keys=sc[:7])
    L.card('Perché è comodo',
           'Se cambi famiglia le note cambiano, i numeri no. Questa melodia 1–3–5–1 in G è G–B–D–G; '
           'in C sarebbe C–E–G–C. Impari una volta, suoni in tutte le tonalità.',
           play=[67, 71, 74, 79, 60, 64, 67, 72], keys=[67, 71, 74, 79])
    L.card('Ogni numero ha un carattere',
           '1 è riposo, 5 è attesa (vuole tornare a casa), 4 è “partire per un viaggio”, 7 spinge forte verso l’1. '
           'Ascolta 1 – 5 … e poi casa.',
           play=[67, 74, 74, 67], keys=[67, 74])
    L.recap('1–7: il posto della nota nella famiglia', 'Le note cambiano con la tonalità, i numeri no')


@story('04')
def _(L):
    L.card('Il tasto nero non è un errore',
           'Nella famiglia di G c’è un tasto nero: F♯ (♯ si legge “diesis” = mezzo passo più in alto di F). '
           'È il 7 della famiglia.',
           play=[65, 66], keys=[66, 78])
    L.card('Il 7 spinge verso casa',
           'F♯ sta a mezzo passo da G: è così vicino a casa che l’orecchio “vuole” sentire G subito dopo. '
           'Ascolta F♯ da solo… e poi G.',
           play=[66, 66, 67], keys=[66, 67])
    L.card('Senti la differenza',
           'Nella lezione senti prima la scala con F (suona storta) e poi con F♯ (suona giusta). '
           'Poi tocca a te trovare F♯.')
    L.recap('In G il 7 è F♯, un tasto nero', 'Il 7 è a mezzo passo da casa e la chiama')


# ───────────── 2 · Parole ─────────────
@story('05')
def _(L):
    g = L.v(1)
    L.card('Dalle lettere alle parole',
           'Una nota da sola è una lettera. Tre note insieme fanno un accordo: per noi è una “parola”. '
           'La parola più comune si chiama triade.',
           play=[g], keys=g)
    L.card('La ricetta: salta una, prendi una',
           'Parti da una nota della famiglia, salta la successiva, prendi la dopo, salta, prendi. '
           'Partendo da G: salta A, prendi B, salta C, prendi D. Viene G–B–D. Sono il 1°, 3° e 5° pezzo della parola.',
           play=g + [g], keys=g)
    L.card('Funziona su ogni nota',
           'Con la destra: pollice, medio e mignolo su tre bianchi “uno sì e uno no”. '
           'Da C viene C–E–G, da D viene D–F♯–A. Sempre la stessa forma della mano.',
           play=[L.v(4), L.v(5), L.v(1)], keys=L.v(4))
    L.card('Come si leggono gli accordi',
           'Un accordo prende il nome dalla nota da cui parte. Il nome da solo vuol dire maggiore: {G!}. '
           'Con la m minuscola vuol dire minore: {Am!}. Il numero dice da quale nota della scala parte: '
           '2m è l’accordo minore che parte dalla nota 2. Nella scala di {G} la nota 2 è {A}: '
           'per questo {Am!} e 2m sono lo stesso accordo.',
           play=[L.v(1), L.v(2)], keys=L.v(2), raw=True)
    L.recap('Nome da solo = accordo maggiore, con la m = minore; il numero dice da quale nota della scala parte',
            'Parola = accordo di 3 note: 1 – 3 – 5', 'Ricetta: salta una, prendi una')


@story('06')
def _(L):
    L.card('Due colori: maggiore e minore',
           'Le parole hanno due colori principali. Maggiore: luminoso, allegro. Minore: scuro, malinconico. '
           'Ascolta G maggiore e poi G minore.',
           play=[[55, 59, 62], [55, 58, 62]], keys=[55, 59, 62])
    L.card('Cambia solo la nota in mezzo',
           'In G maggiore la nota in mezzo è B; in G minore è B♭, mezzo passo più giù. '
           'Basta quel mezzo passo per cambiare tutta l’emozione.',
           play=[59, 58, 59, 58], keys=[58, 59])
    L.card('Chi è maggiore e chi minore',
           'Con la ricetta nella famiglia di G ottieni 3 maggiori (1, 4, 5 = G, C, D) e 3 minori '
           '(2m, 3m, 6m = Am, Bm, Em). La “m” nel numero vuol dire minore: blu i maggiori, viola i minori.',
           play=ch(L, 1) + ch(L, 4) + ch(L, 5) + ch(L, 2) + ch(L, 3) + ch(L, 6))
    L.card('Come riconoscerli a orecchio',
           'Ascolta la nota in mezzo: se l’accordo “sorride” è maggiore, se “sospira” è minore. '
           'Nella lezione prima li ascolti, poi li suoni.')
    L.recap('Maggiori: 1, 4, 5 — minori: 2m, 3m, 6m', 'La differenza è la nota in mezzo (mezzo passo)')


@story('07')
def _(L):
    L.card('Le 6 parole che usi sempre',
           '1, 2m, 3m, 4, 5, 6m: con queste sei parole si suona gran parte delle canzoni pop. '
           'Ascoltale in fila: G, Am, Bm, C, D, Em.',
           play=[L.v(d) for d in range(1, 7)])
    L.card('L’ordine delle note non conta',
           'G–B–D oppure B–D–G oppure D–G–B sono sempre G: cambia solo quale nota sta sotto (si chiamano rivolti). '
           'Qui ogni ottava e ogni ordine valgono.',
           play=[[55, 59, 62], [59, 62, 67], [62, 67, 71]], keys=[55, 59, 62, 67, 71])
    L.card('Trucco per trovarle',
           'Trova la nota del nome (A per Am), poi aggiungi sopra le due “salta una”. '
           'Se ti perdi, premi Ascolta e confronta.')
    L.recap('6 parole: G Am Bm C D Em = 1 2m 3m 4 5 6m', 'Qualsiasi rivolto e ottava è la stessa parola')


@story('08')
def _(L):
    d7 = L.v(7)
    L.card('La parola strana',
           'Con la ricetta sul 7 (F♯) ottieni F♯–A–C: due passi “minori” uno sull’altro. '
           'Non è né maggiore né minore: si chiama diminuito (°).',
           play=[d7], keys=d7)
    L.card('Una domanda sospesa',
           'Il 7° crea tensione, come una domanda che aspetta risposta. La risposta quasi sempre è il 1. '
           'Ascolta: F♯° → G.',
           play=[d7, L.v(1)], keys=d7)
    L.recap('Il 7° (F♯–A–C) è diminuito: tensione che va al 1')


# ───────────── 3 · Le 3 B ─────────────
@story('09')
def _(L):
    g = L.v(1)
    L.card('Come dire una parola',
           'Steve chiama “le 3 B” i modi di suonare un accordo: Block, Broken e Back and forth. '
           'Le note sono sempre le stesse: cambia come le dici.',
           play=[g] + g + [g[0], g[2], g[1], g[2]], keys=g)
    L.card('Block: tutte insieme',
           'Le tre note premute nello stesso istante: suono pieno e deciso, come dire la parola ad alta voce. '
           'Si usa per accompagnare il canto, dare il ritmo, chiudere una frase.',
           play=[g, g], keys=g)
    L.recap('Block = tre note nello stesso istante')


@story('10')
def _(L):
    g = L.v(1)
    L.card('Broken: una alla volta',
           'Le stesse note suonate una dopo l’altra, dal basso verso l’alto (si chiama anche arpeggio). '
           'L’accordo diventa morbido, scorre.',
           play=g + g, keys=g)
    L.card('Perché suona ancora come un accordo',
           'Le note si sommano nell’orecchio mentre suonano: alla fine senti la parola intera, costruita pezzo per pezzo. '
           'Perfetto per ballate, ninne nanne e intro.')
    L.recap('Broken = 1, 3, 5 una dopo l’altra')


@story('11')
def _(L):
    g = L.v(1)
    bf = [g[0], g[2], g[1], g[2]]
    L.card('Back and forth: avanti e indietro',
           'Rimbalzi tra le note: 1 – 5 – 3 – 5 (basso, alto, centro, alto). '
           'Crea un movimento continuo, come un motore che gira.',
           play=bf + bf, keys=g)
    L.card('Il segreto è il 5',
           'Il 5 ripetuto fa da pendolo, mentre 1 e 3 si alternano sotto. Ritmo e accordo insieme: '
           'è l’accompagnamento di tante canzoni pop e rock.')
    L.recap('Back and forth = 1 – 5 – 3 – 5')


@story('12')
def _(L):
    g = L.v(1)
    L.card('Stessa parola, tre caratteri',
           'Ascolta G in block, broken e back and forth: le note sono sempre G–B–D, ma la sensazione cambia. '
           'Quando suonerai libero, la parola la sceglie la canzone; come dirla la scegli tu.',
           play=[g] + g + [g[0], g[2], g[1], g[2]], keys=g)
    L.recap('Block, Broken, Back and forth: stessa parola, tre modi')


# ───────────── 4 · Travel ─────────────
@story('13')
def _(L):
    lo, mid, hi = L.v(1, (48, 59)), L.v(1, (60, 71)), L.v(1, (72, 88))
    L.card('Dove dire la parola',
           'Le 3 B dicono COME suonare un accordo; il travel dice DOVE. '
           'Stesso accordo, spostato in basso, al centro e in alto.',
           play=[lo, mid, hi], keys=lo + mid + hi)
    L.card('Stesse parole, voce diversa',
           'In basso suona caldo e profondo, al centro pieno, in alto leggero e brillante. '
           'Come dire la stessa frase sottovoce al tavolo o forte dall’altra parte della stanza.')
    L.card('Le zone',
           'Durante la lezione la striscia arancione sulla tastiera ti dice in quale zona suonare.')
    L.recap('Travel = stesso accordo in un’altra zona', 'Basso caldo, centro pieno, alto brillante')


@story('14')
def _(L):
    L.card('Chi sta sotto',
           'Un accordo ha 3 note e puoi mettere in basso quella che vuoi: G–B–D (posizione base), '
           'B–D–G (1° rivolto), D–G–B (2° rivolto).',
           play=[[55, 59, 62], [59, 62, 67], [62, 67, 71]], keys=[55, 59, 62])
    L.card('Perché servono',
           'Con i rivolti passi da un accordo all’altro spostando poco le dita, e il suono resta legato. '
           'Ascolta G → C senza saltare: G–B–D diventa G–C–E.',
           play=[[55, 59, 62], [55, 60, 64]], keys=[55, 60, 64])
    L.card('Come riconoscerli',
           'Guarda la nota più bassa: se è la nota del nome è posizione base, altrimenti è un rivolto. '
           'L’app ti dirà sempre quale nota hai messo sotto.')
    L.recap('Rivolto = stesso accordo con un’altra nota in basso')


@story('15')
def _(L):
    zs = [L.v(1, (48, 59)), L.v(1, (72, 88)), L.v(1, (60, 71))]
    L.card('Viaggiare a tempo',
           'Come nel video: tieni l’accordo per 3 battiti e al successivo sei già nella nuova zona. '
           'Il metronomo conta per te: il primo click di ogni gruppo è più acuto.',
           play=zs, keys=sum(zs, []))
    L.card('Guarda avanti',
           'Mentre suoni, gli occhi cercano già la prossima zona arancione: così le mani arrivano in tempo.')
    L.recap('Ogni 3 battiti: nuova zona, stessa parola')


@story('16')
def _(L):
    L.card('Muovi il meno possibile',
           'Da G (G–B–D) a C non serve saltare: G resta ferma, B sale a C e D sale a E. Viene G–C–E. '
           'Le dita fanno solo passi piccoli.',
           play=[[55, 59, 62], [55, 60, 64], [57, 62, 66], [55, 59, 62]], keys=[55, 59, 62])
    L.card('Si chiama condotta delle voci',
           'I pianisti scelgono il rivolto più vicino al precedente: suona più fluido e si fa meno fatica. '
           'Qui ogni dito può muoversi al massimo di 3 semitoni.')
    L.recap('Scegli il rivolto più vicino: passi piccoli, suono legato')


# ───────────── 5 · Frasi ─────────────
@story('17')
def _(L):
    ph = [L.v(d) for d in (1, 5, 2, 4)]
    L.card('Dalle parole alle frasi',
           'Parole in fila fanno una frase: in musica si chiama progressione. '
           'Questa è 1 – 5 – 2m – 4: G, D, Am, C.',
           play=ph)
    L.card('Il viaggio della frase',
           '1 è casa, 5 si allontana, 2m è un respiro malinconico, 4 prepara il ritorno… e la frase ricomincia da casa.',
           play=ph + [L.v(1)])
    L.card('Perché i numeri',
           'In un’altra tonalità questa frase ha note diverse ma gli stessi numeri: la impari una volta, '
           'la suoni ovunque.')
    L.recap('Frase = parole in fila (progressione)', '1 – 5 – 2m – 4 = G D Am C')


@story('18')
def _(L):
    ph = [L.v(d) for d in (1, 5, 6, 4)]
    L.card('La frase più famosa',
           '1 – 5 – 6m – 4 (G, D, Em, C) è la base di centinaia di canzoni pop. Probabilmente l’hai già sentita mille volte.',
           play=ph + ph)
    L.card('Come riconoscerla',
           'Ascolta il 6m: è il momento “triste” a metà frase. Poi il 4 rilancia e il giro ricomincia.')
    L.recap('Pattern 2: 1 – 5 – 6m – 4 = G D Em C')


@story('19')
def _(L):
    L.card('1 – 4 – 5 – 1',
           'La frase più antica: rock’n’roll, blues, canzoni per bambini. Parte da casa e torna a casa.',
           play=[L.v(d) for d in (1, 4, 5, 1)])
    L.card('6m – 4 – 1 – 5',
           'Le stesse parole del Pattern 2, ma si parte dal minore: suona più malinconica, epica.',
           play=[L.v(d) for d in (6, 4, 1, 5)])
    L.card('1 – 6m – 4 – 5',
           'La frase degli anni ’50 (doo-wop): dolce e nostalgica.',
           play=[L.v(d) for d in (1, 6, 4, 5)])
    L.recap('1-4-5-1 classica, 6m-4-1-5 epica, 1-6m-4-5 nostalgica')


@story('20')
def _(L):
    g, d = L.v(1), L.v(5)
    L.card('Cosa dire e come dirlo',
           'Ora unisci le cose: la frase dice COSA, le 3 B dicono COME. '
           'Stessa frase 1 – 5 – 6m – 4, prima in block, poi broken, poi back and forth.',
           play=[g, d] + g + d, keys=g)
    L.recap('Frase + 3 B: stesse parole, carattere diverso')


@story('21')
def _(L):
    L.card('Una frase che viaggia',
           'Spostare gli accordi tra le zone fa sembrare la frase suonata da un’orchestra: '
           'il 1 in basso, il 5 al centro, il 6m in alto…',
           play=[L.v(1, (48, 59)), L.v(5, (60, 71)), L.v(6, (72, 88)), L.v(4, (60, 71))])
    L.recap('Frase + travel: ogni parola nella sua zona')


@story('22')
def _(L):
    L.card('Riconoscere a orecchio',
           'Ascolta la nota più grave: ti dice il numero. Il 1 suona “arrivato”, il 5 “in attesa”, '
           'il 6m “triste”, il 4 “aperto”.',
           play=[L.v(d) for d in (1, 5, 6, 4)])
    L.card('Senza aiuti',
           'In questa lezione le note non scendono: ascolta, prova, sbaglia, riprova. '
           'Ogni errore ti insegna come suona quella parola.')
    L.recap('Il basso dice il numero', '1 arrivato, 5 attesa, 6m triste, 4 aperto')


# ───────────── 6 · Orecchio ─────────────
@story('23')
def _(L):
    g = L.v(1)
    L.card('Ascoltare dentro un accordo',
           'Un accordo tenuto “respira”: senti le note che vibrano insieme e il suono che cambia mentre si spegne. '
           'La maggior parte dei pianisti non se ne accorge perché corre alla nota dopo.',
           play=[g], keys=g)
    L.card('Le orecchie prima delle mani',
           'Le mani obbediscono a ciò che senti. Qui l’esercizio è anche non suonare: ascolta fino in fondo, poi rispondi.')
    L.recap('Tieni l’accordo e ascoltalo fino alla fine')


@story('24')
def _(L):
    L.card('Che effetto fa?',
           'Suona una parola qualsiasi della famiglia, poi un’altra. Chiediti: è più chiara o più scura? '
           'Sale o scende? Che emozione ti dà?',
           play=[L.v(1), L.v(6), L.v(4), L.v(5)])
    L.card('Occhi chiusi',
           'Se puoi, chiudi gli occhi: l’app ti dirà quale parola hai suonato. È così che si collega il cuore alle mani.')
    L.recap('Due parole: ascolta cosa cambia tra l’una e l’altra')


@story('25')
def _(L):
    L.card('Un accordo, mille voci',
           'Il pianista jazz Bill Evans passava ore su un solo accordo, cercando ogni modo di suonarlo '
           'finché non “parlava”. Non un esercizio: una conversazione.',
           play=[[55, 59, 62], [59, 62, 67], [67, 71, 74], [62, 67, 71, 74], [43, 55, 59, 62]])
    L.card('La regola',
           'Ogni volta in modo diverso: un altro rivolto, un’altra zona, un’altra ottava. '
           'Se lo ripeti uguale, l’app te lo dice.')
    L.recap('Lo stesso accordo può dire cose diverse')


# ───────────── 7 · Lento e veloce ─────────────
@story('26')
def _(L):
    L.card('Lento per andare veloce',
           'Se ripeti un errore, il cervello lo impara. Suonando lento e giusto, invece, mappa la strada corretta '
           'e poi la velocità arriva da sola.')
    L.card('Le regole del gioco',
           '2 giri senza errori → la velocità sale del 5%. Un errore → si resta lì. '
           'Gli studenti che lo fanno spesso superano la velocità che volevano raggiungere.')
    L.recap('Lento e pulito batte veloce e sbagliato')


@story('27')
def _(L):
    L.card('Gli occhi davanti alle mani',
           'Mentre suoni una parola, guarda già la prossima che sta scendendo. '
           'Così le mani non arrivano mai di sorpresa e la musica non si ferma.')
    L.recap('Suona questa, guarda la prossima')


# ───────────── 8 · Freestyle ─────────────
@story('28')
def _(L):
    sc = L.scale_up(67)
    L.card('Improvvisare è parlare',
           'La band suona 1 – 5 – 6m – 4, tu inventi una melodia con la destra. '
           'Regola d’oro: usa solo le note della famiglia (quelle fuori sono spente).',
           play=sc, keys=sc)
    L.card('Partire sicuri',
           'La nota del nome dell’accordo che sta suonando la band suona sempre bene: '
           'parti da lì e muoviti a piccoli passi. Ripetere una bella idea non è barare.')
    L.recap('Note della famiglia + idee semplici = musica')


@story('29')
def _(L):
    L.card('Scegli tu',
           'Vedi solo il numero. Decidi tu rivolto, zona e quale delle 3 B. '
           'Non c’è un modo giusto: c’è il tuo.')
    L.recap('Il numero dice cosa, tu scegli come e dove')


@story('30')
def _(L):
    L.card('Una conversazione',
           'La musica è un dialogo: la band fa una domanda di 4 note, tu rispondi con 4 note tue. '
           'Una buona risposta spesso finisce su casa (il 1).',
           play=[67, 71, 74, 72, 71, 69, 67])
    L.recap('Domanda e risposta: finire su casa chiude il discorso')


@story('31')
def _(L):
    L.card('Siediti e suona',
           'Lettere, parole, 3 B, travel, frasi, orecchio: hai tutto. Ora nessun aiuto. '
           'Suona quello che senti: non esistono errori, solo scelte.')
    L.recap('Il perché lo metti tu: il resto ora lo sai')


# ───────────── 9 · Altre tonalità ─────────────
@story('32')
def _(L):
    sc = L.scale_up(60)
    L.card('Una nuova famiglia: {C}',
           'La famiglia di C ha solo tasti bianchi: C D E F G A B. Le parole sono C, Dm, Em, F, G, Am: '
           'gli stessi numeri di prima (1, 2m, 3m, 4, 5, 6m).',
           play=sc + [L.v(d) for d in range(1, 7)], keys=sc)
    L.recap('In C: C Dm Em F G Am = 1 2m 3m 4 5 6m')


@story('33')
def _(L):
    sc = L.scale_up(62)
    L.card('La famiglia di {D}',
           'Due tasti neri: F♯ e C♯. Il Pattern 2 (1 – 5 – 6m – 4) diventa D – A – Bm – G: '
           'stessi numeri, altre note.',
           play=sc + [L.v(d) for d in (1, 5, 6, 4)], keys=sc)
    L.recap('In D: 1 – 5 – 6m – 4 = D A Bm G')


@story('34')
def _(L):
    sc = L.scale_up(65)
    L.card('La famiglia di {F}',
           'Un tasto nero: B♭ (♭ si legge “bemolle” = mezzo passo più in basso). '
           '1 – 4 – 5 – 1 diventa F – B♭ – C – F.',
           play=sc + [L.v(d) for d in (1, 4, 5, 1)], keys=sc)
    L.recap('In F: 1 – 4 – 5 – 1 = F B♭ C F', 'Ora sai suonare la stessa frase in 4 tonalità')
