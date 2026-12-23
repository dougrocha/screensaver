set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

veil_rev := "21daca9ed3d69c80de35cbd46b2d9f05d984f172"
veil_vendored := justfile_directory() / "vendor/veil"
# To work on both at once: `just veil=../veil build`, or set VEIL.
veil := env("VEIL", veil_vendored)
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

# Fetch Veil at veil_rev without its assets. A checkout passed as veil= is used as it is.
[private]
veil-ready:
    #!/usr/bin/env bash
    set -euo pipefail
    veil='{{veil}}'
    if [ "$veil" != '{{veil_vendored}}' ]; then
        [ -f "$veil/shared/odin-wayland/wlr/layer-shell.odin" ] && [ -f "$veil/shared/odin-vma/libvma_linux_x86_64.a" ] && exit 0
        echo "$veil is not a prepared Veil: run just vma wayland there" >&2
        exit 1
    fi
    ready=$veil/.git/ready
    [ "$(cat "$ready" 2>/dev/null)" = '{{veil_rev}}' ] && exit 0
    [ -d "$veil/.git" ] || git clone -q --filter=blob:none --sparse --no-checkout https://github.com/dougrocha/veil "$veil"
    git -C "$veil" sparse-checkout set src shared
    git -C "$veil" cat-file -e '{{veil_rev}}^{commit}' 2>/dev/null || git -C "$veil" fetch -q origin
    git -C "$veil" checkout -q --detach '{{veil_rev}}'
    just --justfile "$veil/justfile" vma wayland
    echo '{{veil_rev}}' >"$ready"
