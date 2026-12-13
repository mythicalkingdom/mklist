# mklist

A text-mode file viewer written in Free Pascal, modelled on Vernon Buerg's DOS LIST: text and hex modes, status lines
top and bottom, memory-windowed reading of big files, stdin as a pager, follow/tail, command history, remembered
positions, bytes search and regex search, ANSI colour/bold/underline codes, man-page backspace overstrike (shown as
colours), and Markdown formatting for .md files (toggle with the `md` command).

The terminal viewer in text mode, and in hex mode (Alt-H toggles):

![mklist in a terminal, text mode](docs/mklist.png)

![mklist in a terminal, hex mode](docs/mklist-hex.png)

    make                              # needs fpc 3.2+; produces build/mklist (about 420 KB)
    make install                      # /usr/local/bin/mklist (may need sudo)
    make gui                          # mklistg, the GUI viewer (needs Lazarus, see gui/README.md)
    make install PREFIX=$HOME/.local  # ~/.local/bin/mklist (and mklistg if built)
    make test                         # behavioural tests (python3 + `pip install pyte`)
    build/mklist [-x] [-m SIZE] [- | file | wildcard | directory]...
    some-command | build/mklist

Press F1 for the help: the keys, then the commands you can type on the command line.

![mklist help, the keys](docs/mklist-help.png)

![mklist help, navigation and commands](docs/mklist-help2.png)

The configuration (`list.cfg`, `history.txt`, `positions.txt`) lives in
`~/.config/list/` (`%APPDATA%\list\` on Windows); `mklist` and `mklistg` share it.

## Regex search

`r` or `re PATTERN` (any case) / `rex PATTERN` (exact case), using FPC's `RegExpr` (TRegExpr): Perl-like syntax
with `\d \w \s`, classes, groups, `|`, `{n,m}`, lazy quantifiers. Matching is byte-wise and per line (`^`/`$` are
line anchors, `.` does not cross a newline), non-overlapping, and highlighted on screen. Case-insensitive matching
is ASCII only, and `.` matches one byte, so it takes two to match an accented letter. In hex mode only the last hit
is highlighted, and in windowed (big) files a match longer than 4 KB that straddles a 1 MB chunk boundary can be missed.

## Terminal viewer notes

* **Terminal layer:** mktui's `TuiTerm`, `TuiKeys` and `TuiScreen` (UTF-8 output with only the changed cells written, the
  xterm / VT / Linux console key sequences, a resize follows the terminal). Text is shown as real Unicode where a character
  is one column wide; a wide character (CJK, emoji) shows as `?`, and a character a file has in no encoding shows as the
  nearest CP437 character. Files that are not UTF-8 are shown as CP437.
* **Colours:** the 16 standard terminal colours (so exact shades depend on the terminal theme), and only 8
  background colours (0-7). Find highlight defaults to black on brown.
* **Mouse:** the wheel scrolls three lines (Shift or Ctrl+wheel a page). Drag to select text (the selection is
  shown reversed), double click a word, click three times for a line; letting go copies the text to the terminal's
  clipboard (the OSC 52 sequence: xterm, kitty, WezTerm, Windows Terminal and tmux with `set-clipboard on` accept it;
  some terminals need it enabled). Any key clears the selection. While the mouse is on, the terminal's own selection needs
  Shift+drag; the `mouse` command (or the toggles list) switches it off, and `mouse=` in `list.cfg` keeps the choice.
* **Keyboard:** mktui's key parser. A lone Esc is delivered after 40 ms, long pastes work, and UTF-8 can be typed on the
  command line.
* Alt-E (25/43 rows) is not supported. Resizing the terminal works on Unix.
* No threads: piped input is read with non-blocking reads from the main loop.
* **Untested:** everything was developed and tested on Linux only. The Windows branches (stdin pipe via
  `PeekNamedPipe`, `PRN` printing, `%APPDATA%`) have not been compiled or run.

## Tests

`tests/run_tests.py` drives the program through a pseudo-terminal and reads the screen back with a terminal
emulator (`pyte`), so it checks what a user would see: views, search and regex, big-file windowing and line
numbers, stdin, follow/tail, Esc handling, key bursts, history, remembered positions, windows, copy, resize, etc.
`LIST_BIN=/path/to/mklist python3 tests/run_tests.py` tests another build; `-k NAME` selects tests and `-v` prints
tracebacks.

## mklistg, the GUI viewer

`mklistg` is the same viewer in a window (Lazarus / BGRABitmap, like mkedit's `mkeditg`): tabs, a monospace text and hex
view with real bold / italic for ANSI, man-page and Markdown formatting, a find dialog (text, regex, hex bytes), mouse
selection and copy, scroll bar for huge files, light and dark themes. It shares the viewing core with the terminal
program (`src/uViewer.pas`, `src/uSession.pas`); `gui/` holds the front end. See [gui/README.md](gui/README.md).

![mklistg, light theme, with search hits](docs/mklistg.png)

![mklistg, dark theme, hex mode](docs/mklistg-hex.png)

## Shared code

The units that the MK programs have in common are git submodules: `mkrtl` (file calls through `MKFile`, `MKCp437`, `MKFold` ...) and `mktui` (a text user interface library, not used yet). Clone with `git clone --recursive`, or run `git submodule update --init` in an existing clone. Every file call in `src/` goes through `MKFile` (`python3 mkrtl/tests/filecalls.py src` checks it); non-CP437 characters in the terminal viewer are shown as the nearest CP437 character (`MKFold`).

## Packages

- `make deb` builds `build/mklist_<version>_<arch>.deb` (terminal viewer, and `mklistg` with its menu entry and icons when Lazarus is available).
- `make arm64` cross-compiles `mklist` for 64 bit ARM Linux (Raspberry Pi, ARM servers) and builds `build/mklist_<version>_arm64.deb`, terminal viewer only (needs fpcupdeluxe, `binutils-aarch64-linux-gnu` and `libc6-dev-arm64-cross`; see `tools/cross-arm64.sh`). Not run on ARM hardware.
- `make installer` cross-compiles `mklist.exe` and `mklistg.exe` (`make win-console`, `make win` build one each) and builds the Inno Setup installer with both under wine; `installer\build-installer.bat` does it on Windows (see `installer/README.md`).
- `python3 tools/mkicons.py` regenerates the PNG, `.ico` and `.res` icon files from `icons/mklistg.svg`.
