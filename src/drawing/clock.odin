package drawing

import "core:c/libc"
import "core:fmt"
import "core:math"
import "core:strings"

import "veil:draw"
import txt "veil:text"

@(private)
clock_draw :: proc(d: ^Drawing, center: [2]f32, scale: f32, local: libc.tm) -> draw.Rect {
	local := local
	date_text: [64]u8
	libc.strftime(raw_data(date_text[:]), len(date_text), "%A, %B %-d", &local)

	time := txt.layout(&d.text, time_text(local), {style = TIME_STYLE, scale = scale})
	date := txt.layout(&d.text, strings.truncate_to_byte(string(date_text[:]), 0), {style = DATE_STYLE, scale = scale})

	// Without a font the text has no size, and the shaders divide by the width.
	width := max(time.size.x, date.size.x, FIELD_WIDTH * scale)
	time_height := math.ceil(time.size.y) + math.round(TIME_TO_DATE * scale)
	height := time_height + math.ceil(date.size.y)
	top := clock_top(center.y, height)
	draw.text(&d.list, &d.text, time, {center.x - time.size.x / 2, top}, {d.colors.text})
	draw.text(&d.list, &d.text, date, {center.x - date.size.x / 2, top + time_height}, {d.colors.text})
	return {center.x - width / 2, top, width, height}
}

@(private)
clock_top :: proc(center, height: f32) -> f32 {
	return max(math.round(center - height / 2), 0)
}

@(private)
time_text :: proc(local: libc.tm) -> string {
	hour := (local.tm_hour + 11) %% 12 + 1
	return fmt.tprintf("%d:%02d %s", hour, local.tm_min, "PM" if local.tm_hour >= 12 else "AM")
}
