package main

import "core:testing"

import "veil:input"

@(private = "file")
move :: proc(x, y: f32) -> input.Event {
	return input.Mouse_Move{pos = {x, y}}
}

@(test)
presses_wake_and_releases_do_not :: proc(t: ^testing.T) {
	p: Pointer
	testing.expect(t, wakes(&p, input.Key_Event{down = true}, 1, 0))
	testing.expect(t, wakes(&p, input.Mouse_Event{down = true}, 1, 0))
	testing.expect(t, wakes(&p, input.Wheel_Event{delta = {0, 1}}, 1, 0))
	testing.expect(t, !wakes(&p, input.Key_Event{down = false}, 1, 0))
	testing.expect(t, !wakes(&p, input.Mouse_Event{down = false}, 1, 0))
	testing.expect(t, !wakes(&p, input.Wheel_Event{stop = true}, 1, 0))
	testing.expect(t, !wakes(&p, input.Focus_Event{focused = true}, 1, 0))
}

@(test)
pointer_wakes_past_the_distance_from_where_it_rests :: proc(t: ^testing.T) {
	p: Pointer
	testing.expect(t, !wakes(&p, move(100, 100), 1, 0))
	// 12 pixels is still resting, however many moves it took to get there.
	testing.expect(t, !wakes(&p, move(106, 100), 1, 0))
	testing.expect(t, !wakes(&p, move(112, 100), 1, 0))
	testing.expect(t, wakes(&p, move(113, 100), 1, 0))

	// The distance is in logical pixels: at scale 2, events count twice as many.
	p = {}
	testing.expect(t, !wakes(&p, move(100, 100), 2, 0))
	testing.expect(t, !wakes(&p, move(124, 100), 2, 0))
	testing.expect(t, wakes(&p, move(100, 126), 2, 0))
}

@(test)
moves_the_compositor_makes_do_not_wake :: proc(t: ^testing.T) {
	p: Pointer
	testing.expect(t, !wakes(&p, move(100, 100), 1, 0))
	// Outputs changed: the pointer is put somewhere else, maybe more than once.
	pointer_unsettle(&p, 10)
	testing.expect(t, !wakes(&p, move(900, 100), 1, 10))
	testing.expect(t, !wakes(&p, move(500, 500), 1, 10 + SETTLE_SECONDS / 2))
	// After it settles, moves count from the last of those.
	testing.expect(t, !wakes(&p, move(505, 500), 1, 11))
	testing.expect(t, wakes(&p, move(520, 500), 1, 11))

	// It left this screen and comes back elsewhere.
	p = {}
	testing.expect(t, !wakes(&p, move(100, 100), 1, 0))
	testing.expect(t, !wakes(&p, input.Mouse_Leave{}, 1, 0))
	testing.expect(t, !wakes(&p, move(2000, 100), 1, 0))

	// A screen changed size under it.
	testing.expect(t, !wakes(&p, input.Resize_Event{}, 1, 20))
	testing.expect(t, !wakes(&p, move(700, 100), 1, 20))
}
