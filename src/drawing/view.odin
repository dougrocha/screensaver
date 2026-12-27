package drawing

import "core:c/libc"
import "core:fmt"
import "core:strings"

import "veil:draw"
import "veil:ui"

@(private)
view :: proc(c: ^ui.Context, colors: Colors, now: Moment, drift: [2]f32, card: Maybe(Password_Card)) -> (clock, field: ^ui.Box) {
	middle := ui.to_dip(c, c.frame.size.y) / 2 - CLOCK_ABOVE_CENTER + drift.y
	if ui.column(c, {flags = {.Floating}, width = ui.fill(), height = ui.fit(min = 2 * middle), align = .Center, justify = .Center}) {
		ui.parent_box(c).place.offset.x = drift.x
		// Without a font the text has no size, and the shaders divide by the width.
		if ui.column(c, {width = ui.fit(min = FIELD_WIDTH), gap = TIME_TO_DATE, align = .Center}) {
			clock = ui.parent_box(c)
			ui.text(c, time_text(now.local), TIME_STYLE, colors.text)
			ui.text(c, date_text(now.local), DATE_STYLE, colors.text)
			if p, shown := card.?; shown do field = password_view(c, colors, p, now.seconds)
		}
	}
	return
}

@(private = "file")
password_view :: proc(c: ^ui.Context, colors: Colors, p: Password_Card, now: f64) -> (card: ^ui.Box) {
	if ui.column(c, {flags = {.Floating}, align = .Center}) {
		card = ui.parent_box(c)
		card.place = {
			at     = {0.5, 1},
			pivot  = {0.5, 0},
			offset = {shake_offset(p, now), DATE_TO_FIELD},
		}
		paint := ui.Paint{fill = fade_at(p.field, now), radii = FIELD_RADIUS}
		if ui.row(c, {width = ui.dip(FIELD_WIDTH), height = ui.dip(FIELD_HEIGHT), gap = DOT_GAP, justify = .Center, paint = paint}) {
			if p.characters > 0 do for _ in 0 ..< min(p.characters, MOST_DOTS) do dot(c, fade_at(p.dots, now))
			else if p.wrong do ui.text(c, "Wrong password", FIELD_STYLE, over(colors.danger, colors.text, 25))
			else do ui.text(c, "Password", FIELD_STYLE, colors.subtext)
		}
		if p.caps_lock do ui.text(c, "Caps Lock is on", FIELD_STYLE, colors.text).height = ui.dip(FIELD_HEIGHT)
	}
	return
}

@(private = "file")
dot :: proc(c: ^ui.Context, color: draw.Color) {
	b := ui.box(c)
	b.width, b.height = ui.dip(DOT_SIZE), ui.dip(DOT_SIZE)
	b.paint = {
		fill  = color,
		radii = DOT_SIZE / 2,
	}
}

@(private)
time_text :: proc(local: libc.tm) -> string {
	hour := (local.tm_hour + 11) %% 12 + 1
	return fmt.tprintf("%d:%02d %s", hour, local.tm_min, "PM" if local.tm_hour >= 12 else "AM")
}

@(private = "file")
date_text :: proc(local: libc.tm) -> string {
	local := local
	text := make([]u8, 64, context.temp_allocator)
	libc.strftime(raw_data(text), len(text), "%A, %B %-d", &local)
	return strings.truncate_to_byte(string(text), 0)
}
