package main

import "core:testing"

@(test)
wallpaper_is_the_image_line :: proc(t: ^testing.T) {
	conf := "$background = rgba(1a120eff)\n\n$image = /home/a/My Pictures/sky.png \n$primary = rgba(ffb691ff)\n"
	testing.expect_value(t, wallpaper_from_conf(conf), "/home/a/My Pictures/sky.png")
	testing.expect_value(t, wallpaper_from_conf("$images = /a.png\n# $image = /b.png\n"), "")
}

@(test)
colors_come_from_the_palette_where_it_has_them :: proc(t: ^testing.T) {
	colors := colors_from_palette(`{"bg": "#000000", "text": "#102030", "accent": "tomato"}`)
	testing.expect_value(t, colors.text, [4]u8{0x10, 0x20, 0x30, 0xFF})
	testing.expect_value(t, colors.subtext, DEFAULT_COLORS.subtext)
	testing.expect_value(t, colors.accent, DEFAULT_COLORS.accent)
	testing.expect_value(t, colors_from_palette("not json"), DEFAULT_COLORS)
}
