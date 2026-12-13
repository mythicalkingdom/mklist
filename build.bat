@echo off
rem Build the GUI viewer mklistg.exe on Windows into .\build   (the Windows counterpart of `make gui`)
rem Needs Lazarus (lazbuild on the PATH) with the BGRABitmap and BGRAControls packages, see gui\README.md.
rem Also builds the console viewer mklist.exe with fpc.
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
if not exist build\win-units mkdir build\win-units
fpc -O2 -Xs -FUbuild\win-units -Fusrc -Fumkrtl\src -Fimkrtl\src -Fumktui\src -Fimktui\src -obuild\mklist.exe src\mklist.pas
if errorlevel 1 exit /b 1
echo built: build\mklist.exe
endlocal
