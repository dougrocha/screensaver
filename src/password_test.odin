package main

import "core:mem"
import "core:strings"
import "core:testing"

@(private = "file")
text_of :: proc(p: ^Password) -> string {
	return string(p.bytes[:p.len])
}

@(test)
password_deletes_whole_characters :: proc(t: ^testing.T) {
	p: Password
	testing.expect(t, password_add(&p, "aé"))
	testing.expect(t, password_add(&p, "€😀"))
	testing.expect_value(t, password_characters(&p), 4)
	for left in ([]string{"aé€", "aé", "a", "", ""}) {
		password_delete_last(&p)
		testing.expect_value(t, text_of(&p), left)
		testing.expect(t, mem.check_zero(p.bytes[p.len:]))
	}
}

@(test)
password_refuses_text_it_would_have_to_cut :: proc(t: ^testing.T) {
	p: Password
	longest := strings.repeat("x", PAM_MAX_RESP_SIZE - 1, context.temp_allocator)
	testing.expect(t, password_add(&p, "plum"))
	testing.expect(t, !password_add(&p, longest))
	testing.expect(t, !password_add(&p, "tart\x00s"))
	testing.expect_value(t, text_of(&p), "plum")

	password_clear(&p)
	testing.expect(t, password_add(&p, longest))
	testing.expect(t, !password_add(&p, "x"))
	testing.expect_value(t, p.len, PAM_MAX_RESP_SIZE - 1)
}

@(test)
password_clear_leaves_only_zeros :: proc(t: ^testing.T) {
	p: Password
	password_add(&p, "plum tart 7")
	password_clear(&p)
	testing.expect(t, mem.check_zero(mem.ptr_to_bytes(&p)))
}
