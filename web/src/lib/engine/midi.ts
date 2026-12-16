// MIDI reader. Lessons carry "@mode|label|num|say|k=v;k=v" markers, "@lesson|key=G|goal=…",
// "@card|title|text|play=…;keys=…" explanation cards and "@recap|…" lines
// text (see tools/make_lessons.py). Keep in step with PianoTutor/Tutor.swift.

export type CueMode = 'exact' | 'pc' | 'seq' | 'chord' | 'word' | 'free' | 'listen';

export interface Cue {
	time: number;
	mode: CueMode;
	label: string;
	num: string;
	say: string;
	opts: Record<string, string>;
	/** free/listen steps don't stop the song */
	blocks: boolean;
	hint: boolean;
	zone: [number, number] | null;
}

export interface Note {
	pitch: number;
	start: number;
	end: number;
	right: boolean;
	drum: boolean;
	melody?: boolean;
}

/** Explanation card shown before a lesson: "@card|title|text|play=55+59+62,67;keys=55+59+62". */
export interface Card {
	title: string;
	text: string;
	/** groups played one after another; a group with several notes is a chord */
	play: number[][];
	/** keys lit while the card is open */
	keys: number[];
}

export interface Song {
	notes: Note[];
	min: number;
	max: number;
	duration: number;
	cues: Cue[];
	info: Record<string, string>;
	isLesson: boolean;
	scale: number[];
	cards: Card[];
	/** "what you learned" lines shown when the lesson ends */
	recap: string[];
}

function parseCard(text: string): Card {
	const [title = '', body = '', o = ''] = text.split('|');
	const opts = Object.fromEntries(o.split(';').filter(Boolean).map((kv) => kv.split('=')));
	const nums = (s?: string) => (s ? s.split('+').map(Number) : []);
	return {
		title,
		text: body,
		play: opts.play ? opts.play.split(',').map(nums) : [],
		keys: nums(opts.keys)
	};
}

const KEY_PC: Record<string, number> = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };

function parseCue(time: number, text: string): Cue | null {
	const f = text.split('|');
	if (f.length < 4) return null;
	const opts: Record<string, string> = {};
	for (const kv of (f[4] ?? '').split(';')) {
		if (!kv) continue;
		const i = kv.indexOf('=');
		if (i < 0) opts[kv] = '1';
		else opts[kv.slice(0, i)] = kv.slice(i + 1);
	}
	const z = (opts.zone ?? '').split('-').map(Number);
	const mode = f[0] as CueMode;
	return {
		time,
		mode,
		label: f[1],
		num: f[2],
		say: f[3],
		opts,
		blocks: mode !== 'free' && mode !== 'listen',
		hint: !('nohint' in opts),
		zone: z.length === 2 && z.every((v) => !isNaN(v)) ? [z[0], z[1]] : null
	};
}

type RawNote = [pitch: number, startTick: number, endTick: number, drum: boolean];

export function parseMidi(buf: ArrayBuffer): Song {
	const d = new DataView(buf);
	let p = 0;
	const str = (n: number) => {
		let s = '';
		for (let i = 0; i < n; i++) s += String.fromCharCode(d.getUint8(p++));
		return s;
	};
	const u32 = () => ((p += 4), d.getUint32(p - 4));
	const u16 = () => ((p += 2), d.getUint16(p - 2));
	const vlq = () => {
		let v = 0;
		let b: number;
		do {
			b = d.getUint8(p++);
			v = (v << 7) | (b & 0x7f);
		} while (b & 0x80);
		return v;
	};
	const utf8 = new TextDecoder('utf-8');
	if (str(4) !== 'MThd') throw new Error('Not a MIDI file');
	const hl = u32();
	u16();
	const ntr = u16();
	const div = u16();
	p = 8 + hl;

	const tracks: { notes: RawNote[]; metas: [number, string][] }[] = [];
	const tempos: [number, number][] = [];
	for (let t = 0; t < ntr && p < d.byteLength; t++) {
		const id = str(4);
		const len = u32();
		const end = p + len;
		if (id !== 'MTrk') {
			p = end;
			continue;
		}
		let tick = 0;
		let status = 0;
		const on: Record<number, number[]> = {};
		const notes: RawNote[] = [];
		const metas: [number, string][] = [];
		while (p < end) {
			tick += vlq();
			let s = d.getUint8(p);
			if (s & 0x80) {
				p++;
				if (s < 0xf0) status = s;
			} else s = status;
			if (s === 0xff) {
				const mt = d.getUint8(p++);
				const l = vlq();
				if (mt === 0x51)
					tempos.push([tick, (d.getUint8(p) << 16) | (d.getUint8(p + 1) << 8) | d.getUint8(p + 2)]);
				if (mt === 0x01 || mt === 0x06) {
					const txt = utf8.decode(new Uint8Array(buf, p, l));
					if (txt[0] === '@') metas.push([tick, txt.slice(1)]);
				}
				p += l;
			} else if (s === 0xf0 || s === 0xf7) {
				p += vlq();
			} else {
				const type = s & 0xf0;
				const ch = s & 0x0f;
				const a = d.getUint8(p++);
				const b = type === 0xc0 || type === 0xd0 ? 0 : d.getUint8(p++);
				if (type === 0x90 && b > 0) (on[a] ??= []).push(tick);
				else if (type === 0x80 || (type === 0x90 && b === 0)) {
					const st = on[a]?.shift();
					if (st !== undefined) notes.push([a, st, tick, ch === 9]);
				}
			}
		}
		p = end;
		tracks.push({ notes, metas });
	}
	tempos.sort((a, b) => a[0] - b[0]);
	const sec = (tk: number) => {
		let s = 0;
		let pt = 0;
		let tp = 500000;
		for (const [t, v] of tempos) {
			if (t >= tk) break;
			s += ((t - pt) * tp) / 1e6 / div;
			pt = t;
			tp = v;
		}
		return s + ((tk - pt) * tp) / 1e6 / div;
	};

	// lesson markers
	const info: Record<string, string> = {};
	const cues: Cue[] = [];
	const cards: Card[] = [];
	const recap: string[] = [];
	const metas = tracks
		.flatMap((t) => t.metas.map(([tk, txt]) => [sec(tk), txt] as const))
		.sort((a, b) => a[0] - b[0]);
	for (const [tm, txt] of metas) {
		if (txt.startsWith('lesson|')) {
			for (const kv of txt.slice(7).split('|')) {
				const i = kv.indexOf('=');
				if (i > 0) info[kv.slice(0, i)] = kv.slice(i + 1);
			}
		} else if (txt.startsWith('card|')) cards.push(parseCard(txt.slice(5)));
		else if (txt.startsWith('recap|')) recap.push(txt.slice(6));
		else {
			const c = parseCue(tm, txt);
			if (c) cues.push(c);
		}
	}

	const mk = (n: RawNote, right: boolean): Note => ({
		pitch: n[0],
		start: sec(n[1]),
		end: sec(n[2]),
		right,
		drum: n[3]
	});
	const notes: Note[] = [];
	if (cues.length) {
		// lesson: you play the track with the markers
		const li = tracks.findIndex((t) => t.metas.some((m) => !m[1].startsWith('lesson|')));
		tracks.forEach((t, i) =>
			t.notes.forEach((n) => {
				const x = mk(n, i === li && !n[3]);
				x.melody = x.right;
				notes.push(x);
			})
		);
	} else {
		// right hand = track with the highest average pitch; a single track splits at middle C
		const tonal = tracks.map((t) => t.notes.filter((n) => !n[3])).filter((t) => t.length);
		if (tonal.length >= 2) {
			const avg = tonal.map((t) => t.reduce((s, n) => s + n[0], 0) / t.length);
			const ri = avg.indexOf(Math.max(...avg));
			tonal.forEach((t, i) => t.forEach((n) => notes.push(mk(n, i === ri))));
		} else if (tonal.length) {
			tonal[0].forEach((n) => notes.push(mk(n, n[0] >= 60)));
		}
		tracks.forEach((t) => t.notes.filter((n) => n[3]).forEach((n) => notes.push(mk(n, false))));
	}
	for (const n of notes) if (n.end - n.start < 0.05) n.end = n.start + 0.05;
	notes.sort((a, b) => a.start - b.start || a.pitch - b.pitch);
	if (!cues.length) {
		// one-finger melody: the highest note of each right-hand onset
		const rights = notes.filter((n) => n.right);
		for (let i = 0; i < rights.length;) {
			let j = i;
			let best = rights[i];
			while (j < rights.length && rights[j].start - rights[i].start < 0.05) {
				if (rights[j].pitch > best.pitch) best = rights[j];
				j++;
			}
			best.melody = true;
			i = j;
		}
	}
	const ps = notes.filter((n) => !n.drum).map((n) => n.pitch);
	const tonic = KEY_PC[info.key ?? 'C'] ?? 0;
	return {
		notes,
		min: ps.length ? Math.min(...ps) : 48,
		max: ps.length ? Math.max(...ps) : 72,
		duration: Math.max(
			0,
			...notes.map((n) => n.end),
			cues.length ? cues[cues.length - 1].time + 2 : 0
		),
		cues,
		info,
		isLesson: cues.length > 0,
		scale: [0, 2, 4, 5, 7, 9, 11].map((i) => (tonic + i) % 12),
		cards,
		recap
	};
}
