<script lang="ts">
	import type { Component } from 'svelte';
	import { Button, type ButtonProps } from '#lib/components/ui/button/index.js';
	import * as Tooltip from '#lib/components/ui/tooltip/index.js';

	let {
		label,
		icon: Icon,
		iconClass,
		size = 'icon',
		variant = 'ghost',
		...rest
	}: ButtonProps & { label: string; icon: Component; iconClass?: string } = $props();
</script>

<Tooltip.Root>
	<Tooltip.Trigger>
		{#snippet child({ props })}
			<Button {...props} {...rest} {size} {variant} aria-label={label}>
				<Icon class={iconClass} />
			</Button>
		{/snippet}
	</Tooltip.Trigger>
	<Tooltip.Content>{label}</Tooltip.Content>
</Tooltip.Root>
