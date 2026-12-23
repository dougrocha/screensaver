package main

import "core:math"
import "core:sys/posix"

import backend "veil:graphics/backend"
import "veil:input"
import "veil:platform"

import "drawing"

// The movement is slow enough to look the same at this rate, which costs less than the display's own.
FRAME_SECONDS :: 1.0 / 30
RETRY_SECONDS :: 0.01

@(private = "file")
stopped: bool
@(private = "file")
system: platform.Platform

// Shows the screensaver in an ordinary window until the window is closed or a signal stops it.
window_run :: proc(config: drawing.Config) -> bool {
	platform.init(&system) or_return
	defer platform.shutdown(&system)

	ctx: backend.Context
	gpu_open(&ctx, {extensions = backend.WAYLAND_INSTANCE_EXTENSIONS[:], wayland_display = system.display}) or_return
	defer backend.context_destroy(&ctx)
	d: drawing.Drawing
	drawing.init(&d, &ctx, config) or_return
	defer drawing.destroy(&d)

	window := platform.window_create(&system, {title = "screensaver", size = {1280, 720}, min_size = {320, 180}})
	if window == nil do return false
	defer platform.window_destroy(window)
	surface := backend.surface_create_wayland(&ctx, system.display, window.surface) or_return
	defer backend.surface_destroy(&ctx, surface)
	swapchain := backend.swapchain_create(
		&ctx,
		surface,
		{
			width = u32(window.client.x),
			height = u32(window.client.y),
			format = drawing.FORMAT,
			present_mode = .Fifo,
			direct = true,
		},
	) or_return
	defer backend.swapchain_destroy(&ctx, &swapchain)
	defer backend.device_wait_idle(&ctx)
	platform.window_show(window, activate = true)

	posix.signal(.SIGINT, stop)
	posix.signal(.SIGTERM, stop)
	start := platform.now()
	next := start
	for !stopped {
		if platform.pump(&system) do break
		for event in window.events {
			if _, closed := event.(input.Close_Event); closed do return true
		}

		now := platform.now()
		if platform.window_can_draw(window) && (window.damaged || now >= next) {
			platform.window_begin_frame(window)
			next = now + FRAME_SECONDS
			width, height := u32(window.client.x), u32(window.client.y)
			if cmd, ok := backend.frame_begin(&ctx, &swapchain, width, height); ok {
				target := backend.frame_backbuffer(&swapchain)
				drawing.render(&d, cmd, target, window.scale, moment(now - start))
				if !platform.window_present(window, backend.frame_end_direct, &ctx, &swapchain, cmd) {
					next = now + RETRY_SECONDS
				}
			} else {
				next = now + RETRY_SECONDS
			}
			free_all(context.temp_allocator)
		}

		// While the compositor hasn't asked for a frame, only it can give us something to do.
		timeout := max(u32)
		if platform.window_can_draw(window) {
			timeout = u32(math.ceil(max(next - platform.now(), 0) * 1000))
		}
		platform.wait(&system, timeout)
	}
	return true
}

@(private = "file")
stop :: proc "c" (_: posix.Signal) {
	stopped = true
	platform.wake(&system)
}
