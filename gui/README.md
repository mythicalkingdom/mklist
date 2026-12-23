# mklistg - the GUI viewer

The graphical version of mklist: the same viewing core (text and hex views, ANSI / man-page / Markdown formatting,
find / regex / hex-byte search, memory-windowed reading of files of any size, stdin as a pager), drawn with
BGRABitmap on Lazarus (LCL) in the style of mkeditg: a flat menu bar, a tab for every file, a monospace text area, a
scroll bar that works on huge files, light and dark themes.

Build (Lazarus 4 and its LCL for GTK2 are needed; GTK3 / Qt6 only need a different `--ws`):

    git clone https://github.com/bgrabitmap/bgrabitmap ~/lazarus-packages/bgrabitmap
    git clone https://github.com/bgrabitmap/bgracontrols ~/lazarus-packages/bgracontrols
    lazbuild --add-package-link ~/lazarus-packages/bgrabitmap/bgrabitmap/bgrabitmappack.lpk
    lazbuild --add-package-link ~/lazarus-packages/bgracontrols/bgracontrols.lpk
    make gui          # build/mklistg
    make install      # also installs it, with its menu entry and icon, when it has been built

## Using it

* **Keys:** the arrow keys, PgUp / PgDn / Space, Home / End scroll; Left / Right scroll sideways. Ctrl+F or `/` finds,
  `\` finds with exact case, F3 / Shift+F3 (or `n` / `N`) repeat, Ctrl+G goes to a line (`+N`, `-N`, `N%` and `$hex`
  too). F2 or Alt+H switches between text and hex; `W` wraps; Alt+T tabs, Alt+R ruler, Alt+J junk filter, Alt+Q
  ANSI codes; `F` follows (tails) the file. Ctrl+O opens, Ctrl+W closes the tab, Ctrl+Tab changes tab, Ctrl+Q quits.
  F1 lists them all.
* **Formatting:** ANSI colours, bold, underline and reverse, man-page overstrike (`X BS X`, `_ BS X`) and Markdown
  (`.md` files) are shown with real bold and italic faces and the theme's colours. View, ANSI / man-page codes and
  View, Markdown switch them off to see the raw text.
* **Mouse:** drag to select, double click a word, triple click a line, Ctrl+C copies the text as displayed (formatting
  codes removed); the wheel scrolls (Ctrl+wheel changes the text size); the scroll bar works on files of any size;
  right click opens the View menu. Drop files on the window to open them.
* **Standard input:** `some-command | mklistg` shows the output as it arrives; it also works as `$PAGER`-style viewer.
* **Settings:** theme, font and size are kept in `~/.config/list/mklistg.cfg`; the view options (wrap, tabs, ruler,
  ...) are the ones mklist saves with Save options, in the same folder, so the two share them.

Options for tests: `--dark`, `--light`, `--size WxH`, `-x` (hex), `-m SIZE`, `--keys "down pgdn hex find:text ..."`,
`--dump FILE.txt` (the state of the viewer and the rows as shown, with a line of style letters under each),
`--screenshot FILE.png`, `--wait SECONDS`. `make test-gui` runs the suite in `tests/gui_tests.py` on a nested X
server (Xephyr; python3-xlib for the tests that send real key events).

Text is one cell per character, so fixed width fonts only (View, Larger / Smaller text, or Ctrl+wheel; the font
is chosen with View, Font... which lists the installed fixed-width fonts, or all fonts if you tick the box; the choice is
kept as `font=` in `mklistg.cfg`); wide (CJK) characters are shown in one cell. **Not in this version:** split
windows, block marking and writing, print, and a Windows build (nothing in the code is Unix only, but it has not been
tried).
