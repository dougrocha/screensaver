package drawing

import "core:math"
import "core:math/linalg"

import "veil:draw"

Fade :: struct {
	from, to: draw.Color,
	start:    f64,
}

Password_Card :: struct {
	characters:  int,
	wrong:       bool,
	caps_lock:   bool,
	field, dots: Fade,
	shake_start: f64,
}

card_create :: proc(colors: Colors) -> Password_Card {
	c := Password_Card {
		shake_start = -SHAKE_SECONDS,
	}
	card_update(&c, colors, 0, false, -FADE_SECONDS)
	return c
}

card_update :: proc(c: ^Password_Card, colors: Colors, typed: int, checking: bool, now: f64) {
	if !checking do c.characters = typed
	field := over(colors.surface, colors.danger, 30) if c.wrong && !checking else colors.surface
	fade_to(&c.field, see_through(field, FIELD_OPACITY), now)
	fade_to(&c.dots, see_through(colors.text, CHECKING_OPACITY) if checking else colors.text, now)
}

card_moving :: proc(c: Password_Card, now: f64) -> bool {
	return now < max(c.field.start + FADE_SECONDS, c.dots.start + FADE_SECONDS, c.shake_start + SHAKE_SECONDS)
}

@(private)
shake_offset :: proc(c: Password_Card, now: f64) -> f32 {
	phase := clamp((now - c.shake_start) / SHAKE_SECONDS, 0, 1)
	return f32(math.sin(phase * math.TAU * SHAKE_CYCLES) * (1 - phase) * SHAKE_DISTANCE)
}

@(private)
fade_to :: proc(f: ^Fade, to: draw.Color, now: f64) {
	if to != f.to do f^ = {fade_at(f^, now), to, now}
}

@(private)
fade_at :: proc(f: Fade, now: f64) -> draw.Color {
	from, to := linalg.to_f32(f.from), linalg.to_f32(f.to)
	return linalg.to_u8(linalg.round(math.lerp(from, to, f32(clamp((now - f.start) / FADE_SECONDS, 0, 1)))))
}

@(private)
over :: proc(under, color: draw.Color, percent: f32) -> draw.Color {
	alpha := math.round(percent * 255 / 100) / 255
	return linalg.to_u8(linalg.round(math.lerp(linalg.to_f32(under), linalg.to_f32(color), alpha)))
}

@(private = "file")
see_through :: proc(color: draw.Color, opacity: f32) -> draw.Color {
	return {color.r, color.g, color.b, u8(math.round(opacity * 255))}
}
