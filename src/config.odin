package main

import "core:encoding/hex"
import "core:log"
import "core:os"
import "core:path/filepath"
import "core:strings"

import "veil:draw"

import "drawing"

Settings :: struct {
	scene:  string,
	image:  string,
	colors: drawing.Colors,
}

DEFAULT_SETTINGS :: Settings {
	scene = "image",
	colors = {
		text = {0xE9, 0xED, 0xE9, 0xFF},
		subtext = {0xAB, 0xBB, 0xAD, 0xFF},
		accent = {0x9B, 0xD4, 0xA2, 0xFF},
		surface = {0x1B, 0x25, 0x1C, 0xFF},
		danger = {0xFF, 0x5F, 0x57, 0xFF},
	},
}

config_dir :: proc() -> string {
	base := os.get_env("XDG_CONFIG_HOME", context.allocator)
	if base == "" do base = expand_home("~/.config")
	dir, _ := filepath.join({base, "screensaver"}, context.allocator)
	return dir
}

settings_read :: proc(dir: string) -> Settings {
	settings := DEFAULT_SETTINGS
	for name in ([]string{"theme", "config"}) {
		path, _ := filepath.join({dir, name}, context.temp_allocator)
		if drawing.file_irregular(path) {
			log.warnf("%s is not a regular file", path)
			continue
		}
		data, err := os.read_entire_file(path, context.allocator)
		if err == nil do settings_apply(&settings, string(data), name)
	}
	return settings
}

settings_apply :: proc(settings: ^Settings, text, name: string) {
	rest := text
	for raw_line in strings.split_lines_iterator(&rest) {
		line := strings.trim_space(raw_line)
		if line == "" || line[0] == '#' do continue
		key, equals, value := strings.partition(line, "=")
		if equals == "" {
			log.warnf("%s: expected `setting = value`, not %q", name, line)
			continue
		}
		key, value = strings.trim_space(key), strings.trim_space(value)
		ok := true
		switch key {
		case "scene":
			settings.scene = value
		case "image":
			settings.image = value
		case "text":
			ok = color_from_hex(value, &settings.colors.text)
		case "subtext":
			ok = color_from_hex(value, &settings.colors.subtext)
		case "accent":
			ok = color_from_hex(value, &settings.colors.accent)
		case "surface":
			ok = color_from_hex(value, &settings.colors.surface)
		case "danger":
			ok = color_from_hex(value, &settings.colors.danger)
		case:
			log.warnf("%s: unknown setting %q", name, key)
		}
		if !ok do log.warnf("%s: %s wants #RRGGBB, not %q", name, key, value)
	}
}

scene_shader_path :: proc(scene, dir: string) -> string {
	if strings.has_suffix(scene, ".slang") do return expand_home(scene)
	path, _ := filepath.join({dir, strings.concatenate({scene, ".slang"}, context.temp_allocator)}, context.allocator)
	return path
}

expand_home :: proc(path: string) -> string {
	if !strings.has_prefix(path, "~/") do return path
	home := os.get_env("HOME", context.temp_allocator)
	expanded, _ := filepath.join({home, path[2:]}, context.allocator)
	return expanded
}

@(private = "file")
color_from_hex :: proc(str: string, out: ^draw.Color) -> bool {
	if len(str) != 7 || str[0] != '#' do return false
	bytes, err := hex.decode(transmute([]u8)str[1:], context.temp_allocator)
	if err != nil do return false
	out^ = {bytes[0], bytes[1], bytes[2], 0xFF}
	return true
}
