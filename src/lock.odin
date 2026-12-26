package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:sync"
import "core:sys/linux"
import "core:sys/posix"

import backend "veil:graphics/backend"
import "veil:input"
import "veil:platform"

import "drawing"

@(private = "file")
ANSWER_SECONDS :: 6

Keyboard_Focus :: struct {
	output: u32,
	held:   bool,
}

@(private = "file")
login: Login

// An empty problem means that the right password unlocked the session.
lock_run :: proc(config: drawing.Config) -> (problem: string) {
	if !display_is_nested() do return "did not lock: WAYLAND_DISPLAY is not a nested compositor"
	// With it libwayland prints every key of the password to stderr.
	posix.unsetenv("WAYLAND_DEBUG")
	ctx: backend.Context
	d: drawing.Drawing
	if problem = display_open(&ctx, &d, config); problem != "" do return
	screens: [dynamic]Screen
	defer display_close(&ctx, &d, &screens)
	if !login_init(&login, proc() {platform.wake(&system)}) do return "did not lock: cannot check passwords"

	PR_SET_DUMPABLE :: 4
	linux.prctl(PR_SET_DUMPABLE, 0, 0, 0, 0)
	// Not SIGALRM: the programs that PAM starts inherit this, and may need their alarm.
	ignored := []posix.Signal{.SIGINT, .SIGTERM, .SIGHUP, .SIGPIPE, .SIGQUIT, .SIGUSR1, .SIGUSR2, .SIGTSTP}
	for signal in ignored do posix.signal(signal, auto_cast posix.SIG_IGN)

	switch platform.session_lock(&system) {
	case .None:
	case .No_Session_Lock, .Has_Lock:
		return "did not lock: the compositor has no session lock"
	case .Not_Confirmed:
		return "lost the connection to the compositor while locking"
	}

	card := drawing.card_create(config.colors)
	keyboard: Keyboard_Focus
	start := platform.now()
	for {
		if platform.pump(&system) do return "lost the connection to the compositor without unlocking"
		now := platform.now()
		wait_ms := max(u32)
		switch system.lock_state {
		case .None, .Finished:
			return "the compositor refused the lock or gave it to another program"
		case .Pending:
			if now >= start + ANSWER_SECONDS do return "the compositor did not answer the lock"
			wait_ms = milliseconds_until(start + ANSWER_SECONDS, now)
		case .Locked:
		}

		at := moment(now - start)
		for &s in screens {
			for event in events_take_unseen(&s) {
				keyboard_follow(&keyboard, s.output, event)
				password_edit(&card, &login, event)
			}
		}
		if system.lock_state == .Locked {
			accepted, ended := login_take_result(&login)
			if accepted {
				if platform.session_unlock(&system) != .None do return "the unlock was not confirmed"
				return
			}
			if ended do card.wrong, card.shake_start = true, at.seconds
		}
		card.caps_lock = keyboard.held && platform.caps_lock_on(&system)
		typed := password_characters(&login.typed)
		drawing.card_update(&card, config.colors, typed, login_checking(&login), at.seconds)

		screens_match_lock(&ctx, &screens)
		with_card := screen_with_card(screens[:], keyboard)
		for &s, i in screens {
			if i == with_card && drawing.card_moving(card, at.seconds) do s.next_draw_at = min(s.next_draw_at, now)
			if !screen_wants_frame(s, now) do continue
			shown: Maybe(drawing.Password_Card)
			if i == with_card do shown = card
			if screen_connect_gpu(&ctx, &s) == "" && screen_draw(&ctx, &s, &d, now, at, shown) do continue
			s.window.damaged = true
			s.next_draw_at = now + RETRY_SECONDS
		}
		free_all(context.temp_allocator)
		screens_wait(screens[:], wait_ms)
	}
}

// Must hold before anything connects: the real session's socket is under /run/user.
@(private = "file")
display_is_nested :: proc() -> bool {
	// libwayland prefers this connection, which was opened already, and it could be to anything.
	if posix.getenv("WAYLAND_SOCKET") != nil do return false
	path := os.get_env("WAYLAND_DISPLAY", context.temp_allocator)
	if path == "" do return false
	if path[0] != '/' do path = fmt.tprintf("%s/%s", os.get_env("XDG_RUNTIME_DIR", context.temp_allocator), path)
	resolved := posix.realpath(strings.clone_to_cstring(path, context.temp_allocator))
	return resolved != nil && !strings.has_prefix(string(resolved), "/run/user/")
}

password_edit :: proc(card: ^drawing.Password_Card, login: ^Login, event: input.Event) {
	if login_checking(login) do return
	#partial switch e in event {
	case input.Text_Event:
		if password_add(&login.typed, e.text) do card.wrong = false
	case input.Key_Event:
		if !e.down do return
		#partial switch e.key {
		case .Backspace:
			password_delete_last(&login.typed)
		case .Escape:
			password_clear(&login.typed)
		case .U:
			if .Ctrl in e.mods do password_clear(&login.typed)
		case .Enter:
			login_check(login)
		}
	}
}

login_checking :: proc(login: ^Login) -> bool {
	return sync.atomic_load(&login.state) != .Idle
}

keyboard_follow :: proc(k: ^Keyboard_Focus, output: u32, event: input.Event) {
	focus, changed := event.(input.Focus_Event)
	if !changed do return
	// The window that lost the keyboard may report it after the one that got it.
	if focus.focused do k^ = {output, true}
	else if k.output == output do k.held = false
}

screen_with_card :: proc(screens: []Screen, k: Keyboard_Focus) -> int {
	for s, i in screens {
		if s.output == k.output do return i
	}
	return 0
}

@(private = "file")
screens_match_lock :: proc(ctx: ^backend.Context, screens: ^[dynamic]Screen) {
	#reverse for &s, i in screens {
		if !s.window.closed do continue
		screen_close(ctx, &s)
		ordered_remove(screens, i)
	}
	for o in system.outputs {
		if output_covered(screens[:], o.id) do continue
		window, err := platform.window_create_lock(&system, o.id)
		if err != .None do continue
		platform.window_set_cursor(window, .Hidden)
		platform.window_show(window, activate = true)
		append(screens, Screen{output = o.id, window = window})
	}
}
