package drawing

import "core:math"
import "core:math/linalg"

import "veil:draw"
import txt "veil:text"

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
card_draw :: proc(d: ^Drawing, c: Password_Card, clock: draw.Rect, scale: f32, now: f64) -> (bottom: f32) {
	center := clock.x + clock.w / 2 + shake_offset(c, now) * scale
	width := FIELD_WIDTH * scale
	field := draw.rect_snap({center - width / 2, clock.y + clock.h + DATE_TO_FIELD * scale, width, FIELD_HEIGHT * scale})
	draw.rect(&d.list, field, fade_at(c.field, now), FIELD_RADIUS * scale)

	if c.characters > 0 do dots_draw(d, min(c.characters, MOST_DOTS), fade_at(c.dots, now), field, scale)
	else if c.wrong do line_draw(d, "Wrong password", FIELD_STYLE, over(d.colors.danger, d.colors.text, 25), field, scale)
	else do line_draw(d, "Password", FIELD_STYLE, d.colors.subtext, field, scale)

	if !c.caps_lock do return field.y + field.h
	below := field
	below.y += field.h
	line_draw(d, "Caps Lock is on", MESSAGE_STYLE, d.colors.text, below, scale)
	return below.y + below.h
}

@(private = "file")
dots_draw :: proc(d: ^Drawing, count: int, color: draw.Color, field: draw.Rect, scale: f32) {
	size, step := math.round(DOT_SIZE * scale), math.round(DOT_STEP * scale)
	left := math.round(field.x + (field.w - f32(count - 1) * step - size) / 2)
	top := math.round(field.y + (field.h - size) / 2)
	for i in 0 ..< count do draw.rect(&d.list, {left + f32(i) * step, top, size, size}, color, size / 2)
}

@(private = "file")
line_draw :: proc(d: ^Drawing, text: string, style: txt.Style, color: draw.Color, inside: draw.Rect, scale: f32) {
	line := txt.layout(&d.text, text, {style = style, scale = scale})
	at := [2]f32{inside.x, inside.y} + ([2]f32{inside.w, inside.h} - line.size) / 2
	draw.text(&d.list, &d.text, line, linalg.round(at), {color})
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
