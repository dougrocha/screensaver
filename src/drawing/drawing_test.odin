package drawing

import "core:c/libc"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:testing"

import stbi "vendor:stb/image"

import backend "veil:graphics/backend"

@(private = "file")
SIZE :: [2]u32{640, 360}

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
		seen := [2]f32{uv[2] - uv[0], uv[3] - uv[1]} * image
		testing.expectf(t, abs(seen.x / seen.y - rect.x / rect.y) < 0.001, "%v is stretched: %v", image, uv)
	}
}

// Draws on this computer's GPU. A validation error is logged as an error, which fails the test.
@(test)
frames_on_the_gpu :: proc(t: ^testing.T) {
	context.logger.lowest_level = .Warning
	dir, err := os.make_directory_temp("", "screensaver-test-*", context.temp_allocator)
	if !testing.expect_value(t, err, nil) do return
	defer os.remove_all(dir)
	image, _ := filepath.join({dir, "grey.png"}, context.temp_allocator)
	grey: [4 * 4 * 3]u8 = 200
	name := strings.clone_to_cstring(image, context.temp_allocator)
	if !testing.expect(t, stbi.write_png(name, 4, 4, 3, raw_data(grey[:]), 12) != 0) do return

	colors := Colors{{255, 255, 255, 255}, {200, 200, 200, 255}, {255, 128, 0, 255}}
	wallpaper := frame(t, {wallpaper = image, colors = colors}, 0)
	defer delete(wallpaper)
	testing.expect_value(t, wallpaper[0], 130) // 200 under a 35% dim
	testing.expect(t, brightest_in_middle(wallpaper) > 240, "no clock over the wallpaper")

	// An image that can't be read leaves a dark background, with the clock.
	broken, _ := filepath.join({dir, "broken.png"}, context.temp_allocator)
	testing.expect_value(t, os.write_entire_file(broken, "not an image"), nil)
	context.logger.lowest_level = .Error // the warning is expected
	plain := frame(t, {wallpaper = broken, colors = colors}, 0)
	defer delete(plain)
	testing.expect_value(t, plain[0], BACKGROUND.r)
	testing.expect(t, brightest_in_middle(plain) > 240, "no clock over the plain background")

	early := frame(t, {scene = .Contours, colors = colors}, 0)
	defer delete(early)
	later := frame(t, {scene = .Contours, colors = colors}, 60)
	defer delete(later)
	lit, changed: int
	// Away from the clock.
	for i := 0; i < int(SIZE.x * SIZE.y / 4) * 4; i += 4 {
		if early[i] > BACKGROUND.r + 10 do lit += 1
		if abs(int(early[i]) - int(later[i])) > 10 do changed += 1
	}
	testing.expectf(t, lit > 100, "the scene lit %d pixels", lit)
	testing.expectf(t, changed > 100, "the scene changed %d pixels in a minute", changed)
}

@(private = "file")
frame :: proc(t: ^testing.T, config: Config, seconds: f64) -> []u8 {
	// A context each: the renderer can be made only once on one.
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
	render(&d, cmd, target, 1, {seconds = seconds, local = libc.tm{tm_hour = 12, tm_mday = 1}})
	backend.frame_end_offscreen(&ctx, cmd)
	return backend.image_read_rgba8(&ctx, target)
}

@(private = "file")
brightest_in_middle :: proc(pixels: []u8) -> (brightest: u8) {
	for y in SIZE.y / 3 ..< 2 * SIZE.y / 3 {
		for x in SIZE.x / 3 ..< 2 * SIZE.x / 3 {
			brightest = max(brightest, pixels[(y * SIZE.x + x) * 4])
		}
	}
	return
}
