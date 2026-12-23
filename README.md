# screensaver

A screensaver for Linux and Wayland, written in Odin on [Veil](../veil). For now it draws in an ordinary window.

It shows what the quickshell screensaver shows: the wallpaper from `~/.config/hypr/colors.conf`, panning slowly and dimmed, with the time and date in the colours of `~/.config/quickshell/palette.json`. The other scene, `contours`, is a shader: contour lines of a slowly changing height field, in the palette's accent colour.

## Build

Needs Odin, just, `slangc`, a Vulkan 1.3 driver, and a Veil checkout beside this one. Images are read by stb_image: JPEG, PNG, BMP and GIF work, WebP and AVIF don't and leave the background plain.

```sh
just run                        # the wallpaper, in a window
just run -scene:contours
just check
just veil=/path/to/veil run     # or set VEIL
```

Veil generates its Wayland bindings and builds VMA; git ignores both. A build stops with a message when they are missing, and `just veil-prepare` makes them. That is the only recipe that writes to the Veil checkout.

## Save a frame

```sh
just run -shot:frame.png -scene:contours -at:200 -size:2560x1440
```

`-at` is the time in seconds since the start, which sets the pan and the shader. The clock shows the time it is now. This needs a GPU, and no compositor.

## Shader

`shaders/contours.slang` is baked to `src/drawing/contours.spv`, which is committed. After an edit, run `just shaders`.
