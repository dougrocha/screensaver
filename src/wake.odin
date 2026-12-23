// What the user does that ends the screensaver.
package main

import "core:math/linalg"

import "veil:input"

// quickshell's wakeDistance: how far the pointer may go from where it rests, in logical pixels.
WAKE_DISTANCE :: 12
// The compositor moves the pointer by itself as an overlay opens and as outputs change, so a move
// this soon after either only says where the pointer rests now.
SETTLE_SECONDS :: 0.5

// What one screen's pointer moves are judged against. The zero value takes the first move as the rest.
Pointer :: struct {
	rest:    Maybe([2]f32), // in logical pixels
	settled: f64, // from this time on a move can end the screensaver
}

// Forgets where the pointer rests, and lets the compositor's own moves pass.
pointer_unsettle :: proc(p: ^Pointer, now: f64) {
	p^ = {
		settled = now + SETTLE_SECONDS,
	}
}

// Whether this event of a screen with this scale ends the screensaver. Releases and focus changes
// don't: the key that started it is let go over the overlay.
wakes :: proc(p: ^Pointer, event: input.Event, scale: f32, now: f64) -> bool {
	#partial switch e in event {
	case input.Key_Event:
		return e.down
	case input.Mouse_Event:
		return e.down
	case input.Wheel_Event:
		// Without a distance it only says that the fingers lifted.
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
