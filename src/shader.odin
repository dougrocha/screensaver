package main

import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strings"

import "drawing"

@(private = "file")
PRELUDE :: #load("../shaders/screensaver.slang", string)
@(private = "file")
SLANGC_FLAGS :: #load("../shaders/slangc_flags", string)

shader_compile :: proc(path: string) -> (code: drawing.Shader_Code, problem: string) {
	if !os.exists(path) do return nil, "no such file"
	if drawing.file_irregular(path) do return nil, "not a regular file"
	dir, dir_err := os.make_directory_temp("", "screensaver-*", context.temp_allocator)
	if dir_err != nil do return nil, "cannot make a temporary folder"
	defer os.remove_all(dir)
	prelude, _ := filepath.join({dir, "screensaver.slang"}, context.temp_allocator)
	out, _ := filepath.join({dir, "out.spv"}, context.temp_allocator)
	if os.write_entire_file(prelude, PRELUDE) != nil do return nil, "cannot write a temporary file"

	command := make([dynamic]string, context.temp_allocator)
	append(&command, "slangc", path, "-I", dir, "-o", out)
	append(&command, ..strings.fields(SLANGC_FLAGS, context.temp_allocator))
	state, _, stderr, err := os.process_exec({command = command[:]}, context.temp_allocator)
	if err != nil do return nil, "cannot run slangc: is it installed and on PATH?"
	if state.exit_code != 0 do return nil, strings.trim_space(string(stderr))

	bytes, read_err := os.read_entire_file(out, context.temp_allocator)
	if read_err != nil || len(bytes) == 0 || len(bytes) % size_of(u32) != 0 do return nil, "slangc wrote no shader"
	code = make(drawing.Shader_Code, len(bytes) / size_of(u32))
	mem.copy(raw_data(code), raw_data(bytes), len(bytes))
	return code, ""
}
