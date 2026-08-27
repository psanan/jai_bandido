#import "Basic";
#import "POSIX";

/*
Terminal raw mode and single keystroke input handling.
Encapsulates low-level termios and libc details.

Completely written by Gemini
*/

Key :: enum {
    UNKNOWN :: 0;

    // Special / Navigation
    ENTER;
    TAB;
    SPACE;
    BACKSPACE;
    ESCAPE;
    UP;
    DOWN;
    LEFT;
    RIGHT;

    // Letters
    A; B; C; D; E; F; G; H; I; J; K; L; M;
    N; O; P; Q; R; S; T; U; V; W; X; Y; Z;

    // Digits
    NUM_0; NUM_1; NUM_2; NUM_3; NUM_4;
    NUM_5; NUM_6; NUM_7; NUM_8; NUM_9;
}

// Low-level termios definitions.
// The struct layout, VMIN/VTIME indices and ICANON/ECHO values below are macOS-specific
// (on Linux they would silently corrupt the terminal settings), so only allow macOS.
#assert(OS == .MACOS);

termios :: struct {
    c_iflag  : u64;
    c_oflag  : u64;
    c_cflag  : u64;
    c_lflag  : u64;
    c_cc     : [20] u8;
    c_ispeed : u64;
    c_ospeed : u64;
}

libc :: #library,system "libc";
tcgetattr :: (fd: s32, termios_p: *termios) -> s32 #foreign libc;
tcsetattr :: (fd: s32, optional_actions: s32, termios_p: *termios) -> s32 #foreign libc;

TCSANOW :: 0;
ICANON  :: 0x0100;
ECHO    :: 0x0008;

// Blocks until a single keystroke is received from the terminal and returns the corresponding Key.
read_key :: () -> Key {
    orig: termios;
    is_terminal := (tcgetattr(STDIN_FILENO, *orig) == 0);

    if is_terminal {
        raw := orig;
        raw.c_lflag &= ~(cast(u64)(ICANON | ECHO));
        raw.c_cc[16] = 1; // VMIN = 1 character
        raw.c_cc[17] = 0; // VTIME = 0
        tcsetattr(STDIN_FILENO, TCSANOW, *raw);
    }
    defer if is_terminal tcsetattr(STDIN_FILENO, TCSANOW, *orig);

    buffer: [256] u8;
    while true {
        bytes_read := read(STDIN_FILENO, buffer.data, buffer.count - 1);
        if bytes_read < 0 continue; // Interrupted, retry
        if bytes_read == 0 {
            // End of input reached (e.g. closed pipe or Ctrl+D)
            exit(0);
        }

        str := to_string(buffer.data, bytes_read);

        // Enter
        if str == "\n" || str == "\r" return .ENTER;

        // Common whitespace and controls
        if str == "\t" return .TAB;
        if str == " "  return .SPACE;
        if str == "\x7f" || str == "\x08" return .BACKSPACE;

        // Escape sequences for arrow keys
        if str == "\e[A" || str == "\eOA" return .UP;
        if str == "\e[B" || str == "\eOB" return .DOWN;
        if str == "\e[C" || str == "\eOC" return .RIGHT;
        if str == "\e[D" || str == "\eOD" return .LEFT;

        // Escape key itself
        if str == "\e" return .ESCAPE;

        // Single character ASCII letters and digits
        if bytes_read == 1 {
            c := buffer[0];
            if c >= #char "a" && c <= #char "z" {
                return xx (cast(s64)Key.A + (c - #char "a"));
            }
            if c >= #char "A" && c <= #char "Z" {
                return xx (cast(s64)Key.A + (c - #char "A"));
            }
            if c >= #char "0" && c <= #char "9" {
                return xx (cast(s64)Key.NUM_0 + (c - #char "0"));
            }
        }

        return .UNKNOWN;
    }
}

// Convenience helper to block until Enter is pressed, ignoring any other keys.
wait_for_enter :: () {
    while true {
        key := read_key();
        if key == .ENTER break;
    }
}
