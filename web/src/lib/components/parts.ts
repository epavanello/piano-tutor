import Hand from '@lucide/svelte/icons/hand';
import Headphones from '@lucide/svelte/icons/headphones';
import Pointer from '@lucide/svelte/icons/pointer';
import HandMetal from '@lucide/svelte/icons/hand-metal';
import type { Component } from 'svelte';
import type { Hand as HandMode } from '#lib/engine/tutor.svelte.js';

export const PARTS: {
	value: HandMode;
	label: string;
	short: string;
	icon: Component;
	flip?: boolean;
}[] = [
	{ value: 'melody', label: 'Melody · 1 finger', short: 'Melody', icon: Pointer },
	{ value: 'right', label: 'Right hand', short: 'Right', icon: Hand, flip: true },
	{ value: 'left', label: 'Left hand', short: 'Left', icon: Hand },
	{ value: 'both', label: 'Both hands', short: 'Both', icon: HandMetal },
	{ value: 'none', label: 'Listen', short: 'Listen', icon: Headphones }
];
