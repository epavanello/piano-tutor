<script lang="ts">
	import ChevronLeft from '@lucide/svelte/icons/chevron-left';
	import ChevronRight from '@lucide/svelte/icons/chevron-right';
	import MoveHorizontal from '@lucide/svelte/icons/move-horizontal';
	import Ruler from '@lucide/svelte/icons/ruler';
	import ZoomIn from '@lucide/svelte/icons/zoom-in';
	import ZoomOut from '@lucide/svelte/icons/zoom-out';
	import * as ButtonGroup from '#lib/components/ui/button-group/index.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';
	import TipButton from './tip-button.svelte';

	const glass =
		'bg-zinc-900/70 backdrop-blur-md border-white/10 text-zinc-200 hover:bg-zinc-800/80';
</script>

<div
	class="pointer-events-auto absolute top-2 right-[max(0.5rem,env(safe-area-inset-right))] flex flex-col gap-2 sm:top-3"
>
	<ButtonGroup.Root orientation="vertical">
		<TipButton
			label="Fewer keys"
			icon={ZoomIn}
			variant="outline"
			size="icon-sm"
			class={glass}
			disabled={T.real}
			onclick={() => T.zoom(-3)}
		/>
		<TipButton
			label="More keys"
			icon={ZoomOut}
			variant="outline"
			size="icon-sm"
			class={glass}
			disabled={T.real}
			onclick={() => T.zoom(3)}
		/>
	</ButtonGroup.Root>
	<ButtonGroup.Root orientation="vertical">
		<TipButton
			label="Octave down"
			icon={ChevronLeft}
			variant="outline"
			size="icon-sm"
			class={glass}
			onclick={() => T.pan(-7)}
		/>
		<TipButton
			label="Octave up"
			icon={ChevronRight}
			variant="outline"
			size="icon-sm"
			class={glass}
			onclick={() => T.pan(7)}
		/>
	</ButtonGroup.Root>
	<TipButton
		label={T.real ? 'Real size' : 'Fit to song'}
		icon={T.real ? Ruler : MoveHorizontal}
		variant="outline"
		size="icon-sm"
		class={glass}
		onclick={() => T.fit()}
	/>
</div>
