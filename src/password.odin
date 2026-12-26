package main

import "core:mem"
import "core:strings"
import "core:unicode/utf8"

PAM_MAX_RESP_SIZE :: 512

Password :: struct {
	bytes: [PAM_MAX_RESP_SIZE]u8,
	len:   int,
}

password_add :: proc(p: ^Password, text: string) -> bool {
	fits_with_terminator := p.len + len(text) < len(p.bytes)
	ends_early_in_c := strings.index_byte(text, 0) >= 0
	if !fits_with_terminator || ends_early_in_c do return false
	p.len += copy(p.bytes[p.len:], text)
	return true
}

password_delete_last :: proc(p: ^Password) {
	_, width := utf8.decode_last_rune(p.bytes[:p.len])
	p.len -= width
	mem.zero_explicit(&p.bytes[p.len], width)
}

password_clear :: proc(p: ^Password) {
	mem.zero_explicit(p, size_of(Password))
}

password_characters :: proc(p: ^Password) -> int {
	return utf8.rune_count(p.bytes[:p.len])
}
