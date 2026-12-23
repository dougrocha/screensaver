package drawing

import "core:slice"

import "veil:draw"
import backend "veil:graphics/backend"

@(private = "file")
CONTOURS_SPV :: #load("contours.spv", []u32)

// A full-screen fragment shader. It returns light to add, with alpha 0.
@(private)
Shader_Scene :: struct {
	shader:   backend.Shader,
	pipeline: backend.Pipeline,
}

// What shaders/contours.slang reads.
@(private = "file")
Push :: struct {
	resolution: [2]f32,
	clock:      [2]f32,
	quiet:      [2]f32,
	time:       f32,
	line_width: f32,
	color:      [4]f32,
}

@(private)
contours_create :: proc(ctx: ^backend.Context) -> Shader_Scene {
	code := CONTOURS_SPV
	shader := backend.shader_create(
		ctx,
		{code = slice.to_bytes(code), entry_points = {{"vertex_main", .Vertex}, {"fragment_main", .Fragment}}},
	)
	attachments := backend.AttachmentLayout {
		color_count = 1,
		samples     = 1,
	}
	attachments.color[0] = FORMAT
	pipeline := backend.pipeline_create(
		ctx,
		{attachments = attachments, cull = .None, blend = .Premultiplied},
		{{shader, "vertex_main"}, {shader, "fragment_main"}},
	)
	return {shader, pipeline}
}

@(private)
shader_scene_destroy :: proc(ctx: ^backend.Context, s: Shader_Scene) {
	backend.pipeline_destroy(ctx, s.pipeline)
	backend.shader_destroy(ctx, s.shader)
}

// After draw.render, which clears the target: the scene can only add to what is there.
@(private)
shader_scene_draw :: proc(
	s: Shader_Scene,
	cmd: backend.CommandBuffer,
	target: backend.Image,
	size: [2]f32,
	clock: draw.Rect,
	scale: f32,
	seconds: f64,
	color: draw.Color,
) {
	push := Push {
		resolution = size,
		clock      = {clock.x + clock.w / 2, clock.y + clock.h / 2},
		quiet      = {clock.w, clock.h},
		time       = f32(seconds),
		line_width = 1.3 * scale,
		color      = {f32(color.r), f32(color.g), f32(color.b), f32(color.a)} / 255,
	}
	backend.image_barrier(cmd, target, .Color_Write, backend.ImageAspectFlags{.Color})
	pass := backend.begin_render_pass(cmd, {color = {image = target}, load_op = .Load})
	backend.pipeline_bind(pass, s.pipeline)
	backend.pipeline_push(pass, &push)
	backend.cmd_draw(pass)
	backend.end_render_pass(pass)
}
