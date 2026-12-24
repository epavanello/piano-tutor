<script lang="ts">
	import BookOpen from '@lucide/svelte/icons/book-open';
	import Check from '@lucide/svelte/icons/check';
	import ChevronDown from '@lucide/svelte/icons/chevron-down';
	import InfinityIcon from '@lucide/svelte/icons/infinity';
	import Lightbulb from '@lucide/svelte/icons/lightbulb';
	import LightbulbOff from '@lucide/svelte/icons/lightbulb-off';
	import ListMusic from '@lucide/svelte/icons/list-music';
	import Pause from '@lucide/svelte/icons/pause';
	import Play from '@lucide/svelte/icons/play';
	import RotateCcw from '@lucide/svelte/icons/rotate-ccw';
	import SkipBack from '@lucide/svelte/icons/skip-back';
	import SlidersHorizontal from '@lucide/svelte/icons/sliders-horizontal';
	import X from '@lucide/svelte/icons/x';
	import { Button } from '#lib/components/ui/button/index.js';
	import * as Popover from '#lib/components/ui/popover/index.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';
	import { splitName } from '#lib/library.svelte.js';
	import PartSelect from './part-select.svelte';
	import SettingsPanel from './settings-panel.svelte';
	import SpeedControl from './speed-control.svelte';
	import TipButton from './tip-button.svelte';

	let { onLibrary, onRealSize }: { onLibrary: () => void; onRealSize: () => void } = $props();

	let settingsOpen = $state(false);

	const subtitle = $derived.by(() => {
		if (!T.file) return T.isLesson ? 'Lesson' : 'My songs';
		const [sec] = splitName(T.file);
		const m = sec.match(/^(\d+) (.*)$/);
		return m ? `Lesson ${m[1]} · ${m[2]}` : sec;
	});
</script>

<header
	class="relative z-20 flex h-12 shrink-0 items-center gap-1 border-b border-white/5 bg-zinc-950/90 pr-[max(0.5rem,env(safe-area-inset-right))] pl-[max(0.5rem,env(safe-area-inset-left))] backdrop-blur-xl sm:gap-2"
>
	<TipButton label="Library" icon={ListMusic} onclick={onLibrary} />

	<button
		type="button"
		class="group flex min-w-0 flex-1 flex-col items-start rounded-md px-1.5 py-0.5 text-left hover:bg-white/5"
		onclick={onLibrary}
	>
		<span class="flex w-full min-w-0 items-center gap-1 text-sm leading-tight font-medium">
			<span class="truncate">{T.isLesson ? T.titleText(T.title) : T.title}</span>
			<ChevronDown
				class="size-3.5 shrink-0 text-muted-foreground transition group-hover:translate-y-px"
			/>
		</span>
		<span class="flex w-full items-center gap-2 text-[11px] leading-tight text-muted-foreground">
			<span class="truncate">{subtitle}</span>
			<!-- compact score on phones -->
			<span class="flex items-center gap-1.5 tabular-nums sm:hidden">
				<span class="flex items-center text-emerald-400"><Check class="size-3" />{T.hits}</span>
				<span class="flex items-center text-red-400"><X class="size-3" />{T.misses}</span>
			</span>
		</span>
	</button>

	{#if T.isLesson}
		{#if T.song?.cards.length}
			<TipButton
				label="Spiegazione"
				icon={BookOpen}
				class={T.card !== null ? 'text-violet-300' : ''}
				onclick={() => (T.card === null ? T.openCards() : T.closeCards())}
			/>
		{/if}
		<TipButton
			label={T.hints ? 'Hints on' : 'Hints off'}
			icon={T.hints ? Lightbulb : LightbulbOff}
			class={T.hints ? 'text-amber-300' : 'text-muted-foreground'}
			onclick={() => T.toggleHints()}
		/>
		{#if T.song?.info.loop !== 'ramp'}
			<TipButton
				label={T.endless ? 'Endless on' : 'Endless practice'}
				icon={InfinityIcon}
				class={['hidden sm:inline-flex', T.endless ? 'text-orange-300' : 'text-muted-foreground']}
				onclick={() => T.setEndless(!T.endless)}
			/>
		{/if}
	{:else}
		<PartSelect class="hidden md:flex" />
	{/if}

	<SpeedControl class="hidden w-52 px-2 md:flex lg:w-60" />

	<div
		class="hidden items-center gap-1 rounded-lg bg-white/5 px-2 py-1 text-xs tabular-nums sm:flex"
	>
		<Check class="size-3.5 text-emerald-400" />
		<span class="min-w-4">{T.hits}</span>
		<X class="ml-1 size-3.5 text-red-400" />
		<span class="min-w-4">{T.misses}</span>
	</div>

	<div class="flex items-center">
		<TipButton
			label="Restart"
			icon={SkipBack}
			class="hidden sm:inline-flex"
			onclick={() => T.restart()}
		/>
		<TipButton label="Back 5 s" icon={RotateCcw} onclick={() => T.seek(T.time - 5)} />
	</div>

	<Button
		size="icon-lg"
		class="rounded-full shadow-lg shadow-white/10"
		aria-label={T.playing ? 'Pause' : 'Play'}
		onclick={() => T.togglePlay()}
	>
		{#if T.playing}<Pause class="fill-current" />{:else}<Play
				class="translate-x-px fill-current"
			/>{/if}
	</Button>

	<Popover.Root bind:open={settingsOpen}>
		<Popover.Trigger>
			{#snippet child({ props })}
				<Button {...props} variant="ghost" size="icon" aria-label="Settings">
					<SlidersHorizontal />
				</Button>
			{/snippet}
		</Popover.Trigger>
		<Popover.Content align="end" class="w-[min(20rem,calc(100vw-1rem))]">
			<SettingsPanel
				onRealSize={() => {
					settingsOpen = false;
					onRealSize();
				}}
			/>
		</Popover.Content>
	</Popover.Root>

	<!-- song / lesson progress -->
	<div class="absolute inset-x-0 -bottom-px h-0.5 bg-transparent">
		<div
			class={['h-full', T.isLesson ? 'bg-orange-400' : 'bg-sky-400']}
			style:width="{(T.isLesson && T.steps.length ? T.stepIndex / T.steps.length : T.progress) *
				100}%"
		></div>
	</div>
</header>
