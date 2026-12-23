package main

import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:sys/linux"
import "core:sys/posix"

import backend "veil:graphics/backend"
import "veil:input"
import "veil:platform"

import "drawing"

@(private = "file")
FRAME_SECONDS :: 1.0 / 30
@(private = "file")
RETRY_SECONDS :: 0.01
@(private = "file")
UNCOVERED_OUTPUT_RETRY_MS :: 100

@(private = "file")
Screen :: struct {
	output:       u32,
	window:       ^platform.Window,
	surface:      backend.Surface,
	swapchain:    backend.Swapchain,
	pointer:      Pointer,
	events_seen:  int,
	next_draw_at: f64,
}

stopped: bool
@(private = "file")
system: platform.Platform

already_running :: proc() -> bool {
	display := os.get_env("WAYLAND_DISPLAY", context.temp_allocator)
	if display == "" do display = "wayland-0"
	path := fmt.ctprintf(
		"%s/screensaver-%s.lock",
		os.get_env("XDG_RUNTIME_DIR", context.temp_allocator),
		filepath.base(display),
	)
	fd, err := linux.open(path, {.CREAT, .RDWR, .CLOEXEC}, {.IRUSR, .IWUSR})
	if err != .NONE do return false
	// Never closed: the lock lasts as long as this process.
	return linux.flock(fd, {.EX, .NB}) == .EAGAIN
}

stop_on_signals :: proc() {
	posix.signal(.SIGINT, stop)
	posix.signal(.SIGTERM, stop)
}

overlays_run :: proc(config: drawing.Config) -> (problem: string) {
	if !platform.init(&system) do return "cannot connect to a Wayland compositor"
	defer platform.shutdown(&system)

	ctx: backend.Context
	instance := backend.InstanceDesc {
		extensions      = backend.WAYLAND_INSTANCE_EXTENSIONS[:],
		wayland_display = system.display,
	}
	if !gpu_open(&ctx, instance) do return "cannot use a Vulkan GPU"
	defer backend.context_destroy(&ctx)

	d: drawing.Drawing
	if !drawing.init(&d, &ctx, config) do return "cannot set up drawing"
	defer drawing.destroy(&d)

	screens: [dynamic]Screen
	defer screens_destroy(&ctx, &screens)

	start := platform.now()
	for !stopped {
		if platform.pump(&system) do return "lost the connection to the compositor"
		if problem = screens_match_outputs(&ctx, &screens); problem != "" do return

		now := platform.now()
		for &s in screens {
			if screen_woken(&s, now) do return
		}
		at := moment(now - start)
		for &s in screens do screen_draw(&ctx, &s, &d, now, at)
		free_all(context.temp_allocator)

		timeout := max(u32)
		now = platform.now()
		for s in screens {
			if !platform.window_can_draw(s.window) do continue
			timeout = min(timeout, u32(math.ceil(max(s.next_draw_at - now, 0) * 1000)))
		}
		for o in system.outputs {
			if !output_covered(screens[:], o.id) do timeout = min(timeout, UNCOVERED_OUTPUT_RETRY_MS)
		}
		platform.wait(&system, timeout)
	}
	return
}

@(private = "file")
screens_match_outputs :: proc(ctx: ^backend.Context, screens: ^[dynamic]Screen) -> (problem: string) {
	changed := false
	#reverse for &s, i in screens {
		if !s.window.closed && output_listed(s.output) do continue
		screen_close(ctx, &s)
		ordered_remove(screens, i)
		changed = true
	}
	for id in output_ids() {
		if output_covered(screens[:], id) do continue
		window, err := platform.window_create_overlay(&system, id, "screensaver")
		switch err {
		case .None:
		case .No_Output:
			continue
		case .No_Layer_Shell:
			return "the compositor has no layer shell"
		case .Failed:
			return "cannot open a layer surface"
		}
		platform.window_set_cursor(window, .Hidden)
		surface, surface_ok := backend.surface_create_wayland(ctx, system.display, window.surface)
		if !surface_ok do return "cannot create a Vulkan surface"
		swapchain, swapchain_ok := backend.swapchain_create(
			ctx,
			surface,
			{
				width = u32(window.client.x),
				height = u32(window.client.y),
				format = drawing.FORMAT,
				present_mode = .Fifo,
				direct = true,
			},
		)
		if !swapchain_ok do return "cannot create a swapchain"
		platform.window_show(window, activate = true)
		append(screens, Screen{output = id, window = window, surface = surface, swapchain = swapchain})
		changed = true
	}
	if changed {
		now := platform.now()
		for &s in screens do pointer_unsettle(&s.pointer, now)
	}
	return
}

@(private = "file")
output_ids :: proc() -> []u32 {
	ids := make([]u32, len(system.outputs), context.temp_allocator)
	for o, i in system.outputs do ids[i] = o.id
	return ids
}

@(private = "file")
output_listed :: proc(id: u32) -> bool {
	for o in system.outputs {
		if o.id == id do return true
	}
	return false
}

@(private = "file")
output_covered :: proc(screens: []Screen, id: u32) -> bool {
	for s in screens {
		if s.output == id do return true
	}
	return false
}

@(private = "file")
screen_woken :: proc(s: ^Screen, now: f64) -> bool {
	for event in events_take_unseen(s) {
		if wakes(&s.pointer, event, s.window.scale, now) do return true
	}
	return false
}

@(private = "file")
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

@(private = "file")
next_shared_beat :: proc(now: f64) -> f64 {
	return (math.floor(now / FRAME_SECONDS) + 1) * FRAME_SECONDS
}

@(private = "file")
screen_draw :: proc(ctx: ^backend.Context, s: ^Screen, d: ^drawing.Drawing, now: f64, at: drawing.Moment) {
	w := s.window
	if !platform.window_can_draw(w) || !(w.damaged || now >= s.next_draw_at) do return
	platform.window_begin_frame(w)
	s.events_seen = 0
	s.next_draw_at = next_shared_beat(now)
	if cmd, ok := backend.frame_begin(ctx, &s.swapchain, u32(w.client.x), u32(w.client.y)); ok {
		drawing.render(d, cmd, backend.frame_backbuffer(&s.swapchain), w.scale, at)
		if platform.window_present(w, backend.frame_end_direct, ctx, &s.swapchain, cmd) do return
	}
	s.next_draw_at = now + RETRY_SECONDS
}

@(private = "file")
screen_close :: proc(ctx: ^backend.Context, s: ^Screen) {
	backend.device_wait_idle(ctx)
	backend.swapchain_destroy(ctx, &s.swapchain)
	backend.surface_destroy(ctx, s.surface)
	platform.window_destroy(s.window)
}

@(private = "file")
screens_destroy :: proc(ctx: ^backend.Context, screens: ^[dynamic]Screen) {
	for &s in screens do screen_close(ctx, &s)
	delete(screens^)
}

@(private = "file")
stop :: proc "c" (_: posix.Signal) {
	stopped = true
	if can_be_woken() do platform.wake(&system)
}

@(private = "file")
can_be_woken :: proc "contextless" () -> bool {
	return system.wake_fd > 0
}
