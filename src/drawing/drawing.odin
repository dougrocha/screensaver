// Draws one frame of the screensaver into an image: a scene, and the clock over it. The image gives
// the size; the caller gives the scale and the time. Nothing here knows about windows.
package drawing

import "core:c/libc"
import "core:math"

import "veil:draw"
import backend "veil:graphics/backend"
import txt "veil:text"

FORMAT :: backend.Format.Bgra8_Unorm

@(private)
BACKGROUND :: draw.Color{0x0A, 0x0A, 0x0A, 0xFF}

Scene_Kind :: enum {
	Wallpaper,
	Shader,
}

// The shell's palette.
Colors :: struct {
	text, subtext, accent: draw.Color,
}

Config :: struct {
	scene:     Scene_Kind,
	wallpaper: string, // a path; empty or unreadable leaves the background plain
	shader:    []u32, // SPIR-V for .Shader; empty is the contours
	colors:    Colors,
}

Moment :: struct {
	seconds: f64, // since the screensaver started; drives all movement
	local:   libc.tm, // what the clock shows
}

// A scene is a wallpaper, drawn as part of the list, or a fragment shader that adds its light to
// the finished frame.
@(private)
Scene :: union {
	Wallpaper,
	Shader_Scene,
}

// Must not move after init: the renderer points at the text system.
Drawing :: struct {
	ctx:      ^backend.Context,
	renderer: draw.Renderer,
	text:     txt.System,
	list:     draw.List,
	colors:   Colors,
	scene:    Scene,
}

init :: proc(d: ^Drawing, ctx: ^backend.Context, config: Config) -> bool {
	d.ctx = ctx
	d.colors = config.colors
	txt.linux_system_init(&d.text, .Grayscale) or_return
	draw.renderer_init(&d.renderer, {ctx = ctx, text = &d.text, target_format = FORMAT}) or_return
	switch config.scene {
	case .Wallpaper:
		d.scene = wallpaper_load(d, config.wallpaper)
	case .Shader:
		d.scene = shader_scene_create(ctx, config.shader if len(config.shader) > 0 else CONTOURS_SPV)
	}
	return true
}

destroy :: proc(d: ^Drawing) {
	backend.device_wait_idle(d.ctx)
	switch s in d.scene {
	case Wallpaper:
		draw.texture_destroy(&d.renderer, s.texture)
	case Shader_Scene:
		shader_scene_destroy(d.ctx, s)
	}
	draw.list_destroy(&d.list)
	draw.renderer_destroy(&d.renderer)
	txt.system_destroy(&d.text)
}

// Records the frame into cmd. target is a FORMAT color attachment.
render :: proc(d: ^Drawing, cmd: backend.CommandBuffer, target: backend.Image, scale: f32, now: Moment) {
	extent := backend.image_desc(d.ctx, target).extent
	size := [2]f32{f32(extent.width), f32(extent.height)}
	center := size / 2
	draw.list_reset(&d.list, {0, 0, size.x, size.y})

	switch s in d.scene {
	case Wallpaper:
		wallpaper_draw(&d.list, s, size, now.seconds)
	case Shader_Scene:
		// A bright clock that never moves would be the one thing burning into the screen.
		turn := now.seconds * math.TAU
		center += {f32(math.sin(turn / 240)) * 24, f32(math.sin(turn / 170)) * 16} * scale
	}
	clock := clock_draw(d, center, scale, now.local)

	draw.render(&d.renderer, cmd, target, &d.list, BACKGROUND, txt.FREETYPE_GAMMA)
	if s, ok := d.scene.(Shader_Scene); ok {
		shader_scene_draw(s, cmd, target, size, clock, scale, now.seconds, d.colors.accent)
	}
}
