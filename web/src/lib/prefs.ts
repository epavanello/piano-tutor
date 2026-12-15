// localStorage with the "pt-" prefix used since the first web version (keeps imported songs and settings).
export const prefs = {
	get<T>(k: string, d: T): T {
		try {
			const v = localStorage.getItem('pt-' + k);
			return v === null ? d : (JSON.parse(v) as T);
		} catch {
			return d;
		}
	},
	set(k: string, v: unknown) {
		try {
			localStorage.setItem('pt-' + k, JSON.stringify(v));
		} catch {
			// storage full or disabled
		}
	}
};
