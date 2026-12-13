#!/bin/sh
# Cross-compile the terminal viewer mklist for 64 bit ARM Linux (aarch64: Raspberry Pi, ARM servers) on an x86-64 Linux machine.
#   tools/cross-arm64.sh        -> build/arm64/mklist;  tools/mkdeb.sh arm64 packages it   (make arm64 does both)
# Needs fpcupdeluxe's ppcrossa64 (FPCUP), binutils-aarch64-linux-gnu and libc6-dev-arm64-cross (apt).  The RTL and the FPC
# packages for aarch64-linux are built once into A64 (default ~/.local/share/fpc-a64linux, about 0.5 GB), shared with the
# other mk* projects (mkbible, mkrtl, ...).  Delete that folder to rebuild it (after updating FPC).
# mklistg (the GUI) is not built for ARM: that needs the LCL and BGRA packages for aarch64-linux.
set -e
cd "$(dirname "$0")/.."
FPCUP=${FPCUP:-$HOME/fpcupdeluxe}
A64=${A64:-$HOME/.local/share/fpc-a64linux}
PPC=$FPCUP/fpc/bin/x86_64-linux/ppcrossa64
PFX=aarch64-linux-gnu-
[ -x "$PPC" ] || { echo "no cross compiler at $PPC (set FPCUP)" >&2; exit 1; }
command -v ${PFX}ld > /dev/null || { echo "apt install binutils-aarch64-linux-gnu" >&2; exit 1; }
[ -f /usr/aarch64-linux-gnu/lib/libc.so ] || [ -f /usr/aarch64-linux-gnu/lib/libc.so.6 ] || { echo "apt install libc6-dev-arm64-cross" >&2; exit 1; }
if [ ! -d "$A64/fpcsrc/packages/regexpr/units/aarch64-linux" ]; then
  echo "== first run: building the RTL and the FPC packages for aarch64-linux into $A64" >&2
  mkdir -p "$A64"
  rsync -a --exclude tests --exclude utils --exclude compiler --exclude .git --exclude .svn "$FPCUP/fpcsrc/" "$A64/fpcsrc/"
  make -C "$A64/fpcsrc/rtl" all FPC="$PPC" OS_TARGET=linux CPU_TARGET=aarch64 BINUTILSPREFIX=$PFX > "$A64/rtl.log" 2>&1 \
    || { echo "the RTL failed, see $A64/rtl.log" >&2; exit 1; }
  # (the final 'ide' package fails to build; the others are all that is needed)
  (cd "$A64/fpcsrc" && PATH=$(dirname "$PPC"):$PATH make -C packages all FPC="$PPC" OS_TARGET=linux CPU_TARGET=aarch64 \
     BINUTILSPREFIX=$PFX OPT="-Fu$A64/fpcsrc/rtl/units/aarch64-linux" -j4 > "$A64/pkgs.log" 2>&1) || true
  [ -d "$A64/fpcsrc/packages/regexpr/units/aarch64-linux" ] || { echo "the packages failed, see $A64/pkgs.log" >&2; exit 1; }
fi
# the cross compiler's configuration: aarch64 units of the RTL and every package
{ echo "-Fu$A64/fpcsrc/rtl/units/aarch64-linux"
  ls -d "$A64"/fpcsrc/packages/*/units/aarch64-linux | sed 's/^/-Fu/'
  echo "-XP$PFX"; echo "-Fl/usr/aarch64-linux-gnu/lib"; } > "$A64/fpc.cfg"
mkdir -p build/arm64 build/arm64-units
PPC_CONFIG_PATH=$A64 $PPC -Tlinux -Paarch64 -O2 -XX -Xs -B -Fusrc -Fisrc -Fumkrtl/src -Fimkrtl/src -Fumktui/src -Fimktui/src -FUbuild/arm64-units -FEbuild/arm64 -vew src/mklist.pas \
  > build/arm64/mklist.log 2>&1 || { tail -8 build/arm64/mklist.log; echo "mklist failed"; exit 1; }
rm -f build/arm64/mklist.log
echo "build/arm64/mklist  ($(du -h build/arm64/mklist | cut -f1))"
