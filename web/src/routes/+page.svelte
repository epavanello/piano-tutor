<script lang="ts">
	import { onMount } from 'svelte';
	import LessonDoneDialog from '#lib/components/lesson-done-dialog.svelte';
	import LessonIntro from '#lib/components/lesson-intro.svelte';
	import LessonPanel from '#lib/components/lesson-panel.svelte';
	import LibrarySheet from '#lib/components/library-sheet.svelte';
	import PianoStage from '#lib/components/piano-stage.svelte';
	import RealSizeDialog from '#lib/components/real-size-dialog.svelte';
	import TopBar from '#lib/components/top-bar.svelte';
	import ViewControls from '#lib/components/view-controls.svelte';
	import { sound } from '#lib/engine/sound.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';
	import { library } from '#lib/library.svelte.js';
	import { setupMidi } from '#lib/midi-input.js';

	let libraryOpen = $state(false);
	let realOpen = $state(false);

	onMount(() => {
		sound.preload();
		setupMidi();
		library.init().then(() => {
			if (location.search.includes('demo')) {
				T.hand = 'none';
				T.rebuild();
				T.seek(4);
				T.fit();
				T.setPlaying(true);
			}
		});
	});

	function onKey(e: KeyboardEvent) {
		if (e.target instanceof HTMLInputElement || e.metaKey || e.ctrlKey) return;
		if (e.code === 'Space') {
			e.preventDefault();
			T.togglePlay();
		} else if (e.key === 'ArrowLeft') T.seek(T.time - 5);
		else if (e.key === 'ArrowRight') T.seek(T.time + 5);
		else if (e.key === 'l') libraryOpen = true;
	}
</script>

<svelte:window onkeydown={onKey} />
<svelte:document onpointerdown={() => sound.unlock()} />

<div class="fixed inset-0 flex flex-col bg-zinc-950 pt-[env(safe-area-inset-top)] select-none">
	<TopBar onLibrary={() => (libraryOpen = true)} onRealSize={() => (realOpen = true)} />
	<main class="relative flex-1 overflow-hidden pb-[env(safe-area-inset-bottom)]">
		<div class="relative size-full">
			<PianoStage />
			<LessonPanel />
			<LessonIntro />
			<ViewControls />
		</div>
	</main>
</div>

<LibrarySheet bind:open={libraryOpen} />
<RealSizeDialog bind:open={realOpen} />
<LessonDoneDialog />
