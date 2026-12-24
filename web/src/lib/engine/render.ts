// Canvas drawing: falling notes, hit line, keyboard, lesson zone and key labels.
import { geom, HI, isBlack, LO } from './keyboard';
import type { Fx } from './fx';
import { DEMO_LEAD, LEFT, RIGHT, type RGB, type Tutor } from './tutor.svelte';

const FONT = "'Geist Variable', system-ui, sans-serif";
const L_BLUE = '#38bdf8';
const L_ORANGE = '#fb923c';
const rgba = (c: RGB, a: number) => `rgba(${c[0]},${c[1]},${c[2]},${a})`;

/** Keyboard height for a stage of the given size. */
export function keyHeight(h: number) {
	return Math.round(Math.min(240, Math.max(h * 0.27, Math.min(96, h * 0.4))));
}

function rr(
	g: CanvasRenderingContext2D,
	x: number,
	y: number,
	w: number,
	h: number,
	r: number | number[]
) {
	g.beginPath();
	g.roundRect(x, y, w, h, r);
}

export function draw(g: CanvasRenderingContext2D, W: number, H: number, T: Tutor, fx: Fx) {
	const kb = geom(W, T.view);
	const kh = keyHeight(H);
	const rollH = H - kh;
	const pps = rollH / T.lookAhead;
	const t = T.time;
	const silver = T.fx === 'sparkle';

	g.fillStyle = silver ? '#09090b' : '#111113';
	g.fillRect(0, 0, W, H);

	// octave lines on C
	g.fillStyle = 'rgba(255,255,255,0.06)';
	for (let p = 24; p <= 108; p += 12)
		if (kb.onScreen(p)) g.fillRect(Math.round(kb.span(p)[0]), 0, 1, rollH);

	// falling notes
	const song = T.song;
	if (T.demo) drawDemo(g, T, kb, rollH);
	else if (song) {
		for (const n of song.notes) {
			if (n.end < t) continue;
			if (n.start > t + T.lookAhead) break;
			if (n.drum || T.isHidden(n)) continue;
			const { pitch, ghosts } = T.lanes(n);
			const yB = Math.min(rollH, rollH - (n.start - t) * pps);
			const yT = rollH - (n.end - t) * pps;
			const practice = T.isPractice(n) || T.hand === 'none';
			const h = Math.max(yB - yT - 1, 4);
			// same note, other octaves: just as right
			for (const p of ghosts) {
				if (!kb.onScreen(p)) continue;
				const [gx, gw] = kb.span(p);
				rr(g, gx + 2, yT + 0.5, gw - 4, h - 1, Math.min(gw / 2.5, 6));
				g.fillStyle = 'rgba(251,191,36,.13)';
				g.fill();
				g.strokeStyle = 'rgba(251,191,36,.35)';
				g.lineWidth = 1;
				g.stroke();
			}
			if (!kb.onScreen(pitch)) continue;
			const [x, w] = kb.span(pitch);
			const rx = x + 1.5;
			const rw = w - 3;
			const r = Math.min(rw / 2.5, 6);
			if (!practice) {
				g.fillStyle = 'rgba(161,161,170,0.18)';
				rr(g, rx, yT, rw, h, r);
				g.fill();
				continue;
			}
			if (silver) {
				const base: RGB = n.right ? [228, 228, 231] : [186, 200, 232];
				const gr = g.createLinearGradient(rx, 0, rx + rw, 0);
				gr.addColorStop(0, rgba(base, 0.7));
				gr.addColorStop(1, rgba(base, 1));
				g.fillStyle = gr;
			} else g.fillStyle = rgba(n.right ? RIGHT : LEFT, 1);
			rr(g, rx, yT, rw, h, r);
			g.fill();
			if (h > 22 && w > 18) {
				g.fillStyle = 'rgba(0,0,0,0.65)';
				g.font = `600 ${Math.min(12, (T.notation === 'it' ? w : kb.whiteW) * 0.4)}px ${FONT}`;
				g.textAlign = 'center';
				g.fillText(T.noteName(pitch), rx + rw / 2, yT + h - 6);
			}
		}
	}

	const glow = T.glow;
	fx.draw(g, kb, rollH, glow, T.fx);

	// hit line
	const waiting = T.waiting;
	const gr = g.createLinearGradient(0, rollH - 10, 0, rollH);
	gr.addColorStop(0, 'rgba(255,255,255,0)');
	gr.addColorStop(1, waiting ? 'rgba(251,146,60,.45)' : 'rgba(255,255,255,.22)');
	g.fillStyle = gr;
	g.fillRect(0, rollH - 10, W, 10);
	g.fillStyle = waiting ? L_ORANGE : 'rgba(255,255,255,.7)';
	g.fillRect(0, rollH - 1.5, W, 1.5);

	// keyboard
	// "next" keys: amber outline + soft pulse, so they never look like the green key you are pressing
	const exp = T.card !== null ? new Set<number>() : T.expected;
	const alt = T.card !== null ? new Set<number>() : T.altKeys;
	const demo = T.cardKeys;
	const pulse = 0.55 + 0.45 * Math.sin(performance.now() / 180);
	const keyColor = (p: number, black: boolean) => {
		if (T.pressed.has(p)) return T.flash[p] === false ? '#ef4444' : '#22c55e';
		if (demo.has(p)) return black ? '#7c3aed' : '#ddd6fe';
		if (exp.has(p)) return black ? '#92400e' : '#fde68a';
		if (alt.has(p)) return black ? '#451a03' : '#fef9e7';
		if (glow.has(p)) return silver ? 'rgb(204,224,255)' : rgba(glow.get(p)!, 0.85);
		return null;
	};
	const ring = (p: number, x: number, w: number, h: number, r: number[]) => {
		if (T.pressed.has(p)) return;
		if (alt.has(p)) {
			g.strokeStyle = 'rgba(245,158,11,.45)';
			g.lineWidth = 1.5;
			g.beginPath();
			g.roundRect(x + 1.5, rollH + 1.5, w - 3, h - 3, r);
			g.stroke();
		}
		if (!exp.has(p)) return;
		g.strokeStyle = `rgba(251,191,36,${pulse})`;
		g.lineWidth = Math.max(3, w * 0.12);
		g.beginPath();
		g.roundRect(x + g.lineWidth / 2, rollH + g.lineWidth / 2, w - g.lineWidth, h - g.lineWidth, r);
		g.stroke();
		g.fillStyle = '#fbbf24';
		g.beginPath();
		// just above the labels
		const r0 = Math.min(w * 0.18, 6);
		const up = labelHeight(T, p, w) || g.lineWidth + 4;
		g.arc(x + w / 2, rollH + h - up - r0 - 2, r0, 0, Math.PI * 2);
		g.fill();
	};
	g.fillStyle = '#000';
	g.fillRect(0, rollH, W, kh);
	const wr = Math.min(6, kb.whiteW * 0.18);
	for (let p = LO; p <= HI; p++) {
		if (isBlack(p) || !kb.onScreen(p)) continue;
		const [x, w] = kb.span(p);
		const c = keyColor(p, false);
		if (c) g.fillStyle = c;
		else {
			const kg = g.createLinearGradient(0, rollH, 0, rollH + kh);
			kg.addColorStop(0, '#d4d4d8');
			kg.addColorStop(0.08, '#fafafa');
			kg.addColorStop(1, '#f4f4f5');
			g.fillStyle = kg;
		}
		g.beginPath();
		g.roundRect(x + 0.5, rollH, w - 1, kh - 1, [0, 0, wr, wr]);
		g.fill();
		ring(p, x + 0.5, w - 1, kh - 1, [0, 0, wr, wr]);
	}
	const bh = kh * 0.62;
	for (let p = LO; p <= HI; p++) {
		if (!isBlack(p) || !kb.onScreen(p)) continue;
		const [x, w] = kb.span(p);
		const c = keyColor(p, true);
		if (c) g.fillStyle = c;
		else {
			const kg = g.createLinearGradient(0, rollH, 0, rollH + bh);
			kg.addColorStop(0, '#09090b');
			kg.addColorStop(1, '#3f3f46');
			g.fillStyle = kg;
		}
		g.beginPath();
		g.roundRect(x, rollH, w, bh, [0, 0, 3, 3]);
		g.fill();
		ring(p, x, w, bh, [0, 0, 3, 3]);
	}
	// shadow under the hit line
	const sh = g.createLinearGradient(0, rollH, 0, rollH + 8);
	sh.addColorStop(0, 'rgba(0,0,0,.35)');
	sh.addColorStop(1, 'rgba(0,0,0,0)');
	g.fillStyle = sh;
	g.fillRect(0, rollH, W, 8);

	if (T.isLesson) drawLesson(g, T, kb, kh, rollH);
	drawLabels(g, T, kb, kh, rollH);
}

// lessons: orange zone (the panel is HTML)
function drawLesson(
	g: CanvasRenderingContext2D,
	T: Tutor,
	kb: ReturnType<typeof geom>,
	kh: number,
	rollH: number
) {
	const c = T.cueStep?.cue;
	if (c?.zone) {
		const x0 = kb.span(c.zone[0])[0];
		const [xe, we] = kb.span(c.zone[1]);
		const x1 = xe + we;
		g.fillStyle = 'rgba(251,146,60,.18)';
		rr(g, x0, rollH - 24, x1 - x0, kh + 24, 6);
		g.fill();
		g.fillStyle = L_ORANGE;
		rr(g, x0, rollH - 24, x1 - x0, 20, [6, 6, 0, 0]);
		g.fill();
		g.fillStyle = '#fff';
		g.font = `700 12px ${FONT}`;
		g.textAlign = 'center';
		g.fillText('zone', (x0 + x1) / 2, rollH - 10);
	}
}

/** Example of the open card: violet notes, two seconds of notice. */
function drawDemo(
	g: CanvasRenderingContext2D,
	T: Tutor,
	kb: ReturnType<typeof geom>,
	rollH: number
) {
	const t = T.demoTime;
	const pps = rollH / DEMO_LEAD;
	g.textAlign = 'center';
	for (const n of T.demo!.notes) {
		if (n.end < t || n.start > t + DEMO_LEAD || !kb.onScreen(n.pitch)) continue;
		const [x, w] = kb.span(n.pitch);
		const yB = Math.min(rollH, rollH - (n.start - t) * pps);
		const h = Math.max(yB - (rollH - (n.end - t) * pps) - 1, 4);
		g.fillStyle = '#a78bfa';
		rr(g, x + 1.5, yB - h, w - 3, h, Math.min(w / 2.5, 6));
		g.fill();
		if (h > 22 && w > 18) {
			g.fillStyle = 'rgba(0,0,0,.7)';
			g.font = `600 ${Math.min(12, w * 0.4)}px ${FONT}`;
			g.fillText(T.noteName(n.pitch), x + w / 2, yB - 6);
		}
	}
}

/** Name of a key. "Sol♯" doesn't fit a narrow black key: the sign goes on its own line. */
const keyLabel = (T: Tutor, p: number, w: number) => {
	const name = T.noteName(p);
	const black = isBlack(p);
	if (T.notation === 'en')
		return { lines: [name], size: black ? Math.min(14, w * 0.56) : Math.min(16, w * 0.46) };
	if (!black) return { lines: [name], size: Math.min(16, w * 0.46) };
	return w < 24
		? { lines: [name.slice(0, -1), name.slice(-1)], size: Math.min(10, w * 0.54) }
		: { lines: [name], size: Math.min(14, w * 0.41) };
};
const degSize = (w: number, black: boolean) =>
	black ? Math.min(14, w * 0.56) : Math.min(16, w * 0.46);
/** Height of the labels at the bottom of a key: number (lessons) over the note name. */
const labelHeight = (T: Tutor, p: number, w: number) => {
	if (!showLabels(T, w)) return 0;
	const { lines, size } = keyLabel(T, p, w);
	return 7 + size * 1.05 * lines.length + (T.isLesson ? degSize(w, isBlack(p)) * 1.05 : 0);
};
/** Lessons with help off: bare keys, like a real piano (the explanation cards keep them). */
const showLabels = (T: Tutor, w: number) => w > 12 && (!T.isLesson || T.hints || T.card !== null);

function drawLabels(
	g: CanvasRenderingContext2D,
	T: Tutor,
	kb: ReturnType<typeof geom>,
	kh: number,
	rollH: number
) {
	const sc = T.isLesson ? T.song!.scale : null;
	g.textAlign = 'center';
	for (let p = LO; p <= HI; p++) {
		if (!kb.onScreen(p)) continue;
		const [x, w] = kb.span(p);
		if (!showLabels(T, w)) continue;
		const black = isBlack(p);
		const { lines, size } = keyLabel(T, p, w);
		const deg = sc ? sc.indexOf(p % 12) + 1 : 0;
		const cx = x + w / 2;
		let y = rollH + (black ? kh * 0.62 : kh) - 7;
		// notes outside the lesson's scale stay in the background
		g.globalAlpha = sc && !deg ? 0.4 : 1;
		g.fillStyle = black ? '#fff' : '#18181b';
		g.font = `700 ${size}px ${FONT}`;
		for (const l of [...lines].reverse()) {
			g.fillText(l, cx, y);
			y -= size * 1.05;
		}
		if (deg) {
			g.fillStyle = black ? L_BLUE : '#0284c7';
			g.font = `700 ${degSize(w, black)}px ${FONT}`;
			g.fillText(String(deg), cx, y);
		}
	}
	g.globalAlpha = 1;
}
