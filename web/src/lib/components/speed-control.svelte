<script lang="ts">
	import Rabbit from '@lucide/svelte/icons/rabbit';
	import Turtle from '@lucide/svelte/icons/turtle';
	import { Slider } from '#lib/components/ui/slider/index.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';
	import { cn } from '#lib/utils.js';

	let { class: className }: { class?: string } = $props();
</script>

<div class={cn('flex items-center gap-2.5', className)}>
	<Turtle class="size-4 shrink-0 text-muted-foreground" />
	<Slider
		type="single"
		min={0.2}
		max={1.2}
		step={0.05}
		value={T.speed}
		onValueChange={(v) => T.setSpeed(v)}
		class="flex-1"
		aria-label="Speed"
	/>
	<Rabbit class="size-4 shrink-0 text-muted-foreground" />
	<span class="w-9 text-right text-xs text-muted-foreground tabular-nums">
		{Math.round(T.speed * 100)}%
	</span>
</div>
