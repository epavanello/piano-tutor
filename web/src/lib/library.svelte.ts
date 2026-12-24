// Song library: bundled MIDIs (static/songs/index.json) + MIDIs imported on this device (localStorage).
import { asset } from '$app/paths';
import { toast } from 'svelte-sonner';
import { parseMidi } from '#lib/engine/midi.js';
import { tutor } from '#lib/engine/tutor.svelte.js';
import { prefs } from '#lib/prefs.js';

export interface Entry {
	title: string;
	file?: string;
	imported?: boolean;
}

export interface Section {
	id: string;
	name: string;
	lesson: boolean;
	items: Entry[];
}

/** "3 Le 3 B - 09 Block.mid" → ["3 Le 3 B", "Block"] */
export function splitName(f: string): [string, string] {
	const name = f.replace(/\.midi?$/i, '');
	const parts = name.split(' - ');
	if (parts.length < 2) return ['My songs', name];
	return [
		parts[0],
		parts
			.slice(1)
			.join(' - ')
			.replace(/^\d+\s+/, '')
	];
}

const b64 = (buf: ArrayBuffer) => {
	let s = '';
	const a = new Uint8Array(buf);
	for (let i = 0; i < a.length; i++) s += String.fromCharCode(a[i]);
	return btoa(s);
};
const unb64 = (s: string) => {
	const bin = atob(s);
	const a = new Uint8Array(bin.length);
	for (let i = 0; i < bin.length; i++) a[i] = bin.charCodeAt(i);
	return a.buffer;
};

class Library {
	bundled = $state.raw<string[]>([]);
	imported = $state.raw<Record<string, string>>(prefs.get('songs', {}));

	sections = $derived.by(() => {
		const map = new Map<string, Section>();
		for (const f of this.bundled) {
			const [sec, title] = splitName(f);
			const lesson = /^\d/.test(sec);
			let s = map.get(sec);
			if (!s) {
				s = { id: sec, name: lesson ? sec.replace(/^\d+ /, '') : sec, lesson, items: [] };
				map.set(sec, s);
			}
			s.items.push({ title, file: f });
		}
		const mine = Object.keys(this.imported);
		if (mine.length)
			map.set('My songs', {
				id: 'My songs',
				name: 'My songs',
				lesson: false,
				items: mine.map((title) => ({ title, imported: true }))
			});
		return [...map.values()];
	});

	async init() {
		try {
			this.bundled = await (await fetch(asset('songs/index.json'))).json();
		} catch {
			this.bundled = [];
		}
		tutor.onNext = () => this.next();
		const last = prefs.get<string | null>('last', null);
		if (last && this.imported[last]) return this.open({ title: last, imported: true });
		const f = this.bundled.find((x) => splitName(x)[1] === last) ?? this.bundled[0];
		if (f) await this.open({ title: splitName(f)[1], file: f });
	}

	async open(e: Entry) {
		try {
			if (e.imported) return tutor.load(unb64(this.imported[e.title]), e.title);
			const r = await fetch(asset(`songs/${encodeURIComponent(e.file!)}` as 'songs/index.json'));
			tutor.load(await r.arrayBuffer(), e.title, e.file);
		} catch (err) {
			toast.error(`Cannot open “${e.title}”`, { description: String(err) });
		}
	}

	lessons = $derived(this.bundled.filter((f) => /^\d/.test(f)));
	doneCount = $derived(this.lessons.filter((f) => f in tutor.done).length);
	/** where you are: the first lesson not done after the furthest one completed */
	resume = $derived.by(() => {
		const todo = (f: string) => !(f in tutor.done);
		const furthest = this.lessons.findLastIndex((f) => !todo(f));
		const f = this.lessons.slice(furthest + 1).find(todo) ?? this.lessons.find(todo);
		return f ? { title: splitName(f)[1], file: f } : null;
	});

	hasNext = $derived.by(() => {
		const i = this.bundled.indexOf(tutor.file ?? '');
		return i >= 0 && i + 1 < this.bundled.length && /^\d/.test(this.bundled[i + 1]);
	});

	next() {
		const i = this.bundled.indexOf(tutor.file ?? '');
		const f = this.bundled[i + 1];
		if (i >= 0 && f) this.open({ title: splitName(f)[1], file: f });
	}

	async import(files: FileList) {
		let last: string | null = null;
		const songs = { ...this.imported };
		for (const f of files) {
			const buf = await f.arrayBuffer();
			try {
				parseMidi(buf);
			} catch {
				toast.error(`${f.name} is not a valid MIDI file`);
				continue;
			}
			last = f.name.replace(/\.midi?$/i, '');
			songs[last] = b64(buf);
		}
		this.imported = songs;
		prefs.set('songs', songs);
		if (last) {
			await this.open({ title: last, imported: true });
			toast.success(`Imported “${last}”`);
		}
		return !!last;
	}

	remove(title: string) {
		const { [title]: _, ...rest } = this.imported;
		this.imported = rest;
		prefs.set('songs', rest);
	}
}

export const library = new Library();
