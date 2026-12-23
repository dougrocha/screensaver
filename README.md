# screensaver

A screensaver for Linux and Wayland, written in Odin on [Veil](../veil). It covers every monitor until you press a key or use the mouse.

It shows the wallpaper from `~/.config/hypr/colors.conf`, panning slowly and dimmed, with the time and date in the colours of `~/.config/quickshell/palette.json`. The other scene, `contours`, is a shader: contour lines of a slowly changing height field, in the palette's accent colour.

## Use

```sh
screensaver                     # the wallpaper
screensaver -scene:contours
screensaver -scene:my.slang     # your own shader
```

It ends on a key press, a mouse button, the wheel, or the pointer moving more than 12 logical pixels, and on SIGINT or SIGTERM. All of those exit with 0. Anything else means it could not run, so a caller can fall back. A second copy exits with 0 and leaves the first one running.

It needs a compositor with wlr layer shell. It knows nothing of the session lock: whatever locks the screen should also end it with SIGTERM, or it is still there after the unlock.

## Build

Needs Odin, just, `slangc`, a Vulkan 1.3 driver, and a Veil checkout beside this one. Veil must have layer-shell overlays (`platform.window_create_overlay`). Images are read by stb_image: JPEG, PNG, BMP and GIF work, WebP and AVIF don't and leave the background plain.

```sh
just build                      # makes build/screensaver
just run                        # builds, then covers every screen of this session
just install                    # checks, builds and copies it to ~/.local/bin
just uninstall
just check
just veil=/path/to/veil build   # or set VEIL
```

Veil generates its Wayland bindings and builds VMA; git ignores both. A build stops with a message when they are missing, and `just veil-prepare` makes them. That is the only recipe that writes to the Veil checkout.

## Save a frame

```sh
just run -shot:frame.png -scene:contours -at:200 -size:2560x1440
```

`-at` is the time in seconds since the start, which sets the pan and the shader. The clock shows the time it is now. This needs a GPU, and no compositor.

## Shaders

For a scene of your own, copy `shaders/example.slang`. A scene defines `fragment_main`, and `#include "screensaver.slang"` gives it `pc`: the resolution, the time, the clock's place and the accent colour. The program has that file built in, so yours can be anywhere. Its light is added to a dark screen that already has the clock. There are no textures. It is compiled at each start, which needs `slangc` on `PATH`; an error is printed and nothing covers the screen.

`shaders/contours.slang` is baked to `src/drawing/contours.spv`, which is committed. After an edit, run `just shaders`.
