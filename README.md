# screensaver

A screensaver for Linux and Wayland, written in Odin on [Veil](https://github.com/dougrocha/veil). It covers every monitor until you press a key or use the mouse.

It shows a picture, panning slowly and dimmed, with the time and date over it. It can also draw a shader: the built-in `contours`, or one of your own.

## Use

```sh
screensaver                     # what the config says, a picture by default
screensaver -image:~/Pictures/sky.png
screensaver -scene:contours
screensaver -scene:waves        # waves.slang in the config folder
screensaver -scene:./my.slang   # any file
screensaver -lock               # locks the session behind a password
```

It ends on a key press, a mouse button, the wheel, or the pointer moving more than 12 logical pixels, and on SIGINT or SIGTERM. All of those exit with 0. Anything else means it could not run, so a caller can fall back. A second copy exits with 0 and leaves the first one running.

It needs a compositor with wlr layer shell. Without `-lock` it knows nothing of the session lock: whatever locks the screen should also end it with SIGTERM, or it is still there after the unlock.

### Lock

`-lock` shows the same scene as a real session lock, with a card for the password on the monitor that has the keyboard. The card says when the password was wrong and when Caps Lock is on. PAM checks the password, with the service `login`. Escape or Ctrl+U clears the field.

It exits with 0 only after the right password. A picture or font that can't be loaded only prints a warning: the background stays plain, or there is no text. A settings file that can't be read is skipped. Anything else that fails before the lock, such as a shader that doesn't compile, exits with another code and leaves the session unlocked, so a caller must handle that. Once locked, it ignores the signals that ask a program to stop, such as SIGTERM and SIGINT. If the program is killed, the session stays locked, and the compositor decides whether another locker may take over: in Hyprland that is `misc.allow_session_lock_restore`.

For now it only runs in a nested compositor, and it needs `ext-session-lock-v1`.

## Config

`~/.config/screensaver/config`. Every line is optional, and options on the command line win.

```
# image, contours, or the name of a shader in this folder
scene = image
image = ~/Pictures/sky.png
text = #edeae9
accent = #ffb58f
# with -lock: the card with the password field, and a wrong password
surface = #251e1b
subtext = #bab0ab
danger = #ff5f57
```

A file called `theme` in the same folder takes the same settings and is read first. It is for a theme generator to write, so that `config` stays yours.

## Build

Needs Odin, just, a C++ compiler, `slangc`, a Vulkan 1.3 driver, wayland 1.23, wayland-protocols, libxkbcommon and PAM. The first build fetches [Veil](https://github.com/dougrocha/veil) into `vendor/veil`, at the commit `veil_rev` in the justfile names. Images are read by stb_image: JPEG, PNG, BMP and GIF work, WebP and AVIF don't and leave the background plain.

```sh
just build                      # makes build/screensaver
just run                        # builds, then covers every screen of this session
just install                    # builds and copies it to ~/.local/bin
just uninstall
just check
just veil=../veil build         # against your own Veil checkout
```

To move to a newer Veil, change `veil_rev`.

## Save a frame

```sh
just run -shot:frame.png -scene:contours -at:200 -size:2560x1440
```

`-at` is the time in seconds since the start, which sets the pan and the shader. The clock shows the time it is now. This needs a GPU, and no compositor.

## Shaders

For a scene of your own, copy `shaders/example.slang`. A scene defines `fragment_main`, and `#include "screensaver.slang"` gives it `pc`: the resolution, the time, the clock's place and the accent colour. The program has that file built in. Its light is added to a dark background, under the clock. There are no textures. Save it as `NAME.slang` in the config folder to pick it by name. It is compiled at each start, which needs `slangc` on `PATH`; an error is printed and nothing covers the screen.

`shaders/contours.slang` is baked to `src/drawing/contours.spv`, which is committed. After an edit, run `just shaders`.

## License

[MIT](LICENSE).
