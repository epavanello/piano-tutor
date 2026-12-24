<script lang="ts">
	import Check from '@lucide/svelte/icons/check';
	import FileMusic from '@lucide/svelte/icons/file-music';
	import GraduationCap from '@lucide/svelte/icons/graduation-cap';
	import KeyboardMusic from '@lucide/svelte/icons/keyboard-music';
	import Star from '@lucide/svelte/icons/star';
	import Trash from '@lucide/svelte/icons/trash';
	import Upload from '@lucide/svelte/icons/upload';
	import { watch } from 'runed';
	import Play from '@lucide/svelte/icons/play';
	import { Button } from '#lib/components/ui/button/index.js';
	import { Progress } from '#lib/components/ui/progress/index.js';
	import { ScrollArea } from '#lib/components/ui/scroll-area/index.js';
	import * as Sheet from '#lib/components/ui/sheet/index.js';
	import * as Tabs from '#lib/components/ui/tabs/index.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';
	import { library, type Entry, type Section } from '#lib/library.svelte.js';

	let { open = $bindable(false) }: { open?: boolean } = $props();

	let input: HTMLInputElement;
	let tab = $state(T.isLesson ? 'lessons' : 'songs');
	// open on the tab of what's playing
	watch(
		() => open,
		(o) => {
			if (o) tab = T.isLesson ? 'lessons' : 'songs';
		}
	);

	const lessons = $derived(library.sections.filter((s) => s.lesson));
	const songs = $derived(library.sections.filter((s) => !s.lesson));

	const isCurrent = (e: Entry) => (e.file ? T.file === e.file : !T.file && T.title === e.title);

	function pick(e: Entry) {
		library.open(e);
		open = false;
	}

	async function onFiles() {
		if (input.files?.length && (await library.import(input.files))) open = false;
		input.value = '';
	}
</script>

{#snippet row(e: Entry, n: number | null, Icon: typeof Star)}
	{@const current = isCurrent(e)}
	{@const best = e.file ? T.done[e.file] : undefined}
	<div
		class={[
			'group flex items-center gap-3 rounded-lg px-2 py-2 transition-colors',
			current ? 'bg-white/8' : 'hover:bg-white/5'
		]}
	>
		<button
			type="button"
			class="flex min-w-0 flex-1 items-center gap-3 text-left"
			onclick={() => pick(e)}
		>
			<span
				class={[
					'flex size-8 shrink-0 items-center justify-center rounded-md text-xs font-medium tabular-nums',
					best !== undefined
						? 'bg-emerald-500/15 text-emerald-300'
						: current
							? 'bg-primary text-primary-foreground'
							: 'bg-white/5 text-muted-foreground'
				]}
			>
				{#if best !== undefined}<Check aria-label="Done" class="size-4" />{:else if n !== null}{n}{:else}<Icon
						class="size-4"
					/>{/if}
			</span>
			<span class="flex-1 truncate text-sm">{e.imported ? e.title : T.titleText(e.title)}</span>
			{#if best !== undefined}
				<span class="shrink-0 text-xs text-muted-foreground tabular-nums">
					{best ? `${best} wrong` : 'No mistakes'}
				</span>
			{/if}
		</button>
		{#if e.imported}
			<Button
				variant="ghost"
				size="icon-sm"
				class="text-muted-foreground hover:text-destructive"
				aria-label="Delete {e.title}"
				onclick={() => confirm(`Delete “${e.title}”?`) && library.remove(e.title)}
			>
				<Trash />
			</Button>
		{/if}
	</div>
{/snippet}

{#snippet section(s: Section, i: number, Icon: typeof Star)}
	<section class="flex flex-col gap-0.5">
		<h3 class="flex items-center gap-2 px-2 pt-3 pb-1 text-xs font-medium text-muted-foreground">
			{#if s.lesson}
				<span
					class="rounded bg-orange-400/15 px-1.5 py-0.5 text-[10px] font-semibold text-orange-300 tabular-nums"
				>
					{i + 1}
				</span>
			{/if}
			{s.name}
			{#if s.lesson}
				<span class="ml-auto tabular-nums">
					{s.items.filter((e) => e.file! in T.done).length}/{s.items.length}
				</span>
			{/if}
		</h3>
		{#each s.items as e, j (e.file ?? e.title)}
			{@render row(e, s.lesson ? +(e.file?.match(/ - (\d+) /)?.[1] ?? j + 1) : null, Icon)}
		{/each}
	</section>
{/snippet}

<Sheet.Root bind:open>
	<Sheet.Content side="left" class="w-full gap-0 p-0 sm:max-w-md">
		<Sheet.Header
			class="pt-[max(1rem,env(safe-area-inset-top))] pl-[max(1rem,env(safe-area-inset-left))]"
		>
			<Sheet.Title class="flex items-center gap-2">
				<KeyboardMusic class="size-5" /> Library
			</Sheet.Title>
			<Sheet.Description>Guided lessons and songs to play along.</Sheet.Description>
		</Sheet.Header>

		<Tabs.Root bind:value={tab} class="flex min-h-0 flex-1 flex-col gap-0">
			<div class="flex items-center gap-2 px-4 pb-2 pl-[max(1rem,env(safe-area-inset-left))]">
				<Tabs.List class="flex-1">
					<Tabs.Trigger value="lessons"><GraduationCap /> Lessons</Tabs.Trigger>
					<Tabs.Trigger value="songs"><Star /> Songs</Tabs.Trigger>
				</Tabs.List>
				<Button variant="outline" size="sm" onclick={() => input.click()}>
					<Upload /> Import
				</Button>
			</div>
			<ScrollArea class="min-h-0 flex-1">
				<div
					class="px-2 pb-[max(1rem,env(safe-area-inset-bottom))] pl-[max(0.5rem,env(safe-area-inset-left))]"
				>
					<Tabs.Content value="lessons">
						<div class="mx-2 mt-1 flex flex-col gap-3 rounded-xl bg-white/5 p-3">
							<div class="flex items-center gap-3 text-xs text-muted-foreground tabular-nums">
								<Progress value={library.doneCount} max={library.lessons.length || 1} class="flex-1" />
								{library.doneCount}/{library.lessons.length} done
							</div>
							{#if library.resume}
								{@const next = library.resume}
								<Button class="w-full" onclick={() => pick(next)}>
									<Play class="fill-current" />
									<span class="truncate">{library.doneCount ? 'Continue' : 'Start'}: {T.titleText(next.title)}</span>
								</Button>
							{/if}
						</div>
						{#each lessons as s, i (s.id)}{@render section(s, i, GraduationCap)}{/each}
					</Tabs.Content>
					<Tabs.Content value="songs">
						{#each songs as s, i (s.id)}
							{@render section(s, i, s.id === 'My songs' ? FileMusic : Star)}
						{/each}
						<button
							type="button"
							class="mt-3 flex w-full flex-col items-center gap-1 rounded-xl border border-dashed border-white/10 px-4 py-6 text-center text-sm text-muted-foreground hover:border-white/20 hover:bg-white/5"
							onclick={() => input.click()}
						>
							<Upload class="size-5" />
							<span class="font-medium text-foreground">Import a MIDI file</span>
							<span class="text-xs">It stays saved on this device.</span>
						</button>
					</Tabs.Content>
				</div>
			</ScrollArea>
		</Tabs.Root>
		<input
			bind:this={input}
			type="file"
			accept=".mid,.midi,audio/midi,audio/x-midi"
			multiple
			hidden
			onchange={onFiles}
		/>
	</Sheet.Content>
</Sheet.Root>
