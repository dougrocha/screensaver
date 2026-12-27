package drawing

import "core:c/libc"
import "core:log"
import "core:math"

import "veil:draw"
import backend "veil:graphics/backend"
import txt "veil:text"

FORMAT :: backend.Format.Bgra8_Unorm

@(private)
BACKGROUND :: draw.Color{0x0A, 0x0A, 0x0A, 0xFF}

Colors :: struct {
	text, subtext, accent, surface, danger: draw.Color,
}

Wallpaper_Path :: distinct string
Shader_Code :: distinct []u32

Scene_Source :: union #no_nil {
	Wallpaper_Path,
	Shader_Code,
}

Config :: struct {
	scene:  Scene_Source,
	colors: Colors,
}

Moment :: struct {
	seconds: f64,
	local:   libc.tm,
}

@(private)
Scene :: union {
	Wallpaper,
	Shader_Scene,
}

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
	txt.linux_system_init(&d.text, .Grayscale, ui_font = FONT) or_return
	fonts_open(d)
	draw.renderer_init(&d.renderer, {ctx = ctx, text = &d.text, target_format = FORMAT}) or_return
	switch source in config.scene {
	case Wallpaper_Path:
		d.scene = wallpaper_load(d, string(source))
	case Shader_Code:
		d.scene = shader_scene_create(ctx, source)
	}
	return true
}

// Veil opens a font when it is first used. A slow or missing one must show before the session is locked.
@(private = "file")
fonts_open :: proc(d: ^Drawing) {
	for style in ([]txt.Style{TIME_STYLE, DATE_STYLE, FIELD_STYLE, MESSAGE_STYLE}) {
		if txt.layout(&d.text, "Password " + DOT, {style = style, scale = 1}).size.x > 0 do continue
		log.warn("no font works, so there is no text")
		return
	}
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

render :: proc(
	d: ^Drawing,
	cmd: backend.CommandBuffer,
	target: backend.Image,
	scale: f32,
	now: Moment,
	card: Maybe(Password_Card) = nil,
) {
	extent := backend.image_desc(d.ctx, target).extent
	size := [2]f32{f32(extent.width), f32(extent.height)}
	center := size / 2 - {0, CLOCK_ABOVE_CENTER * scale}
	draw.list_reset(&d.list, {0, 0, size.x, size.y})

	switch s in d.scene {
	case Wallpaper:
		wallpaper_draw(&d.list, s, size, now.seconds)
	case Shader_Scene:
		center += burn_in_drift(now.seconds) * scale
	}
	keep_dark := clock_draw(d, center, scale, now.local)
	if c, shown := card.?; shown {
		keep_dark.h = card_draw(d, c, keep_dark, scale, now.seconds) - keep_dark.y
	}

	clear: Maybe(draw.Color) = BACKGROUND
	if s, ok := d.scene.(Shader_Scene); ok {
		shader_scene_draw(s, cmd, target, size, keep_dark, scale, now.seconds, d.colors.accent)
		clear = nil
	}
	draw.render(&d.renderer, cmd, target, &d.list, clear, txt.FREETYPE_GAMMA)
}

@(private = "file")
burn_in_drift :: proc(seconds: f64) -> [2]f32 {
	turn := seconds * math.TAU
	return {f32(math.sin(turn / 240)) * 24, f32(math.sin(turn / 170)) * 16}
}
