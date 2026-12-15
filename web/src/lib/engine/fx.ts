// Scenic effects: silver sparkle (à la Rousseau) or coloured aura over the keys being played.
import type { Geom } from './keyboard';
import type { FxStyle, RGB } from './tutor.svelte';

const rgba = (c: RGB, a: number) => `rgba(${c[0]},${c[1]},${c[2]},${a})`;
const WHITE: RGB = [255, 255, 255];

interface Particle {
	p: number;
	c: RGB;
	spark: boolean;
	x: number;
	y: number;
	vx: number;
	vy: number;
	life: number;
	max: number;
	size: number;
}

export class Fx {
	private parts: Particle[] = [];
	private acc = new Map<number, number>();
	private sprites = new Map<string, HTMLCanvasElement>();

	/** Pre-drawn soft blob (fast). */
	private sprite(c: RGB) {
		const k = c.join();
		let s = this.sprites.get(k);
		if (s) return s;
		s = document.createElement('canvas');
		s.width = s.height = 64;
		const g = s.getContext('2d')!;
		const gr = g.createRadialGradient(32, 32, 0, 32, 32, 32);
		gr.addColorStop(0, rgba(c, 1));
		gr.addColorStop(1, rgba(c, 0));
		g.fillStyle = gr;
		g.fillRect(0, 0, 64, 64);
		this.sprites.set(k, s);
		return s;
	}

	update(dt: number, glow: Map<number, RGB>, style: FxStyle) {
		for (const q of this.parts) {
			q.life -= dt;
			q.y += q.vy * dt;
			if (q.spark) {
				q.vx += (Math.random() - 0.5) * 12 * dt;
				q.vy *= Math.exp(-0.6 * dt);
			}
			q.x += q.vx * dt + Math.sin(q.y * 0.05) * 0.004;
		}
		this.parts = this.parts.filter((q) => q.life > 0);
		if (style === 'off') {
			this.parts = [];
			return;
		}
		const sp = style === 'sparkle';
		const rate = sp ? 160 : 70;
		const cap = sp ? 2000 : 700;
		for (const [p, c] of glow) {
			let a = (this.acc.get(p) ?? 0) + dt * rate;
			while (a >= 1 && this.parts.length < cap) {
				a--;
				const life = sp ? 0.6 + Math.random() * 1.2 : 0.5 + Math.random() * 0.6;
				this.parts.push({
					p,
					c,
					spark: sp,
					x: (Math.random() - 0.5) * 0.7,
					y: Math.random() * 6,
					vx: (Math.random() - 0.5) * (sp ? 3.2 : 0.5),
					vy: sp ? 30 + Math.random() * 140 : 70 + Math.random() * 90,
					life,
					max: life,
					size: sp ? 0.03 + Math.random() * 0.06 : 0.4 + Math.random() * 0.45
				});
			}
			this.acc.set(p, a);
		}
		for (const k of [...this.acc.keys()]) if (!glow.has(k)) this.acc.delete(k);
	}

	draw(
		g: CanvasRenderingContext2D,
		kb: Geom,
		lineY: number,
		glow: Map<number, RGB>,
		style: FxStyle
	) {
		if (style === 'off') return;
		g.save();
		g.globalCompositeOperation = 'lighter';
		const sp = style === 'sparkle';
		for (const [p, c] of glow) {
			if (!kb.onScreen(p)) continue;
			const [x, w0] = kb.span(p);
			const w = Math.max(w0, 22);
			const cx = x + w0 / 2;
			if (sp) {
				g.globalAlpha = 0.55;
				g.drawImage(this.sprite(WHITE), cx - w * 2.6, lineY - w * 0.9, w * 5.2, w * 1.8);
				g.globalAlpha = 1;
				g.drawImage(this.sprite(WHITE), cx - w * 0.7, lineY - w * 0.55, w * 1.4, w * 0.9);
			} else {
				g.globalAlpha = 0.75;
				g.drawImage(this.sprite(c), cx - w * 1.5, lineY - w * 1.5, w * 3, w * 3);
				g.globalAlpha = 0.6;
				g.drawImage(this.sprite(WHITE), cx - w * 0.6, lineY - w * 0.6, w * 1.2, w * 1.2);
			}
		}
		for (const q of this.parts) {
			if (!kb.onScreen(q.p)) continue;
			const [x0, w0] = kb.span(q.p);
			const w = Math.max(w0, 22);
			const a = q.life / q.max;
			const x = x0 + w0 / 2 + q.x * w;
			const y = lineY - q.y;
			if (q.spark) {
				const r = Math.max(0.7, w * q.size);
				const tw = 0.6 + 0.4 * Math.sin(q.life * 25 + q.x * 40);
				g.globalAlpha = Math.min(1, a * 1.3) * tw;
				g.fillStyle = '#fff';
				g.beginPath();
				g.arc(x, y, r, 0, 6.283);
				g.fill();
			} else {
				const r = w * q.size * (0.6 + (1 - a) * 1.4);
				g.globalAlpha = 0.6 * a;
				g.drawImage(this.sprite(q.c), x - r, y - r, 2 * r, 2 * r);
			}
		}
		g.restore();
	}
}
