<script lang="ts">
	import ArrowRight from '@lucide/svelte/icons/arrow-right';
	import Check from '@lucide/svelte/icons/check';
	import InfinityIcon from '@lucide/svelte/icons/infinity';
	import RotateCcw from '@lucide/svelte/icons/rotate-ccw';
	import Trophy from '@lucide/svelte/icons/trophy';
	import X from '@lucide/svelte/icons/x';
	import { Button } from '#lib/components/ui/button/index.js';
	import * as Dialog from '#lib/components/ui/dialog/index.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';
	import { library } from '#lib/library.svelte.js';

	function again() {
		T.showDone = false;
		T.restart();
		T.setPlaying(true);
	}
	function next() {
		T.showDone = false;
		library.next();
	}
</script>

<Dialog.Root bind:open={T.showDone}>
	<Dialog.Content class="max-w-sm text-center" showCloseButton={false}>
		<div
			class="mx-auto flex size-14 items-center justify-center rounded-2xl bg-amber-400/15 text-amber-300"
		>
			<Trophy class="size-7" />
		</div>
		<Dialog.Header class="items-center text-center">
			<Dialog.Title class="text-xl">Lesson complete</Dialog.Title>
			<Dialog.Description>{T.titleText(T.title)}</Dialog.Description>
		</Dialog.Header>
		{#if T.song?.recap.length}
			<div class="rounded-xl bg-violet-500/10 p-3 text-left text-sm">
				<p class="mb-1 text-[11px] font-medium tracking-wide text-violet-300 uppercase">
					Cosa hai imparato
				</p>
				<ul class="list-disc space-y-0.5 pl-4 text-zinc-200">
					{#each T.song.recap as r (r)}<li>{T.text(r)}</li>{/each}
				</ul>
			</div>
		{/if}
		<div class="flex justify-center gap-3 text-sm tabular-nums">
			<span
				class="flex items-center gap-1.5 rounded-lg bg-emerald-500/10 px-3 py-1.5 text-emerald-300"
			>
				<Check class="size-4" />{T.hits} right
			</span>
			<span class="flex items-center gap-1.5 rounded-lg bg-red-500/10 px-3 py-1.5 text-red-300">
				<X class="size-4" />{T.misses} wrong
			</span>
		</div>
		<Button variant="secondary" size="lg" class="w-full" onclick={() => T.practice()}>
			<InfinityIcon /> Keep practicing
		</Button>
		<Dialog.Footer class="gap-2 sm:justify-center">
			<Button variant="outline" size="lg" onclick={again}><RotateCcw /> Again</Button>
			{#if library.hasNext}
				<Button size="lg" onclick={next}>Next lesson <ArrowRight /></Button>
			{/if}
		</Dialog.Footer>
		{#if library.hasNext && T.midiDevices.length}
			<p class="text-xs text-muted-foreground">Last key on the right of your piano = next lesson</p>
		{/if}
	</Dialog.Content>
</Dialog.Root>
