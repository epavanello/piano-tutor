// Wait-mode engine + guided lessons. Lesson checks mirror PianoTutor/Tutor.swift: keep them aligned.
import { parseMidi, type Cue, type Note, type Song } from './midi';
import { sound } from './sound';
import { clampVisible, TOTAL, wi } from './keyboard';
import { prefs } from '#lib/prefs.js';

export type Hand = 'melody' | 'right' | 'left' | 'both' | 'none';
export type FxStyle = 'sparkle' | 'aura' | 'off';
export type RGB = [number, number, number];

export const RIGHT: RGB = [89, 217, 115];
export const LEFT: RGB = [89, 153, 255];
export const RED: RGB = [255, 69, 58];

const SHARP_NAMES = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'B♭', 'B'];
const FLAT_NAMES = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B'];

const IT: Record<string, string> = { C: 'Do', D: 'Re', E: 'Mi', F: 'Fa', G: 'Sol', A: 'La', B: 'Si' };
/** "F♯" → "Fa♯" */
export const italian = (n: string) => IT[n[0]] + n.slice(1);

export interface Step {
	time: number;
	pitches: Set<number>;
	cue?: Cue;
	order: number[];
	/** start time of each note in `order` ("seq": the song waits note by note) */
	times?: number[];
}

export interface Message {
	text: string;
	ok: boolean;
	id: number;
}

function lowerBound<T>(arr: T[], f: (x: T) => boolean) {
	let lo = 0;
	let hi = arr.length;
	while (lo < hi) {
		const m = (lo + hi) >> 1;
		if (f(arr[m])) hi = m;
		else lo = m + 1;
	}
	return lo;
}

export class Tutor {
	// --- state the UI shows
	song = $state.raw<Song | null>(null);
	title = $state('Piano Tutor');
	file = $state<string | null>(null);
	hand = $state<Hand>(prefs.get('hand', 'melody'));
	speed = $state<number>(prefs.get('speed', 0.6));
	time = $state(0);
	playing = $state(false);
	finished = $state(false);
	hits = $state(0);
	misses = $state(0);
	soundOn = $state(true);
	midiDevices = $state.raw<string[]>([]);
	hints = $state<boolean>(prefs.get('hints', true));
	message = $state<Message | null>(null);
	stepIndex = $state(0);
	steps = $state.raw<Step[]>([]);
	real = $state<boolean>(prefs.get('real', false));
	keyPx = $state<number>(prefs.get('keyPx', /Android/i.test(navigator.userAgent) ? 148 : 89));
	fx = $state<FxStyle>(prefs.get('fx', 'sparkle'));
	showDone = $state(false);
	/** lessons: explanation card open before playing (null = none) */
	card = $state<number | null>(null);

	/** completed lessons: file → fewest mistakes */
	done = $state.raw<Record<string, number>>(prefs.get('done', {}));

	isLesson = $derived(!!this.song?.isLesson);
	progress = $derived(this.song?.duration ? Math.min(1, this.time / this.song.duration) : 0);

	// --- hot state (gestures, drawing)
	view = { offset: 14, visible: 24 };
	width = 0;
	lookAhead = 3;
	early = 0.35;
	lessonTol = 1;
	satisfied = new Set<number>();
	pressed = new Set<number>();
	flash: Record<number, boolean> = {};
	autoIndex = 0;
	autoActive: Note[] = [];
	scrollVelocity = 0;
	scrubbing = false;
	private seqPos = 0;
	private recent: { pitch: number; at: number }[] = [];
	private used = new Set<string>();
	private lastV: number[] = [];
	private cleanRuns = 0;
	private endHandled = false;
	private msgTimer: ReturnType<typeof setTimeout> | undefined;

	/** Loads the next lesson, wired by the library. */
	onNext: (() => void) | null = null;

	isPractice(n: Note) {
		if (n.drum) return false;
		switch (this.hand) {
			case 'melody':
				return !!n.melody;
			case 'right':
				return n.right;
			case 'left':
				return !n.right;
			case 'both':
				return true;
			default:
				return false;
		}
	}

	load(buf: ArrayBuffer, title: string, file: string | null = null) {
		this.song = parseMidi(buf);
		this.title = title;
		this.file = file;
		prefs.set('last', title);
		this.cleanRuns = 0;
		this.message = null;
		this.showDone = false;
		this.stopDemo();
		this.card = this.song.cards.length ? 0 : null;
		if (this.card === 0) setTimeout(() => this.explainCard(0), 350);
		// lessons: you play the "Lezione" track
		this.hand = this.song.isLesson ? 'right' : prefs.get('hand', 'melody');
		this.rebuild();
		this.restart();
		this.fit();
	}

	setHand(h: Hand) {
		this.hand = h;
		prefs.set('hand', h);
		this.rebuild();
		this.seek(this.time);
		this.fit();
	}

	setSpeed(v: number) {
		this.speed = v;
		prefs.set('speed', v);
	}

	toggleHints() {
		this.hints = !this.hints;
		prefs.set('hints', this.hints);
	}

	setFx(s: FxStyle) {
		this.fx = s;
		prefs.set('fx', s);
	}

	setReal(on: boolean) {
		this.real = on;
		prefs.set('real', on);
		if (on) this.applyReal();
		else this.fit();
	}

	setKeyPx(px: number) {
		this.keyPx = px;
		prefs.set('keyPx', px);
		this.setReal(true);
	}

	rebuild() {
		const song = this.song;
		if (song?.isLesson) {
			const cs = song.cues;
			this.steps = cs.map((c, i) => {
				const end = i + 1 < cs.length ? cs[i + 1].time : Infinity;
				const ns = song.notes.filter(
					(n) => n.right && n.start >= c.time - 0.01 && n.start < end - 0.01
				);
				return {
					time: c.time,
					pitches: new Set(ns.map((n) => n.pitch)),
					cue: c,
					order: ns.map((n) => n.pitch),
					times: ns.map((n) => n.start)
				};
			});
			return;
		}
		const st: Step[] = [];
		let cur: Step | null = null;
		for (const n of song?.notes ?? []) {
			if (!this.isPractice(n)) continue;
			if (cur && n.start - cur.time < 0.05) cur.pitches.add(n.pitch);
			else {
				cur = { time: n.start, pitches: new Set([n.pitch]), order: [] };
				st.push(cur);
			}
		}
		this.steps = st;
	}

	restart() {
		this.seek(Math.max(0, (this.steps[0]?.time ?? 0) - 2));
		this.hits = this.misses = 0;
		this.finished = false;
		this.used = new Set();
		this.lastV = [];
		this.setPlaying(false);
	}

	seek(t: number) {
		this.time = Math.max(0, Math.min(t, this.song?.duration ?? 0));
		this.stepIndex = lowerBound(this.steps, (s) => s.time >= this.time - 0.001);
		this.satisfied.clear();
		this.finished = false;
		this.seqPos = 0;
		this.recent = [];
		this.endHandled = false;
		if (this.autoActive.length) this.stopAuto();
		this.autoIndex = this.song
			? lowerBound(this.song.notes, (n) => n.start >= this.time - 0.001)
			: 0;
	}

	private stopAuto() {
		for (const a of this.autoActive) if (!a.drum) sound.stop(a.pitch);
		this.autoActive = [];
	}

	setPlaying(v: boolean) {
		this.playing = v;
		if (!v) this.stopAuto();
		this.scrollVelocity = 0;
		if (v && 'wakeLock' in navigator) navigator.wakeLock.request('screen').catch(() => {});
	}

	togglePlay() {
		sound.unlock();
		if (this.card !== null) this.closeCards();
		if (this.finished) this.restart();
		this.setPlaying(!this.playing);
	}

	private playAuto(t: number) {
		const notes = this.song!.notes;
		while (this.autoIndex < notes.length && notes[this.autoIndex].start <= t) {
			const n = notes[this.autoIndex++];
			if (!this.isPractice(n)) {
				sound.play(n.pitch, 0.55, n.drum);
				this.autoActive.push(n);
			}
		}
		this.autoActive = this.autoActive.filter((n) => {
			if (n.end <= t) {
				if (!n.drum) sound.stop(n.pitch);
				return false;
			}
			return true;
		});
	}

	tick(dt: number) {
		const song = this.song;
		if (!song) return;
		if (Math.abs(this.scrollVelocity) > 0.05) {
			// inertia
			this.seek(this.time + this.scrollVelocity * dt);
			this.scrollVelocity *= Math.exp(-1.5 * dt);
			if (this.time <= 0 || this.time >= song.duration) this.scrollVelocity = 0;
		} else this.scrollVelocity = 0;
		if (!this.playing || this.scrubbing) return;
		let t = this.time + dt * this.speed;
		// "free"/"listen" steps don't stop the song: they're crossed
		let si = this.stepIndex;
		while (
			si < this.steps.length &&
			this.steps[si].cue &&
			!this.steps[si].cue!.blocks &&
			this.steps[si].time <= t
		)
			si++;
		if (si !== this.stepIndex) this.stepIndex = si;
		// never rewinds
		if (si < this.steps.length) t = Math.max(this.time, Math.min(t, this.waitAt(this.steps[si])));
		else if (t > song.duration + 1 && !this.endHandled) {
			this.endHandled = true;
			this.time = t;
			return this.songEnded();
		}
		if (t !== this.time) this.time = t;
		this.playAuto(t);
	}

	private markDone() {
		// scrubbing to the end without playing doesn't count
		if (!this.isLesson || !this.file || !this.hits) return;
		this.done = {
			...this.done,
			[this.file]: Math.min(this.done[this.file] ?? Infinity, this.misses)
		};
		prefs.set('done', this.done);
	}

	private songEnded() {
		if (this.song!.info.loop === 'ramp') {
			// slow to go fast: 2 clean loops → +5% speed, a mistake → stay there
			this.cleanRuns = this.misses === 0 ? this.cleanRuns + 1 : 0;
			const pct = () => Math.round(this.speed * 100);
			if (this.cleanRuns >= 2) {
				this.cleanRuns = 0;
				this.markDone(); // this lesson loops forever: the goal is 2 clean loops
				this.setSpeed(Math.min(this.speed + 0.05, 1.2));
				this.say(`2 giri puliti: velocità ${pct()}%`, true);
			} else
				this.say(
					this.misses === 0
						? 'Giro pulito! Ancora uno'
						: `${this.misses} errori: si resta a ${pct()}%`,
					this.misses === 0
				);
			this.restart();
			this.setPlaying(true);
		} else {
			this.setPlaying(false);
			this.finished = true;
			this.markDone();
			if (this.isLesson) this.showDone = true;
		}
	}

	/** where the song stops for this step: for "seq" at the next note to play, not at the first one */
	waitAt(s: Step): number {
		if (s.cue?.mode === 'seq' && s.times?.length) return s.times[Math.min(this.seqPos, s.times.length - 1)];
		return s.time;
	}

	get waiting() {
		const s = this.steps[this.stepIndex];
		return this.playing && !!s && (!s.cue || s.cue.blocks) && this.time >= this.waitAt(s) - 1e-4;
	}

	get expected(): Set<number> {
		const s = this.steps[this.stepIndex];
		if (!s) return new Set();
		if (s.cue) {
			if (!this.hints || !s.cue.hint || !s.cue.blocks || this.waitAt(s) - this.time > this.lessonTol)
				return new Set();
			if (s.cue.mode === 'seq')
				return new Set(this.seqPos < s.order.length ? [s.order[this.seqPos]] : []);
			if (s.cue.mode === 'word') return new Set();
		} else if (s.time - this.time > this.early) return new Set();
		return new Set([...s.pitches].filter((p) => !this.satisfied.has(p)));
	}

	// ---------------------------------------------------------- lessons
	/** The step shown in the lesson panel (reactive: reads time and stepIndex). */
	cueStep = $derived.by(() => {
		if (!this.isLesson || !this.steps.length) return null;
		const s = this.steps[this.stepIndex];
		if (s && this.waitAt(s) - this.time <= this.lessonTol) return s;
		const i = lowerBound(this.steps, (x) => x.time > this.time + 0.001) - 1;
		return i >= 0 ? this.steps[i] : this.steps[0];
	});

	isHidden(n: Note) {
		// help off, or a "nohint" step (there the band's notes would give the answer away too)
		if (!this.isLesson) return false;
		if (n.right && !this.hints) return true;
		const i = lowerBound(this.steps, (x) => x.time > n.start + 0.001) - 1;
		return i >= 0 && !this.steps[i].cue!.hint;
	}

	noteName(pc: number) {
		return (this.song?.info.key === 'F' ? FLAT_NAMES : SHARP_NAMES)[((pc % 12) + 12) % 12];
	}

	/** "G (Sol)" */
	bothNames(pc: number) {
		const n = this.noteName(pc);
		return `${n} (${italian(n)})`;
	}

	/** Italian meaning of a step's symbols: "La minore: La – Do – Mi · 2ª nota della scala di Sol" */
	explain(c: Cue): string | null {
		const m = /^([A-G][♯♭]?)(m|°)?$/.exec(c.label);
		if (!m || 'reveal' in c.opts) return null; // "reveal" steps: the name is the answer
		const root = (SHARP_NAMES.includes(m[1]) ? SHARP_NAMES : FLAT_NAMES).indexOf(m[1]);
		const deg = this.song!.scale.indexOf(root) + 1;
		const place = deg ? ` · ${deg}ª nota della scala di ${italian(this.song!.info.key ?? 'C')}` : '';
		if (c.mode === 'exact' || c.mode === 'pc') return italian(m[1]) + place;
		const [quality, steps] =
			m[2] === 'm'
				? ['minore', [0, 3, 7]]
				: m[2] === '°'
					? ['diminuito', [0, 3, 6]]
					: ['maggiore', [0, 4, 7]];
		const notes = (steps as number[]).map((i) => italian(this.noteName(root + i))).join(' – ');
		return `${italian(m[1])} ${quality}: ${notes}${place && ' · parte dalla' + place.slice(2)}`;
	}

	private get triads() {
		const s = this.song!.scale;
		return [0, 1, 2, 3, 4, 5, 6].map((d) => {
			const q = [0, 3, 4].includes(d) ? '' : d === 6 ? '°' : 'm';
			return {
				pcs: new Set([s[d], s[(d + 2) % 7], s[(d + 4) % 7]]),
				name: `${this.noteName(s[d])}${q} (${d === 6 ? '7°' : d + 1 + q})`
			};
		});
	}

	say(text: string, ok: boolean) {
		const id = (this.message?.id ?? 0) + 1;
		this.message = { text, ok, id };
		clearTimeout(this.msgTimer);
		this.msgTimer = setTimeout(() => {
			if (this.message?.id === id) this.message = null;
		}, 4000);
	}

	private wrong(p: number, text: string) {
		this.flash[p] = false;
		this.misses++;
		this.say(text, false);
	}

	private pass(c: Cue, text: string) {
		this.stepIndex++;
		this.hits++;
		this.satisfied.clear();
		this.seqPos = 0;
		this.recent = [];
		this.say(c.opts.reveal ? 'Giusto: ' + c.opts.reveal : text, true);
	}

	private lessonNote(p: number) {
		const pc = p % 12;
		const st = this.steps;
		// a non-blocking step in progress (improvise / listen)?
		const i = lowerBound(st, (x) => x.time > this.time + 0.001) - 1;
		const cur = st[this.stepIndex];
		const near = !!cur && cur.cue!.blocks && this.waitAt(cur) - this.time <= this.lessonTol;
		if (!near && i >= 0 && !st[i].cue!.blocks) {
			if (st[i].cue!.mode === 'free') {
				if (this.song!.scale.includes(pc)) {
					this.flash[p] = true;
					this.hits++;
				} else this.wrong(p, `${this.bothNames(pc)} è fuori dalla scala`);
			} else this.wrong(p, 'Shh: ascolta, poi tocca a te');
			return;
		}
		if (!near) return;
		const c = cur.cue!;
		const target = new Set([...cur.pitches].map((q) => q % 12));
		const now = performance.now();
		switch (c.mode) {
			case 'exact':
				if (!cur.pitches.has(p)) return this.wrong(p, `Non è ${c.label}: riprova`);
				this.satisfied.add(p);
				this.flash[p] = true;
				if ([...cur.pitches].every((q) => this.satisfied.has(q))) this.pass(c, 'Giusto!');
				return;
			case 'pc':
				if (!target.has(pc)) return this.wrong(p, `Quello è ${this.bothNames(pc)}`);
				this.flash[p] = true;
				return this.pass(c, 'Giusto: ' + this.bothNames(pc));
			case 'seq':
				if (this.seqPos >= cur.order.length) return;
				if (pc !== cur.order[this.seqPos] % 12) {
					// keep the place: the song is waiting on this note, so it's the one to play next
					return this.wrong(p, `Riprova: ora ${this.bothNames(cur.order[this.seqPos] % 12)}`);
				}
				this.flash[p] = true;
				this.seqPos++;
				if (this.seqPos >= cur.order.length) this.pass(c, `Bene, ${c.label} una nota alla volta!`);
				return;
			case 'word': {
				this.recent = this.recent.filter((r) => now - r.at < 1000).concat([{ pitch: p, at: now }]);
				const have = new Set(this.recent.map((r) => r.pitch % 12));
				const tri = this.triads;
				if (!tri.some((t) => [...have].every((x) => t.pcs.has(x)))) {
					this.recent = [];
					return this.wrong(p, 'Non è una parola della tonalità: riprova');
				}
				this.flash[p] = true;
				const hit = tri.find(
					(t) => t.pcs.size === have.size && [...have].every((x) => t.pcs.has(x))
				);
				if (hit) this.pass(c, 'Hai suonato ' + hit.name);
				return;
			}
			default: {
				// "chord": same letters in any octave and inversion (+ zone, bass, unique, near)
				if (!target.has(pc)) {
					this.recent = [];
					return this.wrong(p, `${this.bothNames(pc)} non è nella parola ${c.label}`);
				}
				this.flash[p] = true;
				this.recent = this.recent.filter((r) => now - r.at < 1000).concat([{ pitch: p, at: now }]);
				const v = [...new Set(this.recent.map((r) => r.pitch))].sort((a, b) => a - b);
				const have = new Set(v.map((x) => x % 12));
				if (![...target].every((x) => have.has(x))) return;
				this.recent = [];
				if (c.zone && !v.every((x) => x >= c.zone![0] && x <= c.zone![1]))
					return this.say('Accordo giusto, ma suonalo nella zona arancione', false);
				if ('bass' in c.opts && v[0] % 12 !== +c.opts.bass)
					return this.say(`Giusto, ma con ${this.bothNames(+c.opts.bass)} in basso`, false);
				if ('unique' in c.opts) {
					const k = v.join(',');
					if (this.used.has(k)) return this.say('Già fatto così: cambia rivolto o zona', false);
					this.used.add(k);
				}
				if (
					'near' in c.opts &&
					this.lastV.length &&
					v.some((x) => Math.min(...this.lastV.map((y) => Math.abs(x - y))) > 3)
				)
					return this.say('Giusto, ma muovi meno le dita (max 3 semitoni)', false);
				this.lastV = v;
				this.pass(c, `Giusto! Con ${this.bothNames(v[0] % 12)} in basso`);
			}
		}
	}

	/** keys lit by the open explanation card (the demo lights the notes as they sound) */
	demoKeys = $state.raw<Set<number>>(new Set());
	get cardKeys(): Set<number> {
		if (this.demoKeys.size) return this.demoKeys;
		const c = this.card !== null ? this.song?.cards[this.card] : null;
		return new Set(c ? c.keys : []);
	}
	/** read the explanation aloud (Web Speech, Italian voice) */
	voice = $state<boolean>(prefs.get('voice', true));
	speaking = $state(false);

	private demoTimers: ReturnType<typeof setTimeout>[] = [];
	private stopDemo() {
		this.demoTimers.forEach(clearTimeout);
		this.demoTimers = [];
		this.demoKeys = new Set();
		if (typeof speechSynthesis !== 'undefined') speechSynthesis.cancel();
		this.speaking = false;
	}

	/** play the card's example: single notes quick, chords held; keys light up as they sound */
	playCard(i = this.card) {
		const c = i !== null ? this.song?.cards[i] : null;
		this.stopDemo();
		if (!c) return;
		let t = 0;
		for (const g of c.play) {
			const dur = g.length > 1 ? 1100 : 420;
			this.demoTimers.push(
				setTimeout(() => {
					g.forEach((p) => sound.play(p, 0.75));
					this.demoKeys = new Set(g);
				}, t),
				setTimeout(() => g.forEach((p) => sound.stop(p)), t + dur * 0.95)
			);
			t += dur;
		}
		this.demoTimers.push(setTimeout(() => (this.demoKeys = new Set()), t + 150));
	}

	/** explain the card: voice first (if on), then the demo */
	explainCard(i = this.card) {
		const c = i !== null ? this.song?.cards[i] : null;
		this.stopDemo();
		if (!c) return;
		if (!this.voice || typeof speechSynthesis === 'undefined') return this.playCard(i);
		const u = new SpeechSynthesisUtterance(
			`${c.title}. ${c.text}`.replaceAll('♯', ' diesis').replaceAll('♭', ' bemolle')
		);
		u.lang = 'it-IT';
		u.rate = 1.02;
		const it = speechSynthesis.getVoices().filter((v) => v.lang.startsWith('it'));
		u.voice = it.find((v) => /premium|enhanced|natural|google/i.test(v.name)) ?? it[0] ?? null;
		u.onend = () => {
			this.speaking = false;
			if (this.card === i) this.playCard(i);
		};
		u.onerror = () => (this.speaking = false);
		this.speaking = true;
		speechSynthesis.speak(u);
	}

	setVoice(on: boolean) {
		this.voice = on;
		prefs.set('voice', on);
		if (!on) this.stopDemo();
	}

	openCards() {
		this.setPlaying(false);
		this.card = 0;
		this.explainCard(0);
	}

	closeCards() {
		this.stopDemo();
		this.card = null;
	}

	noteOn(p: number, fromScreen: boolean) {
		this.pressed.add(p);
		if (this.soundOn || fromScreen) sound.play(p, 0.85);
		if (this.card !== null) return; // reading the explanation: free play, nothing starts
		if (!this.playing && !this.finished && this.song) this.setPlaying(true);
		if (this.isLesson) return this.lessonNote(p);
		const s = this.steps[this.stepIndex];
		if (!s) return;
		if (s.pitches.has(p) && s.time - this.time <= this.early) {
			this.satisfied.add(p);
			this.flash[p] = true;
			if ([...s.pitches].every((q) => this.satisfied.has(q))) {
				this.stepIndex++;
				this.satisfied.clear();
				this.hits++;
			}
		} else {
			this.flash[p] = false;
			this.misses++;
		}
	}

	noteOff(p: number) {
		this.pressed.delete(p);
		sound.stop(p);
	}

	get glow() {
		const g = new Map<number, RGB>();
		for (const n of this.autoActive) if (!n.drum && !this.isHidden(n)) g.set(n.pitch, n.right ? RIGHT : LEFT);
		for (const p of this.pressed) {
			const right =
				this.hand === 'left'
					? false
					: this.hand === 'right' || this.hand === 'melody'
						? true
						: p >= 60;
			g.set(p, this.flash[p] === false ? RED : right ? RIGHT : LEFT);
		}
		return g;
	}

	// ---------------------------------------------------------- view
	fit() {
		if (this.real) return this.applyReal();
		const all = this.song ? this.song.notes.filter((n) => !n.drum) : [];
		let ps = (this.hand === 'none' ? all : all.filter((n) => this.isPractice(n))).map(
			(n) => n.pitch
		);
		if (this.isLesson) ps = [48, 88]; // lessons: C3…E6, all three zones
		if (!ps.length) return;
		const a = wi(Math.min(...ps));
		const b = wi(Math.max(...ps));
		let vis = clampVisible(Math.max(b - a + 3, 10));
		// phones: keep keys at least ~26px wide, centred on the music
		if (this.width) vis = Math.min(vis, clampVisible(this.width / 26));
		this.view.visible = vis;
		this.view.offset = (a + b + 1) / 2 - vis / 2;
		this.clamp();
	}

	applyReal() {
		const center = this.view.offset + this.view.visible / 2;
		this.view.visible = clampVisible(this.width / this.keyPx);
		this.view.offset = center - this.view.visible / 2;
		this.clamp();
	}

	clamp() {
		this.view.offset = Math.min(Math.max(this.view.offset, 0), TOTAL - this.view.visible);
	}

	zoom(d: number) {
		if (this.real) return;
		const c = this.view.offset + this.view.visible / 2;
		this.view.visible = clampVisible(this.view.visible + d);
		this.view.offset = c - this.view.visible / 2;
		this.clamp();
	}

	pan(d: number) {
		this.view.offset += d;
		this.clamp();
	}
}

export const tutor = new Tutor();
