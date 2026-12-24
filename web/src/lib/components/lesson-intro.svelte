<script lang="ts">
	import ArrowLeft from '@lucide/svelte/icons/arrow-left';
	import ArrowRight from '@lucide/svelte/icons/arrow-right';
	import BookOpen from '@lucide/svelte/icons/book-open';
	import Play from '@lucide/svelte/icons/play';
	import Mic from '@lucide/svelte/icons/mic';
	import MicOff from '@lucide/svelte/icons/mic-off';
	import Text from '@lucide/svelte/icons/text';
	import Volume2 from '@lucide/svelte/icons/volume-2';
	import { fly } from 'svelte/transition';
	import { Button } from '#lib/components/ui/button/index.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';

	// Explanation cards shown before a lesson: what it is, why, how to recognise it.
	const cards = $derived(T.song?.cards ?? []);
	const i = $derived(T.card);
	const card = $derived(i !== null ? cards[i] : null);
	const last = $derived(i !== null && i === cards.length - 1);

	function back() {
		T.card = Math.max(0, (T.card ?? 0) - 1);
		T.explainCard();
	}
</script>

{#if card && T.demo}
	<!-- the example is falling: make room for it -->
	<div
		class="absolute inset-x-0 top-0 z-10 flex justify-center p-3 pl-[max(0.75rem,env(safe-area-inset-left))]"
	>
		<div
			class="flex w-full max-w-xl items-center gap-3 rounded-2xl border border-white/10 bg-zinc-900/95 py-2 pr-2 pl-4 shadow-2xl"
		>
			<p class="min-w-0 flex-1 truncate text-sm font-medium text-white">{T.text(card.title)}</p>
			<Button variant="secondary" size="sm" onclick={() => T.stopDemo()}><Text /> Testo</Button>
		</div>
	</div>
{:else if card && i !== null}
	<div
		class="absolute inset-x-0 top-0 z-10 flex justify-center p-3 pl-[max(0.75rem,env(safe-area-inset-left))] sm:p-6"
	>
		{#key i}
			<section
				in:fly={{ y: 10, duration: 220 }}
				class="w-full max-w-xl rounded-2xl border border-white/10 bg-zinc-900/95 p-4 shadow-2xl backdrop-blur-xl sm:p-6"
			>
				<div
					class="mb-2 flex items-center gap-2 text-[11px] font-medium tracking-wide text-violet-300 uppercase"
				>
					<BookOpen class="size-3.5" />
					<span>Spiegazione {i + 1}/{cards.length}</span>
					<span class="ml-auto flex gap-1">
						{#each cards as _, k (k)}
							<span class={['h-1.5 w-4 rounded-full', k <= i ? 'bg-violet-400' : 'bg-white/10']}
							></span>
						{/each}
					</span>
				</div>
				<h2 class="text-xl font-semibold text-balance text-white sm:text-2xl">{T.text(card.title)}</h2>
				<p class="mt-2 text-[15px] leading-relaxed text-pretty text-zinc-300 sm:text-base">
					{T.text(card.text)}
				</p>
				{#if card.keys.length}
					<p class="mt-2 text-xs text-violet-300">
						I tasti viola sulla tastiera sono quelli di cui si parla: prova a suonarli.
					</p>
				{/if}
				<div class="mt-4 flex flex-wrap items-center gap-2">
					<Button variant="secondary" onclick={() => T.explainCard(i, true)}>
						<Volume2 />
						{T.speaking ? 'Sto spiegando…' : card.play.length ? 'Ascolta' : 'Rileggi'}
					</Button>
					<Button
						variant="ghost"
						size="icon"
						aria-label={T.voice ? 'Voce attiva' : 'Voce spenta'}
						class={T.voice ? 'text-violet-300' : 'text-muted-foreground'}
						onclick={() => T.setVoice(!T.voice)}
					>
						{#if T.voice}<Mic />{:else}<MicOff />{/if}
					</Button>
					<span class="flex-1"></span>
					{#if i > 0}
						<Button variant="ghost" size="icon" aria-label="Indietro" onclick={back}>
							<ArrowLeft />
						</Button>
					{/if}
					{#if last}
						<Button onclick={() => T.nextCard()}><Play class="fill-current" /> Inizia</Button>
					{:else}
						<Button onclick={() => T.nextCard()}>Avanti <ArrowRight /></Button>
					{/if}
				</div>
				{#if T.midiDevices.length}
					<p class="mt-3 text-right text-xs text-zinc-400">Ultimo tasto a destra del piano = avanti</p>
				{/if}
			</section>
		{/key}
	</div>
{/if}
