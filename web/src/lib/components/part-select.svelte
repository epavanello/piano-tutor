<script lang="ts">
	import * as Select from '#lib/components/ui/select/index.js';
	import { tutor as T, type Hand } from '#lib/engine/tutor.svelte.js';
	import { cn } from '#lib/utils.js';
	import { PARTS } from './parts';

	let { class: className }: { class?: string } = $props();
	const current = $derived(PARTS.find((p) => p.value === T.hand) ?? PARTS[0]);
</script>

<Select.Root type="single" value={T.hand} onValueChange={(v) => T.setHand(v as Hand)}>
	<Select.Trigger class={cn('min-w-36', className)} aria-label="Part">
		<span class="flex items-center gap-2">
			<current.icon class={cn('size-4 text-muted-foreground', current.flip && '-scale-x-100')} />
			{current.label}
		</span>
	</Select.Trigger>
	<Select.Content>
		{#each PARTS as p (p.value)}
			<Select.Item value={p.value} label={p.label}>
				<p.icon class={cn('size-4 text-muted-foreground', p.flip && '-scale-x-100')} />
				{p.label}
			</Select.Item>
		{/each}
	</Select.Content>
</Select.Root>
