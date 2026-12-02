@echo off
rem Build the Windows installer: installer\Output\mklistg-<version>-setup.exe   (see installer\README.md)
setlocal
cd /d "%~dp0\.."
for /f "tokens=2 delims='" %%v in ('findstr /b /c:"  VERSION = " src\mklist.pas') do set VERSION=%%v
call build.bat
if errorlevel 1 exit /b 1
where iscc >nul 2>nul
if errorlevel 1 (
  echo iscc.exe (Inno Setup 6) was not found on the PATH.  Install it with: winget install JRSoftware.InnoSetup
  exit /b 1
)
iscc /DMyVersion=%VERSION% installer\mklistg.iss
endlocal
