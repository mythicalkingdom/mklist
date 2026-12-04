# Windows installer

An [Inno Setup](https://jrsoftware.org/isinfo.php) 6 installer for the 64 bit Windows build of the graphical viewer
`mklistg.exe`: a Start menu entry (and a desktop shortcut if asked) and an uninstaller. It installs for the current
user by default (no administrator needed). Settings (`%APPDATA%\list\`) are left alone when uninstalling.

## Building it on Linux (cross compiler and wine)

`make installer` (or `tools/cross-win64.sh installer`) cross-compiles `build/mklistg.exe` with a Free Pascal cross compiler
(fpcupdeluxe) and runs Inno Setup under wine. `make win` builds only the exe. See the header of `tools/cross-win64.sh`
for what it needs; the first run builds the Windows units into `~/.cache/mklist-win64`.

## Building it on Windows

1. A 64 bit Free Pascal / Lazarus on the PATH (`fpc -iTP` must print `x86_64`) with BGRABitmap and BGRAControls, as for
   `build.bat` (see `gui\README.md`).
2. Inno Setup 6: `winget install JRSoftware.InnoSetup`.
3. Run `installer\build-installer.bat`. It reads the version from `src\mklist.pas`, builds `mklistg.exe` with
   `build.bat`, and compiles `mklistg.iss` into `installer\Output\mklistg-<version>-setup.exe`.

The installer is unsigned, so Windows SmartScreen may warn on first run ("More info", "Run anyway").

The cross-built exe has been run only under wine (it opens a file and shows it), and the installer installed and
uninstalled there; it has not been tried on real Windows, nor has `build.bat`. Stdin paging (`cmd | mklistg`) is
Unix only. Test it, for example in Windows Sandbox: install, open a file, switch to hex, search, then uninstall.
