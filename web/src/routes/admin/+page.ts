import { loadScreen } from '#lib/screen.js';
import { loadConfig } from '#lib/config.js';
import { loadWiFiStatus } from '#lib/wifi.js';
import { loadSystemInfo } from '#lib/system.js';
import { loadLibrary } from '#lib/library.js';
import { loadImages } from '#lib/images.js';
import { loadUpdate } from '#lib/updater.js';
import type { PageLoad } from './$types';

export const load: PageLoad = async ({ fetch }) => {
	// Screen failure is surfaced inline; the rest degrade to "unavailable" tiles.
	const [config, wifi, system, library, images, update] = await Promise.all([
		loadConfig(fetch),
		loadWiFiStatus(fetch).catch(() => null),
		loadSystemInfo(fetch),
		loadLibrary(fetch).catch(() => null),
		// Album membership (album_id) gates "Remove from album" in the Now playing lightbox.
		loadImages(fetch).catch(() => null),
		loadUpdate(fetch)
	]);
	try {
		return {
			screen: await loadScreen(fetch),
			config,
			wifi,
			system,
			library,
			images,
			update,
			shareUrl: config?.library?.immich?.share_url || null,
			apiUrl: config?.library?.immich_api_key?.url || null
		};
	} catch (e) {
		return {
			screen: null,
			screenError: e instanceof Error ? e.message : 'unknown',
			config,
			wifi,
			system,
			library,
			images,
			update,
			shareUrl: null,
			apiUrl: null
		};
	}
};
