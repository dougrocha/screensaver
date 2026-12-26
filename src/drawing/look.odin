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
CLOCK_ABOVE_CENTER :: 200
@(private)
TIME_TO_DATE :: 4
