package main

import "core:testing"

@(test)
config_overrides_the_theme_and_the_theme_the_defaults :: proc(t: ^testing.T) {
	settings := DEFAULT_SETTINGS
	settings_apply(&settings, "image = /a/My Pictures/x=1.png \ntext = #102030\naccent=#ffb58f\n", "theme")
	settings_apply(&settings, "# image = /c.png\nscene = aurora\n\n  accent = #000001", "config")
	testing.expect_value(t, settings.scene, "aurora")
	testing.expect_value(t, settings.image, "/a/My Pictures/x=1.png")
	testing.expect_value(t, settings.colors.text, [4]u8{0x10, 0x20, 0x30, 0xFF})
	testing.expect_value(t, settings.colors.accent, [4]u8{0, 0, 1, 0xFF})
	testing.expect_value(t, settings.colors.subtext, DEFAULT_SETTINGS.colors.subtext)
}

@(test)
a_wrong_line_is_skipped :: proc(t: ^testing.T) {
	context.logger.lowest_level = .Error
	settings := DEFAULT_SETTINGS
	settings_apply(&settings, "accent = tomato\ntext = #12345g\nspeed = 3\nnot a setting\n", "config")
	testing.expect_value(t, settings, DEFAULT_SETTINGS)
}

@(test)
a_scene_name_is_a_file_in_the_config_folder :: proc(t: ^testing.T) {
	named := scene_shader_path("aurora", "/c")
	defer delete(named)
	testing.expect_value(t, named, "/c/aurora.slang")
	testing.expect_value(t, scene_shader_path("../x/my.slang", "/c"), "../x/my.slang")
}
