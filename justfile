set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

veil_rev := "21daca9ed3d69c80de35cbd46b2d9f05d984f172"
veil_vendored := justfile_directory() / "vendor/veil"
veil := env("VEIL", veil_vendored)
flags := "-collection:veil='" + veil + "/src' -collection:shared='" + veil + "/shared' -custom-attribute:shader_shared"
slangc_flags := trim(read("shaders/slangc_flags"))

build: veil-ready
    mkdir -p build
    odin build src {{flags}} -o:speed -define:VEIL_VALIDATION=false -out:build/screensaver

# Cover every screen of the session this runs in, until a key or the mouse.
run *args: build
    ./build/screensaver {{args}}

# Put the program in ~/.local/bin, where the session starts it from. A later build doesn't change that copy.
install: build
    install -Dm755 build/screensaver ~/.local/bin/screensaver

uninstall:
    rm -f ~/.local/bin/screensaver

# TODO: test on Linux with a GPU: a full run, its time against the steps run in order, and Ctrl-C partway.
# Everything a change has to pass, side by side. Each step's output is shown whole, and kept in build/STEP.log.
check: veil-ready
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p build
    steps=(shaders-check vet test-main test-drawing)
    pids=()
    # With -m each step is a process group, so stopping the check also stops the compilers and tests under it.
    set -m
    trap 'trap "" HUP INT TERM; for pid in "${pids[@]}"; do kill -- "-$pid" 2>/dev/null || true; done; wait; exit 130' HUP INT TERM
    for step in "${steps[@]}"; do
        {{quote(just_executable())}} --justfile {{quote(justfile())}} --no-deps flags={{quote(flags)}} slangc_flags={{quote(slangc_flags)}} "$step" </dev/null >"build/$step.log" 2>&1 &
        pids+=($!)
    done
    failed=()
    for i in "${!steps[@]}"; do
        wait "${pids[i]}" || failed+=("${steps[i]}")
        echo "== ${steps[i]}"
        cat "build/${steps[i]}.log"
    done
    [ ${#failed[@]} = 0 ] || { echo "failed: ${failed[*]}" >&2; exit 1; }

vet: veil-ready
    odin check src {{flags}} -vet -vet-packages:main,drawing

test-main: veil-ready
    mkdir -p build
    odin test src {{flags}} -out:build/test-main

# Draws off-screen on this computer's GPU.
test-drawing: veil-ready
    mkdir -p build
    odin test src/drawing {{flags}} -out:build/test-drawing

# Bake the contours to the committed SPIR-V.
shaders:
    slangc shaders/contours.slang {{slangc_flags}} -o src/drawing/contours.spv

# Fails when the committed SPIR-V is stale.
shaders-check:
    mkdir -p build
    slangc shaders/contours.slang {{slangc_flags}} -o build/contours.spv
    cmp -s build/contours.spv src/drawing/contours.spv || { echo "src/drawing/contours.spv is stale: run just shaders" >&2; exit 1; }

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
