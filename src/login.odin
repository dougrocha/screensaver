package main

import "core:c"
import "core:c/libc"
import "core:fmt"
import "core:mem"
import "core:strings"
import "core:sync"
import "core:sys/posix"
import "core:thread"

foreign import pam "system:pam"

@(private = "file")
PAM_TEST_FOLDER :: #config(PAM_TEST_FOLDER, "")
#assert(ODIN_TEST == (PAM_TEST_FOLDER != ""))
PAM_FOLDER :: "/etc/pam.d" when PAM_TEST_FOLDER == "" else PAM_TEST_FOLDER

PAM_SUCCESS :: 0
PAM_BUF_ERR :: 5
PAM_CONV_ERR :: 19
PAM_PROMPT_ECHO_OFF :: 1
PAM_ERROR_MSG :: 3
PAM_TEXT_INFO :: 4

Pam_Message :: struct {
	style: c.int,
	text:  cstring,
}

Pam_Response :: struct {
	text:    [^]u8,
	retcode: c.int,
}

Pam_Conversation :: struct {
	answer: proc "c" (count: c.int, messages: [^]^Pam_Message, responses: ^[^]Pam_Response, password: rawptr) -> c.int,
	data:   rawptr,
}

Pam_Handle :: struct {}

foreign pam {
	pam_start :: proc(service, user: cstring, conversation: ^Pam_Conversation, handle: ^^Pam_Handle) -> c.int ---
	pam_start_confdir :: proc(service, user: cstring, conversation: ^Pam_Conversation, folder: cstring, handle: ^^Pam_Handle) -> c.int ---
	pam_authenticate :: proc(handle: ^Pam_Handle, flags: c.int) -> c.int ---
	pam_end :: proc(handle: ^Pam_Handle, status: c.int) -> c.int ---
}

Login_State :: enum {
	Idle,
	Checking,
	Denied,
	Accepted,
}

// Must stay where login_init found it: its pages are locked in memory, and a check holds its address.
Login :: struct {
	typed:    Password,
	checking: Password,
	service:  cstring,
	user:     cstring,
	wake:     proc(),
	thread:   ^thread.Thread,
	state:    Login_State,
}

login_init :: proc(login: ^Login, wake: proc(), service: cstring = "login") -> (can_lock: bool) {
	login.service = service
	login.wake = wake
	posix.mlock(login, size_of(Login))

	// With an unlimited stack size no thread starts, and then every check would deny.
	probe := thread.create_and_start(proc() {})
	if probe == nil do return false
	thread.destroy(probe)

	// Without this file pam_start still succeeds, with the service "other", which denies everybody.
	service_file := fmt.ctprintf("%s/%s", PAM_FOLDER, service)
	if posix.access(service_file, {.R_OK}) != .OK do return false

	entry: posix.passwd
	strings_of_entry: [4096]u8
	found: ^posix.passwd
	posix.getpwuid_r(posix.getuid(), &entry, raw_data(&strings_of_entry), len(strings_of_entry), &found)
	if found == nil do return false
	login.user = strings.clone_to_cstring(string(found.pw_name))

	conversation := Pam_Conversation{password_answer, &login.checking}
	handle: ^Pam_Handle
	status := pam_open(login, &conversation, &handle)
	if status != PAM_SUCCESS do return false
	pam_end(handle, status)
	return true
}

login_check :: proc(login: ^Login) {
	if sync.atomic_load(&login.state) != .Idle || login.typed.len == 0 do return
	mem.copy(&login.checking, &login.typed, size_of(Password))
	password_clear(&login.typed)
	sync.atomic_store(&login.state, .Checking)
	login.thread = thread.create_and_start_with_data(login, login_thread)
	if login.thread == nil do login_end(login, .Denied)
}

login_take_result :: proc(login: ^Login) -> (accepted, ended: bool) {
	state := sync.atomic_load(&login.state)
	if state == .Idle || state == .Checking do return
	if login.thread != nil do thread.destroy(login.thread)
	login.thread = nil
	sync.atomic_store(&login.state, .Idle)
	return state == .Accepted, true
}

@(private = "file")
login_thread :: proc(data: rawptr) {
	login := (^Login)(data)
	conversation := Pam_Conversation{password_answer, &login.checking}
	handle: ^Pam_Handle
	if pam_open(login, &conversation, &handle) != PAM_SUCCESS {
		login_end(login, .Denied)
		return
	}
	status := pam_authenticate(handle, 0)
	pam_end(handle, status)
	login_end(login, .Accepted if status == PAM_SUCCESS else .Denied)
}

@(private = "file")
login_end :: proc(login: ^Login, result: Login_State) {
	password_clear(&login.checking)
	sync.atomic_store(&login.state, result)
	login.wake()
}

pam_open :: proc(login: ^Login, conversation: ^Pam_Conversation, handle: ^^Pam_Handle) -> c.int {
	when PAM_TEST_FOLDER == "" {
		return pam_start(login.service, login.user, conversation, handle)
	} else {
		return pam_start_confdir(login.service, login.user, conversation, PAM_FOLDER, handle)
	}
}

password_answer :: proc "c" (
	count: c.int,
	messages: [^]^Pam_Message,
	responses: ^[^]Pam_Response,
	password: rawptr,
) -> c.int {
	password := (^Password)(password)
	size := password.len + 1
	answers := ([^]Pam_Response)(libc.calloc(uint(count), size_of(Pam_Response)))
	if answers == nil do return PAM_BUF_ERR
	for message, i in messages[:count] {
		switch message.style {
		case PAM_PROMPT_ECHO_OFF:
			answers[i].text = ([^]u8)(libc.malloc(uint(size)))
			if answers[i].text == nil {
				answers_discard(answers[:count], size)
				return PAM_BUF_ERR
			}
			mem.copy(answers[i].text, &password.bytes, size)
		case PAM_ERROR_MSG, PAM_TEXT_INFO:
		case:
			answers_discard(answers[:count], size)
			return PAM_CONV_ERR
		}
	}
	responses^ = answers
	return PAM_SUCCESS
}

@(private = "file")
answers_discard :: proc "contextless" (answers: []Pam_Response, size: int) {
	for answer in answers {
		if answer.text == nil do continue
		mem.zero_explicit(answer.text, size)
		libc.free(answer.text)
	}
	libc.free(raw_data(answers))
}
