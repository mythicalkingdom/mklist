#!/bin/sh
# lazbuild for 64 bit Windows from Linux: any Lazarus project, any BGRA-using or plain LCL one.
#   lazbuild-win64 [lazbuild options] project.lpi        (the exe goes where the project's .lpi says)
# One shared cache (WIN64, default ~/.local/share/fpc-win64, about 1 GB) holds the Windows units of the FPC packages, the
# LCL and the packages from PKGS (default ~/lazarus-packages: every package folder there is linked). It is built on the
# first run (about a minute) and reused by every project. Needs fpcupdeluxe's ppcrossx64 with the win64 RTL (FPCUP), the
# mingw-w64 binutils, and Lazarus sources (LAZ). Nothing under LAZ, PKGS or ~/.lazarus is written.
# Delete the cache to rebuild it (e.g. after updating Lazarus, FPC or a package); add packages with: WIN64_REFRESH=1
set -e
FPCUP=${FPCUP:-$HOME/fpcupdeluxe}
WIN64=${WIN64:-$HOME/.local/share/fpc-win64}
LAZ=${LAZ:-/usr/lib/lazarus/4.0}
PKGS=${PKGS:-$HOME/lazarus-packages}
PPC=$FPCUP/fpc/bin/x86_64-linux/ppcrossx64
PFX=x86_64-w64-mingw32-
[ -x "$PPC" ] || { echo "no cross compiler at $PPC (set FPCUP)" >&2; exit 1; }
[ -d "$FPCUP/fpcsrc/rtl/units/x86_64-win64" ] || { echo "the win64 RTL is not built in $FPCUP" >&2; exit 1; }
command -v ${PFX}ld >/dev/null || { echo "mingw-w64 binutils missing: apt install binutils-mingw-w64-x86-64" >&2; exit 1; }
mkdir -p "$WIN64"
if [ ! -d "$WIN64/fpcsrc/packages/regexpr/units/x86_64-win64" ]; then
  echo "== first run: building the FPC packages for win64 into $WIN64" >&2
  rsync -a --exclude tests --exclude utils --exclude compiler --exclude .git --exclude .svn "$FPCUP/fpcsrc/" "$WIN64/fpcsrc/"
  # (the final 'ide' package fails to build; the others are all that is needed)
  (cd "$WIN64/fpcsrc" && PATH=$(dirname "$PPC"):$PATH make -C packages all FPC="$PPC" OS_TARGET=win64 CPU_TARGET=x86_64 \
     BINUTILSPREFIX=$PFX OPT="-Fu$WIN64/fpcsrc/rtl/units/x86_64-win64" -j4 > "$WIN64/pkgs.log" 2>&1) || true
  [ -d "$WIN64/fpcsrc/packages/regexpr/units/x86_64-win64" ] || { echo "building the packages failed, see $WIN64/pkgs.log" >&2; exit 1; }
fi
[ -d "$WIN64/laz" ] || rsync -a --exclude docs --exclude examples --exclude test --exclude 'units/x86_64-linux' "$LAZ/" "$WIN64/laz/"
if [ ! -d "$WIN64/pk" ] || [ -n "$WIN64_REFRESH" ]; then
  # a copy without the Linux .ppu/.o files that sit in the package folders
  rsync -a --exclude '*.ppu' --exclude '*.o' --exclude '*.compiled' --exclude .git --exclude lib "$PKGS/" "$WIN64/pk/"
fi
# the cross compiler's configuration: win64 units of the RTL and every package
{ echo "-Fu$WIN64/fpcsrc/rtl/units/x86_64-win64"
  ls -d "$WIN64"/fpcsrc/packages/*/units/x86_64-win64 | sed 's/^/-Fu/'
  echo "-Sgic"; echo "-XP$PFX"; } > "$WIN64/fpc.cfg"
export PPC_CONFIG_PATH=$WIN64
mkdir -p "$WIN64/cfg"
LB="lazbuild --lazarusdir=$WIN64/laz --primary-config-path=$WIN64/cfg --os=win64 --cpu=x86_64 --ws=win32 --compiler=$PPC"
for lpk in $(find "$WIN64/pk" -name '*.lpk' | grep -v -i 'nolcl\|nogui\|android\|fpgui\|pascalscript'); do
  $LB --add-package-link "$lpk" > /dev/null 2>&1 || true
done
exec $LB "$@"
