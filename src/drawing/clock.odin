package drawing

import "core:c/libc"
import "core:math"
import "core:strings"

import "veil:draw"
import txt "veil:text"

// From quickshell's theme, in logical pixels.
@(private = "file")
TIME_STYLE :: txt.Style {
	family   = .UI,
	weight   = 300,
	size_dip = 96,
}
@(private = "file")
DATE_STYLE :: txt.Style {
	family   = .UI,
	weight   = 500,
	size_dip = 17,
}
@(private = "file")
GAP :: 4

// Draws the time over the date, centred on center, and returns the area they take.
@(private)
clock_draw :: proc(d: ^Drawing, center: [2]f32, scale: f32, local: libc.tm) -> draw.Rect {
	local := local
	time_text, date_text: [64]u8
	libc.strftime(raw_data(time_text[:]), len(time_text), "%-H:%M", &local)
	libc.strftime(raw_data(date_text[:]), len(date_text), "%A, %B %-d", &local)

	time := txt.layout(&d.text, strings.truncate_to_byte(string(time_text[:]), 0), {style = TIME_STYLE, scale = scale})
	date := txt.layout(&d.text, strings.truncate_to_byte(string(date_text[:]), 0), {style = DATE_STYLE, scale = scale})

	width := max(time.size.x, date.size.x)
	height := time.size.y + GAP * scale + date.size.y
	top := math.round(center.y - height / 2)
	draw.text(&d.list, &d.text, time, {center.x - time.size.x / 2, top}, {d.colors.text})
	below := top + math.round(time.size.y + GAP * scale)
	draw.text(&d.list, &d.text, date, {center.x - date.size.x / 2, below}, {d.colors.subtext})
	return {center.x - width / 2, top, width, height}
}
