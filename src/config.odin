// The wallpaper and the colours come from the desktop's own files, so the screensaver follows the theme.
package main

import "core:encoding/hex"
import "core:encoding/json"
import "core:os"
import "core:path/filepath"
import "core:strings"

import "veil:draw"

import "drawing"

// What the shell shows without a palette.
DEFAULT_COLORS :: drawing.Colors {
	text    = {0xE9, 0xED, 0xE9, 0xFF},
	subtext = {0xAB, 0xBB, 0xAD, 0xFF},
	accent  = {0x9B, 0xD4, 0xA2, 0xFF},
}

// The wallpaper is empty when none is set.
config_read :: proc(home: string) -> (wallpaper: string, colors: drawing.Colors) {
	read :: proc(home, name: string) -> string {
		path, _ := filepath.join({home, name}, context.temp_allocator)
		data, _ := os.read_entire_file(path, context.temp_allocator)
		return string(data)
	}
	wallpaper = strings.clone(wallpaper_from_conf(read(home, ".config/hypr/colors.conf")))
	colors = colors_from_palette(read(home, ".config/quickshell/palette.json"))
	return
}

// The value of the first `$image = ...` line. The result points into conf.
wallpaper_from_conf :: proc(conf: string) -> string {
	rest := conf
	for line in strings.split_lines_iterator(&rest) {
		if !strings.has_prefix(line, "$image") do continue
		after := strings.trim_left_space(line[len("$image"):])
		if !strings.has_prefix(after, "=") do continue
		if value := strings.trim_space(after[1:]); value != "" do return value
	}
	return ""
}

// palette is the shell's JSON of "#RRGGBB" strings. What it lacks keeps its default.
colors_from_palette :: proc(palette: string) -> drawing.Colors {
	Palette :: struct {
		text, subtext, accent: string,
	}
	parsed: Palette
	colors := DEFAULT_COLORS
	if json.unmarshal_string(palette, &parsed, allocator = context.temp_allocator) != nil do return colors
	color_from_hex(parsed.text, &colors.text)
	color_from_hex(parsed.subtext, &colors.subtext)
	color_from_hex(parsed.accent, &colors.accent)
	return colors
}

@(private = "file")
color_from_hex :: proc(str: string, out: ^draw.Color) {
	if len(str) != 7 || str[0] != '#' do return
	bytes, ok := hex.decode(transmute([]u8)str[1:], context.temp_allocator)
	if ok do out^ = {bytes[0], bytes[1], bytes[2], 0xFF}
}
