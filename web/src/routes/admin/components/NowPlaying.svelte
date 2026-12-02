<script lang="ts">
	import type { ImageItem, ImagePayload } from '#lib/api/types.gen.js';
	import { dev } from '$app/env';
	import { ImageOffIcon, ShuffleIcon, ArrowRightIcon, MaximizeIcon } from '@lucide/svelte';
	import { formatDuration } from '#lib/duration.js';
	import { openKioskFullscreen } from '#lib/kioskMode.js';
	import { removeImageFromAlbum } from '#lib/images.js';
	import Slide from '#lib/Slide.svelte';
	import Lightbox from '#lib/Lightbox.svelte';
	import ConfirmDialog from '#lib/ConfirmDialog.svelte';
	import { fade } from 'svelte/transition';
	import { sineInOut } from 'svelte/easing';

	let {
		image,
		aspect = null,
		interval,
		shuffle,
		images = null,
		immichLinks = {},
		canRemoveFromAlbum = false
	}: {
		image: ImagePayload | null;
		aspect?: number | null;
		interval: string;
		shuffle: boolean;
		images?: ImageItem[] | null;
		immichLinks?: { apiUrl?: string | null; shareUrl?: string | null };
		canRemoveFromAlbum?: boolean;
	} = $props();

	let lightboxName = $state<string | null>(null);
	let pendingRemove = $state<string | null>(null);
	let removing = $state(false);

	const cadence = $derived(formatDuration(interval, 'Manual'));
	const names = $derived(image?.names?.length ? image.names : null);
	const boxAspect = $derived(aspect && aspect > 0 ? aspect : 16 / 9);
	// Cap height so a portrait frame's preview doesn't dominate the dashboard.
	const boxMaxWidth = $derived(`calc(${boxAspect} * 18rem)`);
	const lightboxImage = $derived(images?.find((i) => i.name === lightboxName));

	function requestRemoveFromAlbum(name: string) {
		lightboxName = null;
		pendingRemove = name;
	}

	async function confirmRemoveFromAlbum() {
		if (!pendingRemove) return;
		removing = true;
		try {
			await removeImageFromAlbum(pendingRemove);
		} finally {
			removing = false;
			pendingRemove = null;
		}
	}
</script>

<div class="card bg-surface-100-900 reveal space-y-3 p-4">
	<div class="flex items-center justify-between gap-2">
		<h2 class="h4">Now playing</h2>
		<!-- Dev only: lets a local browser show the kiosk the way the panel does. -->
		{#if dev}
			<button
				class="btn btn-sm preset-tonal-surface flex items-center gap-1.5"
				title="Open the kiosk full screen"
				onclick={openKioskFullscreen}
				data-testid="now-playing-kiosk"
			>
				<MaximizeIcon class="size-4" />
				Kiosk mode
			</button>
		{/if}
	</div>
	{#if names}
		<div
			class="bg-surface-200-800 relative mx-auto w-full overflow-hidden rounded-lg"
			style:aspect-ratio={boxAspect}
			style:max-width={boxMaxWidth}
		>
			{#key names.join('|')}
				<div class="absolute inset-0" transition:fade={{ duration: 1000, easing: sineInOut }}>
					<Slide
						images={names}
						vertical={boxAspect < 1}
						width={960}
						testId="now-playing-image"
						onImageClick={(name) => (lightboxName = name)}
					/>
				</div>
			{/key}
		</div>
	{:else}
		<div
			class="bg-surface-200-800 text-surface-500-400 mx-auto flex w-full flex-col items-center justify-center gap-2 rounded-lg"
			style:aspect-ratio={boxAspect}
			style:max-width={boxMaxWidth}
		>
			<ImageOffIcon class="size-7" />
			<p class="text-sm">Waiting for the slideshow…</p>
		</div>
	{/if}
	<div class="text-surface-500-400 flex flex-wrap items-center gap-x-4 gap-y-1 text-sm">
		<span class="flex items-center gap-1.5">
			{#if shuffle}
				<ShuffleIcon class="size-4" />Shuffle
			{:else}
				<ArrowRightIcon class="size-4" />In order
			{/if}
		</span>
		<span>Every {cadence}</span>
	</div>
</div>

<Lightbox
	name={lightboxName}
	albumId={lightboxImage?.album_id}
	{immichLinks}
	canRemoveFromAlbum={canRemoveFromAlbum && !!lightboxImage?.album_id}
	onClose={() => (lightboxName = null)}
	onRemoveFromAlbum={requestRemoveFromAlbum}
/>

<ConfirmDialog
	open={pendingRemove !== null}
	title="Remove from album?"
	confirmLabel={removing ? 'Removing…' : 'Remove'}
	busy={removing}
	confirmTestid="now-playing-remove-confirm"
	onconfirm={confirmRemoveFromAlbum}
	onclose={() => (pendingRemove = null)}
>
	This removes <span class="font-mono">{pendingRemove}</span> from your Immich album and deletes the local
	copy on the frame. The photo stays in Immich.
</ConfirmDialog>
