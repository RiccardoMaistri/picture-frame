package httpapi

import (
	"image"
	"image/color"
	"testing"
)

func TestDownscaleFitsLongestEdge(t *testing.T) {
	src := image.NewRGBA(image.Rect(0, 0, 100, 50))
	dst := downscale(src, 20)
	if dst == nil {
		t.Fatal("downscale returned nil")
	}
	if got := dst.Bounds().Dx(); got != 20 {
		t.Errorf("width = %d, want 20", got)
	}
	if got := dst.Bounds().Dy(); got != 10 {
		t.Errorf("height = %d, want 10", got)
	}
}

func TestDownscalePortrait(t *testing.T) {
	src := image.NewRGBA(image.Rect(0, 0, 50, 100))
	dst := downscale(src, 20)
	if dst.Bounds().Dx() != 10 || dst.Bounds().Dy() != 20 {
		t.Errorf("size = %dx%d, want 10x20", dst.Bounds().Dx(), dst.Bounds().Dy())
	}
}

// Never upscale: an image already inside the cap comes back at its own size.
func TestDownscaleDoesNotUpscale(t *testing.T) {
	src := image.NewRGBA(image.Rect(0, 0, 8, 8))
	dst := downscale(src, 40)
	if dst.Bounds().Dx() != 8 || dst.Bounds().Dy() != 8 {
		t.Errorf("size = %dx%d, want 8x8", dst.Bounds().Dx(), dst.Bounds().Dy())
	}
}

// Each destination pixel averages the source pixels it covers, so a 2x2
// quadrants image halves to the four exact quadrant colours.
func TestDownscaleAveragesPixels(t *testing.T) {
	src := image.NewRGBA(image.Rect(0, 0, 4, 4))
	fill := func(x, y int, c color.RGBA) {
		for dy := 0; dy < 2; dy++ {
			for dx := 0; dx < 2; dx++ {
				src.SetRGBA(x*2+dx, y*2+dy, c)
			}
		}
	}
	fill(0, 0, color.RGBA{255, 0, 0, 255})
	fill(1, 0, color.RGBA{0, 255, 0, 255})
	fill(0, 1, color.RGBA{0, 0, 255, 255})
	fill(1, 1, color.RGBA{255, 255, 255, 255})

	dst := downscale(src, 2)
	want := []color.RGBA{
		{255, 0, 0, 255},
		{0, 255, 0, 255},
		{0, 0, 255, 255},
		{255, 255, 255, 255},
	}
	for i, c := range want {
		x, y := i%2, i/2
		r, g, b, a := dst.At(x, y).RGBA()
		got := color.RGBA{uint8(r >> 8), uint8(g >> 8), uint8(b >> 8), uint8(a >> 8)}
		if got != c {
			t.Errorf("pixel (%d,%d) = %v, want %v", x, y, got, c)
		}
	}
}

func TestDownscaleEmpty(t *testing.T) {
	if downscale(image.NewRGBA(image.Rect(0, 0, 0, 0)), 10) != nil {
		t.Error("expected nil for an empty image")
	}
	if downscale(image.NewRGBA(image.Rect(0, 0, 4, 4)), 0) != nil {
		t.Error("expected nil for maxEdge 0")
	}
}

func TestThumbCacheEvictsOldest(t *testing.T) {
	c := newThumbCache(10)
	c.put("a", make([]byte, 4))
	c.put("b", make([]byte, 4))
	c.put("c", make([]byte, 4)) // pushes past 10, evicting a

	if _, ok := c.get("a"); ok {
		t.Error("a should have been evicted")
	}
	if _, ok := c.get("b"); !ok {
		t.Error("b should still be cached")
	}
	if _, ok := c.get("c"); !ok {
		t.Error("c should still be cached")
	}
}

func TestThumbCacheOverwrite(t *testing.T) {
	c := newThumbCache(100)
	c.put("a", make([]byte, 10))
	c.put("a", make([]byte, 20))
	if c.size != 20 {
		t.Errorf("size = %d, want 20 (not double-counted)", c.size)
	}
	if len(c.order) != 1 {
		t.Errorf("order = %v, want one entry", c.order)
	}
}
