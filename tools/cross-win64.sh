#!/bin/sh
# Cross-compile mklistg.exe (64 bit Windows) on Linux, and optionally build the installer with Inno Setup under wine.
#   tools/cross-win64.sh            build/mklistg.exe (the GUI)
#   tools/cross-win64.sh console    build/mklist.exe (the console viewer)
#   tools/cross-win64.sh installer  both, and installer/Output/mklist-<version>-setup.exe
# Needs what tools/lazbuild-win64.sh needs (cross compiler, mingw-w64 binutils, Lazarus sources, BGRA packages; its
# Windows units are cached once for all projects), and for the installer wine with Inno Setup in C:\Program Files.
set -e
cd "$(dirname "$0")/.."
PFX=x86_64-w64-mingw32-
mkdir -p build/gui-units build/win-units
FPCUP=${FPCUP:-$HOME/fpcupdeluxe}
WIN64=${WIN64:-$HOME/.local/share/fpc-win64}
if [ "$1" != console ]; then
  LOG=$(mktemp)
  tools/lazbuild-win64.sh gui/mklistg.lpi > "$LOG" 2>&1 || { grep -i "error\|fatal" "$LOG" | tail; echo "build failed, full log: $LOG"; exit 1; }
  rm -f "$LOG"
  ${PFX}strip --strip-unneeded build/mklistg.exe
  echo "build/mklistg.exe  ($(du -h build/mklistg.exe | cut -f1))"
fi
if [ "$1" = console ] || [ "$1" = installer ]; then
  # the console viewer is plain FPC (no Lazarus): the same cache supplies the Windows units
  [ -d "$WIN64/fpcsrc/packages/regexpr/units/x86_64-win64" ] || { echo "the win64 cache is missing: build the GUI first (make win)"; exit 1; }
  PPC_CONFIG_PATH=$WIN64 "$FPCUP/fpc/bin/x86_64-linux/ppcrossx64" -Twin64 -Px86_64 -O2 -Xs -FUbuild/win-units -Fusrc -Fumkrtl/src -Fimkrtl/src -Fumktui/src -Fimktui/src \
    -obuild/mklist.exe src/mklist.pas > build/win-units/log.txt 2>&1 || { grep -i "error\|fatal" build/win-units/log.txt | tail; exit 1; }
  echo "build/mklist.exe  ($(du -h build/mklist.exe | cut -f1))"
fi
if [ "$1" = installer ]; then
  VERSION=$(sed -n "s/^ *VERSION = '\(.*\)';/\1/p" src/mklist.pas | head -1)
  ISCC=$(ls -d "$HOME"/.wine/drive_c/Program\ Files/Inno\ Setup*/ISCC.exe 2>/dev/null | tail -1)
  [ -n "$ISCC" ] || { echo "Inno Setup not found under wine ($HOME/.wine)"; exit 1; }
  (cd installer && wine "$ISCC" /DMyVersion="$VERSION" mklist.iss 2>&1 | tail -3)
  echo "installer/Output/mklist-$VERSION-setup.exe"
fi
