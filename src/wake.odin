package main

import "core:math/linalg"

import "veil:input"

WAKE_DISTANCE :: 12
// The compositor moves the pointer by itself as an overlay opens and as outputs change, so a move
// this soon after either only says where the pointer rests now.
SETTLE_SECONDS :: 0.5

Pointer :: struct {
	rest:    Maybe([2]f32),
	settled: f64,
}

pointer_unsettle :: proc(p: ^Pointer, now: f64) {
	p^ = {
		settled = now + SETTLE_SECONDS,
	}
}

wakes :: proc(p: ^Pointer, event: input.Event, scale: f32, now: f64) -> bool {
	#partial switch e in event {
	case input.Key_Event:
		return e.down
	case input.Mouse_Event:
		return e.down
	case input.Wheel_Event:
		return e.delta != {}
	case input.Mouse_Move:
		at := e.pos / scale
		rest, resting := p.rest.?
		if resting && now >= p.settled do return linalg.length(at - rest) > WAKE_DISTANCE
		p.rest = at
	case input.Mouse_Leave:
		p.rest = nil
	case input.Resize_Event, input.Scale_Event:
		pointer_unsettle(p, now)
	}
	return false
}
