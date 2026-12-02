@echo off
rem Build the GUI viewer mklistg.exe on Windows into .\build   (the Windows counterpart of `make gui`)
rem Needs Lazarus (lazbuild on the PATH) with the BGRABitmap and BGRAControls packages, see gui\README.md.
rem The terminal viewer (mklist) is Unix only and is not built here.  This build has not been tried.
setlocal
cd /d "%~dp0"
if not exist build mkdir build
if not exist build\gui-units mkdir build\gui-units
where lazbuild >nul 2>nul
if errorlevel 1 (
  echo lazbuild was not found on the PATH; add the Lazarus folder to the PATH.
  exit /b 1
)
lazbuild --ws=win32 gui\mklistg.lpi
if errorlevel 1 exit /b 1
echo built: build\mklistg.exe
endlocal
