package drawing

import "core:strings"
import "core:sys/posix"

// Reading a FIFO waits for a writer, and nothing is locked while it waits. stat doesn't open the file.
file_irregular :: proc(path: string) -> bool {
	info: posix.stat_t
	found := posix.stat(strings.clone_to_cstring(path, context.temp_allocator), &info) == .OK
	return found && !posix.S_ISREG(info.st_mode)
}
