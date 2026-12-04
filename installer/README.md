# Windows installer

An [Inno Setup](https://jrsoftware.org/isinfo.php) 6 installer for the 64 bit Windows builds of the console viewer
`mklist.exe` and the graphical viewer `mklistg.exe`: Start menu entries (and a desktop shortcut if asked), an optional
entry on the PATH so both run from a command prompt, and an uninstaller. It installs for the current user by default (no
administrator needed). Settings (`%APPDATA%\list\`) are left alone when uninstalling.

## Building it on Linux (cross compiler and wine)

`make installer` (or `tools/cross-win64.sh installer`) cross-compiles `build/mklistg.exe` and `build/mklist.exe` with a
Free Pascal cross compiler (fpcupdeluxe) and runs Inno Setup under wine, giving `installer/Output/mklist-<version>-setup.exe`.
`make win` and `make win-console` build one exe each. See the header of `tools/cross-win64.sh` for what it needs; the
first run builds the Windows units into `~/.local/share/fpc-win64`.

## Building it on Windows

1. A 64 bit Free Pascal / Lazarus on the PATH (`fpc -iTP` must print `x86_64`) with BGRABitmap and BGRAControls, as for
   `build.bat` (see `gui\README.md`).
2. Inno Setup 6: `winget install JRSoftware.InnoSetup`.
3. Run `installer\build-installer.bat`. It reads the version from `src\mklist.pas`, builds both exes with `build.bat`,
   and compiles `mklist.iss` into `installer\Output\mklist-<version>-setup.exe`.

The installer is unsigned, so Windows SmartScreen may warn on first run ("More info", "Run anyway").

Tested: `mklist.exe` was run on real Windows (console) by the author; the installer installed and uninstalled under
wine. Not tried on real Windows: `mklistg.exe`, the installer's PATH entry, and `build.bat`. Stdin paging
(`cmd | mklist`, `cmd | mklistg`) is Unix only.
