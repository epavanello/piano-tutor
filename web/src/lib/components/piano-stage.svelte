<script lang="ts">
	import { onMount } from 'svelte';
	import { Fx } from '#lib/engine/fx.js';
	import { clampVisible, geom } from '#lib/engine/keyboard.js';
	import { draw, keyHeight } from '#lib/engine/render.js';
	import { sound } from '#lib/engine/sound.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';

	let canvas: HTMLCanvasElement;
	let W = 0;
	let H = 0;

	onMount(() => {
		const g = canvas.getContext('2d')!;
		const fx = new Fx();
		const resize = () => {
			const dpr = window.devicePixelRatio || 1;
			W = canvas.clientWidth;
			H = canvas.clientHeight;
			canvas.width = Math.round(W * dpr);
			canvas.height = Math.round(H * dpr);
			g.setTransform(dpr, 0, 0, dpr, 0, 0);
			const first = !T.width;
			T.width = W;
			if (T.real) T.applyReal();
			else if (first) T.fit();
		};
		const ro = new ResizeObserver(resize);
		ro.observe(canvas);
		resize();

		let raf = 0;
		let last = 0;
		const frame = (now: number) => {
			const dt = last ? Math.min((now - last) / 1000, 0.1) : 0;
			last = now;
			T.tick(dt);
			fx.update(dt, T.glow, T.fx);
			draw(g, W, H, T, fx);
			raf = requestAnimationFrame(frame);
		};
		raf = requestAnimationFrame(frame);
		return () => {
			cancelAnimationFrame(raf);
			ro.disconnect();
		};
	});

	// ------------------------------------------------ gestures (Pointer Events, multitouch)
	interface Ptr {
		id: number;
		x: number;
		y: number;
		area: 'keys' | 'roll';
		pitch: number | null;
	}
	const ptrs = new Map<number, Ptr>();
	let pinch: { vis0: number; dist0: number; anchor: number } | null = null;
	let pan: {
		id: number;
		x0: number;
		y0: number;
		axis: 'h' | 'v' | null;
		off0: number;
		t0: number;
		samples: [number, number][];
	} | null = null;
	const rollPtrs = () => [...ptrs.values()].filter((q) => q.area === 'roll');
	const kh = () => keyHeight(H);
	const pps = () => (H - kh()) / T.lookAhead;

	function beginPan(q: Ptr) {
		pan = { id: q.id, x0: q.x, y0: q.y, axis: null, off0: T.view.offset, t0: T.time, samples: [] };
	}
	function beginPinch() {
		const [a, b] = rollPtrs();
		if (!b) return;
		const mid = (a.x + b.x) / 2;
		const dist = Math.hypot(a.x - b.x, a.y - b.y) || 1;
		pinch = {
			vis0: T.view.visible,
			dist0: dist,
			anchor: T.view.offset + (mid / W) * T.view.visible
		};
		pan = null;
		T.scrubbing = false;
	}
	const local = (e: PointerEvent) => {
		const r = canvas.getBoundingClientRect();
		return [e.clientX - r.left, e.clientY - r.top] as const;
	};

	function down(e: PointerEvent) {
		sound.unlock();
		canvas.setPointerCapture(e.pointerId);
		const [x, y] = local(e);
		const top = H - kh();
		const q: Ptr = { id: e.pointerId, x, y, area: y >= top ? 'keys' : 'roll', pitch: null };
		ptrs.set(e.pointerId, q);
		if (q.area === 'keys') {
			q.pitch = geom(W, T.view).pitchAt(x, y, top, kh());
			if (q.pitch != null) T.noteOn(q.pitch, true);
		} else {
			T.scrollVelocity = 0;
			T.stopPan();
			if (rollPtrs().length >= 2) beginPinch();
			else beginPan(q);
		}
	}

	function move(e: PointerEvent) {
		const q = ptrs.get(e.pointerId);
		if (!q) return;
		[q.x, q.y] = local(e);
		if (q.area === 'keys') {
			const top = H - kh();
			const p = q.y >= top ? geom(W, T.view).pitchAt(q.x, q.y, top, kh()) : null;
			if (p !== q.pitch) {
				if (q.pitch != null) T.noteOff(q.pitch);
				if (p != null) T.noteOn(p, true);
				q.pitch = p;
			}
			return;
		}
		if (pinch) {
			const [a, b] = rollPtrs();
			if (!b) return;
			const mid = (a.x + b.x) / 2;
			const dist = Math.hypot(a.x - b.x, a.y - b.y) || 1;
			// real size: only move
			if (!T.real) T.view.visible = clampVisible((pinch.vis0 * pinch.dist0) / dist);
			T.view.offset = pinch.anchor - (mid / W) * T.view.visible;
			T.clamp();
			return;
		}
		if (!pan || pan.id !== q.id) return;
		const dx = q.x - pan.x0;
		const dy = q.y - pan.y0;
		if (!pan.axis) {
			if (Math.max(Math.abs(dx), Math.abs(dy)) < 6) return;
			pan.axis = Math.abs(dy) > Math.abs(dx) ? 'v' : 'h';
			pan.x0 = q.x;
			pan.y0 = q.y;
			pan.off0 = T.view.offset;
			pan.t0 = T.time;
			if (pan.axis === 'v') T.scrubbing = true;
			return;
		}
		if (pan.axis === 'h') {
			T.view.offset = pan.off0 - dx / (W / T.view.visible);
			T.clamp();
		} else {
			T.seek(pan.t0 + dy / pps());
			pan.samples.push([e.timeStamp, q.y]);
			if (pan.samples.length > 8) pan.samples.shift();
		}
	}

	function up(e: PointerEvent) {
		const q = ptrs.get(e.pointerId);
		if (!q) return;
		ptrs.delete(e.pointerId);
		if (q.area === 'keys') {
			if (q.pitch != null) T.noteOff(q.pitch);
			return;
		}
		if (pinch) {
			// one finger stays down: keep panning without jumps
			pinch = null;
			const rest = rollPtrs()[0];
			if (rest) {
				beginPan(rest);
				pan!.axis = 'h';
			}
			return;
		}
		if (pan && pan.id === q.id) {
			if (pan.axis === 'v') {
				const s = pan.samples.filter((v) => e.timeStamp - v[0] < 100);
				if (s.length >= 2) {
					const vy = (s[s.length - 1][1] - s[0][1]) / ((s[s.length - 1][0] - s[0][0]) / 1000 || 1);
					const v = vy / pps();
					if (Math.abs(v) > 0.3) T.scrollVelocity = v * 3;
				}
			}
			T.scrubbing = false;
			pan = null;
		}
	}
</script>

<canvas
	bind:this={canvas}
	class="absolute inset-0 block size-full touch-none"
	onpointerdown={down}
	onpointermove={move}
	onpointerup={up}
	onpointercancel={up}
	oncontextmenu={(e) => e.preventDefault()}
></canvas>
