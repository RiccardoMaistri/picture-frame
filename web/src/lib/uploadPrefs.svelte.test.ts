import { describe, it, expect, beforeEach } from 'vitest';
import { getCropRatio, setCropRatio, CROP_RATIOS } from './uploadPrefs';

// Browser project: localStorage available.
describe('uploadPrefs', () => {
	beforeEach(() => localStorage.clear());

	it('defaults to 16:9 when nothing is stored', () => {
		expect(getCropRatio().id).toBe('16:9');
	});

	it('falls back to the default for an unknown stored id', () => {
		localStorage.setItem('pf:crop-ratio', 'bogus');
		expect(getCropRatio().id).toBe('16:9');
	});

	it('reads the ratio stored under the crop-ratio key', () => {
		localStorage.setItem('pf:crop-ratio', '4:3');
		expect(getCropRatio().id).toBe('4:3');
	});

	// The ids are persisted, so renaming one silently resets the user's choice.
	it('keeps the stored ids stable', () => {
		expect(CROP_RATIOS.map((r) => r.id)).toEqual(['16:9', '9:16', '4:3', '1:1']);
	});

	it('round-trips every offered ratio', () => {
		for (const r of CROP_RATIOS) {
			setCropRatio(r);
			expect(getCropRatio()).toEqual(r);
		}
	});
});
