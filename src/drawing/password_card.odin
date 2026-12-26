package drawing

import "core:math"
import "core:math/linalg"
import "core:strings"

import "veil:draw"
import txt "veil:text"

@(private)
DOT :: "•"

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
	field := over(colors.surface, colors.text, 6)
	if checking do field = over(colors.surface, colors.text, 6 * CHECKING_OPACITY)
	else if c.wrong do field = over(colors.surface, colors.danger, 15)
	else if c.characters > 0 do field = over(colors.surface, colors.text, 14)
	fade_to(&c.field, field, now)
	fade_to(&c.dots, over(colors.surface, colors.text, 100 * CHECKING_OPACITY) if checking else colors.text, now)
}

card_moving :: proc(c: Password_Card, now: f64) -> bool {
	return now < max(c.field.start + FADE_SECONDS, c.dots.start + FADE_SECONDS, c.shake_start + SHAKE_SECONDS)
}

@(private)
card_draw :: proc(d: ^Drawing, c: Password_Card, clock: draw.Rect, scale: f32, now: f64) -> (bottom: f32) {
	message, message_color := "", d.colors.subtext
	if c.wrong do message, message_color = "Wrong password", d.colors.danger
	else if c.caps_lock do message = "Caps Lock is on"

	height: f32 = CARD_PADDING + FIELD_HEIGHT + CARD_PADDING
	if message != "" do height += FIELD_TO_MESSAGE + MESSAGE_HEIGHT
	center := clock.x + clock.w / 2 + shake_offset(c, now) * scale
	card := draw.rect_snap(
		{center - CARD_WIDTH * scale / 2, clock.y + clock.h + DATE_TO_CARD * scale, CARD_WIDTH * scale, height * scale},
	)
	draw.rect(&d.list, card, d.colors.surface, CARD_RADIUS * scale)
	field := draw.rect_inset(card, math.round(CARD_PADDING * scale))
	field.h = math.round(FIELD_HEIGHT * scale)
	draw.rect(&d.list, field, fade_at(c.field, now), FIELD_RADIUS * scale)

	left := field.x + math.round(FIELD_PADDING * scale)
	inside, color := "Password", d.colors.subtext
	if c.characters > 0 {
		dot := txt.layout(&d.text, DOT, {style = FIELD_STYLE, scale = scale})
		// Without a font a dot has no width.
		fitting := int((field.w - 2 * FIELD_PADDING * scale) / dot.size.x) if dot.size.x > 0 else 0
		inside = strings.repeat(DOT, clamp(c.characters, 0, fitting), context.temp_allocator)
		color = fade_at(c.dots, now)
	}
	line_draw(d, inside, FIELD_STYLE, color, {left, field.y}, field.h, scale)
	below := field.y + field.h + math.round(FIELD_TO_MESSAGE * scale)
	line_draw(d, message, MESSAGE_STYLE, message_color, {left, below}, MESSAGE_HEIGHT * scale, scale)
	return card.y + card.h
}

@(private = "file")
line_draw :: proc(d: ^Drawing, text: string, style: txt.Style, color: draw.Color, at: [2]f32, height, scale: f32) {
	line := txt.layout(&d.text, text, {style = style, scale = scale})
	draw.text(&d.list, &d.text, line, {at.x, math.round(at.y + (height - line.size.y) / 2)}, {color})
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
