package drawing

import txt "veil:text"

@(private)
FONT :: "JetBrainsMono Nerd Font Propo"
@(private)
TIME_STYLE :: txt.Style {
	family   = .UI,
	weight   = 300,
	size_dip = 96,
	tabular  = true,
}
@(private)
DATE_STYLE :: txt.Style {
	family   = .UI,
	weight   = 500,
	size_dip = 17,
}
@(private)
FIELD_STYLE :: txt.Style {
	family   = .UI,
	weight   = 400,
	size_dip = 13,
}
@(private)
MESSAGE_STYLE :: txt.Style {
	family   = .UI,
	weight   = 400,
	size_dip = 12,
}

@(private)
CLOCK_ABOVE_CENTER :: 200
@(private)
TIME_TO_DATE :: 4
@(private)
DATE_TO_CARD :: 32

@(private)
CARD_WIDTH :: 360
@(private)
CARD_PADDING :: 16
@(private)
CARD_RADIUS :: 16
@(private)
FIELD_HEIGHT :: 32
@(private)
FIELD_PADDING :: 8
@(private)
FIELD_RADIUS :: 8
@(private)
FIELD_TO_MESSAGE :: 8
@(private)
MESSAGE_HEIGHT :: 16

@(private)
CHECKING_OPACITY :: 0.4
@(private)
FADE_SECONDS :: 0.14
@(private)
SHAKE_SECONDS :: 0.32
@(private)
SHAKE_CYCLES :: 3
@(private)
SHAKE_DISTANCE :: 8
