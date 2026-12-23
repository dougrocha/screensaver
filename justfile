set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

# The Veil checkout to build against: `just veil=/path/to/veil build`, or set $VEIL.
veil := env("VEIL", justfile_directory() / ".." / "veil")
flags := "-collection:veil='" + veil + "/src' -collection:shared='" + veil + "/shared' -custom-attribute:shader_shared"
slangc_flags := "-target spirv -fvk-use-entrypoint-name -entry vertex_main -stage vertex -entry fragment_main -stage fragment"

build: veil-ready
    mkdir -p build
    odin build src {{flags}} -o:speed -define:VEIL_VALIDATION=false -out:build/screensaver

# Cover every screen of the session this runs in, until a key or the mouse.
run *args: build
    ./build/screensaver {{args}}

# Put the program in ~/.local/bin, where the session starts it from. A later build doesn't change that copy.
install: check build
    install -Dm755 build/screensaver ~/.local/bin/screensaver

uninstall:
    rm -f ~/.local/bin/screensaver

# Everything a change has to pass. The tests draw off-screen on this computer's GPU.
check: veil-ready shaders-check
    mkdir -p build
    odin check src {{flags}} -vet -vet-packages:main,drawing
    odin test src {{flags}} -out:build/test-main
    odin test src/drawing {{flags}} -out:build/test-drawing

# Bake the contours to the committed SPIR-V.
shaders:
    slangc shaders/contours.slang {{slangc_flags}} -o src/drawing/contours.spv

# Fails when the committed SPIR-V is stale.
shaders-check:
    mkdir -p build
    slangc shaders/contours.slang {{slangc_flags}} -o build/contours.spv
    cmp -s build/contours.spv src/drawing/contours.spv || { echo "src/drawing/contours.spv is stale: run just shaders" >&2; exit 1; }

# Build the files Veil generates. This writes to the Veil checkout, so nothing else here runs it.
veil-prepare:
    just --justfile '{{veil}}/justfile' vma wayland

[private]
veil-ready:
    #!/usr/bin/env bash
    set -euo pipefail
    veil='{{veil}}'
    [ -d "$veil/src/draw" ] || { echo "no Veil checkout at $veil: pass veil=<path> or set VEIL" >&2; exit 1; }
    # veil-prepare can't help a Veil that is too old to have these.
    [ -f "$veil/shared/odin-wayland/protocols/wlr-layer-shell-unstable-v1.xml" ] ||
        { echo "the Veil at $veil has no layer-shell overlays: pass veil=<path> to one that has, or set VEIL" >&2; exit 1; }
    for file in odin-vma/libvma_linux_x86_64.a odin-wayland/{wayland,xdg/shell,wlr/layer-shell,wp/viewporter}.odin; do
        [ -f "$veil/shared/$file" ] || { echo "$veil lacks shared/$file: run just veil='$veil' veil-prepare" >&2; exit 1; }
    done
