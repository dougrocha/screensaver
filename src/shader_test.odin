package main

import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:testing"

@(test)
shader_compiles_or_says_what_is_wrong :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "screensaver-test-*", context.temp_allocator)
	if !testing.expect_value(t, err, nil) do return
	defer os.remove_all(dir)
	good, _ := filepath.join({dir, "good.slang"}, context.temp_allocator)
	bad, _ := filepath.join({dir, "bad.slang"}, context.temp_allocator)
	_ = os.write_entire_file(good, #load("../shaders/example.slang", string))
	_ = os.write_entire_file(bad, "#include \"screensaver.slang\"\nfloat4 fragment_main() { return nope; }\n")

	code, problem := shader_compile(good)
	defer delete(code)
	testing.expect_value(t, problem, "")
	testing.expect(t, len(code) > 0 && code[0] == 0x07230203, "not SPIR-V")

	_, problem = shader_compile(bad)
	testing.expectf(t, strings.contains(problem, "bad.slang") && strings.contains(problem, "nope"), "got %q", problem)
}
