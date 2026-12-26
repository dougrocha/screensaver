package main

import "core:os"
import "core:path/filepath"
import "core:testing"

@(test)
config_overrides_the_theme_and_the_theme_the_defaults :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	dir, err := os.make_directory_temp("", "screensaver-test-*", context.temp_allocator)
	if !testing.expect_value(t, err, nil) do return
	defer os.remove_all(dir)
	theme, _ := filepath.join({dir, "theme"}, context.temp_allocator)
	config, _ := filepath.join({dir, "config"}, context.temp_allocator)
	_ = os.write_entire_file(theme, "image = /a/My Pictures/x=1.png \ntext = #102030\naccent=#ffb58f\nsurface = #040506\ndanger = #070809\n")
	_ = os.write_entire_file(config, "# image = /c.png\nscene = aurora\n\n  accent = #000001")

	settings := settings_read(dir)
	testing.expect_value(t, settings.scene, "aurora")
	testing.expect_value(t, settings.image, "/a/My Pictures/x=1.png")
	testing.expect_value(t, settings.colors.text, [4]u8{0x10, 0x20, 0x30, 0xFF})
	testing.expect_value(t, settings.colors.accent, [4]u8{0, 0, 1, 0xFF})
	testing.expect_value(t, settings.colors.surface, [4]u8{4, 5, 6, 0xFF})
	testing.expect_value(t, settings.colors.danger, [4]u8{7, 8, 9, 0xFF})
	testing.expect_value(t, settings.colors.subtext, DEFAULT_SETTINGS.colors.subtext)
}

@(test)
a_wrong_line_is_skipped :: proc(t: ^testing.T) {
	context.logger.lowest_level = .Error
	settings := DEFAULT_SETTINGS
	settings_apply(&settings, "accent = tomato\ntext = #12345g\nspeed = 3\nnot a setting\n", "config")
	testing.expect_value(t, settings, DEFAULT_SETTINGS)
}
