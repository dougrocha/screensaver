package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:sys/linux"
import "core:sys/posix"

import backend "veil:graphics/backend"
import "veil:platform"

import "drawing"

stopped: bool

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
	ctx: backend.Context
	d: drawing.Drawing
	if problem = display_open(&ctx, &d, config); problem != "" do return
	screens: [dynamic]Screen
	defer display_close(&ctx, &d, &screens)

	start := platform.now()
	for !stopped {
		if platform.pump(&system) do return "lost the connection to the compositor"
		if problem = screens_match_outputs(&ctx, &screens); problem != "" do return

		now := platform.now()
		for &s in screens {
			if screen_woken(&s, now) do return
		}
		at := moment(now - start)
		for &s in screens {
			if !screen_wants_frame(s, now) do continue
			if !screen_draw(&ctx, &s, &d, now, at) do s.next_draw_at = now + RETRY_SECONDS
		}
		free_all(context.temp_allocator)
		screens_wait(screens[:])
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
		s := Screen {
			output = id,
			window = window,
		}
		if problem = screen_connect_gpu(ctx, &s); problem != "" do return
		platform.window_show(window, activate = true)
		append(screens, s)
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
screen_woken :: proc(s: ^Screen, now: f64) -> bool {
	for event in events_take_unseen(s) {
		if wakes(&s.pointer, event, s.window.scale, now) do return true
	}
	return false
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
