<script lang="ts">
	import ArrowRight from '@lucide/svelte/icons/arrow-right';
	import Check from '@lucide/svelte/icons/check';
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
			<Dialog.Description>{T.title}</Dialog.Description>
		</Dialog.Header>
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
		<Dialog.Footer class="gap-2 sm:justify-center">
			<Button variant="outline" size="lg" onclick={again}><RotateCcw /> Again</Button>
			{#if library.hasNext}
				<Button size="lg" onclick={next}>Next lesson <ArrowRight /></Button>
			{/if}
		</Dialog.Footer>
	</Dialog.Content>
</Dialog.Root>
