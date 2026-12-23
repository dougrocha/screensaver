package main

import "core:math/linalg"

import "veil:input"

WAKE_LOGICAL_PIXELS :: 12
// The compositor moves the pointer by itself as an overlay opens and as outputs change, so a move
// this soon after either only says where the pointer rests now.
SETTLE_SECONDS :: 0.5

Pointer :: struct {
	logical_rest: Maybe([2]f32),
	settles_at:   f64,
}

pointer_unsettle :: proc(p: ^Pointer, now: f64) {
	p^ = {
		settles_at = now + SETTLE_SECONDS,
	}
}

wakes :: proc(p: ^Pointer, event: input.Event, scale: f32, now: f64) -> bool {
	#partial switch e in event {
	case input.Key_Event:
		return e.down
	case input.Mouse_Event:
		return e.down
	case input.Wheel_Event:
		scrolled := e.delta != {}
		return scrolled
	case input.Mouse_Move:
		at := e.pos / scale
		rest, resting := p.logical_rest.?
		if resting && now >= p.settles_at do return linalg.length(at - rest) > WAKE_LOGICAL_PIXELS
		p.logical_rest = at
	case input.Mouse_Leave:
		p.logical_rest = nil
	case input.Resize_Event, input.Scale_Event:
		pointer_unsettle(p, now)
	}
	return false
}
