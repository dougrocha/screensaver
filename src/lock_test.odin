package main

import "core:testing"

import "veil:input"

import "drawing"

@(private = "file")
press :: proc(card: ^drawing.Password_Card, login: ^Login, key: input.Key, mods: input.Mods = {}) {
	password_edit(card, login, input.Key_Event{key = key, mods = mods, down = true})
	password_edit(card, login, input.Key_Event{key = key, mods = mods})
}

@(private = "file")
typed :: proc(login: ^Login) -> string {
	return string(login.typed.bytes[:login.typed.len])
}

@(test)
keys_edit_the_password :: proc(t: ^testing.T) {
	card: drawing.Password_Card
	login: Login
	password_edit(&card, &login, input.Text_Event{"plué"})
	press(&card, &login, .Backspace)
	testing.expect_value(t, typed(&login), "plu")
	press(&card, &login, .U)
	testing.expect_value(t, typed(&login), "plu")
	press(&card, &login, .U, {.Ctrl})
	testing.expect_value(t, typed(&login), "")
	password_edit(&card, &login, input.Text_Event{"tart"})
	press(&card, &login, .Escape)
	testing.expect_value(t, typed(&login), "")
}

@(test)
keys_do_nothing_until_the_result_is_taken :: proc(t: ^testing.T) {
	card := drawing.Password_Card{wrong = true}
	for state in ([]Login_State{.Checking, .Denied, .Accepted}) {
		login := Login{state = state}
		password_add(&login.typed, "plum")
		password_edit(&card, &login, input.Text_Event{"tart"})
		for key in ([]input.Key{.Backspace, .Escape, .Enter}) do press(&card, &login, key)
		testing.expect_value(t, typed(&login), "plum")
		testing.expect_value(t, login.state, state)
	}
	testing.expect(t, card.wrong)
}

@(test)
wrong_password_goes_when_typing_starts :: proc(t: ^testing.T) {
	card := drawing.Password_Card{wrong = true}
	login: Login
	press(&card, &login, .Shift)
	press(&card, &login, .Enter)
	testing.expect(t, card.wrong)
	password_edit(&card, &login, input.Text_Event{"p"})
	testing.expect(t, !card.wrong)
}

@(test)
the_card_follows_the_keyboard :: proc(t: ^testing.T) {
	screens := []Screen{{output = 7}, {output = 9}}
	k: Keyboard_Focus
	testing.expect_value(t, screen_with_card(screens, k), 0)
	keyboard_follow(&k, 7, input.Focus_Event{true})
	keyboard_follow(&k, 9, input.Focus_Event{true})
	keyboard_follow(&k, 7, input.Focus_Event{false})
	testing.expect_value(t, k, Keyboard_Focus{9, true})
	testing.expect_value(t, screen_with_card(screens, k), 1)
	keyboard_follow(&k, 9, input.Focus_Event{false})
	testing.expect_value(t, k, Keyboard_Focus{9, false})
	testing.expect_value(t, screen_with_card(screens[:1], k), 0)
}
