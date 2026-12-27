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
	size_dip = 15,
}
@(private)
MESSAGE_STYLE :: txt.Style {
	family   = .UI,
	weight   = 400,
	size_dip = 15,
}

@(private)
CLOCK_ABOVE_CENTER :: 200
@(private)
TIME_TO_DATE :: 4
@(private)
DATE_TO_FIELD :: 32

@(private)
FIELD_WIDTH :: 240
@(private)
FIELD_HEIGHT :: 38
@(private)
FIELD_RADIUS :: 12
@(private)
FIELD_OPACITY :: 0.6
@(private)
DOT_SIZE :: 8
@(private)
DOT_STEP :: 14
@(private)
MOST_DOTS :: 14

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
