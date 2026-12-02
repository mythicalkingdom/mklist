#!/bin/sh
# Build a Debian package from the build/ directory:  tools/mkdeb.sh  (or make deb)
#   build/mklist_<version>_<arch>.deb  with the terminal viewer, the documents and, if build/mklistg exists
#   (make gui), the GUI viewer with its menu entry and icons.  Run make (and make gui) first.
set -e
cd "$(dirname "$0")/.."
[ -x build/mklist ] || { echo "build first: make"; exit 1; }
VERSION=$(sed -n "s/^ *VERSION = '\(.*\)';/\1/p" src/mklist.pas | head -1)
ARCH=$(dpkg --print-architecture)
STAGE=build/deb-stage
OUT=build/mklist_${VERSION}_${ARCH}.deb
[ -d "$STAGE" ] && rm -r "$STAGE"
make install DESTDIR="$STAGE" PREFIX=/usr > /dev/null
# no debug symbols (the GUI binary is 60 MB with them)
for f in "$STAGE"/usr/bin/*; do strip --strip-unneeded "$f"; done
cat > "$STAGE/usr/share/doc/mklist/copyright" <<EOT
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: mklist
Source: https://github.com/mythicalkingdom/mklist

Files: *
Copyright: 2026 The mklist authors
License: GPL-3
 This program is free software: you can redistribute it and/or modify it under the terms of the GNU General
 Public License version 3 as published by the Free Software Foundation.
 .
 On Debian systems the full text of the GNU General Public License version 3 is in
 /usr/share/common-licenses/GPL-3.
EOT
rm -f "$STAGE/usr/share/doc/mklist/LICENSE"
MAINT="${DEBFULLNAME:-mklist} <${DEBEMAIL:-noreply@users.noreply.github.com}>"
cat > "$STAGE/usr/share/doc/mklist/changelog" <<EOT
mklist ($VERSION) unstable; urgency=low

  * Release $VERSION. History: github.com/mythicalkingdom/mklist

 -- $MAINT  $(date -R)
EOT
gzip -9n "$STAGE/usr/share/doc/mklist/changelog"
DEPS="libc6"
DESC="LIST style file viewer for the terminal"
if [ -x "$STAGE/usr/bin/mklistg" ]; then
  DEPS="$DEPS, libgtk2.0-0t64 | libgtk2.0-0"
  DESC="$DESC, with a GUI version"
fi
SIZE=$(du -sk "$STAGE" | cut -f1)
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOT
Package: mklist
Version: $VERSION
Section: utils
Priority: optional
Architecture: $ARCH
Depends: $DEPS
Installed-Size: $SIZE
Maintainer: $MAINT
Homepage: https://github.com/mythicalkingdom/mklist
Description: $DESC
 mklist is a viewer for text and binary files modelled on the DOS LIST: quick
 paging, a hex view, find with regular expressions and hex bytes, ANSI colour,
 man-page and Markdown formatting, files of any size through a sliding window,
 and use as a pager. mklistg, when present, is the graphical version on the
 same viewer core, drawn on a monospace grid.
EOT
find "$STAGE" -type d -exec chmod 755 {} +
find "$STAGE/usr/share" -type f -exec chmod 644 {} +
fakeroot dpkg-deb --build --root-owner-group "$STAGE" "$OUT" > /dev/null
rm -r "$STAGE"
echo "$OUT"
dpkg-deb --info "$OUT" | sed -n '1,/Description/p' | grep -E "Package|Version|Architecture|Depends|Installed|Size"
