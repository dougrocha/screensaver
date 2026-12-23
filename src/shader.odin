// Compiles a scene shader of the user's own.
package main

import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:slice"
import "core:strings"

@(private = "file")
PRELUDE :: #load("../shaders/screensaver.slang", string)

// The SPIR-V of a Slang file that defines fragment_main. problem is slangc's own message when the file is wrong.
shader_compile :: proc(path: string) -> (code: []u32, problem: string) {
	if !os.exists(path) do return nil, "no such file"
	dir, dir_err := os.make_directory_temp("", "screensaver-*", context.temp_allocator)
	if dir_err != nil do return nil, "cannot make a temporary folder"
	defer os.remove_all(dir)
	prelude, _ := filepath.join({dir, "screensaver.slang"}, context.temp_allocator)
	out, _ := filepath.join({dir, "out.spv"}, context.temp_allocator)
	if os.write_entire_file(prelude, PRELUDE) != nil do return nil, "cannot write a temporary file"

	// The same flags as slangc_flags in the justfile.
	command := []string {
		"slangc",
		path,
		"-I",
		dir,
		"-target",
		"spirv",
		"-fvk-use-entrypoint-name",
		"-entry",
		"vertex_main",
		"-stage",
		"vertex",
		"-entry",
		"fragment_main",
		"-stage",
		"fragment",
		"-o",
		out,
	}
	state, _, stderr, err := os.process_exec({command = command}, context.temp_allocator)
	if err != nil do return nil, "cannot run slangc: is it installed and on PATH?"
	if state.exit_code != 0 do return nil, strings.trim_space(string(stderr))

	bytes, read_err := os.read_entire_file(out, context.temp_allocator)
	if read_err != nil || len(bytes) == 0 || len(bytes) % size_of(u32) != 0 do return nil, "slangc wrote no shader"
	code = make([]u32, len(bytes) / size_of(u32))
	mem.copy(raw_data(code), raw_data(bytes), len(slice.to_bytes(code)))
	return code, ""
}
