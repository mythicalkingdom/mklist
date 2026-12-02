# Windows installer

An [Inno Setup](https://jrsoftware.org/isinfo.php) 6 installer for the 64 bit Windows build of the graphical viewer
`mklistg.exe`: a Start menu entry (and a desktop shortcut if asked) and an uninstaller. It installs for the current
user by default (no administrator needed). Settings (`%APPDATA%\list\`) are left alone when uninstalling.

## Building it

1. A 64 bit Free Pascal / Lazarus on the PATH (`fpc -iTP` must print `x86_64`) with BGRABitmap and BGRAControls, as for
   `build.bat` (see `gui\README.md`).
2. Inno Setup 6: `winget install JRSoftware.InnoSetup`.
3. Run `installer\build-installer.bat`. It reads the version from `src\mklist.pas`, builds `mklistg.exe` with
   `build.bat`, and compiles `mklistg.iss` into `installer\Output\mklistg-<version>-setup.exe`.

The installer is unsigned, so Windows SmartScreen may warn on first run ("More info", "Run anyway").

**None of the Windows build has been tried**: the viewer core has Windows branches (`src\uSpool.pas`, the settings
folder) that have not been compiled or run on Windows, and neither has this script. Stdin paging (`cmd | mklistg`) is
Unix only. Test it, for example in Windows Sandbox: install, open a file, switch to hex, search, then uninstall.
