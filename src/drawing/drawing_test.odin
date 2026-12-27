package drawing

import "core:c/libc"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:testing"

import stbi "vendor:stb/image"

import "veil:draw"
import backend "veil:graphics/backend"
import txt "veil:text"
import "veil:ui"

@(private = "file")
SIZE :: [2]u32{640, 720}

@(test)
pan_never_shows_an_edge :: proc(t: ^testing.T) {
	size := [2]f32{2560, 1440}
	for tenth in 0 ..< 2500 {
		r := pan_rect(size, f64(tenth) / 10)
		testing.expectf(
			t,
			r.x <= 0.01 && r.y <= 0.01 && r.x + r.w >= size.x - 0.01 && r.y + r.h >= size.y - 0.01,
			"at %v s the wallpaper is %v",
			f64(tenth) / 10,
			r,
		)
	}
	testing.expect(t, pan_rect(size, 0) != pan_rect(size, 30), "the wallpaper doesn't move")
}

@(test)
cover_keeps_the_shape_of_the_image :: proc(t: ^testing.T) {
	for image in ([][2]f32{{4000, 1000}, {1000, 4000}}) {
		rect := [2]f32{1600, 900}
		uv := cover_uv(image, rect)
		E :: 0.001
		inside := uv[0] >= -E && uv[1] >= -E && uv[2] <= 1 + E && uv[3] <= 1 + E
		full := abs(uv[2] - uv[0] - 1) < E || abs(uv[3] - uv[1] - 1) < E
		testing.expectf(t, inside && full, "%v doesn't cover: %v", image, uv)
		seen := [2]f32{uv[2] - uv[0], uv[3] - uv[1]} * image
		testing.expectf(t, abs(seen.x / seen.y - rect.x / rect.y) < 0.001, "%v is stretched: %v", image, uv)
	}
}

@(test)
frames_on_the_gpu :: proc(t: ^testing.T) {
	context.logger.lowest_level = .Warning
	dir, err := os.make_directory_temp("", "screensaver-test-*", context.temp_allocator)
	if !testing.expect_value(t, err, nil) do return
	defer os.remove_all(dir)
	image, _ := filepath.join({dir, "grey.png"}, context.temp_allocator)
	GREY :: 200
	grey: [4 * 4 * 3]u8 = GREY
	name := strings.clone_to_cstring(image, context.temp_allocator)
	if !testing.expect(t, stbi.write_png(name, 4, 4, 3, raw_data(grey[:]), 12) != 0) do return

	colors := Colors {
		text    = {255, 255, 255, 255},
		subtext = {200, 200, 200, 255},
		accent  = {255, 128, 0, 255},
	}
	wallpaper := frame(t, {scene = Wallpaper_Path(image), colors = colors}, 0)
	defer delete(wallpaper)
	testing.expect_value(t, wallpaper[0], GREY * (100 - DIM_PERCENT) / 100)
	testing.expect(t, brightest_at_clock(wallpaper) > 240, "no clock over the wallpaper")

	broken, _ := filepath.join({dir, "broken.png"}, context.temp_allocator)
	testing.expect_value(t, os.write_entire_file(broken, "not an image"), nil)
	context.logger.lowest_level = .Error
	plain := frame(t, {scene = Wallpaper_Path(broken), colors = colors}, 0)
	defer delete(plain)
	testing.expect_value(t, plain[0], BACKGROUND.r)
	testing.expect(t, brightest_at_clock(plain) > 240, "no clock over the plain background")

	early := frame(t, {scene = contours(), colors = colors}, 0)
	defer delete(early)
	later := frame(t, {scene = contours(), colors = colors}, 60)
	defer delete(later)
	lit, changed: int
	for i := 0; i < int(SIZE.x * SIZE.y / 4) * 4; i += 4 {
		if early[i] > BACKGROUND.r + 10 do lit += 1
		if abs(int(early[i]) - int(later[i])) > 10 do changed += 1
	}
	testing.expectf(t, lit > 100, "the scene lit %d pixels", lit)
	testing.expectf(t, changed > 100, "the scene changed %d pixels in a minute", changed)
}

@(test)
the_card_covers_the_light :: proc(t: ^testing.T) {
	context.logger.lowest_level = .Warning
	dir, err := os.make_directory_temp("", "screensaver-test-*", context.temp_allocator)
	if !testing.expect_value(t, err, nil) do return
	defer os.remove_all(dir)
	source, _ := filepath.join({dir, "bright.slang"}, context.temp_allocator)
	compiled, _ := filepath.join({dir, "bright.spv"}, context.temp_allocator)
	BRIGHT :: `#include "screensaver.slang"
[shader("fragment")] float4 fragment_main() : SV_Target { return added_light(1.0); }`
	testing.expect_value(t, os.write_entire_file(source, BRIGHT), nil)
	command := make([dynamic]string, context.temp_allocator)
	append(&command, "slangc", source, "-I", #directory + "../../shaders", "-o", compiled)
	append(&command, ..strings.fields(#load("../../shaders/slangc_flags", string), context.temp_allocator))
	state, _, stderr, run_err := os.process_exec({command = command[:]}, context.temp_allocator)
	if !testing.expectf(t, run_err == nil && state.exit_code == 0, "slangc: %v %s", run_err, stderr) do return
	bytes, read_err := os.read_entire_file(compiled, context.temp_allocator)
	if !testing.expect_value(t, read_err, nil) do return
	code := make(Shader_Code, len(bytes) / size_of(u32), context.temp_allocator)
	mem.copy(raw_data(code), raw_data(bytes), len(bytes))

	colors := Colors {
		text    = {255, 255, 255, 255},
		surface = {40, 30, 20, 255},
	}
	config := Config {
		scene  = code,
		colors = colors,
	}
	pixels := frame(t, config, 0, card_create(colors))
	defer delete(pixels)
	testing.expect_value(t, pixels[0], 255)
	covered: int
	for i := 0; i < len(pixels); i += 4 {
		if abs(int(pixels[i]) - 126) <= 1 && abs(int(pixels[i + 1]) - 120) <= 1 && abs(int(pixels[i + 2]) - 114) <= 1 do covered += 1
	}
	testing.expectf(t, covered > FIELD_WIDTH * FIELD_HEIGHT / 2, "%d pixels show the light through the field", covered)
}

@(test)
the_clock_stays_on_a_low_screen :: proc(t: ^testing.T) {
	TIME_HEIGHT, DATE_HEIGHT :: 127, 23
	c: ui.Context
	ui.init(&c, nil)
	defer ui.destroy(&c)
	c.measure.measure = proc(_: rawptr, _: string, p: txt.Params, _: []txt.Span) -> ui.Vec2 {
		return {400, TIME_HEIGHT if p.style.size_dip == TIME_STYLE.size else DATE_HEIGHT}
	}
	list: draw.List
	defer draw.list_destroy(&list)
	theme: ui.Theme
	for screen in ([][2]f32{{1440, 443}, {554, 0}, {480, 0}}) {
		ui.begin(&c, {size = {2560, screen[0]}, scale = 1, theme = &theme}, &list)
		clock, _ := view(&c, {}, {local = {tm_mday = 1}}, {}, nil)
		ui.end(&c)
		testing.expect_value(t, clock.rect, draw.Rect{1080, screen[1], 400, TIME_HEIGHT + TIME_TO_DATE + DATE_HEIGHT})
	}
}

@(test)
the_time_has_12_hours :: proc(t: ^testing.T) {
	Case :: struct {
		hour, minute: i32,
		text:         string,
	}
	cases := []Case{{0, 0, "12:00 AM"}, {1, 5, "1:05 AM"}, {12, 0, "12:00 PM"}, {13, 5, "1:05 PM"}, {23, 59, "11:59 PM"}}
	for c in cases do testing.expect_value(t, time_text({tm_hour = c.hour, tm_min = c.minute}), c.text)
}

@(private = "file")
frame :: proc(t: ^testing.T, config: Config, seconds: f64, card: Maybe(Password_Card) = nil) -> []u8 {
	ctx: backend.Context
	d: Drawing
	loader, loaded := backend.vulkan_loader_linux()
	opened :=
		loaded &&
		backend.instance_init(&ctx, {app_name = "test", loader = loader}) &&
		backend.device_init(&ctx, {profile = .UI}) &&
		init(&d, &ctx, config)
	if !testing.expect(t, opened, "no drawing on this GPU") do return make([]u8, int(SIZE.x * SIZE.y) * 4)
	defer backend.context_destroy(&ctx)
	defer destroy(&d)
	target := backend.render_target_create(&ctx, {SIZE.x, SIZE.y, 1}, FORMAT, {.ColorAttachment, .TransferSrc})
	defer backend.image_destroy(&ctx, target)
	cmd := backend.frame_begin_offscreen(&ctx)
	render(&d, cmd, target, 1, {seconds = seconds, local = libc.tm{tm_hour = 12, tm_mday = 1}}, card)
	backend.frame_end_offscreen(&ctx, cmd)
	return backend.image_read_rgba8(&ctx, target)
}

@(private = "file")
brightest_at_clock :: proc(pixels: []u8) -> (brightest: u8) {
	middle := SIZE.y / 2 - CLOCK_ABOVE_CENTER
	for y in middle - 60 ..< middle + 60 {
		for x in SIZE.x / 3 ..< 2 * SIZE.x / 3 {
			brightest = max(brightest, pixels[(y * SIZE.x + x) * 4])
		}
	}
	return
}
