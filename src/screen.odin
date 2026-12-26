package main

import "core:math"

import backend "veil:graphics/backend"
import "veil:input"
import "veil:platform"

import "drawing"

@(private = "file")
FRAME_SECONDS :: 1.0 / 30
RETRY_SECONDS :: 0.01
@(private = "file")
UNCOVERED_OUTPUT_RETRY_MS :: 100

Screen :: struct {
	output:       u32,
	window:       ^platform.Window,
	surface:      backend.Surface,
	swapchain:    backend.Swapchain,
	pointer:      Pointer,
	events_seen:  int,
	next_draw_at: f64,
}

system: platform.Platform

display_open :: proc(ctx: ^backend.Context, d: ^drawing.Drawing, config: drawing.Config) -> (problem: string) {
	if !platform.init(&system) do return "cannot connect to a Wayland compositor"
	instance := backend.InstanceDesc {
		extensions      = backend.WAYLAND_INSTANCE_EXTENSIONS[:],
		wayland_display = system.display,
	}
	if !gpu_open(ctx, instance) do return "cannot use a Vulkan GPU"
	if !drawing.init(d, ctx, config) do return "cannot set up drawing"
	return
}

display_close :: proc(ctx: ^backend.Context, d: ^drawing.Drawing, screens: ^[dynamic]Screen) {
	for &s in screens do screen_close(ctx, &s)
	delete(screens^)
	drawing.destroy(d)
	backend.context_destroy(ctx)
	platform.shutdown(&system)
}

output_covered :: proc(screens: []Screen, id: u32) -> bool {
	for s in screens {
		if s.output == id do return true
	}
	return false
}

events_take_unseen :: proc(s: ^Screen) -> []input.Event {
	events := s.window.events[:]
	from := s.events_seen
	if from > 0 {
		_, last_seen_may_have_moved_on := events[from - 1].(input.Mouse_Move)
		if last_seen_may_have_moved_on do from -= 1
	}
	s.events_seen = len(events)
	return events[from:]
}

screen_connect_gpu :: proc(ctx: ^backend.Context, s: ^Screen) -> (problem: string) {
	ok: bool
	if s.surface == {} {
		s.surface, ok = backend.surface_create_wayland(ctx, system.display, s.window.surface)
		if !ok do return "cannot create a Vulkan surface"
	}
	if len(s.swapchain.images) == 0 {
		desc := backend.SwapchainDesc {
			width        = u32(s.window.client.x),
			height       = u32(s.window.client.y),
			format       = drawing.FORMAT,
			present_mode = .Fifo,
			direct       = true,
		}
		s.swapchain, ok = backend.swapchain_create(ctx, s.surface, desc)
		if !ok do return "cannot create a swapchain"
	}
	return
}

screen_wants_frame :: proc(s: Screen, now: f64) -> bool {
	return platform.window_can_draw(s.window) && (s.window.damaged || now >= s.next_draw_at)
}

screen_draw :: proc(
	ctx: ^backend.Context,
	s: ^Screen,
	d: ^drawing.Drawing,
	now: f64,
	at: drawing.Moment,
	card: Maybe(drawing.Password_Card) = nil,
) -> (
	drawn: bool,
) {
	w := s.window
	platform.window_begin_frame(w)
	s.events_seen = 0
	s.next_draw_at = next_shared_beat(now)
	cmd := backend.frame_begin(ctx, &s.swapchain, u32(w.client.x), u32(w.client.y)) or_return
	drawing.render(d, cmd, backend.frame_backbuffer(&s.swapchain), w.scale, at, card)
	return platform.window_present(w, backend.frame_end_direct, ctx, &s.swapchain, cmd)
}

screens_wait :: proc(screens: []Screen, at_most_ms := max(u32)) {
	timeout := at_most_ms
	now := platform.now()
	for s in screens {
		if !platform.window_can_draw(s.window) do continue
		timeout = min(timeout, milliseconds_until(s.next_draw_at, now))
	}
	for o in system.outputs {
		if !output_covered(screens, o.id) do timeout = min(timeout, UNCOVERED_OUTPUT_RETRY_MS)
	}
	platform.wait(&system, timeout)
}

milliseconds_until :: proc(at, now: f64) -> u32 {
	return u32(math.ceil(max(at - now, 0) * 1000))
}

screen_close :: proc(ctx: ^backend.Context, s: ^Screen) {
	backend.device_wait_idle(ctx)
	if len(s.swapchain.images) > 0 do backend.swapchain_destroy(ctx, &s.swapchain)
	backend.surface_destroy(ctx, s.surface)
	platform.window_destroy(s.window)
}

@(private = "file")
next_shared_beat :: proc(now: f64) -> f64 {
	return (math.floor(now / FRAME_SECONDS) + 1) * FRAME_SECONDS
}
