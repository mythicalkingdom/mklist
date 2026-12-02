; Inno Setup 6 script for mklistg, the graphical mklist.
; Build it with installer\build-installer.bat (see installer\README.md); it needs a 64 bit build in ..\build.

#ifndef MyVersion
  #define MyVersion "0.0.0"
#endif
#define MyName "mklistg"
#define MyExe "mklistg.exe"

#if !FileExists(SourcePath + "..\build\" + MyExe)
  #error "..\build\mklistg.exe is missing: run build.bat first (a 64 bit compiler)."
#endif

[Setup]
; the id marks this program for upgrades and the uninstaller: never change it
AppId={{B4C7D1E2-8A35-4E6B-9F10-5D2A7C3E9B68}
AppName={#MyName}
AppVersion={#MyVersion}
AppVerName={#MyName} {#MyVersion}
AppPublisher=mklist
AppPublisherURL=https://github.com/mythicalkingdom/mklist
AppSupportURL=https://github.com/mythicalkingdom/mklist/issues
AppUpdatesURL=https://github.com/mythicalkingdom/mklist/releases
DefaultDirName={autopf}\{#MyName}
DefaultGroupName={#MyName}
DisableProgramGroupPage=yes
LicenseFile=..\LICENSE
OutputDir=Output
OutputBaseFilename=mklistg-{#MyVersion}-setup
SetupIconFile=..\gui\mklistg.ico
UninstallDisplayIcon={app}\{#MyExe}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; a per user install by default (no administrator needed); the dialog lets the user choose all users
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; Flags: unchecked

[Files]
Source: "..\build\{#MyExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyName}"; Filename: "{app}\{#MyExe}"
Name: "{autodesktop}\{#MyName}"; Filename: "{app}\{#MyExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyExe}"; Description: "Start {#MyName}"; Flags: nowait postinstall skipifsilent
