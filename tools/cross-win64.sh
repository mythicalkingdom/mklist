#!/bin/sh
# Cross-compile mklistg.exe (64 bit Windows) on Linux, and optionally build the installer with Inno Setup under wine.
#   tools/cross-win64.sh            build/mklistg.exe
#   tools/cross-win64.sh installer  ... and installer/Output/mklistg-<version>-setup.exe
# Needs what tools/lazbuild-win64.sh needs (cross compiler, mingw-w64 binutils, Lazarus sources, BGRA packages; its
# Windows units are cached once for all projects), and for the installer wine with Inno Setup in C:\Program Files.
set -e
cd "$(dirname "$0")/.."
PFX=x86_64-w64-mingw32-
mkdir -p build/gui-units
LOG=$(mktemp)
tools/lazbuild-win64.sh gui/mklistg.lpi > "$LOG" 2>&1 || { grep -i "error\|fatal" "$LOG" | tail; echo "build failed, full log: $LOG"; exit 1; }
rm -f "$LOG"
${PFX}strip --strip-unneeded build/mklistg.exe
echo "build/mklistg.exe  ($(du -h build/mklistg.exe | cut -f1))"
if [ "$1" = installer ]; then
  VERSION=$(sed -n "s/^ *VERSION = '\(.*\)';/\1/p" src/mklist.pas | head -1)
  ISCC=$(ls -d "$HOME"/.wine/drive_c/Program\ Files/Inno\ Setup*/ISCC.exe 2>/dev/null | tail -1)
  [ -n "$ISCC" ] || { echo "Inno Setup not found under wine ($HOME/.wine)"; exit 1; }
  (cd installer && wine "$ISCC" /DMyVersion="$VERSION" mklistg.iss 2>&1 | tail -3)
  echo "installer/Output/mklistg-$VERSION-setup.exe"
fi
