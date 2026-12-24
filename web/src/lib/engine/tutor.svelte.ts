// Wait-mode engine + guided lessons. Lesson checks mirror PianoTutor/Tutor.swift: keep them aligned.
import { parseMidi, type Cue, type Note, type Song } from './midi';
import { sound } from './sound';
import { clampVisible, HI, LO, TOTAL, wi } from './keyboard';
import { prefs } from '#lib/prefs.js';

export type Hand = 'melody' | 'right' | 'left' | 'both' | 'none';
export type FxStyle = 'sparkle' | 'aura' | 'off';
export type RGB = [number, number, number];

/** seconds between seeing the first note of an example and hearing it */
export const DEMO_LEAD = 2;

export const RIGHT: RGB = [89, 217, 115];
export const LEFT: RGB = [89, 153, 255];
export const RED: RGB = [255, 69, 58];

const SHARP_NAMES = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'B♭', 'B'];
const FLAT_NAMES = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B'];
const SONG_NAMES = ['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'B♭', 'B'];

const IT: Record<string, string> = {
	C: 'Do',
	D: 'Re',
	E: 'Mi',
	F: 'Fa',
	G: 'Sol',
	A: 'La',
	B: 'Si'
};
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
	/** lessons: keep looping, new order every round */
	endless = $state(false);
	round = $state(1);
	/** the lesson as written in the file (each round is shuffled from it) */
	private base: Song | null = null;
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
	/** last right note of the step: the guide moves next to it */
	private anchor: number | null = null;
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
		this.stopDemo();
		this.song = this.base = parseMidi(buf);
		this.endless = false;
		this.round = 1;
		this.viewBefore = null;
		this.title = title;
		this.file = file;
		prefs.set('last', title);
		this.cleanRuns = 0;
		this.message = null;
		this.showDone = false;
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
		this.anchor = null;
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
		if (this.panTo !== null) {
			this.view.offset += (this.panTo - this.view.offset) * Math.min(1, dt * 10);
			if (Math.abs(this.panTo - this.view.offset) < 0.02) this.panTo = null;
		}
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

	get loops() {
		return this.endless || this.song?.info.loop === 'ramp';
	}

	setEndless(on: boolean) {
		this.endless = on;
		this.round = 1;
		this.cleanRuns = 0;
	}

	/** from the "lesson complete" dialog: on to a fresh round */
	practice() {
		this.showDone = false;
		this.setEndless(true);
		this.shuffle();
		this.restart();
		this.setPlaying(true);
	}

	/**
	 * Reorders the steps for the next round. "mix=n:from:to" (tools/make_lessons.py): groups of n steps
	 * change place, the ones outside from…to stay put. No "mix" = the order is the lesson.
	 */
	private shuffle() {
		const b = this.base;
		if (!b?.info.mix) return;
		const cs = b.cues;
		const [n, from = 0, to = cs.length] = b.info.mix.split(':').map(Number);
		const groups: number[][] = [];
		for (let i = from; i < to; i += n)
			groups.push(Array.from({ length: Math.min(n, to - i) }, (_, k) => i + k));
		const key = (g: Cue[]) => g.map((c) => c.label + c.say).join();
		const before = from === 0 ? key(this.song!.cues.slice(-n)) : '';
		// the same step twice in a row looks like a stuck song: a few attempts to avoid it
		for (let tries = 0; tries < 20; tries++) {
			for (let i = groups.length - 1; i > 0; i--) {
				const j = Math.floor(Math.random() * (i + 1));
				[groups[i], groups[j]] = [groups[j], groups[i]];
			}
			const ks = [before, ...groups.map((g) => key(g.map((i) => cs[i])))];
			if (ks.every((k, i) => !i || k !== ks[i - 1])) break;
		}
		const all = cs.map((_, i) => i);
		const order = [...all.slice(0, from), ...groups.flat(), ...all.slice(to)];
		const cues: Cue[] = [];
		const notes: Note[] = [];
		let t = cs[0].time;
		for (const i of order) {
			const start = cs[i].time;
			const end = cs[i + 1]?.time ?? +b.info.end;
			cues.push({ ...cs[i], time: t });
			for (const x of b.notes)
				if (x.start >= start - 0.01 && x.start < end - 0.01)
					notes.push({ ...x, start: x.start - start + t, end: x.end - start + t });
			t += end - start;
		}
		notes.sort((x, y) => x.start - y.start || x.pitch - y.pitch);
		this.song = {
			...b,
			cues,
			notes,
			duration: Math.max(...notes.map((x) => x.end), cues[cues.length - 1].time + 2)
		};
		this.rebuild();
	}

	private songEnded() {
		if (this.loops) {
			// slow to go fast: 2 clean loops → +5% speed, a mistake → stay there
			if (this.endless) this.markDone();
			this.cleanRuns = this.misses === 0 && this.hits > 0 ? this.cleanRuns + 1 : 0;
			const pct = () => Math.round(this.speed * 100);
			if (this.cleanRuns >= 2) {
				this.cleanRuns = 0;
				if (!this.endless) this.markDone(); // this lesson loops forever: the goal is 2 clean loops
				this.setSpeed(Math.min(this.speed + 0.05, 1.2));
				this.say(`2 giri puliti: velocità ${pct()}%`, true);
			} else
				this.say(
					this.misses === 0
						? 'Giro pulito! Ancora uno e si accelera'
						: `${this.misses} errori: si resta a ${pct()}%`,
					this.misses === 0
				);
			this.round++;
			if (this.endless) this.shuffle();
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
		if (s.cue?.mode === 'seq' && s.times?.length)
			return s.times[Math.min(this.seqPos, s.times.length - 1)];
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
			if (
				!this.hints ||
				!s.cue.hint ||
				!s.cue.blocks ||
				this.waitAt(s) - this.time > this.lessonTol
			)
				return new Set();
			if (s.cue.mode === 'seq')
				return new Set(this.seqPos < s.order.length ? [this.placement[this.seqPos]] : []);
			if (s.cue.mode === 'chord') return new Set(this.placement);
			if (s.cue.mode === 'word') return new Set();
		} else if (s.time - this.time > this.early) return new Set();
		return new Set([...s.pitches].filter((p) => !this.satisfied.has(p)));
	}

	// ---------------------------------------------------------- lessons
	/** zone, bass and "move little" rules of a chord step */
	private fits(c: Cue, v: number[]) {
		return (
			(!c.zone || v.every((x) => x >= c.zone![0] && x <= c.zone![1])) &&
			(!('bass' in c.opts) || v[0] % 12 === +c.opts.bass) &&
			(!('near' in c.opts) || v.every((x) => this.isNear(x)))
		);
	}
	private isNear(x: number) {
		return !this.lastV.length || Math.min(...this.lastV.map((y) => Math.abs(x - y))) <= 3;
	}

	/** Where the guide shows the current step (parallel to its `order`): the suggested place, or where you are playing it. */
	get placement(): number[] {
		const s = this.steps[this.stepIndex];
		if (!s?.cue) return [];
		if (s.cue.mode === 'seq') {
			const shift =
				this.anchor !== null && this.seqPos > 0 ? this.anchor - s.order[this.seqPos - 1] : 0;
			return s.order.map((p) => p + shift);
		}
		if (s.cue.mode !== 'chord' || (this.anchor === null && this.fits(s.cue, s.order)))
			return s.order;
		// every close voicing of the chord that respects the step's rules
		const pcs = new Set(s.order.map((p) => p % 12));
		const all: number[][] = [];
		for (let lo = LO; lo <= HI; lo++) {
			const v: number[] = [];
			for (let p = lo; p < lo + 12 && p <= HI; p++) if (pcs.has(p % 12)) v.push(p);
			if (v[0] === lo && v.length === pcs.size && this.fits(s.cue, v)) all.push(v);
		}
		const cost = (v: number[]) => v.reduce((a, x, i) => a + Math.abs(x - s.order[i]), 0);
		const played = this.recent.map((r) => r.pitch);
		for (const must of [played, this.anchor !== null ? [this.anchor] : [], []]) {
			const ok = all.filter((v) => must.every((p) => v.includes(p)));
			if (ok.length) return ok.reduce((a, v) => (cost(v) < cost(a) ? v : a));
		}
		return s.order;
	}

	/** Other keys where a note of the current step is just as right (none once you've chosen a place). */
	private alternatives(c: Cue, pitch: number): number[] {
		if (this.anchor !== null || !['pc', 'seq', 'chord'].includes(c.mode)) return [];
		if ('bass' in c.opts && pitch % 12 !== +c.opts.bass) return []; // start from the bass note
		const shown = c.mode === 'seq' ? new Set([pitch]) : new Set(this.placement);
		const out: number[] = [];
		for (let p = LO; p <= HI; p++)
			if (
				p % 12 === pitch % 12 &&
				!shown.has(p) &&
				(!c.zone || (p >= c.zone[0] && p <= c.zone[1])) &&
				(!('near' in c.opts) || this.isNear(p))
			)
				out.push(p);
		return out;
	}

	/** Falling note → the key it falls on, plus the ghost lanes (current step only). */
	lanes(n: Note): { pitch: number; ghosts: number[] } {
		const s = this.steps[this.stepIndex];
		if (n.right && s?.cue?.blocks) {
			const k = s.order.findIndex((p, i) => p === n.pitch && s.times![i] === n.start);
			if (k >= 0) {
				const pitch = this.placement[k] ?? n.pitch;
				return { pitch, ghosts: this.alternatives(s.cue, pitch) };
			}
		}
		return { pitch: n.pitch, ghosts: [] };
	}

	/** Keys softly lit: the same notes in the other octaves. */
	get altKeys(): Set<number> {
		const c = this.steps[this.stepIndex]?.cue;
		const exp = this.expected;
		if (!c || !exp.size) return new Set();
		return new Set([...exp].flatMap((p) => this.alternatives(c, p)));
	}

	/** How much freedom the step leaves. */
	freedom(c: Cue): string | null {
		if (c.mode === 'exact') return 'Solo questo tasto';
		if (!['pc', 'seq', 'chord'].includes(c.mode)) return null;
		if (c.zone) return 'Solo nella zona arancione';
		if ('near' in c.opts) return 'Vicino all’accordo di prima';
		if ('bass' in c.opts) return 'Qualsiasi ottava, nota in basso fissa';
		return c.mode === 'chord' ? 'Qualsiasi ottava e ordine' : 'Qualsiasi ottava';
	}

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

	/** note names on screen: "it" = Do Re Mi, "en" = C D E. One at a time, everywhere. */
	notation = $state<'it' | 'en'>(prefs.get('notation', 'it'));
	setNotation(n: 'it' | 'en') {
		this.notation = n;
		prefs.set('notation', n);
	}

	private letter(pc: number) {
		return (this.song?.info.key === 'F' ? FLAT_NAMES : SHARP_NAMES)[((pc % 12) + 12) % 12];
	}
	noteName(pc: number) {
		return this.label(this.isLesson ? this.letter(pc) : SONG_NAMES[pc % 12]);
	}

	/** big label of a step: "Am" → "La m" (anything that isn't a note or chord stays as is) */
	label(s: string) {
		const m = /^([A-G][♯♭]?)(m|°)?$/.exec(s);
		if (!m || this.notation === 'en') return s;
		return italian(m[1]) + (m[2] === 'm' ? ' m' : (m[2] ?? ''));
	}

	/** lesson texts mark their notes: {G}, {Am} ("La minore"), {Am!} ("La m") */
	text(s: string) {
		return s.replace(/\{([A-G][♯♭]?)([m°]?)(!?)\}/g, (_, n: string, q: string, short: string) => {
			if (short || !q || this.notation === 'en') return this.label(n + q);
			return `${italian(n)} ${q === 'm' ? 'minore' : 'diminuito'}`;
		});
	}

	/** lesson titles come from file names: "La scala di G" → "La scala di Sol" */
	titleText(s: string) {
		return s.replace(
			/ (di|in|nero) ([A-G][♯♭]?)$/,
			(_, w: string, n: string) => ` ${w} ${this.label(n)}`
		);
	}

	/** Meaning of a step's symbols: "La minore: La – Do – Mi · 2m = parte dalla nota 2 della scala di Sol" */
	explain(c: Cue): string | null {
		const m = /^([A-G][♯♭]?)(m|°)?$/.exec(c.label);
		if (!m || 'reveal' in c.opts) return null; // "reveal" steps: the name is the answer
		const root = (SHARP_NAMES.includes(m[1]) ? SHARP_NAMES : FLAT_NAMES).indexOf(m[1]);
		const deg = this.song!.scale.indexOf(root) + 1;
		const scale = `della scala di ${this.label(this.song!.info.key ?? 'C')}`;
		if (c.mode === 'exact' || c.mode === 'pc') return deg ? `Nota ${deg} ${scale}` : null;
		const [quality, steps]: [string, number[]] =
			m[2] === 'm'
				? ['minore', [0, 3, 7]]
				: m[2] === '°'
					? ['diminuito', [0, 3, 6]]
					: ['maggiore', [0, 4, 7]];
		const notes = steps.map((i) => this.noteName(root + i)).join(' – ');
		return (
			`${this.label(m[1])} ${quality}: ${notes}` +
			(deg && c.num ? ` · ${c.num} = parte dalla nota ${deg} ${scale}` : '')
		);
	}

	private get triads() {
		const s = this.song!.scale;
		return [0, 1, 2, 3, 4, 5, 6].map((d) => {
			const q = [0, 3, 4].includes(d) ? '' : d === 6 ? '°' : 'm';
			return {
				pcs: new Set([s[d], s[(d + 2) % 7], s[(d + 4) % 7]]),
				name: `${this.label(this.letter(s[d]) + q)} (${d === 6 ? '7°' : d + 1 + q})`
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
		this.anchor = null;
		this.say(c.opts.reveal ? 'Giusto: ' + this.text(c.opts.reveal) : text, true);
	}

	/** notes of the chord being built: struck in the last second, or still held */
	private strike(p: number, now: number) {
		this.recent = this.recent
			.filter((r) => r.pitch !== p && (now - r.at < 1000 || this.pressed.has(r.pitch)))
			.concat([{ pitch: p, at: now }]);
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
				} else this.wrong(p, `${this.noteName(pc)} è fuori dalla scala`);
			} else this.wrong(p, 'Shh: ascolta, poi tocca a te');
			return;
		}
		if (!near) return;
		const c = cur.cue!;
		const target = new Set([...cur.pitches].map((q) => q % 12));
		const now = performance.now();
		switch (c.mode) {
			case 'exact':
				if (!cur.pitches.has(p)) return this.wrong(p, `Non è ${this.label(c.label)}: riprova`);
				this.satisfied.add(p);
				this.flash[p] = true;
				if ([...cur.pitches].every((q) => this.satisfied.has(q))) this.pass(c, 'Giusto!');
				return;
			case 'pc':
				if (!target.has(pc)) return this.wrong(p, `Quello è ${this.noteName(pc)}`);
				this.flash[p] = true;
				return this.pass(c, 'Giusto: ' + this.noteName(pc));
			case 'seq':
				if (this.seqPos >= cur.order.length) return;
				if (pc !== cur.order[this.seqPos] % 12) {
					// keep the place: the song is waiting on this note, so it's the one to play next
					return this.wrong(p, `Riprova: ora ${this.noteName(cur.order[this.seqPos] % 12)}`);
				}
				this.flash[p] = true;
				this.anchor = p;
				this.seqPos++;
				if (this.seqPos >= cur.order.length)
					this.pass(c, `Bene, ${this.label(c.label)} una nota alla volta!`);
				return;
			case 'word': {
				this.strike(p, now);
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
					this.recent = this.recent.filter((r) => this.pressed.has(r.pitch));
					return this.wrong(p, `${this.noteName(pc)} non è nella parola ${this.label(c.label)}`);
				}
				this.flash[p] = true;
				this.strike(p, now);
				this.anchor = p;
				const v = [...new Set(this.recent.map((r) => r.pitch))].sort((a, b) => a - b);
				const have = new Set(v.map((x) => x % 12));
				if (![...target].every((x) => have.has(x))) return;
				this.recent = [];
				this.anchor = null; // if it's refused below, the guide goes back to a valid place
				if (c.zone && !v.every((x) => x >= c.zone![0] && x <= c.zone![1]))
					return this.say('Accordo giusto, ma suonalo nella zona arancione', false);
				if ('bass' in c.opts && v[0] % 12 !== +c.opts.bass)
					return this.say(`Giusto, ma con ${this.noteName(+c.opts.bass)} in basso`, false);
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
				this.pass(c, `Giusto! Con ${this.noteName(v[0] % 12)} in basso`);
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

	/** the example falls like in the exercise, so you see its shape before you hear it */
	demo = $state.raw<{ notes: { pitch: number; start: number; end: number }[]; t0: number } | null>(
		null
	);
	get demoTime() {
		return this.demo ? (performance.now() - this.demo.t0) / 1000 : 0;
	}
	private demoTimers: ReturnType<typeof setTimeout>[] = [];
	stopDemo() {
		this.demoTimers.forEach(clearTimeout);
		this.demoTimers = [];
		this.demoKeys.forEach((p) => sound.stop(p));
		this.demoKeys = new Set();
		this.demo = null;
		if (typeof speechSynthesis !== 'undefined') speechSynthesis.cancel();
		this.speaking = false;
	}

	/** play the card's example: single notes quick, chords held; keys light up as they sound */
	playCard(i = this.card) {
		const c = i !== null ? this.song?.cards[i] : null;
		this.stopDemo();
		if (!c?.play.length) return;
		this.viewBefore ??= { ...this.view };
		this.reveal(c.play.flat());
		const notes: { pitch: number; start: number; end: number }[] = [];
		let t = DEMO_LEAD;
		for (const g of c.play) {
			const dur = g.length > 1 ? 1.2 : 0.5;
			for (const pitch of g) notes.push({ pitch, start: t, end: t + dur * 0.95 });
			this.demoTimers.push(
				setTimeout(() => {
					g.forEach((p) => sound.play(p, 0.75));
					this.demoKeys = new Set(g);
				}, t * 1000),
				setTimeout(() => g.forEach((p) => sound.stop(p)), (t + dur * 0.95) * 1000)
			);
			t += dur;
		}
		this.demo = { notes, t0: performance.now() };
		this.demoTimers.push(setTimeout(() => this.stopDemo(), t * 1000 + 150));
	}

	/** explain the card: voice first (if on), then the demo; without voice the demo waits for you to ask (you're reading) */
	explainCard(i = this.card, asked = false) {
		const c = i !== null ? this.song?.cards[i] : null;
		this.stopDemo();
		if (!c) return;
		if (!this.voice || typeof speechSynthesis === 'undefined')
			return asked ? this.playCard(i) : undefined;
		const u = new SpeechSynthesisUtterance(
			this.text(`${c.title}. ${c.text}`).replaceAll('♯', ' diesis').replaceAll('♭', ' bemolle')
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
		this.panTo = null;
		if (this.viewBefore) this.view = this.viewBefore;
		this.viewBefore = null;
		this.reveal([...(this.steps[this.stepIndex]?.pitches ?? [])]);
	}

	/** next card, or start playing from the last one */
	nextCard() {
		if (this.card === null) return;
		if (this.card + 1 < (this.song?.cards.length ?? 0)) {
			this.card++;
			this.explainCard();
		} else {
			this.closeCards();
			this.setPlaying(true);
		}
	}

	/** rightmost key seen on the MIDI keyboard (61 keys end at 96, 88 at 108) */
	private topKey = prefs.get('topKey', 96);
	/** Hands-free "next": the last key of the keyboard moves on through cards and finished lessons. */
	private shortcut(p: number) {
		if (p < this.topKey) return false;
		if (p > this.topKey) prefs.set('topKey', (this.topKey = p));
		if (this.showDone) {
			this.showDone = false;
			this.onNext?.();
		} else if (this.card !== null) this.nextCard();
		else return false;
		return true;
	}

	noteOn(p: number, fromScreen: boolean) {
		if (!fromScreen && this.shortcut(p)) return;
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
		// hands off the keys: bring the next notes on screen (you may have moved, or the zone changed)
		if (this.pressed.size || !this.isLesson || !this.playing || !this.hints) return;
		const c = this.steps[this.stepIndex]?.cue;
		if (c?.blocks && c.hint)
			this.reveal(c.mode === 'seq' ? this.placement.slice(this.seqPos) : this.placement);
	}

	get glow() {
		const g = new Map<number, RGB>();
		for (const n of this.autoActive)
			if (!n.drum && !this.isHidden(n)) g.set(n.pitch, n.right ? RIGHT : LEFT);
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
		this.panTo = null;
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

	/** where the keyboard is sliding to */
	private panTo: number | null = null;
	/** view before the examples moved it */
	private viewBefore: { offset: number; visible: number } | null = null;

	stopPan() {
		this.panTo = null;
	}

	/** move the keyboard only if some of these keys are off screen */
	private reveal(ps: number[]) {
		if (!ps.length) return;
		const a = wi(Math.min(...ps));
		const b = wi(Math.max(...ps)) + 1;
		const v = this.view;
		if (a >= v.offset && b <= v.offset + v.visible) return;
		if (!this.real) v.visible = clampVisible(Math.max(v.visible, b - a + 1));
		this.panTo = Math.min(Math.max((a + b) / 2 - v.visible / 2, 0), TOTAL - v.visible);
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
		this.panTo = null;
		this.view.offset += d;
		this.clamp();
	}
}

export const tutor = new Tutor();
