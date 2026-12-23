package main

import "core:strings"

import stbi "vendor:stb/image"

import backend "veil:graphics/backend"

import "drawing"

// Draws one frame off-screen and saves it as a PNG. Needs a GPU, and no compositor.
shot_save :: proc(config: drawing.Config, path: string, size: [2]u32, scale: f32, now: drawing.Moment) -> bool {
	ctx: backend.Context
	gpu_open(&ctx, {}) or_return
	defer backend.context_destroy(&ctx)
	d: drawing.Drawing
	drawing.init(&d, &ctx, config) or_return
	defer drawing.destroy(&d)

	target := backend.render_target_create(&ctx, {size.x, size.y, 1}, drawing.FORMAT, {.ColorAttachment, .TransferSrc})
	defer backend.image_destroy(&ctx, target)
	cmd := backend.frame_begin_offscreen(&ctx)
	drawing.render(&d, cmd, target, scale, now)
	backend.frame_end_offscreen(&ctx, cmd)

	pixels := backend.image_read_rgba8(&ctx, target)
	defer delete(pixels)
	file := strings.clone_to_cstring(path, context.temp_allocator)
	width, height := i32(size.x), i32(size.y)
	return stbi.write_png(file, width, height, 4, raw_data(pixels), width * 4) != 0
}
