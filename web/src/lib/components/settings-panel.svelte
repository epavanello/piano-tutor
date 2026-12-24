<script lang="ts">
	import Cable from '@lucide/svelte/icons/cable';
	import ChevronRight from '@lucide/svelte/icons/chevron-right';
	import CircleOff from '@lucide/svelte/icons/circle-off';
	import Flame from '@lucide/svelte/icons/flame';
	import InfinityIcon from '@lucide/svelte/icons/infinity';
	import Ruler from '@lucide/svelte/icons/ruler';
	import Sparkles from '@lucide/svelte/icons/sparkles';
	import Volume2 from '@lucide/svelte/icons/volume-2';
	import { Separator } from '#lib/components/ui/separator/index.js';
	import { Switch } from '#lib/components/ui/switch/index.js';
	import * as ToggleGroup from '#lib/components/ui/toggle-group/index.js';
	import { tutor as T, type FxStyle } from '#lib/engine/tutor.svelte.js';
	import PartSelect from './part-select.svelte';
	import SpeedControl from './speed-control.svelte';

	let { onRealSize }: { onRealSize: () => void } = $props();

	const FX: { value: FxStyle; label: string; icon: typeof Sparkles }[] = [
		{ value: 'sparkle', label: 'Sparkle', icon: Sparkles },
		{ value: 'aura', label: 'Aura', icon: Flame },
		{ value: 'off', label: 'Off', icon: CircleOff }
	];
</script>

<div class="flex flex-col gap-4">
	<!-- on small screens the bar has no room for these -->
	<div class="flex flex-col gap-4 md:hidden">
		{#if !T.isLesson}
			<section class="flex flex-col gap-2">
				<h4 class="text-xs font-medium text-muted-foreground">Part</h4>
				<PartSelect class="w-full" />
			</section>
		{/if}
		<section class="flex flex-col gap-2">
			<h4 class="text-xs font-medium text-muted-foreground">Speed</h4>
			<SpeedControl class="w-full" />
		</section>
		<Separator />
	</div>

	<section class="flex flex-col gap-2">
		<h4 class="text-xs font-medium text-muted-foreground">Note names</h4>
		<ToggleGroup.Root
			type="single"
			variant="outline"
			size="sm"
			class="w-full"
			value={T.notation}
			onValueChange={(v) => v && T.setNotation(v as 'it' | 'en')}
		>
			<ToggleGroup.Item value="it" class="flex-1">Do Re Mi</ToggleGroup.Item>
			<ToggleGroup.Item value="en" class="flex-1">C D E</ToggleGroup.Item>
		</ToggleGroup.Root>
	</section>

	<section class="flex flex-col gap-2">
		<h4 class="text-xs font-medium text-muted-foreground">Effects</h4>
		<ToggleGroup.Root
			type="single"
			variant="outline"
			size="sm"
			class="w-full"
			value={T.fx}
			onValueChange={(v) => v && T.setFx(v as FxStyle)}
		>
			{#each FX as f (f.value)}
				<ToggleGroup.Item value={f.value} class="flex-1 gap-1.5" aria-label={f.label}>
					<f.icon />
					{f.label}
				</ToggleGroup.Item>
			{/each}
		</ToggleGroup.Root>
	</section>

	<Separator />

	{#if T.isLesson && T.song?.info.loop !== 'ramp'}
		<label class="flex items-center gap-3 text-sm">
			<InfinityIcon class="size-4 text-muted-foreground" />
			<span class="flex-1">Endless practice</span>
			<Switch bind:checked={() => T.endless, (v) => T.setEndless(v)} />
		</label>
	{/if}

	<label class="flex items-center gap-3 text-sm">
		<Volume2 class="size-4 text-muted-foreground" />
		<span class="flex-1">Sound on this device</span>
		<Switch bind:checked={T.soundOn} />
	</label>

	<button
		type="button"
		class="-mx-2 flex items-center gap-3 rounded-md px-2 py-1.5 text-left text-sm hover:bg-muted"
		onclick={onRealSize}
	>
		<Ruler class="size-4 text-muted-foreground" />
		<span class="flex-1">Real-size keys</span>
		<span class="text-xs text-muted-foreground">{T.real ? `${T.keyPx} px` : 'Off'}</span>
		<ChevronRight class="size-4 text-muted-foreground" />
	</button>

	<div class="flex items-center gap-3 text-sm">
		<Cable class="size-4 text-muted-foreground" />
		<span class="flex-1 truncate">
			{T.midiDevices.length ? T.midiDevices.join(', ') : 'No MIDI keyboard'}
		</span>
		<span
			class={[
				'size-2 rounded-full',
				T.midiDevices.length ? 'bg-emerald-500 shadow-[0_0_8px] shadow-emerald-500' : 'bg-zinc-600'
			]}
		></span>
	</div>
</div>
