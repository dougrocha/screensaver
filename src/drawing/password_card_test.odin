package drawing

import "core:testing"

import "veil:draw"

@(test)
a_fade_starts_from_where_the_last_one_is :: proc(t: ^testing.T) {
	HALF :: FADE_SECONDS / 2
	f := Fade{from = {0, 0, 0, 255}, to = {0, 0, 0, 255}, start = -1}
	fade_to(&f, {200, 0, 0, 255}, 10)
	testing.expect_value(t, fade_at(f, 10), draw.Color{0, 0, 0, 255})
	testing.expect_value(t, fade_at(f, 10 + HALF), draw.Color{100, 0, 0, 255})
	fade_to(&f, {200, 0, 0, 255}, 10 + HALF)
	testing.expect_value(t, fade_at(f, 10 + 2 * HALF), draw.Color{200, 0, 0, 255})
	fade_to(&f, {0, 0, 0, 255}, 10 + HALF)
	testing.expect_value(t, fade_at(f, 10 + HALF), draw.Color{100, 0, 0, 255})
}

@(test)
the_card_moves_only_after_a_change :: proc(t: ^testing.T) {
	SOON :: 0.001
	colors := Colors {
		text    = {255, 255, 255, 255},
		surface = {0, 0, 0, 255},
		danger  = {255, 0, 0, 255},
	}
	c := card_create(colors)
	testing.expect(t, !card_moving(c, 0))
	testing.expect_value(t, fade_at(c.field, 0), draw.Color{15, 15, 15, 255})
	card_update(&c, colors, 0, false, 5)
	testing.expect(t, !card_moving(c, 5))
	card_update(&c, colors, 3, false, 5)
	testing.expect(t, card_moving(c, 5 + SOON) && !card_moving(c, 5 + FADE_SECONDS + SOON))
	testing.expect_value(t, c.field.to, draw.Color{36, 36, 36, 255})

	card_update(&c, colors, 0, true, 6)
	testing.expect_value(t, c.characters, 3)
	testing.expect_value(t, c.field.to, draw.Color{6, 6, 6, 255})
	c.wrong, c.shake_start = true, 7
	card_update(&c, colors, 0, false, 7)
	testing.expect_value(t, c.characters, 0)
	testing.expect_value(t, c.field.to, draw.Color{38, 0, 0, 255})
	quarter_turn := SHAKE_SECONDS / f64(4 * SHAKE_CYCLES)
	testing.expect(t, shake_offset(c, 7 + quarter_turn) > 0 && shake_offset(c, 7 + 3 * quarter_turn) < 0)
	testing.expect(t, card_moving(c, 7 + SHAKE_SECONDS - SOON) && !card_moving(c, 7 + SHAKE_SECONDS + SOON))
	testing.expect_value(t, shake_offset(c, 7 + SHAKE_SECONDS + SOON), 0)
}
