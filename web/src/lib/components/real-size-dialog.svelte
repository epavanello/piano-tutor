<script lang="ts">
	import Ruler from '@lucide/svelte/icons/ruler';
	import * as Dialog from '#lib/components/ui/dialog/index.js';
	import { Slider } from '#lib/components/ui/slider/index.js';
	import { Switch } from '#lib/components/ui/switch/index.js';
	import { tutor as T } from '#lib/engine/tutor.svelte.js';

	let { open = $bindable(false) }: { open?: boolean } = $props();
</script>

<Dialog.Root bind:open>
	<Dialog.Content class="max-w-md">
		<Dialog.Header>
			<Dialog.Title class="flex items-center gap-2">
				<Ruler class="size-5" /> Real-size keys
			</Dialog.Title>
			<Dialog.Description>
				Place the tablet above the keyboard and adjust until the white keys on screen are as wide as
				the real ones. Then drag sideways to line them up.
			</Dialog.Description>
		</Dialog.Header>
		<label class="flex items-center justify-between gap-3 text-sm font-medium">
			Use real size
			<Switch checked={T.real} onCheckedChange={(v) => T.setReal(v)} />
		</label>
		<div class="flex flex-col gap-3">
			<div class="flex items-center justify-between text-sm">
				<span class="text-muted-foreground">White key width</span>
				<span class="font-medium tabular-nums">{T.keyPx} px</span>
			</div>
			<Slider
				type="single"
				min={40}
				max={260}
				step={1}
				value={T.keyPx}
				onValueChange={(v) => T.setKeyPx(v)}
				aria-label="White key width"
			/>
		</div>
	</Dialog.Content>
</Dialog.Root>
