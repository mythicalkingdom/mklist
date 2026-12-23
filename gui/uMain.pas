unit uMain;
{$mode objfpc}{$H+}
{ mklistg - the GUI front end of mklist: a menu bar, a tab for every file, the text or hex view drawn on a grid of
  monospace cells, a scroll bar and a status bar. Everything is drawn with BGRABitmap on BGRAVirtualScreen
  controls, like mkeditg. The viewing itself is the mklist core (uViewer, uSession); this unit shows it. }

interface

uses
  Classes, SysUtils, Graphics, Forms, Controls, StdCtrls, ExtCtrls, Menus, Clipbrd, LCLType, Math, Types, Dialogs,
  LazUTF8, {$IFDEF UNIX}BaseUnix, Process,{$ENDIF} BGRABitmap, BGRABitmapTypes, BGRAVirtualScreen,
  uTheme, uCP437, uOpts, uViewer, uSpool, uSession;

const
  VERSION = '0.1.3';

  { commands (menu items and keys) }
  cmOpen = 1; cmClose = 2; cmSaveOpts = 3; cmQuit = 4; cmCopy = 5; cmFind = 6; cmFindExact = 7; cmNext = 8;
  cmPrev = 9; cmGoto = 10; cmHex = 11; cmWrap = 12; cmTabs = 13; cmRuler = 14; cmJunk = 15; cmAnsi = 16;
  cmMd = 17; cmFollow = 18; cmHi8 = 19; cmHi7 = 20; cmHiStar = 21; cmMem = 22; cmDark = 23; cmBigger = 24;
  cmSmaller = 25; cmHelp = 26; cmAbout = 27; cmNextTab = 28; cmPrevTab = 29; cmSelectAll = 30; cmResetSize = 31; cmFont = 32;

type
  TCmdLine = record
    Files: TStringList;
    Dark, Light, Hex: Boolean;
    Width, Height: Integer;
    Mem: Int64;
    Keys, DumpFile, ScreenShot: String;
    WaitSec: Integer;
    Stdin: Boolean;
  end;

  { event handlers for the font dialog (nested procedures cannot be events) }
  TFontPick = class
    LB: TListBox;
    AllB: TCheckBox;
    Prev: TLabel;
    All, Mono: TStringList;
    Current: String;
    procedure Fill;
    procedure Preview(Sender: TObject);
    procedure ToggleAll(Sender: TObject);
  end;

  TTabRect = record
    R, Close: TRect;
  end;

  TMainForm = class(TForm)
  public
    Ses: TSession;
    Spool: TSpool;
    Cmd: TCmdLine;
    Theme: TTheme;
    Dark: Boolean;
    MenuBar, TabBar, View, StatusBar: TBGRAVirtualScreen;
    Timer, ScriptTimer: TTimer;
    Mz: TBGRABitmap;
    FontName: String;
    FontPx: Integer;
    CharW: Double;
    LineH: Integer;
    PadX, PadY, SbW: Integer;
    LastCols, LastRows: Integer;
    Msg: String;
    SelA, SelB: Int64;                 { the selection, absolute offsets (SelA = SelB: none) }
    Selecting, SbDrag, AltHeld: Boolean;
    MenuTitles: array of String;
    MenuRects: array of TRect;
    Menus: array of TPopupMenu;
    MenuHover: Integer;
    Tabs: array of TTabRect;
    TabHover: Integer;
    NewTab: TRect;
    ClipText: String;                  { the last text copied (for tests) }
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  private
    function CurV: TViewer;
    function FindPtr: PFind;
    procedure Fit;
    procedure Redraw;
    procedure AfterChange;
    procedure SetStatus(const S: String);
    procedure ApplyTheme(ADark: Boolean);
    procedure MeasureFont;
    procedure BuildMenus;
    procedure AddItem(M: TPopupMenu; const Cap: String; Id: Integer; const Tip: String = '');
    procedure MenuItemClick(Sender: TObject);
    procedure MenuPopup(Sender: TObject);
    procedure OpenMenu(I: Integer);
    procedure DoCmd(Id: Integer);
    procedure OpenPath(const Path: String);
    procedure CloseTab(I: Integer);
    procedure SwitchTab(I: Integer);
    procedure FindDialog(Exact: Boolean);
    procedure GotoDialog;
    procedure ShowKeys;
    procedure FontDialog;
    procedure SelectWord(Row, Col: Integer);
    procedure SelectLine(Row: Integer);
    procedure CopySelection;
    procedure SelectAllText;
    function OffsetAt(X, Y: Integer): Int64;
    function RowAt(Y: Integer): Integer;
    function ColAt(X: Integer): Integer;
    procedure StyleOf(const C: TVCell; Sel: Boolean; out Fg, Bg: TColor; out HasBg: Boolean; out Fs: TFontStyles;
                      out Ul: Boolean);
    procedure PaintText(Bitmap: TBGRABitmap; V: TViewer);
    procedure PaintHex(Bitmap: TBGRABitmap; V: TViewer);
    procedure PaintScrollbar(Bitmap: TBGRABitmap; V: TViewer);
    procedure ViewRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure MenuBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure TabBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure StatusRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure MenuBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure MenuBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure TabMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure TabMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure ViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ViewMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure ViewMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ViewWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint;
                        var Handled: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormKeyPress(Sender: TObject; var Key: Char);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of String);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure TimerTick(Sender: TObject);
    procedure ScriptTick(Sender: TObject);
    procedure RunToken(const Tok: String);
    procedure Dump(const FileName: String);
    procedure LoadSettings;
    procedure SaveSettings;
    function SettingsPath: String;
  end;

var
  CmdLineGlobal: TCmdLine;

procedure ParseCommandLine(var C: TCmdLine);

implementation

const
  HELP_TEXT =
    'mklistg - the GUI of mklist, a LIST-style file viewer' + LineEnding + LineEnding +
    'Scrolling' + LineEnding +
    '  Up / Down / PgUp / PgDn / Space   scroll;  Home / End   top / bottom of the file' + LineEnding +
    '  Left / Right   scroll sideways (not with wrap);  mouse wheel, scroll bar' + LineEnding + LineEnding +
    'Searching' + LineEnding +
    '  Ctrl+F or /   find (any case, exact case, regular expression, hex bytes)' + LineEnding +
    '  F3 / Shift+F3   find next / previous;   Ctrl+G   go to a line, +N, -N, N%, $hex offset' + LineEnding + LineEnding +
    'Display' + LineEnding +
    '  F2 or Alt+H   hex / text;  W   wrap;  Alt+T tabs;  Alt+R ruler;  Alt+J junk filter' + LineEnding +
    '  Alt+Q   ANSI colour and man-page codes;  F   follow (tail) the file' + LineEnding +
    '  Ctrl++ / Ctrl+-  or  Ctrl+wheel   text size' + LineEnding + LineEnding +
    '  Alt+F / Alt+S / Alt+V   open the File / Search / View menu;  Ctrl+0   normal text size' + LineEnding + LineEnding +
    'Files and selection' + LineEnding +
    '  Ctrl+O open;  Ctrl+W or Ctrl+F4 close the tab;  Ctrl+Tab / Ctrl+PgDn next tab;  Alt+X, Ctrl+Q or F10 quit;  drop files on the window' + LineEnding +
    '  Drag with the mouse to select, double click a word, triple click a line;  Ctrl+C or Ctrl+Ins copies the text as shown';

{ ---------------------------------------------------------------- command line }

procedure ParseCommandLine(var C: TCmdLine);
var
  I, P: Integer;
  A, S: String;
begin
  C.Files := TStringList.Create;
  C.Dark := False; C.Light := False; C.Hex := False; C.Width := 0; C.Height := 0; C.Mem := 0;
  C.Keys := ''; C.DumpFile := ''; C.ScreenShot := ''; C.WaitSec := 0; C.Stdin := False;
  I := 1;
  while I <= ParamCount do begin
    A := ParamStr(I);
    if A = '--dark' then C.Dark := True
    else if A = '--light' then C.Light := True
    else if (A = '--hex') or (A = '-x') then C.Hex := True
    else if (A = '--size') and (I < ParamCount) then begin
      Inc(I);
      S := LowerCase(ParamStr(I));
      P := Pos('x', S);
      if P > 0 then begin C.Width := StrToIntDef(Copy(S, 1, P - 1), 0); C.Height := StrToIntDef(Copy(S, P + 1, 9), 0); end;
    end
    else if ((A = '--mem') or (A = '-m')) and (I < ParamCount) then begin
      Inc(I);
      if not ParseSize(ParamStr(I), C.Mem) then begin WriteLn(StdErr, 'mklistg: bad size ', ParamStr(I)); Halt(2); end;
    end
    else if (A = '--keys') and (I < ParamCount) then begin Inc(I); C.Keys := ParamStr(I); end
    else if (A = '--wait') and (I < ParamCount) then begin Inc(I); C.WaitSec := StrToIntDef(ParamStr(I), 0); end
    else if (A = '--screenshot') and (I < ParamCount) then begin Inc(I); C.ScreenShot := ParamStr(I); end
    else if (A = '--dump') and (I < ParamCount) then begin Inc(I); C.DumpFile := ParamStr(I); end
    else if A = '-' then C.Stdin := True
    else if (A = '--version') or (A = '-V') then begin WriteLn('mklistg ', VERSION); Halt(0); end
    else if (A = '--help') or (A = '-h') then begin
      WriteLn('mklistg - the graphical mklist');
      WriteLn('usage: mklistg [--dark|--light] [--size WxH] [-x] [-m SIZE] [- | file | wildcard | directory]...');
      WriteLn('       command | mklistg          (reads standard input, like a pager)');
      WriteLn('  --keys "down pgdn alt-h find:text ..."   run keys / commands, then --dump FILE.txt and / or');
      WriteLn('  --screenshot FILE.png, and quit (for tests)');
      Halt(0);
    end
    else if (Length(A) > 1) and (A[1] = '-') and (A[2] <> '-') then begin end    { other options are ignored }
    else if (Length(A) > 2) and (Copy(A, 1, 2) = '--') then begin end
    else C.Files.Add(A);
    Inc(I);
  end;
end;

{ standard input is a pipe or a file (not a terminal and not /dev/null) }
function StdinIsData: Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := False;
  if fpFStat(0, St) <> 0 then Exit;
  Result := fpS_ISFIFO(St.st_mode) or fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

{ ---------------------------------------------------------------- construction }

constructor TMainForm.Create(AOwner: TComponent);
var
  Items: TStringList;
  I: Integer;
  V: TViewer;
  Note: String;
begin
  inherited CreateNew(AOwner);
  Cmd := CmdLineGlobal;
  Sc := Screen.PixelsPerInch / 96;
  if Sc < 1 then Sc := 1;
  FontName := 'DejaVu Sans Mono';
  FontPx := 15;
  Dark := False;
  MenuHover := -1; TabHover := -1;
  SelA := -1; SelB := -1;
  LoadSettings;
  if Cmd.Dark then Dark := True;
  if Cmd.Light then Dark := False;
  ApplyTheme(Dark);
  Mz := TBGRABitmap.Create(1, 1);
  MeasureFont;
  Width := S_(960); Height := S_(640);
  if (Cmd.Width > 0) and (Cmd.Height > 0) then begin Width := Cmd.Width; Height := Cmd.Height; end;
  Position := poScreenCenter;
  KeyPreview := True;
  AllowDropFiles := True;
  OnKeyDown := @FormKeyDown;
  OnKeyUp := @FormKeyUp;
  OnKeyPress := @FormKeyPress;
  OnDropFiles := @FormDropFiles;
  OnCloseQuery := @FormCloseQuery;
  PadX := S_(10); PadY := S_(6); SbW := S_(14);

  MenuBar := TBGRAVirtualScreen.Create(Self);
  MenuBar.Parent := Self; MenuBar.Align := alTop; MenuBar.Height := S_(32); MenuBar.Top := 0;
  MenuBar.OnRedraw := @MenuBarRedraw;
  MenuBar.OnMouseUp := @MenuBarMouseUp;
  MenuBar.OnMouseMove := @MenuBarMouseMove;
  TabBar := TBGRAVirtualScreen.Create(Self);
  TabBar.Parent := Self; TabBar.Align := alTop; TabBar.Height := S_(32); TabBar.Top := S_(64);
  TabBar.OnRedraw := @TabBarRedraw;
  TabBar.OnMouseUp := @TabMouseUp;
  TabBar.OnMouseMove := @TabMouseMove;
  StatusBar := TBGRAVirtualScreen.Create(Self);
  StatusBar.Parent := Self; StatusBar.Align := alBottom; StatusBar.Height := S_(28);
  StatusBar.OnRedraw := @StatusRedraw;
  View := TBGRAVirtualScreen.Create(Self);
  View.Parent := Self; View.Align := alClient;
  View.OnRedraw := @ViewRedraw;
  View.OnMouseDown := @ViewMouseDown;
  View.OnMouseMove := @ViewMouseMove;
  View.OnMouseUp := @ViewMouseUp;
  View.OnMouseWheel := @ViewWheel;
  BuildMenus;

  { the files }
  Items := TStringList.Create;
  for I := 0 to Cmd.Files.Count - 1 do ExpandSpec(Cmd.Files[I], Items);
  Spool := nil;
  if (Items.Count = 0) and (Cmd.Stdin or StdinIsData) then begin
    Spool := TSpool.Create;
    Items.Add(Spool.path);
  end;
  Ses := TSession.Create(Items, Cmd.Hex, Cmd.Mem, Spool);
  for I := 0 to Items.Count - 1 do begin
    try
      V := Ses.OpenViewer(I, Note);
      V.fileIdx := I;
      SetLength(Ses.wins, Length(Ses.wins) + 1);
      Ses.wins[High(Ses.wins)] := V;
      if Note <> '' then Msg := Note;
    except
      on E: Exception do Msg := Items[I] + ': ' + E.Message;
    end;
  end;
  Ses.active := 0;
  Timer := TTimer.Create(Self);
  Timer.Interval := 150;
  Timer.OnTimer := @TimerTick;
  ScriptTimer := TTimer.Create(Self);
  ScriptTimer.Enabled := False;
  ScriptTimer.OnTimer := @ScriptTick;
  if (Cmd.Keys <> '') or (Cmd.DumpFile <> '') or (Cmd.ScreenShot <> '') then begin
    ScriptTimer.Interval := Max(500, Cmd.WaitSec * 1000);
    ScriptTimer.Enabled := True;
  end;
  AfterChange;
end;

destructor TMainForm.Destroy;
begin
  Mz.Free;
  inherited Destroy;
end;

function TMainForm.CurV: TViewer;
begin
  if (Ses <> nil) and (Ses.active >= 0) and (Ses.active <= High(Ses.wins)) then Result := Ses.wins[Ses.active]
  else Result := nil;
end;

function TMainForm.FindPtr: PFind;
begin
  if Ses.hasFind then Result := @Ses.find else Result := nil;
end;

{ ---------------------------------------------------------------- theme, font, settings }

procedure TMainForm.ApplyTheme(ADark: Boolean);
begin
  Dark := ADark;
  if ADark then Theme := DarkTheme else Theme := LightTheme;
  Theme.MonoName := FontName;
  Color := Theme.Bg;
end;

procedure TMainForm.MeasureFont;
begin
  Mz.FontName := FontName;
  Mz.FontHeight := FontPx;
  Mz.FontStyle := [];
  CharW := Mz.TextSize('MMMMMMMMMMMMMMMMMMMM').cx / 20;
  if CharW < 4 then CharW := 4;
  LineH := Mz.TextSize('Mg').cy + S_(3);
end;

function TMainForm.SettingsPath: String;
begin
  Result := ConfigDir;
  if Result <> '' then Result := IncludeTrailingPathDelimiter(Result) + 'mklistg.cfg';
end;

procedure TMainForm.LoadSettings;
var
  SL: TStringList;
  I, P: Integer;
  K, V: String;
begin
  if (SettingsPath = '') or not FileExists(SettingsPath) then Exit;
  SL := TStringList.Create;
  try
    try SL.LoadFromFile(SettingsPath); except Exit; end;
    for I := 0 to SL.Count - 1 do begin
      P := Pos('=', SL[I]);
      if P = 0 then Continue;
      K := Trim(Copy(SL[I], 1, P - 1));
      V := Trim(Copy(SL[I], P + 1, MaxInt));
      if K = 'theme' then Dark := V = 'dark'
      else if K = 'font' then begin if V <> '' then FontName := V; end
      else if K = 'size' then FontPx := EnsureRange(StrToIntDef(V, 15), 8, 48);
    end;
  finally
    SL.Free;
  end;
end;

procedure TMainForm.SaveSettings;
var
  SL: TStringList;
begin
  if SettingsPath = '' then Exit;
  SL := TStringList.Create;
  try
    if Dark then SL.Add('theme=dark') else SL.Add('theme=light');
    SL.Add('font=' + FontName);
    SL.Add('size=' + IntToStr(FontPx));
    try
      ForceDirectories(ConfigDir);
      SL.SaveToFile(SettingsPath);
    except
    end;
  finally
    SL.Free;
  end;
end;

{ ---------------------------------------------------------------- state changes }

procedure TMainForm.Redraw;
begin
  MenuBar.DiscardBitmap;
  TabBar.DiscardBitmap;
  View.DiscardBitmap;
  StatusBar.DiscardBitmap;
end;

procedure TMainForm.AfterChange;
var
  V: TViewer;
begin
  V := CurV;
  if V <> nil then Caption := V.name + ' - mklistg' else Caption := 'mklistg';
  Redraw;
end;

procedure TMainForm.SetStatus(const S: String);
begin
  Msg := S;
  StatusBar.DiscardBitmap;
end;

procedure TMainForm.OpenPath(const Path: String);
var
  Found: TStringList;
  I, Idx: Integer;
  V: TViewer;
  Note: String;
begin
  Found := TStringList.Create;
  try
    ExpandSpec(Path, Found);
    if Found.Count = 0 then begin SetStatus('No files match ' + Path); Exit; end;
    for I := 0 to Found.Count - 1 do begin
      Ses.files.Add(Found[I]);
      Idx := Ses.files.Count - 1;
      try
        V := Ses.OpenViewer(Idx, Note);
        V.fileIdx := Idx;
        SetLength(Ses.wins, Length(Ses.wins) + 1);
        Ses.wins[High(Ses.wins)] := V;
        Ses.active := High(Ses.wins);
        SetStatus(Note);
      except
        on E: Exception do SetStatus(Found[I] + ': ' + E.Message);
      end;
    end;
  finally
    Found.Free;
  end;
  SelA := -1; SelB := -1;
  AfterChange;
end;

procedure TMainForm.CloseTab(I: Integer);
var
  K: Integer;
begin
  if (I < 0) or (I > High(Ses.wins)) then Exit;
  Ses.RememberPos(I);
  Ses.wins[I].Free;
  for K := I to High(Ses.wins) - 1 do Ses.wins[K] := Ses.wins[K + 1];
  SetLength(Ses.wins, Length(Ses.wins) - 1);
  if Ses.active > High(Ses.wins) then Ses.active := High(Ses.wins);
  if Ses.active < 0 then Ses.active := 0;
  SelA := -1; SelB := -1;
  AfterChange;
end;

procedure TMainForm.SwitchTab(I: Integer);
begin
  if Length(Ses.wins) = 0 then Exit;
  I := (I + Length(Ses.wins)) mod Length(Ses.wins);
  Ses.active := I;
  SelA := -1; SelB := -1;
  AfterChange;
end;

procedure TMainForm.TimerTick(Sender: TObject);
var
  Chg: Boolean;
  I: Integer;
begin
  Chg := False;
  if (Ses.spool <> nil) and not Ses.spool.done then begin
    if Ses.spool.Pump then Chg := True;
    for I := 0 to High(Ses.wins) do
      if Ses.wins[I].isStream then Ses.wins[I].streamDone := Ses.spool.done;
  end else
    for I := 0 to High(Ses.wins) do
      if Ses.wins[I].isStream and not Ses.wins[I].streamDone then begin
        Ses.wins[I].streamDone := True;
        Chg := True;
      end;
  Ses.Tick(Chg);
  if Chg then begin View.DiscardBitmap; StatusBar.DiscardBitmap; end;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  Timer.Enabled := False;
  Ses.SavePersistent;
  if Spool <> nil then Spool.Cleanup;
  CanClose := True;
end;

procedure TMainForm.FormDropFiles(Sender: TObject; const FileNames: array of String);
var
  I: Integer;
begin
  for I := 0 to High(FileNames) do OpenPath(FileNames[I]);
end;

{ ---------------------------------------------------------------- commands }

procedure TMainForm.AddItem(M: TPopupMenu; const Cap: String; Id: Integer; const Tip: String);
var
  It: TMenuItem;
begin
  It := TMenuItem.Create(M);
  if Cap = '-' then It.Caption := '-'
  else if Tip <> '' then It.Caption := Cap + '      ' + Tip
  else It.Caption := Cap;
  It.Tag := Id;
  It.OnClick := @MenuItemClick;
  M.Items.Add(It);
end;

procedure TMainForm.BuildMenus;
var
  M: TPopupMenu;
begin
  SetLength(MenuTitles, 4); SetLength(Menus, 4);
  MenuTitles[0] := 'File'; MenuTitles[1] := 'Search'; MenuTitles[2] := 'View'; MenuTitles[3] := 'Help';
  M := TPopupMenu.Create(Self); M.OnPopup := @MenuPopup; Menus[0] := M;
  AddItem(M, 'Open...', cmOpen, 'Ctrl+O');
  AddItem(M, 'Close tab', cmClose, 'Ctrl+W / Ctrl+F4');
  AddItem(M, 'Next tab', cmNextTab, 'Ctrl+Tab');
  AddItem(M, 'Previous tab', cmPrevTab, 'Ctrl+Shift+Tab');
  AddItem(M, '-', 0);
  AddItem(M, 'Copy', cmCopy, 'Ctrl+C / Ctrl+Ins');
  AddItem(M, 'Select all', cmSelectAll, 'Ctrl+A');
  AddItem(M, '-', 0);
  AddItem(M, 'Save options', cmSaveOpts);
  AddItem(M, 'Quit', cmQuit, 'Alt+X / Ctrl+Q / F10');
  M := TPopupMenu.Create(Self); M.OnPopup := @MenuPopup; Menus[1] := M;
  AddItem(M, 'Find...', cmFind, 'Ctrl+F');
  AddItem(M, 'Find exact case...', cmFindExact, '\');
  AddItem(M, 'Find next', cmNext, 'F3');
  AddItem(M, 'Find previous', cmPrev, 'Shift+F3');
  AddItem(M, '-', 0);
  AddItem(M, 'Go to...', cmGoto, 'Ctrl+G');
  M := TPopupMenu.Create(Self); M.OnPopup := @MenuPopup; Menus[2] := M;
  AddItem(M, 'Hex mode', cmHex, 'F2');
  AddItem(M, 'Wrap long lines', cmWrap, 'W');
  AddItem(M, 'Expand tabs', cmTabs, 'Alt+T');
  AddItem(M, 'Ruler', cmRuler, 'Alt+R');
  AddItem(M, 'Junk filter', cmJunk, 'Alt+J');
  AddItem(M, 'ANSI / man-page codes', cmAnsi, 'Alt+Q');
  AddItem(M, 'Markdown (.md files)', cmMd);
  AddItem(M, 'Follow (tail)', cmFollow, 'F');
  AddItem(M, '-', 0);
  AddItem(M, 'Show all 8 bits', cmHi8);
  AddItem(M, 'Strip high bit (7 bits)', cmHi7);
  AddItem(M, 'Filter high-bit characters (*)', cmHiStar);
  AddItem(M, 'Max memory per file...', cmMem);
  AddItem(M, '-', 0);
  AddItem(M, 'Dark theme', cmDark);
  AddItem(M, 'Font...', cmFont);
  AddItem(M, 'Larger text', cmBigger, 'Ctrl++');
  AddItem(M, 'Smaller text', cmSmaller, 'Ctrl+-');
  AddItem(M, 'Normal text size', cmResetSize, 'Ctrl+0');
  M := TPopupMenu.Create(Self); M.OnPopup := @MenuPopup; Menus[3] := M;
  AddItem(M, 'Keys', cmHelp, 'F1');
  AddItem(M, 'About mklistg', cmAbout);
end;

procedure TMainForm.MenuPopup(Sender: TObject);
var
  M: TPopupMenu;
  I: Integer;
  V: TViewer;
begin
  M := Sender as TPopupMenu;
  V := CurV;
  for I := 0 to M.Items.Count - 1 do
    case M.Items[I].Tag of
      cmHex: M.Items[I].Checked := (V <> nil) and V.hex;
      cmWrap: M.Items[I].Checked := Ses.opts.wrap;
      cmTabs: M.Items[I].Checked := Ses.opts.tabs;
      cmRuler: M.Items[I].Checked := Ses.opts.ruler;
      cmJunk: M.Items[I].Checked := Ses.opts.junk;
      cmAnsi: M.Items[I].Checked := Ses.opts.ansi;
      cmMd: M.Items[I].Checked := Ses.opts.md;
      cmFollow: M.Items[I].Checked := (V <> nil) and V.follow;
      cmHi8: M.Items[I].Checked := Ses.opts.hibit = 0;
      cmHi7: M.Items[I].Checked := Ses.opts.hibit = 1;
      cmHiStar: M.Items[I].Checked := Ses.opts.hibit = 2;
      cmDark: M.Items[I].Checked := Dark;
    end;
end;

procedure TMainForm.OpenMenu(I: Integer);
var
  P: TPoint;
begin
  if (I < 0) or (I > High(Menus)) then Exit;
  if I <= High(MenuRects) then P := MenuBar.ClientToScreen(Point(MenuRects[I].Left, MenuBar.Height))
  else P := MenuBar.ClientToScreen(Point(S_(6), MenuBar.Height));
  Menus[I].PopUp(P.X, P.Y);
end;

procedure TMainForm.MenuItemClick(Sender: TObject);
begin
  DoCmd((Sender as TMenuItem).Tag);
end;

procedure TMainForm.DoCmd(Id: Integer);
var
  V: TViewer;
  D: TOpenDialog;
  I: Integer;
  S: String;
begin
  V := CurV;
  case Id of
    cmOpen: begin
      D := TOpenDialog.Create(Self);
      try
        D.Options := D.Options + [ofAllowMultiSelect, ofFileMustExist];
        if D.Execute then for I := 0 to D.Files.Count - 1 do OpenPath(D.Files[I]);
      finally
        D.Free;
      end;
    end;
    cmClose: CloseTab(Ses.active);
    cmSaveOpts: begin
      try S := 'Options saved to ' + OptsSave(Ses.opts); except on E: Exception do S := 'Cannot save: ' + E.Message; end;
      SaveSettings;
      SetStatus(S);
    end;
    cmQuit: Close;
    cmCopy: CopySelection;
    cmSelectAll: SelectAllText;
    cmFind: FindDialog(False);
    cmFindExact: FindDialog(True);
    cmNext: if V <> nil then begin SetStatus(Ses.DoFind(True)); View.DiscardBitmap; end;
    cmPrev: if V <> nil then begin SetStatus(Ses.DoFind(False)); View.DiscardBitmap; end;
    cmGoto: GotoDialog;
    cmHex: if V <> nil then V.ToggleHex;
    cmWrap: Ses.opts.wrap := not Ses.opts.wrap;
    cmTabs: Ses.opts.tabs := not Ses.opts.tabs;
    cmRuler: Ses.opts.ruler := not Ses.opts.ruler;
    cmJunk: Ses.opts.junk := not Ses.opts.junk;
    cmAnsi: Ses.opts.ansi := not Ses.opts.ansi;
    cmMd: Ses.opts.md := not Ses.opts.md;
    cmFollow: if V <> nil then begin
      V.follow := not V.follow;
      if V.follow then V.GoEnd(Ses.opts);
      if V.follow then SetStatus('Follow on') else SetStatus('Follow off');
    end;
    cmHi8: Ses.opts.hibit := 0;
    cmHi7: Ses.opts.hibit := 1;
    cmHiStar: Ses.opts.hibit := 2;
    cmMem: begin
      S := FmtSize(Ses.opts.maxMem);
      if InputQuery('Max memory per file', 'Size (512K, 1M, 8M ...); bigger files are read in windows', S) then
        SetStatus(Ses.CmdMem(S));
    end;
    cmDark: begin ApplyTheme(not Dark); SaveSettings; end;
    cmFont: FontDialog;
    cmBigger: begin FontPx := Min(48, FontPx + 1); MeasureFont; SaveSettings; end;
    cmResetSize: begin FontPx := 15; MeasureFont; SaveSettings; end;
    cmSmaller: begin FontPx := Max(8, FontPx - 1); MeasureFont; SaveSettings; end;
    cmHelp: ShowKeys;
    cmAbout: ShowMessage('mklistg ' + VERSION + LineEnding + 'The graphical mklist, a LIST-style file viewer.' +
                         LineEnding + 'Press F1 for the keys.');
    cmNextTab: SwitchTab(Ses.active + 1);
    cmPrevTab: SwitchTab(Ses.active - 1);
  end;
  AfterChange;
end;

procedure TMainForm.ShowKeys;
var
  F: TForm;
  M: TMemo;
  B: TButton;
begin
  F := TForm.CreateNew(Self);
  try
    F.Caption := 'mklistg keys';
    F.Position := poOwnerFormCenter;
    F.Width := S_(720); F.Height := S_(480);
    M := TMemo.Create(F);
    M.Parent := F; M.Align := alClient; M.ReadOnly := True; M.ScrollBars := ssAutoBoth;
    M.Font.Name := FontName; M.Font.Size := 10;
    M.Text := HELP_TEXT;
    B := TButton.Create(F);
    B.Parent := F; B.Align := alBottom; B.Caption := 'Close'; B.ModalResult := mrOk;
    F.ShowModal;
  finally
    F.Free;
  end;
end;

procedure TFontPick.Fill;
var
  J: Integer;
  Src: TStringList;
begin
  if AllB.Checked then Src := All else Src := Mono;
  LB.Items.BeginUpdate;
  try
    LB.Items.Clear;
    for J := 0 to Src.Count - 1 do LB.Items.Add(Src[J]);
  finally
    LB.Items.EndUpdate;
  end;
  J := LB.Items.IndexOf(Current);
  if J >= 0 then LB.ItemIndex := J;
end;

procedure TFontPick.Preview(Sender: TObject);
begin
  if LB.ItemIndex >= 0 then begin
    Prev.Font.Name := LB.Items[LB.ItemIndex];
    Prev.Caption := 'The quick brown fox 0123456789 {}[]()' + LineEnding + 'iiiiiiiiii MMMMMMMMMM';
  end;
end;

procedure TFontPick.ToggleAll(Sender: TObject);
begin
  Fill;
  Preview(nil);
end;

{ the installed fixed-pitch families according to fontconfig (fast; 2000+ fonts are too slow to measure one by one) }
function FixedFromFontconfig(All, Mono: TStringList): Boolean;
{$IFDEF UNIX}
var
  Out, Parts: TStringList;
  M: TMemoryStream;
  Proc: TProcess;
  Buf: array[0..4095] of Byte;
  N, I, J, K: Integer;
  Fam: String;
begin
  Result := False;
  Proc := TProcess.Create(nil);
  M := TMemoryStream.Create;
  Out := TStringList.Create;
  Parts := TStringList.Create;
  try
    try
      Proc.Executable := 'fc-list';
      Proc.Parameters.Add(':spacing=100');
      Proc.Parameters.Add('-f');
      Proc.Parameters.Add('%{family}\n');
      Proc.Options := [poUsePipes, poNoConsole];
      Proc.Execute;
      repeat
        N := Proc.Output.Read(Buf, SizeOf(Buf));
        if N > 0 then M.Write(Buf, N);
      until N <= 0;
      Proc.WaitOnExit;
      if Proc.ExitStatus <> 0 then Exit;
      M.Position := 0;
      Out.LoadFromStream(M);
    except
      Exit;
    end;
    All.CaseSensitive := False;
    for I := 0 to Out.Count - 1 do begin
      Parts.CommaText := StringReplace(Out[I], '"', '', [rfReplaceAll]);
      for J := 0 to Parts.Count - 1 do begin
        Fam := Trim(Parts[J]);
        K := All.IndexOf(Fam);
        if (Fam <> '') and (K >= 0) then Mono.Add(All[K]);
      end;
    end;
    Result := Mono.Count > 0;
  finally
    Parts.Free; Out.Free; M.Free; Proc.Free;
  end;
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

{ the font chooser: every installed fixed-width font (or all fonts), with a preview }
procedure TMainForm.FontDialog;
var
  F: TForm;
  P: TFontPick;
  Ok, Cancel: TButton;
  I: Integer;
  N: String;

  function IsFixed(const Nm: String): Boolean;
  var
    A, B, C: Integer;
  begin
    Mz.FontName := Nm; Mz.FontHeight := 16; Mz.FontStyle := [];
    A := Mz.TextSize('i').cx; B := Mz.TextSize('M').cx; C := Mz.TextSize('W').cx;
    Result := (A > 0) and (A = B) and (B = C);
  end;

begin
  P := TFontPick.Create;
  P.All := TStringList.Create; P.Mono := TStringList.Create;
  P.Current := FontName;
  F := TForm.CreateNew(Self);
  try
    P.All.Sorted := True; P.All.Duplicates := dupIgnore;
    P.Mono.Sorted := True; P.Mono.Duplicates := dupIgnore;
    for I := 0 to Screen.Fonts.Count - 1 do begin
      N := Screen.Fonts[I];
      if (N <> '') and (N[1] <> '@') then P.All.Add(N);
    end;
    if not FixedFromFontconfig(P.All, P.Mono) then
      for I := 0 to P.All.Count - 1 do
        if IsFixed(P.All[I]) then P.Mono.Add(P.All[I]);
    if (FontName <> '') and (P.Mono.IndexOf(FontName) < 0) then P.Mono.Add(FontName);
    F.Caption := 'Font';
    F.Position := poOwnerFormCenter;
    F.BorderStyle := bsDialog;
    F.ClientWidth := S_(420); F.ClientHeight := S_(380);
    P.LB := TListBox.Create(F); P.LB.Parent := F;
    P.LB.Left := S_(12); P.LB.Top := S_(12); P.LB.Width := S_(396); P.LB.Height := S_(200);
    P.AllB := TCheckBox.Create(F); P.AllB.Parent := F; P.AllB.Left := S_(12); P.AllB.Top := S_(220);
    P.AllB.Caption := 'Show all fonts (proportional fonts misalign columns)';
    P.Prev := TLabel.Create(F); P.Prev.Parent := F; P.Prev.Left := S_(12); P.Prev.Top := S_(252);
    P.Prev.Width := S_(396); P.Prev.Height := S_(70); P.Prev.AutoSize := False; P.Prev.Font.Size := 11;
    Ok := TButton.Create(F); Ok.Parent := F; Ok.Caption := 'OK'; Ok.Default := True; Ok.ModalResult := mrOk;
    Ok.Left := S_(240); Ok.Top := S_(338); Ok.Width := S_(80);
    Cancel := TButton.Create(F); Cancel.Parent := F; Cancel.Caption := 'Cancel'; Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel; Cancel.Left := S_(328); Cancel.Top := S_(338); Cancel.Width := S_(80);
    P.Fill;
    P.LB.OnClick := @P.Preview;
    P.AllB.OnChange := @P.ToggleAll;
    P.Preview(nil);
    F.ActiveControl := P.LB;
    if (F.ShowModal = mrOk) and (P.LB.ItemIndex >= 0) then begin
      FontName := P.LB.Items[P.LB.ItemIndex];
      Theme.MonoName := FontName;
      SaveSettings;
      SetStatus('Font: ' + FontName);
    end;
  finally
    F.Free; P.All.Free; P.Mono.Free; P.Free;
  end;
  MeasureFont;
  View.DiscardBitmap;
end;

procedure TMainForm.FindDialog(Exact: Boolean);
var
  F: TForm;
  E: TEdit;
  L: TLabel;
  CaseB, RxB, HexB: TCheckBox;
  Ok, Cancel: TButton;
  Txt: String;
begin
  if CurV = nil then Exit;
  F := TForm.CreateNew(Self);
  try
    F.Caption := 'Find';
    F.Position := poOwnerFormCenter;
    F.BorderStyle := bsDialog;
    F.ClientWidth := S_(420); F.ClientHeight := S_(170);
    L := TLabel.Create(F); L.Parent := F; L.Left := S_(12); L.Top := S_(12); L.Caption := 'Find:';
    E := TEdit.Create(F); E.Parent := F; E.Left := S_(12); E.Top := S_(32); E.Width := S_(396);
    CaseB := TCheckBox.Create(F); CaseB.Parent := F; CaseB.Left := S_(12); CaseB.Top := S_(68); CaseB.Caption := 'Match case';
    CaseB.Checked := Exact;
    RxB := TCheckBox.Create(F); RxB.Parent := F; RxB.Left := S_(140); RxB.Top := S_(68); RxB.Caption := 'Regular expression';
    HexB := TCheckBox.Create(F); HexB.Parent := F; HexB.Left := S_(12); HexB.Top := S_(94); HexB.Caption := 'Hex bytes (41 42 0D 0A)';
    Ok := TButton.Create(F); Ok.Parent := F; Ok.Caption := 'Find'; Ok.Default := True; Ok.ModalResult := mrOk;
    Ok.Left := S_(240); Ok.Top := S_(128); Ok.Width := S_(80);
    Cancel := TButton.Create(F); Cancel.Parent := F; Cancel.Caption := 'Cancel'; Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel; Cancel.Left := S_(328); Cancel.Top := S_(128); Cancel.Width := S_(80);
    F.ActiveControl := E;
    if F.ShowModal = mrOk then begin
      Txt := E.Text;
      if HexB.Checked then SetStatus(Ses.NewBytes(Txt))
      else if RxB.Checked then SetStatus(Ses.NewRegex(Txt, not CaseB.Checked))
      else SetStatus(Ses.NewFind(Txt, not CaseB.Checked));
    end;
  finally
    F.Free;
  end;
  View.DiscardBitmap;
end;

procedure TMainForm.GotoDialog;
var
  S, T: String;
  V: TViewer;
  N: Int64;
  Sign: Char;
begin
  V := CurV;
  if V = nil then Exit;
  S := '';
  if not InputQuery('Go to', 'Line number, +N / -N lines, N%, or $hex offset:', S) then Exit;
  T := Trim(S);
  if T = '' then Exit;
  V.follow := False;
  if T[Length(T)] = '%' then begin
    N := StrToInt64Def(Trim(Copy(T, 1, Length(T) - 1)), -1);
    if (N < 0) or (N > 100) then SetStatus('Bad percentage: ' + T)
    else V.GotoOff(V.fileLen * N div 100, Ses.opts);
  end else if (T[1] = '+') or (T[1] = '-') then begin
    Sign := T[1];
    N := StrToInt64Def(Trim(Copy(T, 2, MaxInt)), -1);
    if N < 0 then SetStatus('Bad number: ' + T)
    else if Sign = '+' then V.Down(N, Ses.opts) else V.Up(N, Ses.opts);
  end else
    SetStatus(Ses.GotoStr(T));
  View.DiscardBitmap;
end;

{ ---------------------------------------------------------------- selection and clipboard }

function TMainForm.ColAt(X: Integer): Integer;
begin
  Result := Floor((X - PadX) / CharW);
end;

function TMainForm.RowAt(Y: Integer): Integer;
var
  V: TViewer;
begin
  Result := (Y - PadY) div LineH;
  V := CurV;
  if (V <> nil) and V.hasRuler then Dec(Result);
end;

{ the absolute offset under the point (X, Y) in the text view }
function TMainForm.OffsetAt(X, Y: Integer): Int64;
var
  V: TViewer;
  R, C: Integer;
begin
  V := CurV;
  Result := -1;
  if (V = nil) or V.hex or (V.nvrows = 0) then Exit;
  R := EnsureRange(RowAt(Y), 0, V.nvrows - 1);
  C := ColAt(X);
  if C < 0 then C := 0;
  if C < V.vrows[R].n then Result := V.vrows[R].cell[C].src
  else if V.vrows[R].n > 0 then Result := V.vrows[R].cell[V.vrows[R].n - 1].src + 1
  else Result := V.base + V.starts[V.vrows[R].line];
end;

procedure TMainForm.SelectWord(Row, Col: Integer);
var
  V: TViewer;
  A, B: Integer;

  function WordCh(U: Cardinal): Boolean;
  begin
    Result := (U = Ord('_')) or ((U >= 48) and (U <= 57)) or ((U >= 65) and (U <= 90)) or ((U >= 97) and (U <= 122)) or (U >= 128);
  end;

begin
  V := CurV;
  if (V = nil) or V.hex or (Row < 0) or (Row >= V.nvrows) or (Col < 0) or (Col >= V.vrows[Row].n) then Exit;
  A := Col; B := Col;
  if WordCh(V.vrows[Row].cell[Col].u) then begin
    while (A > 0) and WordCh(V.vrows[Row].cell[A - 1].u) do Dec(A);
    while (B < V.vrows[Row].n - 1) and WordCh(V.vrows[Row].cell[B + 1].u) do Inc(B);
  end;
  SelA := V.vrows[Row].cell[A].src;
  SelB := V.vrows[Row].cell[B].src + 1;
end;

procedure TMainForm.SelectLine(Row: Integer);
var
  V: TViewer;
begin
  V := CurV;
  if (V = nil) or V.hex or (Row < 0) or (Row >= V.nvrows) then Exit;
  SelA := V.base + V.starts[V.vrows[Row].line];
  SelB := V.base + V.LineEndFull(V.vrows[Row].line);
end;

procedure TMainForm.SelectAllText;
var
  V: TViewer;
begin
  V := CurV;
  if (V = nil) or V.hex then Exit;
  SelA := V.base;
  SelB := V.base + Length(V.data);
  View.DiscardBitmap;
end;

procedure TMainForm.CopySelection;
var
  V: TViewer;
  Lo, Hi: Int64;
  S: String;
begin
  V := CurV;
  if (V = nil) or (SelA = SelB) or (SelA < 0) then begin SetStatus('Nothing selected'); Exit; end;
  Lo := Min(SelA, SelB); Hi := Max(SelA, SelB);
  S := V.TextInRange(Lo, Hi, 8 * 1024 * 1024, Ses.opts);
  ClipText := S;
  Clipboard.AsText := S;
  SetStatus('Copied ' + IntToStr(UTF8Length(S)) + ' characters');
end;

procedure TMainForm.ViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  V: TViewer;
  O: Int64;
begin
  View.SetFocus;
  V := CurV;
  if V = nil then Exit;
  if Button = mbRight then begin
    Menus[2].PopUp(View.ClientToScreen(Point(X, Y)).X, View.ClientToScreen(Point(X, Y)).Y);
    Exit;
  end;
  if Button <> mbLeft then Exit;
  if X >= View.Width - SbW then begin
    SbDrag := True;
    ViewMouseMove(Sender, Shift, X, Y);
    Exit;
  end;
  if V.hex then Exit;
  if ssTriple in Shift then begin SelectLine(RowAt(Y)); View.DiscardBitmap; Exit; end;
  if ssDouble in Shift then begin SelectWord(RowAt(Y), ColAt(X)); View.DiscardBitmap; Exit; end;
  O := OffsetAt(X, Y);
  if ssShift in Shift then begin if SelA < 0 then SelA := O; SelB := O; end
  else begin SelA := O; SelB := O; end;
  Selecting := True;
  View.DiscardBitmap;
end;

procedure TMainForm.ViewMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  V: TViewer;
  Frac: Double;
begin
  V := CurV;
  if V = nil then Exit;
  if SbDrag then begin
    Frac := EnsureRange(Y / Max(1, View.Height), 0, 1);
    if V.hex then V.GotoOff(Trunc(Frac * V.fileLen), Ses.opts) else V.GotoOff(Trunc(Frac * V.fileLen), Ses.opts);
    View.DiscardBitmap; StatusBar.DiscardBitmap;
    Exit;
  end;
  if not Selecting then Exit;
  if Y < PadY then V.Up(1, Ses.opts)
  else if Y > View.Height - PadY then V.Down(1, Ses.opts);
  SelB := OffsetAt(X, Y);
  View.DiscardBitmap;
end;

procedure TMainForm.ViewMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  Selecting := False;
  SbDrag := False;
  if SelA = SelB then begin SelA := -1; SelB := -1; View.DiscardBitmap; end;
end;

procedure TMainForm.ViewWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint;
                              var Handled: Boolean);
var
  V: TViewer;
begin
  Handled := True;
  if ssCtrl in Shift then begin
    if WheelDelta > 0 then DoCmd(cmBigger) else DoCmd(cmSmaller);
    Exit;
  end;
  V := CurV;
  if V = nil then Exit;
  if WheelDelta > 0 then V.Up(3, Ses.opts) else V.Down(3, Ses.opts);
  View.DiscardBitmap; StatusBar.DiscardBitmap;
end;

{ ---------------------------------------------------------------- keys }

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  V: TViewer;
  Ctrl, Alt, Sh, Handled: Boolean;
  Page: Integer;
begin
  if Key = VK_MENU then AltHeld := True;
  Ctrl := ssCtrl in Shift;
  Alt := (ssAlt in Shift) or AltHeld;   { some X servers do not report Alt in the shift state }
  Sh := ssShift in Shift;
  V := CurV;
  Handled := True;
  Page := 20;
  if V <> nil then Page := Max(1, V.vh - 1);
  if Ctrl then begin
    case Key of
      VK_O: DoCmd(cmOpen);
      VK_W: DoCmd(cmClose);
      VK_Q: DoCmd(cmQuit);
      VK_C, VK_INSERT: DoCmd(cmCopy);
      VK_F4: DoCmd(cmClose);
      VK_0, VK_NUMPAD0: DoCmd(cmResetSize);
      VK_A: DoCmd(cmSelectAll);
      VK_F: DoCmd(cmFind);
      VK_G: DoCmd(cmGoto);
      VK_TAB: if Sh then DoCmd(cmPrevTab) else DoCmd(cmNextTab);
      VK_NEXT: DoCmd(cmNextTab);
      VK_PRIOR: DoCmd(cmPrevTab);
      VK_HOME: if V <> nil then V.GoHome;
      VK_END: if V <> nil then V.GoEnd(Ses.opts);
      VK_OEM_PLUS, VK_ADD: DoCmd(cmBigger);
      VK_OEM_MINUS, VK_SUBTRACT: DoCmd(cmSmaller);
    else Handled := False;
    end;
  end else if Alt then begin
    case Key of
      VK_F: OpenMenu(0);
      VK_S: OpenMenu(1);
      VK_V: OpenMenu(2);
      VK_X: DoCmd(cmQuit);
      VK_H: DoCmd(cmHex);
      VK_T: DoCmd(cmTabs);
      VK_R: DoCmd(cmRuler);
      VK_J: DoCmd(cmJunk);
      VK_Q: DoCmd(cmAnsi);
    else Handled := False;
    end;
  end else begin
    case Key of
      VK_UP: if V <> nil then V.Up(1, Ses.opts);
      VK_DOWN: if V <> nil then V.Down(1, Ses.opts);
      VK_PRIOR: if V <> nil then V.Up(Page, Ses.opts);
      VK_NEXT, VK_SPACE: if V <> nil then V.Down(Page, Ses.opts);
      VK_HOME: if V <> nil then begin V.GoHome; V.col := 0; end;
      VK_END: if V <> nil then V.GoEnd(Ses.opts);
      VK_LEFT: if V <> nil then V.col := Max(0, V.col - 8);
      VK_RIGHT: if (V <> nil) and (not Ses.opts.wrap) and (not V.hex) then V.col := V.col + 8;
      VK_F1: DoCmd(cmHelp);
      VK_F2: DoCmd(cmHex);
      VK_F10: DoCmd(cmQuit);
      VK_F3: if Sh then DoCmd(cmPrev) else DoCmd(cmNext);
      VK_ESCAPE: begin SelA := -1; SelB := -1; end;
    else Handled := False;
    end;
  end;
  if Handled then begin
    Key := 0;
    View.DiscardBitmap;
    StatusBar.DiscardBitmap;
  end;
end;

procedure TMainForm.FormKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_MENU then AltHeld := False;
end;

procedure TMainForm.FormKeyPress(Sender: TObject; var Key: Char);
begin
  case Key of
    '/': begin DoCmd(cmFind); Key := #0; end;
    '\': begin DoCmd(cmFindExact); Key := #0; end;
    'w', 'W': begin DoCmd(cmWrap); Key := #0; end;
    'f', 'F': begin DoCmd(cmFollow); Key := #0; end;
    'n': begin DoCmd(cmNext); Key := #0; end;
    'N': begin DoCmd(cmPrev); Key := #0; end;
  end;
end;

{ ---------------------------------------------------------------- painting }

procedure TMainForm.StyleOf(const C: TVCell; Sel: Boolean; out Fg, Bg: TColor; out HasBg: Boolean;
                            out Fs: TFontStyles; out Ul: Boolean);
var
  T: TColor;
begin
  Fg := Theme.Text; Bg := Theme.Bg; HasBg := False; Fs := []; Ul := False;
  if C.rl <> 0 then begin
    { markdown: real bold and italic, and the theme's own colours }
    if (C.rl and RL_HEAD) <> 0 then begin Fs := Fs + [fsBold]; Fg := Theme.Accent; end;
    if (C.rl and RL_QUOTE) <> 0 then Fg := Theme.Muted;
    if (C.rl and RL_BULLET) <> 0 then Fg := Theme.Accent;
    if (C.rl and RL_RULE) <> 0 then Fg := Theme.Muted;
    if (C.rl and RL_BOLD) <> 0 then Fs := Fs + [fsBold];
    if (C.rl and RL_ITAL) <> 0 then Fs := Fs + [fsItalic];
    if (C.rl and RL_CODE) <> 0 then begin HasBg := True; Bg := Theme.Code; end;
    if (C.rl and RL_LINK) <> 0 then begin Fg := Theme.Accent; Ul := True; end;
  end else begin
    if (C.fl and SF_BOLD) <> 0 then Fs := Fs + [fsBold];
    if (C.fl and SF_ITAL) <> 0 then Fs := Fs + [fsItalic];
    if (C.fl and SF_UL) <> 0 then Ul := True;
    if C.fg >= 0 then Fg := Theme.Pal[C.fg and 15];
    if C.bg >= 0 then begin Bg := Theme.Pal[C.bg and 15]; HasBg := True; end;
    if (C.fl and SF_REV) <> 0 then begin
      T := Fg;
      if HasBg then Fg := Bg else Fg := Theme.Bg;
      Bg := T; HasBg := True;
    end;
  end;
  if C.hit then begin HasBg := True; Bg := Theme.Find; Fg := Theme.Text; end
  else if Sel then begin HasBg := True; Bg := Theme.Sel; end;
end;

procedure TMainForm.PaintText(Bitmap: TBGRABitmap; V: TViewer);
var
  R, X, Y, Start, I, Y0: Integer;
  C: TVCell;
  Fg, Bg, PFg, PBg: TColor;
  HasBg, PHas, Ul, PUl, Sel: Boolean;
  Fs, PFs: TFontStyles;
  Run: String;
  Lo, Hi: Int64;
  Started: Boolean;

  procedure FlushRun(EndX: Integer);
  var
    X1, X2: Integer;
  begin
    if not Started then Exit;
    X1 := PadX + Round(Start * CharW);
    X2 := PadX + Round(EndX * CharW);
    if PHas then Bitmap.FillRect(X1, Y, X2, Y + LineH, Pix(PBg), dmSet);
    Bitmap.FontStyle := PFs;
    Bitmap.TextOut(X1, Y + S_(1), Run, Pix(PFg));
    if PUl then Bitmap.FillRect(X1, Y + LineH - S_(2), X2, Y + LineH - S_(1), Pix(PFg), dmSet);
    Started := False;
    Run := '';
  end;

begin
  Lo := Min(SelA, SelB); Hi := Max(SelA, SelB);
  if SelA < 0 then begin Lo := -1; Hi := -1; end;
  Bitmap.FontName := FontName;
  Bitmap.FontHeight := FontPx;
  Y0 := PadY;
  if V.hasRuler then begin
    Bitmap.FontStyle := [];
    Run := '';
    for X := 0 to LastCols - 1 do begin
      I := V.col + X + 1;
      if I mod 10 = 0 then Run := Run + Chr(48 + (I div 10) mod 10)
      else if I mod 5 = 0 then Run := Run + '+'
      else Run := Run + '-';
    end;
    Bitmap.TextOut(PadX, Y0 + S_(1), Run, Pix(Theme.Muted));
    Inc(Y0, LineH);
  end;
  for R := 0 to V.nvrows - 1 do begin
    Y := Y0 + R * LineH;
    Started := False; Run := ''; Start := 0;
    for X := 0 to V.vrows[R].n - 1 do begin
      C := V.vrows[R].cell[X];
      Sel := (Lo >= 0) and (C.src >= Lo) and (C.src < Hi);
      StyleOf(C, Sel, Fg, Bg, HasBg, Fs, Ul);
      if Started and ((Fg <> PFg) or (Bg <> PBg) or (HasBg <> PHas) or (Fs <> PFs) or (Ul <> PUl)) then FlushRun(X);
      if not Started then begin
        Started := True; Start := X; PFg := Fg; PBg := Bg; PHas := HasBg; PFs := Fs; PUl := Ul;
      end;
      Run := Run + UnicodeToUTF8(C.u);
    end;
    FlushRun(V.vrows[R].n);
  end;
end;

procedure TMainForm.PaintHex(Bitmap: TBGRABitmap; V: TViewer);
var
  R, J, Y: Integer;
  B: Byte;
  Lab, Hx: String;
  Fg, Bg: TColor;
  HasBg: Boolean;

  function CellX(Col: Integer): Integer;
  begin
    Result := PadX + Round(Col * CharW);
  end;

begin
  Bitmap.FontName := FontName;
  Bitmap.FontHeight := FontPx;
  Bitmap.FontStyle := [];
  for R := 0 to V.nhrows - 1 do begin
    Y := PadY + R * LineH;
    Lab := V.HexLabel(V.hrows[R].off);
    Bitmap.TextOut(CellX(0), Y + S_(1), Lab, Pix(Theme.Muted));
    for J := 0 to V.hrows[R].n - 1 do begin
      B := V.hrows[R].b[J];
      HasBg := V.hrows[R].hit[J];
      Fg := Theme.Text;
      if HasBg then Bg := Theme.Find;
      Hx := IntToHex(B, 2);
      if HasBg then begin
        Bitmap.FillRect(CellX(HEX_X + J * 3), Y, CellX(HEX_X + J * 3 + 2), Y + LineH, Pix(Bg), dmSet);
        Bitmap.FillRect(CellX(ASC_X + J), Y, CellX(ASC_X + J + 1), Y + LineH, Pix(Bg), dmSet);
      end;
      Bitmap.TextOut(CellX(HEX_X + J * 3), Y + S_(1), Hx, Pix(Fg));
      if J = 7 then Bitmap.TextOut(CellX(HEX_X + J * 3 + 2), Y + S_(1), '-', Pix(Theme.Muted));
      if (B < 32) or (B = 127) then
        Bitmap.TextOut(CellX(ASC_X + J), Y + S_(1), '.', Pix(Theme.Muted))
      else
        Bitmap.TextOut(CellX(ASC_X + J), Y + S_(1), UnicodeToUTF8(Cp437Uni[B]), Pix(Fg));
    end;
  end;
end;

procedure TMainForm.PaintScrollbar(Bitmap: TBGRABitmap; V: TViewer);
var
  Th, ThumbTop, H: Integer;
  Frac, Size: Double;
begin
  H := View.Height;
  Bitmap.FillRect(View.Width - SbW, 0, View.Width, H, Pix(Theme.Panel), dmSet);
  if V.fileLen <= 0 then Exit;
  Frac := V.CurTopOff / V.fileLen;
  Size := (V.botOff - V.CurTopOff) / V.fileLen;
  Th := Max(S_(24), Round(Size * H));
  if Th > H then Th := H;
  ThumbTop := Round(Frac * (H - Th));
  Bitmap.FillRoundRectAntialias(View.Width - SbW + S_(3), ThumbTop + S_(2), View.Width - S_(3), ThumbTop + Th - S_(2), S_(4), S_(4),
                                Pix(Theme.Muted), []);
end;

procedure TMainForm.Fit;
begin
  LastCols := Max(1, Trunc((View.Width - SbW - 2 * PadX) / CharW));
  LastRows := Max(1, (View.Height - PadY) div LineH);
end;

procedure TMainForm.ViewRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  V: TViewer;
begin
  Bitmap.Fill(Pix(Theme.Bg));
  V := CurV;
  Fit;
  if V = nil then begin
    Bitmap.FontName := Theme.SansName;
    Bitmap.FontHeight := S_(16);
    Bitmap.TextOut(PadX, PadY, 'Open a file with Ctrl+O, or drop one on this window.', Pix(Theme.Muted));
    Exit;
  end;
  V.Layout(LastCols, LastRows, Ses.opts, FindPtr);
  if V.hex then PaintHex(Bitmap, V) else PaintText(Bitmap, V);
  PaintScrollbar(Bitmap, V);
end;

procedure TMainForm.MenuBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  I, X, W: Integer;
begin
  Bitmap.Fill(Pix(Theme.Panel));
  Bitmap.FontName := Theme.SansName;
  Bitmap.FontHeight := S_(15);
  SetLength(MenuRects, Length(MenuTitles));
  X := S_(6);
  for I := 0 to High(MenuTitles) do begin
    W := Bitmap.TextSize(MenuTitles[I]).cx + S_(24);
    MenuRects[I] := Rect(X, S_(3), X + W, MenuBar.Height - S_(3));
    if I = MenuHover then
      Bitmap.FillRoundRectAntialias(X, S_(3), X + W, MenuBar.Height - S_(3), S_(6), S_(6), Pix(Theme.Hover), []);
    Bitmap.TextOut(X + S_(12), (MenuBar.Height - Bitmap.TextSize('Mg').cy) div 2, MenuTitles[I], Pix(Theme.Text));
    Inc(X, W + S_(2));
  end;
  Bitmap.FillRect(0, MenuBar.Height - 1, MenuBar.Width, MenuBar.Height, Pix(Theme.Line), dmSet);
end;

procedure TMainForm.MenuBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  I, H: Integer;
begin
  H := -1;
  for I := 0 to High(MenuRects) do if PtInRect(MenuRects[I], Point(X, Y)) then H := I;
  if H <> MenuHover then begin MenuHover := H; MenuBar.DiscardBitmap; end;
end;

procedure TMainForm.MenuBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  P: TPoint;
begin
  for I := 0 to High(MenuRects) do
    if PtInRect(MenuRects[I], Point(X, Y)) then begin
      OpenMenu(I);
      Exit;
    end;
end;

procedure TMainForm.TabBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  I, X, W: Integer;
  Nm: String;
  R: TRect;
begin
  Bitmap.Fill(Pix(Theme.Bg));
  Bitmap.FontName := Theme.SansName;
  Bitmap.FontHeight := S_(14);
  SetLength(Tabs, Length(Ses.wins));
  X := S_(6);
  for I := 0 to High(Ses.wins) do begin
    Nm := Ses.wins[I].name;
    if Nm = '' then Nm := '(no file)';
    if Length(Nm) > 28 then Nm := Copy(Nm, 1, 27) + '...';
    W := Bitmap.TextSize(Nm).cx + S_(46);
    R := Rect(X, S_(4), X + W, TabBar.Height);
    Tabs[I].R := R;
    Tabs[I].Close := Rect(R.Right - S_(24), R.Top + S_(4), R.Right - S_(6), R.Bottom - S_(4));
    if I = Ses.active then
      Bitmap.FillRoundRectAntialias(R.Left, R.Top, R.Right, R.Bottom + S_(8), S_(8), S_(8), Pix(Theme.AccentSoft), [])
    else if I = TabHover then
      Bitmap.FillRoundRectAntialias(R.Left, R.Top, R.Right, R.Bottom + S_(8), S_(8), S_(8), Pix(Theme.Hover), []);
    Bitmap.TextOut(R.Left + S_(12), R.Top + (R.Bottom - R.Top - Bitmap.TextSize('Mg').cy) div 2, Nm, Pix(Theme.Text));
    Bitmap.TextOut(Tabs[I].Close.Left + S_(3), R.Top + (R.Bottom - R.Top - Bitmap.TextSize('x').cy) div 2, 'x', Pix(Theme.Muted));
    X := R.Right + S_(2);
  end;
  NewTab := Rect(X, S_(4), X + S_(30), TabBar.Height);
  Bitmap.TextOut(NewTab.Left + S_(9), NewTab.Top + (NewTab.Bottom - NewTab.Top - Bitmap.TextSize('+').cy) div 2, '+', Pix(Theme.Muted));
  Bitmap.FillRect(0, TabBar.Height - 1, TabBar.Width, TabBar.Height, Pix(Theme.Line), dmSet);
end;

procedure TMainForm.TabMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  I, H: Integer;
begin
  H := -1;
  for I := 0 to High(Tabs) do if PtInRect(Tabs[I].R, Point(X, Y)) then H := I;
  if H <> TabHover then begin TabHover := H; TabBar.DiscardBitmap; end;
end;

procedure TMainForm.TabMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  if PtInRect(NewTab, Point(X, Y)) then begin DoCmd(cmOpen); Exit; end;
  for I := 0 to High(Tabs) do
    if PtInRect(Tabs[I].R, Point(X, Y)) then begin
      if (Button = mbMiddle) or PtInRect(Tabs[I].Close, Point(X, Y)) then CloseTab(I) else SwitchTab(I);
      Exit;
    end;
end;

procedure TMainForm.StatusRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  V: TViewer;
  L, Rt: String;
  Pct: Int64;
begin
  Bitmap.Fill(Pix(Theme.Panel));
  Bitmap.FillRect(0, 0, StatusBar.Width, 1, Pix(Theme.Line), dmSet);
  Bitmap.FontName := Theme.SansName;
  Bitmap.FontHeight := S_(14);
  V := CurV;
  if V = nil then begin
    Bitmap.TextOut(S_(10), S_(5), 'mklistg ' + VERSION, Pix(Theme.Muted));
    Exit;
  end;
  if V.byOffset then L := Format('@%d - @%d', [V.first, V.last]) else L := Format('Lines %d - %d', [V.first, V.last]);
  if V.hex then L := 'Hex rows ' + IntToStr(V.first) + ' - ' + IntToStr(V.last);
  if V.mtime <> '' then L := L + '    ' + V.mtime;
  if V.fileLen = 0 then Pct := 100 else Pct := V.botOff * 100 div V.fileLen;
  if Pct > 100 then Pct := 100;
  Rt := IntToStr(Pct) + '%';
  if (not V.hex) and (not Ses.opts.wrap) and (V.col > 0) then Rt := 'Col ' + IntToStr(V.col + 1) + '   ' + Rt;
  if V.follow then Rt := 'FOLLOW   ' + Rt;
  Bitmap.TextOut(S_(10), S_(5), L, Pix(Theme.Text));
  if Msg <> '' then Bitmap.TextOut(S_(10) + Bitmap.TextSize(L).cx + S_(24), S_(5), Msg, Pix(Theme.Warn));
  Bitmap.TextOut(StatusBar.Width - Bitmap.TextSize(Rt).cx - S_(12), S_(5), Rt, Pix(Theme.Muted));
end;

{ ---------------------------------------------------------------- scripting (for tests) }

procedure TMainForm.RunToken(const Tok: String);
var
  V: TViewer;
  T, Arg: String;
  P, A1, A2, A3, A4: Integer;
  Parts: TStringList;
  O: Int64;
begin
  V := CurV;
  T := LowerCase(Tok);
  P := Pos(':', Tok);
  if P > 0 then begin T := LowerCase(Copy(Tok, 1, P - 1)); Arg := Copy(Tok, P + 1, MaxInt); end else Arg := '';
  if T <> 'open' then Arg := StringReplace(Arg, '_', ' ', [rfReplaceAll]);
  if T = 'down' then begin if V <> nil then V.Down(1, Ses.opts); end
  else if T = 'up' then begin if V <> nil then V.Up(1, Ses.opts); end
  else if T = 'pgdn' then begin if V <> nil then V.Down(Max(1, V.vh - 1), Ses.opts); end
  else if T = 'pgup' then begin if V <> nil then V.Up(Max(1, V.vh - 1), Ses.opts); end
  else if T = 'home' then begin if V <> nil then V.GoHome; end
  else if T = 'end' then begin if V <> nil then V.GoEnd(Ses.opts); end
  else if T = 'right' then begin if V <> nil then V.col := V.col + 8; end
  else if T = 'left' then begin if V <> nil then V.col := Max(0, V.col - 8); end
  else if T = 'hex' then DoCmd(cmHex)
  else if T = 'wrap' then DoCmd(cmWrap)
  else if T = 'tabs' then DoCmd(cmTabs)
  else if T = 'ruler' then DoCmd(cmRuler)
  else if T = 'junk' then DoCmd(cmJunk)
  else if T = 'ansi' then DoCmd(cmAnsi)
  else if T = 'md' then DoCmd(cmMd)
  else if T = 'follow' then DoCmd(cmFollow)
  else if T = 'dark' then ApplyTheme(True)
  else if T = 'light' then ApplyTheme(False)
  else if T = 'bigger' then DoCmd(cmBigger)
  else if T = 'smaller' then DoCmd(cmSmaller)
  else if T = 'next' then DoCmd(cmNext)
  else if T = 'prev' then DoCmd(cmPrev)
  else if T = 'nexttab' then DoCmd(cmNextTab)
  else if T = 'close' then DoCmd(cmClose)
  else if T = 'open' then OpenPath(Arg)
  else if T = 'find' then SetStatus(Ses.NewFind(Arg, True))
  else if T = 'exact' then SetStatus(Ses.NewFind(Arg, False))
  else if T = 'rx' then SetStatus(Ses.NewRegex(Arg, True))
  else if T = 'bytes' then SetStatus(Ses.NewBytes(StringReplace(Arg, ',', ' ', [rfReplaceAll])))
  else if T = 'goto' then SetStatus(Ses.GotoStr(Arg))
  else if T = 'mem' then SetStatus(Ses.CmdMem(Arg))
  else if T = 'copy' then CopySelection
  else if T = 'selall' then SelectAllText
  else if (T = 'sel') and (V <> nil) then begin
    { sel:row:col:row:col - select from one cell to another (the text view as last painted) }
    Parts := TStringList.Create;
    try
      Parts.Delimiter := ':'; Parts.StrictDelimiter := True; Parts.DelimitedText := Arg;
      if Parts.Count >= 4 then begin
        Fit;
        V.Layout(LastCols, LastRows, Ses.opts, FindPtr);
        A1 := StrToIntDef(Parts[0], 0); A2 := StrToIntDef(Parts[1], 0);
        A3 := StrToIntDef(Parts[2], 0); A4 := StrToIntDef(Parts[3], 0);
        O := OffsetAt(PadX + Round(A2 * CharW) + 1, PadY + (A1 + Ord(V.hasRuler)) * LineH + 1);
        SelA := O;
        SelB := OffsetAt(PadX + Round(A4 * CharW) + 1, PadY + (A3 + Ord(V.hasRuler)) * LineH + 1);
      end;
    finally
      Parts.Free;
    end;
  end
  else if T = 'word' then begin Parts := nil; Fit; if V <> nil then V.Layout(LastCols, LastRows, Ses.opts, FindPtr);
    P := Pos(':', Arg);
    if P > 0 then SelectWord(StrToIntDef(Copy(Arg, 1, P - 1), 0), StrToIntDef(Copy(Arg, P + 1, 9), 0)); end
  else if T = 'line' then begin Fit; if V <> nil then V.Layout(LastCols, LastRows, Ses.opts, FindPtr);
    SelectLine(StrToIntDef(Arg, 0)); end;
  AfterChange;
end;

procedure TMainForm.ScriptTick(Sender: TObject);
var
  Parts: TStringList;
  I: Integer;
  Img: TBitmap;
  Png: TPortableNetworkGraphic;
begin
  ScriptTimer.Enabled := False;
  Application.ProcessMessages;
  Fit;
  if Cmd.Keys <> '' then begin
    Parts := TStringList.Create;
    try
      Parts.Delimiter := ' '; Parts.StrictDelimiter := True; Parts.DelimitedText := Cmd.Keys;
      for I := 0 to Parts.Count - 1 do if Parts[I] <> '' then RunToken(Parts[I]);
    finally
      Parts.Free;
    end;
    Cmd.Keys := '';
  end;
  View.DiscardBitmap;
  Application.ProcessMessages;
  Sleep(200);
  Application.ProcessMessages;
  if Cmd.ScreenShot <> '' then begin
    Img := GetFormImage;
    Png := TPortableNetworkGraphic.Create;
    try
      Png.Assign(Img);
      Png.SaveToFile(Cmd.ScreenShot);
    finally
      Png.Free;
      Img.Free;
    end;
  end;
  if Cmd.DumpFile <> '' then Dump(Cmd.DumpFile);
  if (Cmd.ScreenShot <> '') or (Cmd.DumpFile <> '') then begin
    Timer.Enabled := False;
    Ses.SavePersistent;
    if Spool <> nil then Spool.Cleanup;
    Application.Terminate;
  end;
end;

{ A text description of what is shown, for the tests. Each text row is followed by a line of style letters:
  . plain, B bold, I italic, U underline, V reverse, H heading, Q quote, R rule, C code, L link, * search hit,
  S selected, and a digit-free letter 'c' for an explicit colour. }
procedure TMainForm.Dump(const FileName: String);
var
  SL: TStringList;
  V: TViewer;
  R, X: Integer;
  Row, St: String;
  Lo, Hi: Int64;
  C: TVCell;
  Ch: Char;
begin
  SL := TStringList.Create;
  try
    V := CurV;
    SL.Add('tabs=' + IntToStr(Length(Ses.wins)));
    SL.Add('active=' + IntToStr(Ses.active));
    SL.Add('theme=' + BoolToStr(Dark, 'dark', 'light'));
    SL.Add('message=' + Msg);
    SL.Add('clipboard=' + StringReplace(ClipText, #10, '\n', [rfReplaceAll]));
    SL.Add('cols=' + IntToStr(LastCols) + ' rows=' + IntToStr(LastRows) + ' charw=' + FloatToStr(Round(CharW * 100) / 100));
    if V <> nil then begin
      V.Layout(LastCols, LastRows, Ses.opts, FindPtr);
      SL.Add('file=' + V.name);
      SL.Add('mode=' + BoolToStr(V.hex, 'hex', 'text'));
      SL.Add('first=' + IntToStr(V.first));
      SL.Add('last=' + IntToStr(V.last));
      SL.Add('byoffset=' + BoolToStr(V.byOffset, '1', '0'));
      SL.Add('percent=' + IntToStr(IfThen(V.fileLen = 0, 100, Min(100, V.botOff * 100 div V.fileLen))));
      SL.Add('col=' + IntToStr(V.col + 1));
      Lo := Min(SelA, SelB); Hi := Max(SelA, SelB);
      if SelA < 0 then begin Lo := -1; Hi := -1; end;
      if V.hex then begin
        for R := 0 to V.nhrows - 1 do begin
          Row := V.HexLabel(V.hrows[R].off) + '  ';
          for X := 0 to V.hrows[R].n - 1 do begin
            Row := Row + IntToHex(V.hrows[R].b[X], 2) + ' ';
            if V.hrows[R].hit[X] then Row := Row + '*';
          end;
          SL.Add('|' + Row);
        end;
      end else
        for R := 0 to V.nvrows - 1 do begin
          Row := ''; St := '';
          for X := 0 to V.vrows[R].n - 1 do begin
            C := V.vrows[R].cell[X];
            Row := Row + UnicodeToUTF8(C.u);
            Ch := '.';
            if (Lo >= 0) and (C.src >= Lo) and (C.src < Hi) then Ch := 'S'
            else if C.hit then Ch := '*'
            else if C.rl <> 0 then begin
              if (C.rl and RL_HEAD) <> 0 then Ch := 'H'
              else if (C.rl and RL_RULE) <> 0 then Ch := 'R'
              else if (C.rl and RL_CODE) <> 0 then Ch := 'C'
              else if (C.rl and RL_LINK) <> 0 then Ch := 'L'
              else if (C.rl and RL_QUOTE) <> 0 then Ch := 'Q'
              else if (C.rl and RL_BOLD) <> 0 then Ch := 'B'
              else if (C.rl and RL_ITAL) <> 0 then Ch := 'I'
              else Ch := 'b';
            end else if (C.fl and SF_REV) <> 0 then Ch := 'V'
            else if (C.fl and SF_BOLD) <> 0 then Ch := 'B'
            else if (C.fl and SF_ITAL) <> 0 then Ch := 'I'
            else if (C.fl and SF_UL) <> 0 then Ch := 'U'
            else if (C.fg >= 0) or (C.bg >= 0) then Ch := 'c';
            St := St + Ch;
          end;
          SL.Add('|' + Row);
          SL.Add('~' + St);
        end;
    end;
    SL.SaveToFile(FileName);
  finally
    SL.Free;
  end;
end;

end.
