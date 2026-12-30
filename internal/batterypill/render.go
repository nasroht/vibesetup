package batterypill

import "math"

// Canvas renders premultiplied-alpha 32-bit BGRA pixels for Win32 UpdateLayeredWindow.
type Canvas struct {
	Width  int
	Height int
	Pixels []byte
}

// NewCanvas allocates a zeroed BGRA canvas of width x height pixels.
func NewCanvas(width, height int) *Canvas {
	if width < 1 {
		width = 1
	}
	if height < 1 {
		height = 1
	}
	return &Canvas{
		Width:  width,
		Height: height,
		Pixels: make([]byte, width*height*4),
	}
}

// BlendPixel blends a straight RGBA color with coverage [0..1] onto premultiplied BGRA (x, y).
func (c *Canvas) BlendPixel(x, y int, col ColorRGBA, coverage float64) {
	if x < 0 || y < 0 || x >= c.Width || y >= c.Height || coverage <= 0 {
		return
	}
	if coverage > 1 {
		coverage = 1
	}
	sa := (float64(col.A) / 255.0) * coverage
	if sa <= 0 {
		return
	}
	idx := (y*c.Width + x) * 4
	inv := 1.0 - sa

	dstB := float64(c.Pixels[idx+0])
	dstG := float64(c.Pixels[idx+1])
	dstR := float64(c.Pixels[idx+2])
	dstA := float64(c.Pixels[idx+3])

	outB := float64(col.B)*sa + dstB*inv
	outG := float64(col.G)*sa + dstG*inv
	outR := float64(col.R)*sa + dstR*inv
	outA := 255.0*sa + dstA*inv

	c.Pixels[idx+0] = clampByte(outB)
	c.Pixels[idx+1] = clampByte(outG)
	c.Pixels[idx+2] = clampByte(outR)
	c.Pixels[idx+3] = clampByte(outA)
}

// DrawRoundedPill draws an anti-aliased translucent pill with a 1px border across the canvas.
func (c *Canvas) DrawRoundedPill(radius float64, fill, border ColorRGBA) {
	w := float64(c.Width)
	h := float64(c.Height)
	if radius > h/2 {
		radius = h / 2
	}
	halfW := (w - 1.0) / 2.0
	halfH := (h - 1.0) / 2.0
	cx := halfW
	cy := halfH
	bx := halfW - radius
	by := halfH - radius
	if bx < 0 {
		bx = 0
	}
	if by < 0 {
		by = 0
	}

	for y := 0; y < c.Height; y++ {
		py := math.Abs(float64(y)-cy) - by
		for x := 0; x < c.Width; x++ {
			px := math.Abs(float64(x)-cx) - bx
			dx := math.Max(px, 0)
			dy := math.Max(py, 0)
			dist := math.Hypot(dx, dy) + math.Min(math.Max(px, py), 0) - radius

			// Outer anti-aliased edge coverage.
			outerCov := clamp01(0.5 - dist)
			if outerCov <= 0 {
				continue
			}

			// Border occupies roughly [-1.0, 0.0] from outer edge inward.
			borderCov := outerCov * clamp01(dist+1.2)
			fillCov := outerCov * (1.0 - borderCov)

			if fillCov > 0 {
				c.BlendPixel(x, y, fill, fillCov)
			}
			if borderCov > 0 {
				c.BlendPixel(x, y, border, borderCov)
			}
		}
	}
}

// DrawKeyboardIcon draws a crisp geometric keyboard glyph at (ox, oy) inside a w x h box.
func (c *Canvas) DrawKeyboardIcon(ox, oy, w, h int, col ColorRGBA) {
	if w < 10 || h < 8 {
		return
	}
	// Outer outline (1px thick, rounded corners clipped).
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			isCorner := (x == 0 || x == w-1) && (y == 0 || y == h-1)
			if isCorner {
				continue
			}
			isBorder := x == 0 || x == w-1 || y == 0 || y == h-1
			if isBorder {
				c.BlendPixel(ox+x, oy+y, col, 0.95)
			}
		}
	}
	// Two rows of small keycaps + bottom spacebar.
	topY := oy + 2
	midY := oy + h/2
	spaceY := oy + h - 3
	for x := ox + 2; x < ox+w-2; x += 2 {
		c.BlendPixel(x, topY, col, 0.85)
		if midY > topY+1 && midY < spaceY {
			c.BlendPixel(x, midY, col, 0.85)
		}
	}
	for x := ox + 3; x < ox+w-3; x++ {
		c.BlendPixel(x, spaceY, col, 0.9)
	}
}

// DrawMouseIcon draws a crisp geometric wireless mouse glyph at (ox, oy) inside a w x h box.
func (c *Canvas) DrawMouseIcon(ox, oy, w, h int, col ColorRGBA) {
	if w < 7 || h < 10 {
		return
	}
	cx := float64(w-1) / 2.0
	cy := float64(h-1) / 2.0
	rx := cx - 0.5
	ry := cy - 0.5
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			nx := (float64(x) - cx) / rx
			ny := (float64(y) - cy) / ry
			r := math.Hypot(nx, ny)
			// Elliptical outline around r == 1.0.
			edgeDist := math.Abs(r - 1.0)
			cov := clamp01(1.0 - edgeDist*math.Min(rx, ry))
			if cov > 0.15 {
				c.BlendPixel(ox+x, oy+y, col, cov)
			}
		}
	}
	// Scroll wheel line at top center.
	wheelX := ox + w/2
	for y := oy + 2; y <= oy+h/2-1; y++ {
		c.BlendPixel(wheelX, y, col, 0.95)
	}
}

// DrawBoltIcon draws a compact charging lightning bolt inside a w x h box.
func (c *Canvas) DrawBoltIcon(ox, oy, w, h int, col ColorRGBA) {
	if w < 5 || h < 8 {
		return
	}
	// Normalized 7x11 bolt bitmap scaled nearest-neighbor cleanly.
	var bolt = [11]uint8{
		0b0001100,
		0b0011000,
		0b0111000,
		0b1111110,
		0b0001100,
		0b0011000,
		0b0111111,
		0b0001100,
		0b0001000,
		0b0010000,
		0b0100000,
	}
	for y := 0; y < h; y++ {
		sy := (y * len(bolt)) / h
		row := bolt[sy]
		for x := 0; x < w; x++ {
			sx := (x * 7) / w
			if (row & (1 << (6 - sx))) != 0 {
				c.BlendPixel(ox+x, oy+y, col, 1.0)
			}
		}
	}
}

// CompositeGrayscaleMask blends a white-on-black BGRA GDI text bitmap onto the canvas using luminance as coverage.
func (c *Canvas) CompositeGrayscaleMask(maskBGRA []byte, dstX, dstY, maskW, maskH int, col ColorRGBA) {
	if maskW <= 0 || maskH <= 0 || len(maskBGRA) < maskW*maskH*4 {
		return
	}
	for y := 0; y < maskH; y++ {
		for x := 0; x < maskW; x++ {
			idx := (y*maskW + x) * 4
			// Max RGB channel avoids slight color bias while capturing full glyph coverage.
			b := maskBGRA[idx+0]
			g := maskBGRA[idx+1]
			r := maskBGRA[idx+2]
			lum := r
			if g > lum {
				lum = g
			}
			if b > lum {
				lum = b
			}
			if lum == 0 {
				continue
			}
			cov := math.Pow(float64(lum)/255.0, 1.35)
			c.BlendPixel(dstX+x, dstY+y, col, cov)
		}
	}
}

func clamp01(v float64) float64 {
	if v < 0 {
		return 0
	}
	if v > 1 {
		return 1
	}
	return v
}

func clampByte(v float64) uint8 {
	if v <= 0 {
		return 0
	}
	if v >= 255 {
		return 255
	}
	return uint8(math.Round(v))
}
