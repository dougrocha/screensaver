// The screensaver on screen: an overlay over every output, until the user does something.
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

// The movement is slow enough to look the same at this rate, which costs less than the display's own.
@(private = "file")
FRAME_SECONDS :: 1.0 / 30
@(private = "file")
RETRY_SECONDS :: 0.01

// One output covered.
@(private = "file")
Screen :: struct {
	output:    u32,
	window:    ^platform.Window,
	surface:   backend.Surface,
	swapchain: backend.Swapchain,
	pointer:   Pointer,
	seen:      int, // how many of window.events have been looked at
	next:      f64, // when to draw again
}

@(private = "file")
stopped: bool
@(private = "file")
system: platform.Platform

// One screensaver for each Wayland display. The kernel drops the lock with the process, so a
// leftover file means nothing.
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

// Covers every output until the user does something, or SIGINT or SIGTERM. problem says why it
// could not run, and is empty otherwise.
overlays_run :: proc(config: drawing.Config) -> (problem: string) {
	// Before the slow start, so that a signal during it is a clean end too.
	posix.signal(.SIGINT, stop)
	posix.signal(.SIGTERM, stop)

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
			timeout = min(timeout, u32(math.ceil(max(s.next - now, 0) * 1000)))
		}
		// An output removed while others were being covered can shift one past its turn.
		for o in system.outputs {
			if !output_covered(screens[:], o.id) do timeout = min(timeout, 100)
		}
		platform.wait(&system, timeout)
	}
	return
}

// Drops the screens whose output is gone and opens one for each output without. With no output at
// all there is nothing to show, and the loop waits for one.
@(private = "file")
screens_match_outputs :: proc(ctx: ^backend.Context, screens: ^[dynamic]Screen) -> (problem: string) {
	changed := false
	#reverse for &s, i in screens {
		if !s.window.closed && output_listed(s.output) do continue
		backend.device_wait_idle(ctx)
		screen_close(ctx, &s)
		ordered_remove(screens, i)
		changed = true
	}
	// By index: opening dispatches events, which can change the outputs.
	for i := 0; i < len(system.outputs); i += 1 {
		id := system.outputs[i].id
		if output_covered(screens[:], id) do continue
		window, err := platform.window_create_overlay(&system, id, "screensaver")
		switch err {
		case .None:
		case .No_Output:
			continue // unplugged meanwhile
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

// Whether the user did something on this screen since the last look. The events are read as they
// arrive, since a screen that can't draw, under a lock screen say, takes none.
@(private = "file")
screen_woken :: proc(s: ^Screen, now: f64) -> bool {
	events := s.window.events[:]
	from := s.seen
	// A Mouse_Move overwrites one that is last in the queue, so that one is looked at again.
	if from > 0 {
		if _, move := events[from - 1].(input.Mouse_Move); move do from -= 1
	}
	s.seen = len(events)
	for event in events[from:] {
		if wakes(&s.pointer, event, s.window.scale, now) do return true
	}
	return false
}

@(private = "file")
screen_draw :: proc(ctx: ^backend.Context, s: ^Screen, d: ^drawing.Drawing, now: f64, at: drawing.Moment) {
	w := s.window
	if !platform.window_can_draw(w) || !(w.damaged || now >= s.next) do return
	// This empties window.events, all of which have been looked at.
	platform.window_begin_frame(w)
	s.seen = 0
	// The same beat on every screen, so that they wake the process together.
	s.next = (math.floor(now / FRAME_SECONDS) + 1) * FRAME_SECONDS
	if cmd, ok := backend.frame_begin(ctx, &s.swapchain, u32(w.client.x), u32(w.client.y)); ok {
		drawing.render(d, cmd, backend.frame_backbuffer(&s.swapchain), w.scale, at)
		if platform.window_present(w, backend.frame_end_direct, ctx, &s.swapchain, cmd) do return
	}
	s.next = now + RETRY_SECONDS
}

// The GPU must be done with it.
@(private = "file")
screen_close :: proc(ctx: ^backend.Context, s: ^Screen) {
	backend.swapchain_destroy(ctx, &s.swapchain)
	backend.surface_destroy(ctx, s.surface)
	platform.window_destroy(s.window)
}

@(private = "file")
screens_destroy :: proc(ctx: ^backend.Context, screens: ^[dynamic]Screen) {
	backend.device_wait_idle(ctx)
	for &s in screens do screen_close(ctx, &s)
	delete(screens^)
}

@(private = "file")
stop :: proc "c" (_: posix.Signal) {
	stopped = true
	// There is nothing to wake before the connection is made, or after it is closed.
	if system.wake_fd > 0 do platform.wake(&system)
}
