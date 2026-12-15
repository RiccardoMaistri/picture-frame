import { describe, it, expect, vi, beforeEach } from 'vitest';
import { load } from './+page';

const mockLoadScreen = vi.fn();
const mockLoadConfig = vi.fn();
const mockLoadWiFiStatus = vi.fn();
const mockLoadSystemInfo = vi.fn();
const mockLoadLibrary = vi.fn();
const mockLoadImages = vi.fn();
const mockLoadUpdate = vi.fn();

vi.mock('#lib/screen.js', () => ({ loadScreen: (...a: unknown[]) => mockLoadScreen(...a) }));
vi.mock('#lib/config.js', () => ({ loadConfig: (...a: unknown[]) => mockLoadConfig(...a) }));
vi.mock('#lib/wifi.js', () => ({ loadWiFiStatus: (...a: unknown[]) => mockLoadWiFiStatus(...a) }));
vi.mock('#lib/system.js', () => ({
	loadSystemInfo: (...a: unknown[]) => mockLoadSystemInfo(...a)
}));
vi.mock('#lib/library.js', () => ({ loadLibrary: (...a: unknown[]) => mockLoadLibrary(...a) }));
vi.mock('#lib/images.js', () => ({ loadImages: (...a: unknown[]) => mockLoadImages(...a) }));
vi.mock('#lib/updater.js', () => ({ loadUpdate: (...a: unknown[]) => mockLoadUpdate(...a) }));

// The loader only reads `fetch`; cast the minimal event once.
function event() {
	return { fetch: vi.fn() } as unknown as Parameters<typeof load>[0];
}

describe('admin dashboard load', () => {
	beforeEach(() => {
		vi.clearAllMocks();
		mockLoadScreen.mockResolvedValue({ state: 'on', auto: true, low_power: false });
		mockLoadConfig.mockResolvedValue({
			log_level: 'info',
			library: {
				backend: 'fs',
				immich: { share_url: 'http://share.example.com' },
				immich_api_key: { url: 'http://immich.example.com' }
			}
		});
		mockLoadWiFiStatus.mockResolvedValue({ mode: 'connected' });
		mockLoadSystemInfo.mockResolvedValue({ version: '1.0' });
		mockLoadLibrary.mockResolvedValue({ backend: 'fs' });
		mockLoadImages.mockResolvedValue([{ name: 'a.jpg', album_id: 'album-1' }]);
		mockLoadUpdate.mockResolvedValue({ current: '1.0', available: false });
	});

	it('aggregates every tile on the happy path with no screen error', async () => {
		const result = await load(event());
		expect(result).toMatchObject({
			screen: { state: 'on', auto: true, low_power: false },
			config: { log_level: 'info' },
			wifi: { mode: 'connected' },
			system: { version: '1.0' },
			library: { backend: 'fs' },
			images: [{ name: 'a.jpg', album_id: 'album-1' }],
			update: { current: '1.0', available: false },
			shareUrl: 'http://share.example.com',
			apiUrl: 'http://immich.example.com'
		});
	});

	it('surfaces a screen error inline while keeping the other tiles', async () => {
		mockLoadScreen.mockRejectedValue(new Error('screen offline'));

		const result = await load(event());
		expect(result).toMatchObject({
			screen: null,
			screenError: 'screen offline',
			config: { log_level: 'info' },
			system: { version: '1.0' }
		});
	});

	it('uses "unknown" for a non-Error screen failure', async () => {
		mockLoadScreen.mockRejectedValue('boom');

		expect(await load(event())).toMatchObject({ screen: null, screenError: 'unknown' });
	});

	it('degrades wifi and library to null when they reject, without failing the page', async () => {
		mockLoadWiFiStatus.mockRejectedValue(new Error('no wifi'));
		mockLoadLibrary.mockRejectedValue(new Error('no library'));

		const result = await load(event());
		expect(result).toMatchObject({ wifi: null, library: null, config: { log_level: 'info' } });
		expect(result).not.toHaveProperty('screenError');
	});

	it('degrades the image list to null when it rejects, hiding remove-from-album only', async () => {
		mockLoadImages.mockRejectedValue(new Error('no images'));

		const result = await load(event());
		expect(result).toMatchObject({ images: null, config: { log_level: 'info' } });
		expect(result).not.toHaveProperty('screenError');
	});
});
