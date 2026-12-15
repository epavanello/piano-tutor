// Web MIDI (Chrome on Android/desktop): a connected keyboard plays its own sound, so the device stays quiet.
import { tutor } from '#lib/engine/tutor.svelte.js';

export function setupMidi() {
	if (!navigator.requestMIDIAccess) return;
	navigator
		.requestMIDIAccess()
		.then((acc) => {
			const bind = () => {
				const names: string[] = [];
				acc.inputs.forEach((inp) => {
					names.push(inp.name ?? 'MIDI');
					inp.onmidimessage = (m) => {
						if (!m.data) return;
						const [s, a, b] = m.data;
						const type = s & 0xf0;
						if (type === 0x90 && b > 0) tutor.noteOn(a, false);
						else if (type === 0x80 || (type === 0x90 && b === 0)) tutor.noteOff(a);
					};
				});
				tutor.midiDevices = names;
				tutor.soundOn = names.length === 0;
			};
			acc.onstatechange = bind;
			bind();
		})
		.catch(() => {});
}
