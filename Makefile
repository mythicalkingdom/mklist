# Free Pascal build: `make` produces build/mklist (the terminal viewer); `make gui` produces build/mklistg
FPC    ?= fpc
FLAGS  ?= -O2 -XX -CX -Xs -FU$(BUILD)
PREFIX ?= /usr/local
DESTDIR ?=

SRC     = src
BUILD   = build
BIN     = $(BUILD)/mklist

SOURCES = $(addprefix $(SRC)/,mklist.pas uApp.pas uSession.pas uViewer.pas uScreen.pas uOpts.pas uCP437.pas uSpool.pas uKeys.pas)

$(BIN): $(SOURCES)
	@mkdir -p $(BUILD)
	$(FPC) $(FLAGS) -Fu$(SRC) -o$(BIN) $(SRC)/mklist.pas

mklist: $(BIN)

# The GUI (needs Lazarus with BGRABitmap and BGRAControls, see gui/README.md)
gui: $(wildcard gui/*.pas) $(wildcard gui/*.lpr) $(SOURCES)
	mkdir -p $(BUILD)/gui-units
	lazbuild --ws=gtk2 gui/mklistg.lpi

# make install                     -> /usr/local/bin/mklist (may need sudo), and mklistg if `make gui` built it
# make install PREFIX=$$HOME/.local -> ~/.local/bin/mklist
install: $(BIN)
	install -d $(DESTDIR)$(PREFIX)/bin
	install -m 755 $(BIN) $(DESTDIR)$(PREFIX)/bin/mklist
	@if [ -x $(BUILD)/mklistg ]; then \
	  install -s -m 755 $(BUILD)/mklistg $(DESTDIR)$(PREFIX)/bin/mklistg; echo installed mklistg; \
	  install -d $(DESTDIR)$(PREFIX)/share/applications $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps; \
	  install -m 644 tools/mklistg.desktop $(DESTDIR)$(PREFIX)/share/applications/mklistg.desktop; \
	  install -m 644 icons/mklistg.svg $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps/mklistg.svg; \
	else echo 'mklistg (the GUI) not installed (not built: run make gui first, it needs Lazarus)'; fi

uninstall:
	rm -f $(DESTDIR)$(PREFIX)/bin/mklist $(DESTDIR)$(PREFIX)/bin/mklistg
	rm -f $(DESTDIR)$(PREFIX)/share/applications/mklistg.desktop $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps/mklistg.svg

# Behavioural tests on a pseudo-terminal (needs python3 and `pip install pyte`).
# Run them against another build with: LIST_BIN=/path/to/mklist python3 tests/run_tests.py
test: $(BIN)
	LIST_BIN=$(CURDIR)/$(BIN) python3 tests/run_tests.py

# The GUI on a nested X server (Xephyr), driven by command line options (see mklistg --help)
test-gui:
	MKLISTG_BIN=$(CURDIR)/$(BUILD)/mklistg python3 tests/gui_tests.py

clean:
	rm -rf $(BUILD)

.PHONY: mklist gui install uninstall test test-gui clean
