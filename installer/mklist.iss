; Inno Setup 6 script for mklist (the console viewer) and mklistg (the graphical one).
; Build it with installer\build-installer.bat (see installer\README.md); it needs a 64 bit build in ..\build.

#ifndef MyVersion
  #define MyVersion "0.0.0"
#endif
#define MyName "mklist"
#define MyGui "mklistg.exe"
#define MyCon "mklist.exe"

#if !FileExists(SourcePath + "..\build\" + MyGui) || !FileExists(SourcePath + "..\build\" + MyCon)
  #error "..\build\mklistg.exe or mklist.exe is missing: run build.bat first (a 64 bit compiler)."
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
OutputBaseFilename=mklist-{#MyVersion}-setup
SetupIconFile=..\gui\mklistg.ico
UninstallDisplayIcon={app}\{#MyGui}
ChangesEnvironment=yes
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
Name: "addpath"; Description: "Add mklist and mklistg to the &PATH (to run them from a command prompt)"

[Files]
Source: "..\build\{#MyGui}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\{#MyCon}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\mklistg"; Filename: "{app}\{#MyGui}"
Name: "{autoprograms}\mklist (console)"; Filename: "{cmd}"; Parameters: "/k ""{app}\{#MyCon}"" --help"; WorkingDir: "{userdocs}"
Name: "{autodesktop}\mklistg"; Filename: "{app}\{#MyGui}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyGui}"; Description: "Start mklistg"; Flags: nowait postinstall skipifsilent

[Registry]
; the install folder on the PATH: the user's, or the system's for an all users install
Root: HKA; Subkey: "Environment"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; Tasks: addpath; Check: NeedsPath('Environment') and not IsAdminInstallMode
Root: HKLM; Subkey: "SYSTEM\CurrentControlSet\Control\Session Manager\Environment"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; Tasks: addpath; Check: NeedsPath('SYSTEM\CurrentControlSet\Control\Session Manager\Environment') and IsAdminInstallMode

[Code]
function PathKey: String;
begin
  if IsAdminInstallMode then Result := 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
  else Result := 'Environment';
end;

function PathRoot: Integer;
begin
  if IsAdminInstallMode then Result := HKEY_LOCAL_MACHINE else Result := HKEY_CURRENT_USER;
end;

function NeedsPath(Key: String): Boolean;
var
  P: String;
begin
  if not RegQueryStringValue(PathRoot, Key, 'Path', P) then P := '';
  Result := Pos(';' + Lowercase(ExpandConstant('{app}')) + ';', ';' + Lowercase(P) + ';') = 0;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  P, App: String;
  I: Integer;
begin
  if CurUninstallStep <> usPostUninstall then Exit;
  if not RegQueryStringValue(PathRoot, PathKey, 'Path', P) then Exit;
  App := ExpandConstant('{app}');
  I := Pos(';' + Lowercase(App), ';' + Lowercase(P));
  if I = 0 then Exit;
  Delete(P, I, Length(App) + 1);   { the entry and one separator }
  RegWriteExpandStringValue(PathRoot, PathKey, 'Path', P);
end;
