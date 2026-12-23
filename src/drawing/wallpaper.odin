package drawing

import "core:log"
import "core:math"
import "core:os"

import stbi "vendor:stb/image"

import "veil:draw"
import backend "veil:graphics/backend"
import txt "veil:text"

// From quickshell's screensaver: the wallpaper is larger than the screen and pans from one corner to
// the other and back.
@(private)
ZOOM :: 1.12
@(private)
PAN_SECONDS :: 60
@(private = "file")
DIM :: draw.Color{0, 0, 0, 89} // 35%

// Past this a GPU may refuse the image.
@(private = "file")
MAX_SIDE :: 16384

// The zero value draws nothing, which leaves the background plain.
@(private)
Wallpaper :: struct {
	texture: draw.Texture,
	size:    [2]f32,
}

// Every way this fails is logged and gives the zero Wallpaper.
@(private)
wallpaper_load :: proc(d: ^Drawing, path: string) -> Wallpaper {
	if path == "" {
		log.warn("no wallpaper is set")
		return {}
	}
	file, err := os.read_entire_file(path, context.allocator)
	if err != nil {
		log.warnf("cannot read the wallpaper %s: %v", path, err)
		return {}
	}
	defer delete(file)

	width, height, channels: i32
	length := i32(min(len(file), int(max(i32))))
	if stbi.info_from_memory(raw_data(file), length, &width, &height, &channels) == 0 {
		log.warnf("cannot decode the wallpaper %s: %s", path, stbi.failure_reason())
		return {}
	}
	if width > MAX_SIDE || height > MAX_SIDE {
		log.warnf("the wallpaper %s is %dx%d, more than %d a side", path, width, height, MAX_SIDE)
		return {}
	}
	decoded := stbi.load_from_memory(raw_data(file), length, &width, &height, &channels, 4)
	if decoded == nil {
		log.warnf("cannot decode the wallpaper %s: %s", path, stbi.failure_reason())
		return {}
	}

	flatten(decoded[:int(width) * int(height) * 4])

	w, h := u32(width), u32(height)
	mips := draw.mip_count(w, h)
	texture, ok := draw.texture_create(&d.renderer, {w, h, mips})
	if !ok {
		stbi.image_free(decoded)
		return {}
	}
	// Mips, so that a wallpaper much larger than the screen doesn't shimmer as it pans.
	level := decoded[:int(w) * int(h) * 4]
	release := proc(data: []u8) {stbi.image_free(raw_data(data))}
	for mip in 0 ..< mips {
		next: []u8
		if mip + 1 < mips do next = halve(level, int(w), int(h))
		draw.texture_write(&d.renderer, texture, {data = level, width = w, height = h, mip = mip, release = release})
		level = next
		release = proc(data: []u8) {delete(data)}
		w, h = max(w / 2, 1), max(h / 2, 1)
	}
	upload(d, texture)
	return {texture, {f32(width), f32(height)}}
}

// Puts an image with transparency over black, as quickshell's black window shows it. The renderer
// would otherwise read straight alpha as premultiplied.
@(private = "file")
flatten :: proc(pixels: []u8) {
	for i := 0; i < len(pixels); i += 4 {
		alpha := int(pixels[i + 3])
		if alpha == 255 do continue
		for c in 0 ..< 3 do pixels[i + c] = u8((int(pixels[i + c]) * alpha + 127) / 255)
		pixels[i + 3] = 255
	}
}

// The next mip of an RGBA image: each texel is the mean of a 2x2 block.
@(private = "file")
halve :: proc(src: []u8, width, height: int) -> []u8 {
	w, h := max(width / 2, 1), max(height / 2, 1)
	out := make([]u8, w * h * 4)
	for y in 0 ..< h {
		top := min(2 * y, height - 1) * width
		bottom := min(2 * y + 1, height - 1) * width
		for x in 0 ..< w {
			left, right := min(2 * x, width - 1), min(2 * x + 1, width - 1)
			for c in 0 ..< 4 {
				sum := int(src[(top + left) * 4 + c]) + int(src[(top + right) * 4 + c])
				sum += int(src[(bottom + left) * 4 + c]) + int(src[(bottom + right) * 4 + c])
				out[(y * w + x) * 4 + c] = u8((sum + 2) / 4)
			}
		}
	}
	return out
}

// The renderer copies a limited amount each frame. Spend frames on a scrap target until the whole
// image is there, so that the first frame anyone sees is complete.
@(private = "file")
upload :: proc(d: ^Drawing, texture: draw.Texture) {
	scrap := backend.render_target_create(d.ctx, {1, 1, 1}, FORMAT, {.ColorAttachment})
	defer backend.image_destroy(d.ctx, scrap)
	draw.list_reset(&d.list, {0, 0, 1, 1})
	for !draw.texture_ready(&d.renderer, texture) {
		cmd := backend.frame_begin_offscreen(d.ctx)
		draw.render(&d.renderer, cmd, scrap, &d.list, BACKGROUND, txt.FREETYPE_GAMMA)
		backend.frame_end_offscreen(d.ctx, cmd)
	}
}

// Where the wallpaper is at a time, on a target of this size. It always covers the target.
@(private)
pan_rect :: proc(size: [2]f32, seconds: f64) -> draw.Rect {
	zoomed := size * ZOOM
	reach := (zoomed - size) / 2

	legs := max(seconds, 0) / PAN_SECONDS
	t := f32(legs - math.floor(legs))
	eased := 2 * t * t if t < 0.5 else 1 - 2 * (1 - t) * (1 - t)
	// Every other leg goes back.
	if int(legs) % 2 == 1 do eased = 1 - eased

	offset := [2]f32{math.lerp(-reach.x, reach.x, eased), math.lerp(reach.y, -reach.y, eased)}
	at := offset - reach
	return {at.x, at.y, zoomed.x, zoomed.y}
}

// The part of the image that fills a rect of this shape, centred: x0, y0, x1, y1 in texture space.
@(private)
cover_uv :: proc(image, rect: [2]f32) -> [4]f32 {
	scale := max(rect.x / image.x, rect.y / image.y)
	seen := rect / (image * scale)
	low := (1 - seen) / 2
	return {low.x, low.y, low.x + seen.x, low.y + seen.y}
}

@(private)
wallpaper_draw :: proc(l: ^draw.List, w: Wallpaper, size: [2]f32, seconds: f64) {
	if w.texture == {} do return
	rect := pan_rect(size, seconds)
	draw.image(l, rect, w.texture, cover_uv(w.size, {rect.w, rect.h}))
	draw.rect(l, {0, 0, size.x, size.y}, DIM)
}
