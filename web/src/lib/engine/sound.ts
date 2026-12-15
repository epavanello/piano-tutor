// Piano samples (FluidR3, free) from static/sounds/piano.js + a woodblock metronome (MIDI channel 10).
import { asset } from '$app/paths';

declare global {
	interface Window {
		MIDI?: { Soundfont?: { acoustic_grand_piano?: Record<string, string> } };
		webkitAudioContext?: typeof AudioContext;
	}
}

const NAMES = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
const sampleName = (p: number) => NAMES[p % 12] + (Math.floor(p / 12) - 1);

let fontPromise: Promise<void> | null = null;
function loadFont() {
	fontPromise ??= new Promise((resolve, reject) => {
		const s = document.createElement('script');
		s.src = asset('sounds/piano.js');
		s.onload = () => resolve();
		s.onerror = reject;
		document.head.appendChild(s);
	});
	return fontPromise;
}

class SoundEngine {
	private ctx: AudioContext | null = null;
	private buffers = new Map<number, AudioBuffer | 'loading'>();
	private active = new Map<number, { src: AudioBufferSourceNode; g: GainNode }>();
	private decoding = false;

	/** Start fetching samples early: decoding waits for the first tap. */
	preload() {
		loadFont().catch(() => {});
	}

	unlock() {
		if (!this.ctx) this.ctx = new (window.AudioContext || window.webkitAudioContext!)();
		if (this.ctx.state === 'suspended') this.ctx.resume();
		if (this.decoding) return;
		this.decoding = true;
		loadFont().then(() => {
			for (let p = 21; p <= 108; p++) this.decode(p);
		});
	}

	private decode(p: number) {
		const url = window.MIDI?.Soundfont?.acoustic_grand_piano?.[sampleName(p)];
		if (!url || this.buffers.has(p) || !this.ctx) return;
		const bin = atob(url.split(',')[1]);
		const arr = new Uint8Array(bin.length);
		for (let i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
		this.buffers.set(p, 'loading');
		this.ctx.decodeAudioData(
			arr.buffer,
			(b) => this.buffers.set(p, b),
			() => this.buffers.delete(p)
		);
	}

	private click(accent: boolean) {
		const c = this.ctx!;
		const t = c.currentTime;
		const o = c.createOscillator();
		const g = c.createGain();
		o.frequency.value = accent ? 2400 : 1800;
		g.gain.setValueAtTime(0.0001, t);
		g.gain.exponentialRampToValueAtTime(accent ? 0.5 : 0.35, t + 0.002);
		g.gain.exponentialRampToValueAtTime(0.0001, t + 0.05);
		o.connect(g).connect(c.destination);
		o.start(t);
		o.stop(t + 0.06);
	}

	play(p: number, vel = 0.8, drum = false) {
		if (!this.ctx) return;
		if (drum) return this.click(p === 77);
		const b = this.buffers.get(p);
		if (!b || b === 'loading') return;
		this.stop(p, 0.05);
		const src = this.ctx.createBufferSource();
		const g = this.ctx.createGain();
		src.buffer = b;
		g.gain.value = vel;
		src.connect(g).connect(this.ctx.destination);
		src.start();
		this.active.set(p, { src, g });
	}

	stop(p: number, fade = 0.35) {
		const a = this.active.get(p);
		if (!a || !this.ctx) return;
		const t = this.ctx.currentTime;
		a.g.gain.cancelScheduledValues(t);
		a.g.gain.setValueAtTime(a.g.gain.value, t);
		a.g.gain.exponentialRampToValueAtTime(0.001, t + fade);
		a.src.stop(t + fade + 0.05);
		this.active.delete(p);
	}
}

export const sound = new SoundEngine();
