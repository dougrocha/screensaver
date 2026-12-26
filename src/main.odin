package main

import "core:c/libc"
import "core:flags"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strconv"
import "core:strings"

import backend "veil:graphics/backend"

import "drawing"

Options :: struct {
	scene: string `usage:"image, contours, NAME for NAME.slang in the config folder, or the path of a .slang file"`,
	image: string `usage:"the picture for the image scene"`,
	lock:  bool `usage:"lock the session until your password is typed"`,
	shot:  string `usage:"save one frame to this PNG instead of covering the screens"`,
	at:    f64 `usage:"with -shot: seconds since the start"`,
	size:  string `usage:"with -shot: WIDTHxHEIGHT in pixels, 2560x1440 by default"`,
	scale: f32 `usage:"with -shot: pixels per logical pixel, 1 by default"`,
}

main :: proc() {
	context.logger = log.create_console_logger(.Warning)
	options := Options {
		size  = "2560x1440",
		scale = 1,
	}
	flags.parse_or_exit(&options, os.args, .Odin)

	if options.lock && options.shot != "" do usage_error("-lock and -shot don't go together")
	if !options.lock && options.shot == "" do stop_on_signals()

	dir := config_dir()
	settings := settings_read(dir)
	if options.scene != "" do settings.scene = options.scene
	if options.image != "" do settings.image = options.image
	config := drawing.Config {
		colors = settings.colors,
	}
	switch settings.scene {
	case "image":
		config.scene = drawing.Wallpaper_Path(expand_home(settings.image))
	case "contours":
		config.scene = drawing.contours()
	case:
		path := scene_shader_path(settings.scene, dir)
		code, problem := shader_compile(path)
		if stopped do return
		if problem != "" do fail("screensaver: %s: %s", path, problem)
		config.scene = code
	}

	if options.lock {
		if problem := lock_run(config); problem != "" do fail("screensaver: %s", problem)
		return
	}
	if options.shot == "" {
		if already_running() {
			fmt.eprintln("screensaver: already running")
			return
		}
		if problem := overlays_run(config); problem != "" do fail("screensaver: %s", problem)
		return
	}
	size, ok := size_parse(options.size)
	if !ok do usage_error("-size wants WIDTHxHEIGHT, not %q", options.size)
	if !(options.scale > 0) do usage_error("-scale must be above 0")
	if !shot_save(config, options.shot, size, options.scale, moment(options.at)) {
		fail("could not save %s", options.shot)
	}
}

moment :: proc(seconds: f64) -> drawing.Moment {
	now := libc.time(nil)
	return {seconds = seconds, local = libc.localtime(&now)^}
}

gpu_open :: proc(ctx: ^backend.Context, instance: backend.InstanceDesc) -> bool {
	instance := instance
	instance.app_name = "screensaver"
	instance.loader = backend.vulkan_loader_linux() or_return
	backend.instance_init(ctx, instance) or_return
	return backend.device_init(ctx, {profile = .UI, prefer = .Low_Power})
}

@(private = "file")
size_parse :: proc(str: string) -> (size: [2]u32, ok: bool) {
	width, _, height := strings.partition(str, "x")
	w := strconv.parse_uint(width, 10) or_return
	h := strconv.parse_uint(height, 10) or_return
	if w == 0 || h == 0 || w > 16384 || h > 16384 do return
	return {u32(w), u32(h)}, true
}

@(private = "file")
usage_error :: proc(format: string, args: ..any) -> ! {
	fmt.eprintfln(format, ..args)
	os.exit(2)
}

@(private = "file")
fail :: proc(format: string, args: ..any) -> ! {
	fmt.eprintfln(format, ..args)
	os.exit(1)
}
