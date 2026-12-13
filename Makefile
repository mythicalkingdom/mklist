# Free Pascal build: `make` produces build/mklist (the terminal viewer); `make gui` produces build/mklistg
FPC    ?= fpc
FLAGS  ?= -O2 -XX -CX -Xs -FU$(BUILD)
PREFIX ?= /usr/local
DESTDIR ?=
DOCDIR   = $(DESTDIR)$(PREFIX)/share/doc/mklist

SRC     = src
BUILD   = build
BIN     = $(BUILD)/mklist

SOURCES = $(addprefix $(SRC)/,mklist.pas uApp.pas uSession.pas uViewer.pas uScreen.pas uOpts.pas uCP437.pas uSpool.pas uKeys.pas) $(wildcard mkrtl/src/*.pas) $(wildcard mktui/src/*.pas)

$(BIN): $(SOURCES)
	@mkdir -p $(BUILD)
	$(FPC) $(FLAGS) -Fu$(SRC) -Fumkrtl/src -Fimkrtl/src -Fumktui/src -Fimktui/src -o$(BIN) $(SRC)/mklist.pas

mklist: $(BIN)

# The GUI (needs Lazarus with BGRABitmap and BGRAControls, see gui/README.md)
gui: $(wildcard gui/*.pas) $(wildcard gui/*.lpr) $(SOURCES)
	mkdir -p $(BUILD)/gui-units
	lazbuild --ws=gtk2 gui/mklistg.lpi

# make install                     -> /usr/local/bin/mklist (may need sudo), and mklistg if `make gui` built it
# make install PREFIX=$$HOME/.local -> ~/.local/bin/mklist
install: $(BIN)
	install -d $(DESTDIR)$(PREFIX)/bin $(DOCDIR)
	install -m 755 $(BIN) $(DESTDIR)$(PREFIX)/bin/mklist
	@if [ -x $(BUILD)/mklistg ]; then \
	  install -s -m 755 $(BUILD)/mklistg $(DESTDIR)$(PREFIX)/bin/mklistg; echo installed mklistg; \
	  install -d $(DESTDIR)$(PREFIX)/share/applications $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps; \
	  install -m 644 tools/mklistg.desktop $(DESTDIR)$(PREFIX)/share/applications/mklistg.desktop; \
	  install -m 644 icons/mklistg.svg $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps/mklistg.svg; \
	  for n in 16 32 48 64 128 256; do install -d $(DESTDIR)$(PREFIX)/share/icons/hicolor/$${n}x$${n}/apps; \
	    install -m 644 icons/mklistg-$$n.png $(DESTDIR)$(PREFIX)/share/icons/hicolor/$${n}x$${n}/apps/mklistg.png; done; \
	else echo 'mklistg (the GUI) not installed (not built: run make gui first, it needs Lazarus)'; fi
	install -m 644 README.md LICENSE $(DOCDIR)/

uninstall:
	rm -f $(DESTDIR)$(PREFIX)/bin/mklist $(DESTDIR)$(PREFIX)/bin/mklistg
	rm -f $(DESTDIR)$(PREFIX)/share/applications/mklistg.desktop $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps/mklistg.svg
	for n in 16 32 48 64 128 256; do rm -f $(DESTDIR)$(PREFIX)/share/icons/hicolor/$${n}x$${n}/apps/mklistg.png; done
	rm -f $(DOCDIR)/README.md $(DOCDIR)/LICENSE
	rmdir $(DOCDIR) 2>/dev/null || true

# A Debian package, build/mklist_<version>_<arch>.deb; it includes mklistg (built first, if Lazarus is there)
deb: $(BIN)
	@$(MAKE) gui || echo "mklistg could not be built (Lazarus with BGRABitmap and BGRAControls is needed): packaging without it"
	tools/mkdeb.sh

# 64 bit ARM Linux (Raspberry Pi, ARM servers): cross-compile mklist and build build/mklist_<version>_arm64.deb (no GUI)
arm64:
	tools/cross-arm64.sh
	tools/mkdeb.sh arm64

# Windows, cross-compiled on Linux (see tools/cross-win64.sh): build/mklistg.exe (win), build/mklist.exe (win-console), and
# the Inno Setup installer with both, built under wine (installer)
win:
	tools/cross-win64.sh

win-console:
	tools/cross-win64.sh console

installer:
	tools/cross-win64.sh installer

# Behavioural tests on a pseudo-terminal (needs python3 and `pip install pyte`).
# Run them against another build with: LIST_BIN=/path/to/mklist python3 tests/run_tests.py
test: $(BIN)
	LIST_BIN=$(CURDIR)/$(BIN) python3 tests/run_tests.py

# The GUI on a nested X server (Xephyr), driven by command line options (see mklistg --help)
test-gui:
	MKLISTG_BIN=$(CURDIR)/$(BUILD)/mklistg python3 tests/gui_tests.py

clean:
	rm -rf $(BUILD)

.PHONY: mklist gui install uninstall deb arm64 win win-console installer test test-gui clean
