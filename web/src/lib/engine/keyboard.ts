// 88-key geometry. Positions are in white-key units; the view is (offset, visible) in those units.

export const LO = 21;
export const HI = 108;
const BLACK = [1, 3, 6, 8, 10];
export const isBlack = (p: number) => BLACK.includes(p % 12);

const table: number[] = [];
{
	let c = 0;
	for (let p = 0; p < 129; p++) {
		table[p] = c;
		if (p >= LO && p <= HI && !isBlack(p)) c++;
	}
}
/** White-key index of a pitch (black keys sit on the edge of the next white key). */
export const wi = (p: number) => table[Math.max(0, Math.min(128, p))];
export const TOTAL = table[128];
export const clampVisible = (v: number) => Math.min(Math.max(v, 4), TOTAL);

export interface View {
	offset: number;
	visible: number;
}

export type Geom = ReturnType<typeof geom>;

export function geom(width: number, view: View) {
	const whiteW = width / view.visible;
	const span = (p: number): [number, number] => {
		const x = (wi(p) - view.offset) * whiteW;
		if (isBlack(p)) {
			const w = whiteW * 0.6;
			return [x - w / 2, w];
		}
		return [x, whiteW];
	};
	return {
		whiteW,
		span,
		onScreen(p: number) {
			const [x, w] = span(p);
			return x + w > 0 && x < width;
		},
		pitchAt(x: number, y: number, keyTop: number, keyH: number) {
			if (y < keyTop + keyH * 0.62)
				for (let p = LO; p <= HI; p++)
					if (isBlack(p)) {
						const [sx, w] = span(p);
						if (x >= sx && x <= sx + w) return p;
					}
			for (let p = LO; p <= HI; p++)
				if (!isBlack(p)) {
					const [sx, w] = span(p);
					if (x >= sx && x < sx + w) return p;
				}
			return null;
		}
	};
}
