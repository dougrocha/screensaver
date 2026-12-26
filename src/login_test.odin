package main

import "core:c/libc"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:strings"
import "core:sync"
import "core:testing"
import "core:time"

@(private = "file")
RIGHT :: "plum tart é7"

@(private = "file")
slow_check_ended: sync.Sema

@(private = "file")
file_write :: proc(t: ^testing.T, name, text: string) {
	path := fmt.tprintf("%s/%s", PAM_FOLDER, name)
	testing.expect_value(t, os.write_entire_file(path, text), nil)
}

@(private = "file")
service_write :: proc(t: ^testing.T, name, before_compare: string) {
	script := fmt.tprintf("%s\nIFS= read -r -d '' given\n[ \"$given\" = '%s' ]\n", before_compare, RIGHT)
	file_write(t, fmt.tprintf("%s.sh", name), script)
	line := fmt.tprintf("auth required pam_exec.so quiet expose_authtok /bin/bash [%s/%s.sh]\n", PAM_FOLDER, name)
	file_write(t, name, line)
}

@(private = "file")
accepts :: proc(t: ^testing.T, login: ^Login, password: string) -> bool {
	testing.expect(t, password_add(&login.typed, password))
	login_check(login)
	for {
		accepted, ended := login_take_result(login)
		if ended {
			testing.expect(t, mem.check_zero(mem.ptr_to_bytes(&login.checking)))
			return accepted
		}
		time.sleep(time.Millisecond)
	}
}

@(test)
only_the_owners_right_password_is_accepted :: proc(t: ^testing.T) {
	testing.set_fail_timeout(t, 20 * time.Second)
	service_write(t, "compares", "[ \"$PAM_USER\" = \"$(id -un)\" ] || exit 1")
	login: Login
	defer delete(login.user)
	if !testing.expect(t, login_init(&login, proc() {}, "compares")) do return
	testing.expect(t, accepts(t, &login, RIGHT))
	testing.expect(t, !accepts(t, &login, "plum tart"))
	testing.expect(t, !accepts(t, &login, strings.repeat("x", PAM_MAX_RESP_SIZE - 1, context.temp_allocator)))
	testing.expect(t, accepts(t, &login, RIGHT))
}

@(test)
an_empty_password_is_not_sent :: proc(t: ^testing.T) {
	login: Login
	login_check(&login)
	testing.expect_value(t, login.state, Login_State.Idle)
}

@(test)
typing_during_a_slow_check_changes_the_next_password_only :: proc(t: ^testing.T) {
	testing.set_fail_timeout(t, 20 * time.Second)
	release := fmt.tprintf("%s/release", PAM_FOLDER)
	os.remove(release)
	service_write(t, "slow", fmt.tprintf("for _ in {{1..1000}}; do [ -e '%s' ] && break; sleep 0.01; done", release))
	login: Login
	defer delete(login.user)
	if !testing.expect(t, login_init(&login, proc() {sync.sema_post(&slow_check_ended)}, "slow")) do return

	password_add(&login.typed, RIGHT)
	login_check(&login)
	password_add(&login.typed, "wrong")
	login_check(&login)
	_, ended := login_take_result(&login)
	testing.expect(t, !ended)
	testing.expect_value(t, string(login.typed.bytes[:login.typed.len]), "wrong")

	file_write(t, "release", "")
	sync.sema_wait(&slow_check_ended)
	accepted: bool
	accepted, ended = login_take_result(&login)
	testing.expect(t, ended && accepted)
}

@(test)
a_module_that_denies_is_a_no :: proc(t: ^testing.T) {
	testing.set_fail_timeout(t, 20 * time.Second)
	file_write(t, "denies", "auth required pam_deny.so\n")
	login: Login
	defer delete(login.user)
	if !testing.expect(t, login_init(&login, proc() {}, "denies")) do return
	testing.expect(t, !accepts(t, &login, RIGHT))
}

@(test)
a_missing_service_cannot_lock :: proc(t: ^testing.T) {
	file_write(t, "other", "auth required pam_deny.so\n")
	login: Login
	testing.expect(t, !login_init(&login, proc() {}, "missing"))

	conversation := Pam_Conversation{password_answer, &login.checking}
	login.user = "someone"
	handle: ^Pam_Handle
	status := pam_open(&login, &conversation, &handle)
	testing.expect_value(t, status, PAM_SUCCESS)
	pam_end(handle, status)
}

@(test)
a_thread_that_cannot_start_is_a_no_and_cannot_lock :: proc(t: ^testing.T) {
	file_write(t, "threadless", "auth required pam_deny.so\n")
	context.allocator = mem.nil_allocator()
	login: Login
	testing.expect(t, !login_init(&login, proc() {}, "threadless"))
	password_add(&login.typed, RIGHT)
	login_check(&login)
	accepted, ended := login_take_result(&login)
	testing.expect(t, ended && !accepted)
	testing.expect(t, mem.check_zero(mem.ptr_to_bytes(&login.checking)))
}

@(test)
a_service_that_cannot_be_opened_is_a_no :: proc(t: ^testing.T) {
	testing.set_fail_timeout(t, 20 * time.Second)
	login := Login {
		user = "someone",
		wake = proc() {},
	}
	testing.expect(t, !accepts(t, &login, RIGHT))
}

@(test)
only_hidden_prompts_are_answered :: proc(t: ^testing.T) {
	PAM_PROMPT_ECHO_ON :: 2
	p: Password
	password_add(&p, RIGHT)
	info := Pam_Message{PAM_TEXT_INFO, "hello"}
	hidden := Pam_Message{PAM_PROMPT_ECHO_OFF, "Password: "}
	shown := Pam_Message{PAM_PROMPT_ECHO_ON, "Name: "}

	responses: [^]Pam_Response
	messages := [2]^Pam_Message{&hidden, &shown}
	testing.expect_value(t, password_answer(2, raw_data(&messages), &responses, &p), PAM_CONV_ERR)
	testing.expect(t, responses == nil)

	messages = {&info, &hidden}
	if !testing.expect_value(t, password_answer(2, raw_data(&messages), &responses, &p), PAM_SUCCESS) do return
	testing.expect(t, responses[0].text == nil)
	testing.expect_value(t, string(cstring(responses[1].text)), RIGHT)
	libc.free(responses[1].text)
	libc.free(responses)
}
