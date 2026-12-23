// Draws one frame of the screensaver into an image: the wallpaper, and the clock over it. The image gives
// the size; the caller gives the scale and the time. Nothing here knows about windows.
package drawing

import "core:c/libc"

import "veil:draw"
import backend "veil:graphics/backend"
import txt "veil:text"

FORMAT :: backend.Format.Bgra8_Unorm

@(private)
BACKGROUND :: draw.Color{0x0A, 0x0A, 0x0A, 0xFF}

// The shell's palette.
Colors :: struct {
	text, subtext, accent: draw.Color,
}

Config :: struct {
	wallpaper: string, // a path; empty or unreadable leaves the background plain
	colors:    Colors,
}

Moment :: struct {
	seconds: f64, // since the screensaver started; drives all movement
	local:   libc.tm, // what the clock shows
}

// Must not move after init: the renderer points at the text system.
Drawing :: struct {
	ctx:       ^backend.Context,
	renderer:  draw.Renderer,
	text:      txt.System,
	list:      draw.List,
	colors:    Colors,
	wallpaper: Wallpaper,
}

init :: proc(d: ^Drawing, ctx: ^backend.Context, config: Config) -> bool {
	d.ctx = ctx
	d.colors = config.colors
	txt.linux_system_init(&d.text, .Grayscale) or_return
	draw.renderer_init(&d.renderer, {ctx = ctx, text = &d.text, target_format = FORMAT}) or_return
	d.wallpaper = wallpaper_load(d, config.wallpaper)
	return true
}

destroy :: proc(d: ^Drawing) {
	backend.device_wait_idle(d.ctx)
	draw.texture_destroy(&d.renderer, d.wallpaper.texture)
	draw.list_destroy(&d.list)
	draw.renderer_destroy(&d.renderer)
	txt.system_destroy(&d.text)
}

// Records the frame into cmd. target is a FORMAT color attachment.
render :: proc(d: ^Drawing, cmd: backend.CommandBuffer, target: backend.Image, scale: f32, now: Moment) {
	extent := backend.image_desc(d.ctx, target).extent
	size := [2]f32{f32(extent.width), f32(extent.height)}
	draw.list_reset(&d.list, {0, 0, size.x, size.y})
	wallpaper_draw(&d.list, d.wallpaper, size, now.seconds)
	clock_draw(d, size / 2, scale, now.local)
	draw.render(&d.renderer, cmd, target, &d.list, BACKGROUND, txt.FREETYPE_GAMMA)
}
