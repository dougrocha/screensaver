package drawing

import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:sys/posix"
import "core:testing"

@(test)
only_what_is_there_and_not_a_file_is_irregular :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	dir, err := os.make_directory_temp("", "screensaver-test-*", context.temp_allocator)
	if !testing.expect_value(t, err, nil) do return
	defer os.remove_all(dir)
	at :: proc(dir, name: string) -> string {
		path, _ := filepath.join({dir, name}, context.temp_allocator)
		return path
	}
	link :: proc(to, from: string) -> posix.result {
		return posix.symlink(strings.clone_to_cstring(to), strings.clone_to_cstring(from))
	}
	file, fifo := at(dir, "file"), at(dir, "fifo")
	file_link, fifo_link := at(dir, "file-link"), at(dir, "fifo-link")
	testing.expect_value(t, os.write_entire_file(file, "text"), nil)
	testing.expect_value(t, posix.mkfifo(strings.clone_to_cstring(fifo), {.IRUSR, .IWUSR}), posix.result.OK)
	testing.expect_value(t, link(file, file_link), posix.result.OK)
	testing.expect_value(t, link(fifo, fifo_link), posix.result.OK)

	for path in ([]string{file, file_link, at(dir, "missing")}) do testing.expectf(t, !file_irregular(path), "%s", path)
	for path in ([]string{fifo, fifo_link, dir}) do testing.expectf(t, file_irregular(path), "%s", path)
}
