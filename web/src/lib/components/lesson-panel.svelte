<script lang="ts">
	import CircleCheck from '@lucide/svelte/icons/circle-check';
	import CircleX from '@lucide/svelte/icons/circle-x';
	import InfinityIcon from '@lucide/svelte/icons/infinity';
	import { fly } from 'svelte/transition';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';

	const step = $derived(T.cueStep);
	const cue = $derived(step?.cue);
	const meaning = $derived(cue ? T.explain(cue) : null);
	const freedom = $derived(cue ? T.freedom(cue) : null);
	const index = $derived(step ? T.steps.indexOf(step) : 0);
	const showGoal = $derived(!!T.song?.info.goal && !!T.steps[0] && T.time < T.steps[0].time + 0.5);
	// blue majors, purple minors, orange the 5
	const numColor = $derived(
		!cue
			? ''
			: /m|°/.test(cue.num)
				? 'text-violet-400'
				: cue.num === '5'
					? 'text-orange-400'
					: 'text-sky-400'
	);
</script>

{#if cue && T.card === null}
	<div
		class="pointer-events-none absolute top-2 right-14 left-[max(0.75rem,env(safe-area-inset-left))] flex flex-col items-start gap-1 [text-shadow:0_1px_12px_rgb(0_0_0/0.9)] sm:top-4 sm:left-6"
	>
		<div
			class="flex items-center gap-2 text-[11px] font-medium tracking-wide text-zinc-400 uppercase"
		>
			<span class="tabular-nums">Step {index + 1}/{T.steps.length}</span>
			<span class="h-1 w-16 overflow-hidden rounded-full bg-white/10 sm:w-24">
				<span
					class="block h-full rounded-full bg-orange-400 transition-[width] duration-300"
					style:width="{((index + 1) / T.steps.length) * 100}%"
				></span>
			</span>
			{#if T.loops}
				<span class="flex items-center gap-1 text-orange-300 tabular-nums">
					<InfinityIcon class="size-3.5" /> Giro {T.round}
				</span>
			{/if}
		</div>

		{#if showGoal}
			<p class="max-w-xl text-sm text-balance text-zinc-300">{T.text(T.song?.info.goal ?? '')}</p>
		{/if}

		{#key index}
			<div in:fly={{ y: 8, duration: 220 }} class="flex flex-col items-start">
				<div class="flex items-baseline gap-3">
					<span class="text-5xl leading-none font-semibold tracking-tight text-white sm:text-7xl">
						{T.label(cue.label)}
					</span>
					{#if cue.num}
						<span class={['text-3xl font-semibold tabular-nums sm:text-4xl', numColor]}>
							{cue.num}
						</span>
					{/if}
				</div>
				{#if meaning}
					<p class="mt-1 max-w-xl text-sm text-balance text-zinc-300 sm:text-base">{meaning}</p>
				{/if}
				<p class="mt-1.5 max-w-xl text-base font-medium text-balance text-zinc-100 sm:text-xl">
					{T.text(cue.say)}
				</p>
				{#if freedom && T.hints}
					<p class="mt-1 text-xs font-medium text-amber-300">{freedom}</p>
				{/if}
			</div>
		{/key}

		{#if T.message}
			{#key T.message.id}
				<div
					in:fly={{ y: -6, duration: 180 }}
					class={[
						'mt-2 flex items-center gap-2 rounded-full border px-3 py-1.5 text-sm font-medium backdrop-blur-md',
						T.message.ok
							? 'border-emerald-400/30 bg-emerald-500/15 text-emerald-300'
							: 'border-red-400/30 bg-red-500/15 text-red-300'
					]}
				>
					{#if T.message.ok}<CircleCheck class="size-4" />{:else}<CircleX class="size-4" />{/if}
					{T.message.text}
				</div>
			{/key}
		{/if}
	</div>
{/if}
