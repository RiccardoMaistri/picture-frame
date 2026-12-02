package httpapi

import (
	"image"
	"image/color"
	"sync"
)

const (
	// thumbMaxEdge caps a requested preview so a caller can't ask us to build a
	// full-size copy and call it a thumbnail.
	thumbMaxEdge = 1920
	// thumbQuality trades a little fidelity for a big byte cut on the phone-sized
	// previews the admin dashboard and gallery render.
	thumbQuality = 80
	// thumbCacheBudget bounds the in-memory thumbnails. A 960px preview is roughly
	// 80–120KB, so this holds a few dozen — enough that scrolling the gallery and
	// cycling the dashboard slide stays warm without growing a Pi's footprint.
	thumbCacheBudget = 16 << 20
	// thumbConcurrency bounds simultaneous decodes: eight gallery thumbnails
	// arriving at once must not allocate eight full bitmaps on a 512MB board.
	thumbConcurrency = 2
)

// thumbCache is a small FIFO byte-budget cache of generated previews. It is
// deliberately not an LRU: gallery scrolling is one-way, so insertion order
// already tracks what is stale.
type thumbCache struct {
	mu      sync.Mutex
	budget  int
	size    int
	entries map[string][]byte
	order   []string
}

func newThumbCache(budget int) *thumbCache {
	return &thumbCache{budget: budget, entries: make(map[string][]byte)}
}

func (c *thumbCache) get(key string) ([]byte, bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	b, ok := c.entries[key]
	return b, ok
}

func (c *thumbCache) put(key string, b []byte) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if old, ok := c.entries[key]; ok {
		c.size -= len(old)
	} else {
		c.order = append(c.order, key)
	}
	c.entries[key] = b
	c.size += len(b)
	for c.size > c.budget && len(c.order) > 0 {
		oldest := c.order[0]
		c.order = c.order[1:]
		if old, ok := c.entries[oldest]; ok {
			delete(c.entries, oldest)
			c.size -= len(old)
		}
	}
}

// downscale returns a box-filtered copy of src whose longest edge is at most
// maxEdge. Averaging every source pixel that maps into a destination pixel is
// what keeps the result from looking jagged; it costs one pass over the source,
// so shrinking a 30MP image is no more work than a 3MP one.
func downscale(src image.Image, maxEdge int) *image.RGBA {
	b := src.Bounds()
	sw, sh := b.Dx(), b.Dy()
	if sw <= 0 || sh <= 0 || maxEdge <= 0 {
		return nil
	}

	dw, dh := sw, sh
	if sw > maxEdge || sh > maxEdge {
		if sw >= sh {
			dw = maxEdge
			dh = sh * maxEdge / sw
		} else {
			dh = maxEdge
			dw = sw * maxEdge / sh
		}
	}
	if dw < 1 {
		dw = 1
	}
	if dh < 1 {
		dh = 1
	}

	dst := image.NewRGBA(image.Rect(0, 0, dw, dh))
	for dy := 0; dy < dh; dy++ {
		sy0 := b.Min.Y + dy*sh/dh
		sy1 := b.Min.Y + (dy+1)*sh/dh
		if sy1 <= sy0 {
			sy1 = sy0 + 1
		}
		for dx := 0; dx < dw; dx++ {
			sx0 := b.Min.X + dx*sw/dw
			sx1 := b.Min.X + (dx+1)*sw/dw
			if sx1 <= sx0 {
				sx1 = sx0 + 1
			}
			var r, g, bl, a, n uint64
			for sy := sy0; sy < sy1; sy++ {
				for sx := sx0; sx < sx1; sx++ {
					cr, cg, cb, ca := src.At(sx, sy).RGBA()
					r += uint64(cr)
					g += uint64(cg)
					bl += uint64(cb)
					a += uint64(ca)
					n++
				}
			}
			// Averaging 16-bit channels then dropping the low byte is exactly
			// the 16→8-bit conversion, so the result cannot exceed 255.
			dst.SetRGBA(dx, dy, color.RGBA{
				R: uint8(r / n >> 8),  //nolint:gosec // bounded by the channel width
				G: uint8(g / n >> 8),  //nolint:gosec // bounded by the channel width
				B: uint8(bl / n >> 8), //nolint:gosec // bounded by the channel width
				A: uint8(a / n >> 8),  //nolint:gosec // bounded by the channel width
			})
		}
	}
	return dst
}
