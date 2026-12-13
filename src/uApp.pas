unit uApp;
{$mode objfpc}{$H+}
{ Application state: key handling (DOS LIST compatible), the command line, popups and drawing. }

interface

uses SysUtils, Classes, RegExpr, MKFile, {$IFDEF UNIX} BaseUnix, Unix, termio, {$ENDIF}
     uOpts, uCP437, uScreen, uViewer, uSpool, uKeys, uSession;

type
  TMode = (mNormal, mInput, mHelp, mMenu, mToggles);
  TQuit = (qNone, qClear, qRestore);
  TEntry = record
    name: string;
    dir: Boolean;
    size: Int64;
  end;

  TApp = class
  public
    ses: TSession;
    mouseApplied: Boolean;
    selAnchor: Int64;            { where the mouse went down }
    selWin: Integer;             { the window of the selection }
    selecting, selMoved: Boolean;
    lastWordTick: QWord;         { for the third click (a line) }
    lastWordRow: Integer;
    constructor Create(AFiles: TStringList; const AMenuDir: string; AHex: Boolean; AMem: Int64;
                       ASpool: TSpool);
    procedure Run;
    procedure ClearSelection;
    procedure MouseKey(const k: TKey);
    procedure Finish;
    function ExitClear: Boolean;
  private
    mode: TMode;
    helpPage: Integer;
    msg: string;
    input: string;
    cursor: Integer;        { byte index, 0-based }
    quit: TQuit;
    shellReq: Boolean;
    histPos: Integer;
    draft: string;
    menuDir: string;
    menuEntries: array of TEntry;
    menuSel, menuScroll: Integer;
    lastInput: QWord;
    blank: Boolean;

    procedure CheckResize;
    function WaitInput(out k: TKey): Boolean;
    procedure Draw;
    procedure DrawHelp;
    procedure DrawMenu;
    procedure DrawToggles;
    procedure Boxed(x, y, w, h: Integer; const title: string);
    procedure OnKey(const k: TKey);
    procedure NormalKey(const k: TKey);
    procedure InputKey(const k: TKey);
    procedure MenuKey(const k: TKey);
    procedure FKey(n: Integer);
    procedure PlainKey(c: Char);
    procedure AltKey(c: Char);
    procedure StartInput(const prefill: string);
    procedure SetInput(const s: string);
    procedure HistMove(up: Boolean);
    procedure Exec(const s: string);
    procedure NewFind(const text: string; ci: Boolean);
    procedure NewRegex(const pat: string; ci: Boolean);
    procedure NewBytes(const arg: string);
    procedure DoFind(fwd: Boolean);
    procedure ToggleFollow;
    procedure GotoStr(const s: string);
    procedure CmdOpen(const spec: string; insert: Boolean);
    procedure CmdWrite(const name: string; append: Boolean);
    procedure CmdMem(const arg: string);
    procedure PrintMarked;
    procedure MenuLoad(const dir: string);
    procedure OpenMenu;
    procedure QuitNext;
    procedure OpenInActive(idx: Integer);
    function OpenViewer(idx: Integer): TViewer;
    procedure RememberPos(w: Integer);
    procedure RunShell;
    procedure Tick(var changed: Boolean);
  end;

implementation

const
  KEYS_HINT = 'Keys: ↑↓→← PgUp PgDn F10=exit F1=Help';

  HELP2: array[0..25] of string = (
    '',
    '                  NAVIGATION AND COMMAND LINE',
    '',
    '  Up/Down/PgUp/PgDn  scroll             Home/End  top / bottom of file',
    '  Left/Right         scroll sideways    Space     page down',
    '  Enter or :         open command line  Esc       quit to next file',
    '  Up/Down (on the command line)  recall earlier commands and searches',
    '  / \ + - # $ r      open it pre-filled for a find, skip or regex search',
    '',
    '  Commands (type on the Command line, then Enter):',
    '    goto N | #N | +N | -N    skip to a line (in hex mode, a row)',
    '    $HEX                     skip to a hex byte offset',
    '    find TEXT | exact TEXT   search any case / exact; next | prev repeat it',
    '    re PATTERN | rex PAT     regex search, any case / exact (per line, byte-wise)',
    '    bytes 41 42 0D 0A        search for hex bytes',
    '    follow | remember        tail the file / remember the last position',
    '    hex | text | wrap | tabs | ruler | junk | ansi | md | mouse | hibit 7|8|*',
    '    open SPEC | insert SPEC | files | nextfile | firstfile',
    '    copy FILE | append FILE | print | mark top|bottom|clear | recall',
    '    windows | save | toggles | dos | help | quit | exit',
    '    mem SIZE                 max memory per file (512K, 1M, 8M ...); bigger',
    '                             files are read in windows around your position',
    '  Alt-W splits the screen into two windows; Alt-W switches, Q closes one.',
    '  Mouse: the wheel scrolls (Shift or Ctrl: a page); drag selects and copies to the',
    '  terminal clipboard, double click a word, three clicks a line; Shift+drag is the',
    '  terminal''s own selection; the mouse command switches it off.');

  FKEYS: array[0..19] of string = (
    'F1  Display HELP', 'F2  set FIND bg', 'F3  Find next text', 'F4  set FIND fg',
    'F5  set text bg', 'F6  set text fg', 'F7  set 1/25 bg', 'F8  set 1/25 fg',
    'F9  Find prev text', 'F10 Exit to DOS', '\   Scan for exact text', '/   Find any case text',
    '', 'P   Printer on/off', 'W   Wrap long lines', 'Q   quit to next file', 'X   Exit to DOS, cls',
    '', '', '');
  ALT1: array[0..19] of string = (
    'a-A  find text Again', 'a-B  mark Bottom line', 'a-C  Save options', 'a-D  copy to file',
    'a-E  toggle EGA 25/43', 'a-F  get new Filespec', 'a-G  Goto DOS', 'a-H  toggle Hex mode',
    'a-I  insert new file', 'a-J  Junk filter', 'a-K  toggle Key ahead', 'a-L  toggle preLoading',
    'a-M  Mark top line', 'a-N  screen saving', 'a-O  append data', 'a-P  print marked',
    'a-Q  ANSI/man codes', 'a-R  Ruler on/off', '', '');
  ALT2: array[0..19] of string = (
    'a-S  Sharing on/off', 'a-T  Tabs on/off', 'a-U  Unmark lines', 'a-V  file select menu',
    'a-W  toggle windows', 'a-X  exit, restore screen', 'a-Y  recall bookmark', 'a-Z  show toggles',
    '', '7/8/*  hi-bit filters', '+/-/#  skip to line #', '$      skip to hex offset',
    '1      display first file', '', 'f      follow (tail) on/off', 'r      regex search',
    'Enter  command line',
    'MOUSE  wheel scrolls', 'drag   select + copy', 'dbl/triple click: word/line');

{ ---------------------------------------------------------------- small helpers }

function PadR(const s: string; n: Integer): string;
var
  k: Integer;
begin
  k := Utf8Len(s);
  if k >= n then Result := s else Result := s + StringOfChar(' ', n - k);
end;

function LC(c: Char): Char;
begin
  if (c >= 'A') and (c <= 'Z') then Result := Chr(Ord(c) + 32) else Result := c;
end;

function OnOff(b: Boolean): string;
begin
  if b then Result := 'ON ' else Result := 'off';
end;

procedure Cycle(var c: Byte; other: Byte; modulus: Integer);
begin
  c := (c + 1) mod modulus;
  if c = other then c := (c + 1) mod modulus;
end;

function Utf8PrevStart(const s: string; idx: Integer): Integer;
{ idx is a 1-based byte index; returns the start of the character before it }
begin
  Result := idx - 1;
  while (Result > 1) and ((Byte(s[Result]) and $C0) = $80) do Dec(Result);
end;

function Utf8NextStart(const s: string; idx: Integer): Integer;
begin
  Result := idx + 1;
  while (Result <= Length(s)) and ((Byte(s[Result]) and $C0) = $80) do Inc(Result);
end;

function CpToUtf8(cp: Cardinal): string;
begin
  if cp < $80 then Result := Chr(cp)
  else if cp < $800 then Result := Chr($C0 or (cp shr 6)) + Chr($80 or (cp and $3F))
  else Result := Chr($E0 or (cp shr 12)) + Chr($80 or ((cp shr 6) and $3F)) + Chr($80 or (cp and $3F));
end;

{ ---------------------------------------------------------------- construction }

constructor TApp.Create(AFiles: TStringList; const AMenuDir: string; AHex: Boolean; AMem: Int64;
                        ASpool: TSpool);
begin
  inherited Create;
  ses := TSession.Create(AFiles, AHex, AMem, ASpool);
  mode := mNormal;
  quit := qNone;
  histPos := -1;
  SetLength(ses.wins, 1);
  ses.wins[0] := TViewer.Create;
  if ses.files.Count > 0 then begin
    ses.wins[0].Free;
    ses.wins[0] := OpenViewer(0);
  end else begin
    if AMenuDir <> '' then MenuLoad(AMenuDir) else MenuLoad(mfGetCurrentDir);
    mode := mMenu;
  end;
  lastInput := GetTickCount64;
end;

function TApp.ExitClear: Boolean;
begin
  Result := quit = qClear;
end;

{ ---------------------------------------------------------------- input }

procedure TApp.CheckResize;
begin
  if ScrCheckResize then ScrInvalidate;
end;

{ Wait for a key. Returns True with the key, or False when the screen should just be redrawn
  (new data arrived, the terminal was resized, or the screen saver kicked in). }
function TApp.WaitInput(out k: TKey): Boolean;
var
  lastRefresh: QWord;
  pending, changed, grew: Boolean;
  i, interval: Integer;
  sw, sh: Integer;
begin
  Result := False;
  k.kind := kNone;
  lastRefresh := GetTickCount64;
  sw := ScrW; sh := ScrH;
  repeat
    if KeyRead(k) then Exit(True);
    CheckResize;
    if (sw <> ScrW) or (sh <> ScrH) then Exit(False);
    grew := False;
    if (ses.spool <> nil) and not ses.spool.done then begin
      if ses.spool.Pump then grew := True;
      pending := True;
      for i := 0 to High(ses.wins) do
        if ses.wins[i].isStream then ses.wins[i].streamDone := ses.spool.done;
    end else begin
      pending := False;
      for i := 0 to High(ses.wins) do
        if ses.wins[i].isStream and not ses.wins[i].streamDone then begin
          ses.wins[i].streamDone := True;
          grew := True;
        end;
    end;
    if pending then interval := 100 else interval := 500;
    if grew or (GetTickCount64 - lastRefresh >= QWord(interval)) then begin
      lastRefresh := GetTickCount64;
      changed := grew;
      Tick(changed);
      if changed then Exit(False);
    end;
    if ses.opts.saver and not blank and (GetTickCount64 - lastInput > 300000) then begin
      blank := True;
      Exit(False);
    end;
    Sleep(10);
  until False;
end;

procedure TApp.Run;
var
  k: TKey;
  cx, cy, skipped: Integer;
begin
  skipped := 0;
  repeat
    { while more keys are already waiting (a paste, or a held-down key) skip the redraw }
    if (quit = qNone) and KeyPending and (skipped < 60) then
      Inc(skipped)
    else begin
      skipped := 0;
      if blank then ScrClear(0, 0) else Draw;
      ScrFlush;
    end;
    if (mode = mInput) and not blank then begin
      cx := 8 + Utf8Len(Copy(input, 1, cursor));
      if cx >= ScrW then cx := ScrW - 1;
      cy := ScrH - 1;
      ScrSetCursor(cx, cy, True);
    end else
      ScrSetCursor(0, 0, False);
    if quit <> qNone then Break;
    if ses.opts.mouse <> mouseApplied then begin ScrMouse(ses.opts.mouse); mouseApplied := ses.opts.mouse; end;
    if WaitInput(k) then begin
      lastInput := GetTickCount64;
      if blank then begin
        blank := False;
        ScrInvalidate;
      end else begin
        OnKey(k);
        if not ses.opts.keyAhead then KeysFlush;
      end;
    end;
    if shellReq then begin
      shellReq := False;
      RunShell;
    end;
  until False;
end;

procedure TApp.RunShell;
var
  sh: string;
begin
  ScrClose;
  WriteLn('Type EXIT to return to LIST.');
  {$IFDEF WINDOWS}
  sh := GetEnvironmentVariable('COMSPEC');
  if sh = '' then sh := 'cmd';
  {$ELSE}
  sh := GetEnvironmentVariable('SHELL');
  if sh = '' then sh := '/bin/sh';
  {$ENDIF}
  try
    ExecuteProcess(sh, '');
  except
  end;
  ScrOpen(ses.opts.mouse);
  mouseApplied := ses.opts.mouse;
  KeysInit;
  ScrInvalidate;
end;

{ ---------------------------------------------------------------- drawing }

procedure TApp.Boxed(x, y, w, h: Integer; const title: string);
var
  r, i: Integer;
  t: string;
  fg, bg: Byte;
begin
  fg := ses.opts.statFg; bg := ses.opts.statBg;
  for r := 0 to h - 1 do ScrFill(x, y + r, w, 32, fg, bg);
  for i := 1 to w - 2 do begin
    ScrPut(x + i, y, $CD, fg, bg);
    ScrPut(x + i, y + h - 1, $CD, fg, bg);
  end;
  for r := 1 to h - 2 do begin
    ScrPut(x, y + r, $BA, fg, bg);
    ScrPut(x + w - 1, y + r, $BA, fg, bg);
  end;
  ScrPut(x, y, $C9, fg, bg);
  ScrPut(x + w - 1, y, $BB, fg, bg);
  ScrPut(x, y + h - 1, $C8, fg, bg);
  ScrPut(x + w - 1, y + h - 1, $BC, fg, bg);
  t := ' ' + title + ' ';
  ScrPutsN(x + 2, y, t, w - 4, fg, bg);
end;

procedure TApp.DrawHelp;
var
  i, fg, row: Integer;
  l: string;
  rows: array of string;
begin
  SetLength(rows, 0);
  if helpPage = 0 then begin
    SetLength(rows, 22);
    rows[0] := '';
    rows[1] := PadR('   FUNCTION KEYS', 26) + PadR('   ALT- KEYS', 26) + '   ALT- KEYS';
    for i := 0 to 19 do
      rows[2 + i] := ' ' + PadR(FKEYS[i], 25) + ' ' + PadR(ALT1[i], 25) + ' ' + ALT2[i];
  end else begin
    SetLength(rows, Length(HELP2));
    for i := 0 to High(HELP2) do rows[i] := HELP2[i];
  end;
  for row := 0 to High(rows) do begin
    if row >= ScrH - 1 then Break;
    l := rows[row];
    if (Pos('KEYS', l) > 0) or (Pos('NAVIGATION', l) > 0) then fg := 14 else fg := ses.opts.textFg;
    ScrPuts(0, row, l, fg, ses.opts.textBg);
  end;
end;

procedure TApp.DrawMenu;
var
  w, h, x, y, r, f, b, namew, i: Integer;
  e: TEntry;
  size: string;
begin
  w := ScrW - 4; if w > 64 then w := 64;
  h := ScrH - 3; if h > 24 then h := 24;
  if (w < 20) or (h < 5) then Exit;
  x := (ScrW - w) div 2;
  y := (ScrH - 1 - h) div 2;
  Boxed(x, y, w, h, 'Select file - ' + menuDir);
  for r := 0 to h - 3 do begin
    i := menuScroll + r;
    if i > High(menuEntries) then Break;
    e := menuEntries[i];
    if i = menuSel then begin f := ses.opts.statBg; b := ses.opts.statFg; end else begin f := ses.opts.statFg; b := ses.opts.statBg; end;
    if e.dir then size := '<DIR>' else size := IntToStr(e.size);
    namew := w - 4 - 12;
    ScrFill(x + 1, y + 1 + r, w - 2, 32, f, b);
    ScrPutsN(x + 2, y + 1 + r, e.name, namew, f, b);
    ScrPuts(x + w - 3 - Length(size), y + 1 + r, size, f, b);
  end;
end;

procedure TApp.DrawToggles;
var
  v: TViewer;
  lines: array of string;
  i, w, h, x, y: Integer;
  hb: string;
begin
  v := ses.wins[ses.active];
  case ses.opts.hibit of
    1: hb := '7 (strip)';
    2: hb := '* (filter)';
  else hb := '8 (all)';
  end;
  SetLength(lines, 17);
  lines[0] := 'Hex mode ........ ' + OnOff(v.hex) + '   (Alt-H)';
  lines[1] := 'Wrap long lines . ' + OnOff(ses.opts.wrap) + '   (W)';
  lines[2] := 'Tabs ............ ' + OnOff(ses.opts.tabs) + '   (Alt-T)';
  lines[3] := 'Ruler ........... ' + OnOff(ses.opts.ruler) + '   (Alt-R)';
  lines[4] := 'Junk filter ..... ' + OnOff(ses.opts.junk) + '   (Alt-J)';
  lines[5] := 'Hi-bit filter ... ' + hb + '   (7/8/*)';
  lines[6] := 'Key ahead ....... ' + OnOff(ses.opts.keyAhead) + '   (Alt-K)';
  lines[7] := 'Preloading ...... ' + OnOff(ses.opts.preload) + '   (Alt-L)';
  lines[8] := 'Screen saving ... ' + OnOff(ses.opts.saver) + '   (Alt-N)';
  lines[9] := 'Sharing ......... ' + OnOff(ses.opts.sharing) + '   (Alt-S)';
  lines[10] := 'Printer ......... ' + OnOff(ses.opts.printer) + '   (P)';
  lines[11] := 'Max memory ..... ' + FmtSize(ses.opts.maxMem) + '   (mem SIZE)';
  lines[12] := 'Follow (tail) ... ' + OnOff(v.follow) + '   (f)';
  lines[13] := 'Remember pos .... ' + OnOff(ses.opts.remember) + '   (remember)';
  lines[14] := 'ANSI/man codes .. ' + OnOff(ses.opts.ansi) + '   (Alt-Q)';
  lines[15] := 'Markdown (.md) .. ' + OnOff(ses.opts.md) + '   (md)';
  lines[16] := 'Mouse ........... ' + OnOff(ses.opts.mouse) + '   (mouse)';
  w := 50;
  h := Length(lines) + 2;
  if (ScrW < w) or (ScrH < h + 1) then Exit;
  x := (ScrW - w) div 2;
  y := (ScrH - 1 - h) div 2;
  Boxed(x, y, w, h, 'Toggles');
  for i := 0 to High(lines) do ScrPuts(x + 3, y + 1 + i, lines[i], ses.opts.statFg, ses.opts.statBg);
end;

procedure TApp.Draw;
var
  w, h, body, h1, i, y, hintX, room: Integer;
  bottomMsg, text: string;
  hasBottom: Boolean;
  v: TViewer;
  fp: PFind;
begin
  w := ScrW; h := ScrH;
  ScrClear(ses.opts.textFg, ses.opts.textBg);
  if h < 3 then Exit;
  body := h - 1;
  hasBottom := False;
  if ses.hasFind then fp := @ses.find else fp := nil;
  if mode = mHelp then begin
    DrawHelp;
    bottomMsg := '*** Help ' + IntToStr(helpPage + 1) + '/2 - any key ***';
    hasBottom := True;
  end else begin
    if Length(ses.wins) = 1 then
      ses.wins[0].Render(0, body, w, ses.opts, fp, True)
    else begin
      h1 := body div 2;
      for i := 0 to High(ses.wins) do
        if i = 0 then ses.wins[i].Render(0, h1, w, ses.opts, fp, i = ses.active)
        else ses.wins[i].Render(h1, body - h1, w, ses.opts, fp, i = ses.active);
    end;
  end;
  if mode = mMenu then DrawMenu;
  if mode = mToggles then DrawToggles;
  { bottom command line }
  y := h - 1;
  ScrFill(0, y, w, 32, ses.opts.statFg, ses.opts.statBg);
  ScrPuts(0, y, 'Command►', ses.opts.statFg, ses.opts.statBg);
  hintX := w - Utf8Len(KEYS_HINT);
  if mode = mInput then
    ScrPutsN(8, y, input, w - 9, ses.opts.statFg, ses.opts.statBg)
  else begin
    v := ses.wins[ses.active];
    if hasBottom then text := bottomMsg
    else if msg <> '' then text := msg
    else if v.follow then text := '*** Following - f to stop ***'
    else if v.atEof and (mode <> mMenu) then begin
      if v.InputPending then text := '*** Waiting for input ***' else text := '*** End-of-file ***';
    end else text := '';
    if hintX >= 28 then room := hintX - 13 else room := w - 13;
    ScrPutsN(13, y, text, room, ses.opts.statFg, ses.opts.statBg);
    if hintX >= 28 then ScrPuts(hintX, y, KEYS_HINT, ses.opts.statFg, ses.opts.statBg);
  end;
end;

{ ---------------------------------------------------------------- key handling }

procedure TApp.ClearSelection;
var
  i: Integer;
begin
  for i := 0 to High(ses.wins) do begin ses.wins[i].selLo := -1; ses.wins[i].selHi := -1; end;
  selecting := False;
end;

{ the mouse in the text: drag to select (the cell where it went down and the one under it are both in), double click a word,
  a third click the line; letting go copies the text to the terminal's clipboard }
procedure TApp.MouseKey(const k: TKey);
var
  i, w: Integer;
  v: TViewer;
  o, lo, hi: Int64;
  s: string;
begin
  case k.kind of
    kMouseDown: begin
      ClearSelection;
      w := -1;
      for i := 0 to High(ses.wins) do
        if (k.y >= ses.wins[i].winTop) and (k.y < ses.wins[i].winTop + ses.wins[i].winH) then w := i;
      if w < 0 then Exit;
      ses.active := w;
      v := ses.wins[w];
      if v.hex or (k.y <= v.winTop) or (k.y < v.textY) then Exit;
      selWin := w;
      if (k.n >= 2) and (GetTickCount64 - lastWordTick < 700) and (k.y = lastWordRow) and v.LineAtCell(k.y, lo, hi) then begin
        v.selLo := lo; v.selHi := hi; selMoved := True; lastWordTick := 0;
        Exit;
      end;
      if k.n >= 2 then begin
        if v.WordAtCell(k.x, k.y, lo, hi) then begin
          v.selLo := lo; v.selHi := hi; selMoved := True;
          lastWordTick := GetTickCount64; lastWordRow := k.y;
        end;
        Exit;
      end;
      o := v.OffsetAtCell(k.x, k.y);
      if o < 0 then Exit;
      selAnchor := o; selecting := True; selMoved := False;
    end;
    kMouseDrag: if selecting then begin
      v := ses.wins[selWin];
      if k.y < v.textY then v.Up(1, ses.opts)
      else if k.y >= v.winTop + v.winH then v.Down(1, ses.opts);
      o := v.OffsetAtCell(k.x, k.y);
      if o < 0 then Exit;
      if o >= selAnchor then begin v.selLo := selAnchor; v.selHi := o + 1; end
      else begin v.selLo := o; v.selHi := selAnchor + 1; end;
      selMoved := True;
    end;
    kMouseUp: begin
      selecting := False;
      if selWin > High(ses.wins) then Exit;
      v := ses.wins[selWin];
      if (v.selLo < 0) or not selMoved then begin ClearSelection; Exit; end;
      s := v.TextInRange(v.selLo, v.selHi, 4 * 1024 * 1024, ses.opts);
      if s = '' then begin ClearSelection; Exit; end;
      if ScrCopy(s) then msg := 'Copied ' + IntToStr(Utf8Len(s)) + ' characters to the terminal clipboard'
      else msg := 'Copied the first part (text too long for the terminal clipboard)';
    end;
  end;
end;

procedure TApp.OnKey(const k: TKey);
begin
  if k.kind in [kMouseDown, kMouseDrag, kMouseUp] then begin
    if mode = mNormal then MouseKey(k);
    Exit;
  end;
  ClearSelection;
  case mode of
    mHelp: begin
      if (helpPage < 1) and (k.kind <> kEsc) then Inc(helpPage) else mode := mNormal;
    end;
    mToggles: mode := mNormal;
    mMenu: MenuKey(k);
    mInput: InputKey(k);
  else
    NormalKey(k);
  end;
end;

procedure TApp.SetInput(const s: string);
begin
  input := s;
  cursor := Length(s);
end;

procedure TApp.StartInput(const prefill: string);
begin
  SetInput(prefill);
  histPos := -1;
  mode := mInput;
end;

{ Up/Down on the command line: step through history entries that start with what was typed. }
procedure TApp.HistMove(up: Boolean);
var
  i: Integer;
begin
  if histPos < 0 then begin
    if not up then Exit;
    draft := input;
    i := ses.history.Count;
  end else i := histPos;
  repeat
    if up then begin
      if i = 0 then Exit;
      Dec(i);
    end else begin
      Inc(i);
      if i >= ses.history.Count then begin
        histPos := -1;
        SetInput(draft);
        Exit;
      end;
    end;
    if Copy(ses.history[i], 1, Length(draft)) = draft then begin
      histPos := i;
      SetInput(ses.history[i]);
      Exit;
    end;
  until False;
end;

procedure TApp.InputKey(const k: TKey);
var
  s: string;
  p: Integer;
begin
  case k.kind of
    kEsc: mode := mNormal;
    kEnter: begin
      s := input;
      mode := mNormal;
      if (Trim(s) <> '') and ((ses.history.Count = 0) or (ses.history[ses.history.Count - 1] <> s)) then ses.history.Add(s);
      Exec(s);
    end;
    kBack:
      if cursor > 0 then begin
        p := Utf8PrevStart(input, cursor + 1);
        Delete(input, p, cursor - p + 1);
        cursor := p - 1;
      end;
    kDel:
      if cursor < Length(input) then begin
        p := Utf8NextStart(input, cursor + 1);
        Delete(input, cursor + 1, p - cursor - 1);
      end;
    kLeft: if cursor > 0 then cursor := Utf8PrevStart(input, cursor + 1) - 1;
    kRight: if cursor < Length(input) then cursor := Utf8NextStart(input, cursor + 1) - 1;
    kHome: cursor := 0;
    kEnd: cursor := Length(input);
    kUp: HistMove(True);
    kDown: HistMove(False);
    kCtrl: if k.ch = 'u' then begin input := ''; cursor := 0; end;
    kChar: begin
      Insert(k.ch, input, cursor + 1);
      Inc(cursor);
    end;
  end;
end;

procedure TApp.NormalKey(const k: TKey);
var
  v: TViewer;
  page: Integer;
begin
  msg := '';
  v := ses.wins[ses.active];
  page := v.vh;
  if page < 1 then page := 1;
  case k.kind of
    kCtrl: if k.ch = 'c' then quit := qRestore;
    kF: FKey(k.n);
    kAlt: AltKey(k.ch);
    kChar: PlainKey(k.ch);
    kUp: begin v.follow := False; v.Up(1, ses.opts); end;
    kDown: v.Down(1, ses.opts);
    kPgUp: begin v.follow := False; v.Up(page, ses.opts); end;
    kPgDn: v.Down(page, ses.opts);
    kHome: begin v.follow := False; v.GoHome; end;
    kEnd: v.GoEnd(ses.opts);
    kLeft: if not v.hex then begin
      if v.col >= 8 then Dec(v.col, 8) else v.col := 0;
    end;
    kRight: if (not v.hex) and (not ses.opts.wrap) then begin
      Inc(v.col, 8);
      if v.col > v.maxW - 1 then v.col := v.maxW - 1;
      if v.col < 0 then v.col := 0;
    end;
    kEnter: StartInput('');
    kEsc: QuitNext;
  end;
end;

procedure TApp.FKey(n: Integer);
begin
  case n of
    1: begin mode := mHelp; helpPage := 0; end;
    2: Cycle(ses.opts.findBg, ses.opts.findFg, 8);
    3: DoFind(True);
    4: Cycle(ses.opts.findFg, ses.opts.findBg, 16);
    5: Cycle(ses.opts.textBg, ses.opts.textFg, 8);
    6: Cycle(ses.opts.textFg, ses.opts.textBg, 16);
    7: Cycle(ses.opts.statBg, ses.opts.statFg, 8);
    8: Cycle(ses.opts.statFg, ses.opts.statBg, 16);
    9: DoFind(False);
    10: quit := qClear;
  end;
end;

procedure TApp.PlainKey(c: Char);
var
  v: TViewer;
  i: Integer;
begin
  v := ses.wins[ses.active];
  case LC(c) of
    'p': begin
      ses.opts.printer := not ses.opts.printer;
      if ses.opts.printer then msg := 'Printer on' else msg := 'Printer off';
    end;
    'w': begin
      ses.opts.wrap := not ses.opts.wrap;
      for i := 0 to High(ses.wins) do begin ses.wins[i].col := 0; ses.wins[i].sub := 0; end;
    end;
    'q': QuitNext;
    'x': quit := qClear;
    '/', '\', '+', '-', '#', '$': StartInput(c);
    ':': StartInput('');
    'f': ToggleFollow;
    'r': StartInput('re ');
    '1': if ses.files.Count = 0 then msg := 'No file list' else OpenInActive(0);
    '7': ses.opts.hibit := 1;
    '8': ses.opts.hibit := 0;
    '*': ses.opts.hibit := 2;
    ' ': v.Down(v.vh, ses.opts);
  end;
end;

procedure TApp.AltKey(c: Char);
var
  v: TViewer;
  nv: TViewer;
  off: Int64;
begin
  v := ses.wins[ses.active];
  case c of
    'a': DoFind(True);
    'b': begin v.markBot := v.botOff; msg := 'Bottom line marked'; end;
    'c': try
           msg := 'Options saved to ' + OptsSave(ses.opts);
         except
           on E: Exception do msg := 'Cannot save options: ' + E.Message;
         end;
    'd': StartInput('copy ');
    'e': msg := 'Changing the number of rows is not supported in this build';
    'f': StartInput('open ');
    'g': shellReq := True;
    'h': v.ToggleHex;
    'i': StartInput('insert ');
    'j': ses.opts.junk := not ses.opts.junk;
    'k': ses.opts.keyAhead := not ses.opts.keyAhead;
    'l': ses.opts.preload := not ses.opts.preload;
    'm': begin
      off := v.CurTopOff;
      v.markTop := off;
      v.bookmark := off;
      msg := 'Top line marked (bookmark set)';
    end;
    'n': begin
      ses.opts.saver := not ses.opts.saver;
      if ses.opts.saver then msg := 'Screen saving on (5 min)' else msg := 'Screen saving off';
    end;
    'o': StartInput('append ');
    'p': PrintMarked;
    'q': begin
           ses.opts.ansi := not ses.opts.ansi;
           if ses.opts.ansi then msg := 'ANSI colour / man overstrike codes interpreted' else msg := 'ANSI codes shown raw';
         end;
    'r': ses.opts.ruler := not ses.opts.ruler;
    's': ses.opts.sharing := not ses.opts.sharing;
    't': ses.opts.tabs := not ses.opts.tabs;
    'u': begin v.markTop := -1; v.markBot := -1; end;
    'v': OpenMenu;
    'w': begin
      if Length(ses.wins) = 1 then begin
        nv := TViewer.Create;
        nv.CopyFrom(ses.wins[0]);
        SetLength(ses.wins, 2);
        ses.wins[1] := nv;
        ses.active := 1;
        msg := 'Two windows: Alt-W switches, Q closes one';
      end else ses.active := 1 - ses.active;
    end;
    'x': quit := qRestore;
    'y': if v.bookmark >= 0 then v.GotoOff(v.bookmark, ses.opts)
         else msg := 'No bookmark set (Alt-M marks the top line)';
    'z': mode := mToggles;
  end;
end;

{ ---------------------------------------------------------------- file menu }

procedure TApp.MenuLoad(const dir: string);
var
  sr: TSearchRec;
  e: TEntry;
  n, i, j: Integer;
  tmp: TEntry;
begin
  menuDir := mfExpand(dir);
  if (Length(menuDir) > 1) and (menuDir[Length(menuDir)] = PathDelim) then
    SetLength(menuDir, Length(menuDir) - 1);
  SetLength(menuEntries, 0);
  if mfFindFirst(IncludeTrailingPathDelimiter(menuDir) + '*', faAnyFile, sr) = 0 then begin
    repeat
      if (sr.Name = '.') or (sr.Name = '..') then Continue;
      e.name := sr.Name;
      e.dir := (sr.Attr and faDirectory) <> 0;
      e.size := sr.Size;
      SetLength(menuEntries, Length(menuEntries) + 1);
      menuEntries[High(menuEntries)] := e;
    until mfFindNext(sr) <> 0;
    mfFindClose(sr);
  end;
  { directories first, then by name }
  n := Length(menuEntries);
  for i := 1 to n - 1 do begin
    tmp := menuEntries[i];
    j := i - 1;
    while (j >= 0) and ((menuEntries[j].dir < tmp.dir) or
          ((menuEntries[j].dir = tmp.dir) and (LowerCase(menuEntries[j].name) > LowerCase(tmp.name)))) do begin
      menuEntries[j + 1] := menuEntries[j];
      Dec(j);
    end;
    menuEntries[j + 1] := tmp;
  end;
  SetLength(menuEntries, n + 1);
  for i := n downto 1 do menuEntries[i] := menuEntries[i - 1];
  menuEntries[0].name := '..';
  menuEntries[0].dir := True;
  menuEntries[0].size := 0;
  menuSel := 0;
  menuScroll := 0;
end;

procedure TApp.OpenMenu;
var
  d: string;
begin
  d := ExtractFilePath(mfExpand(ses.wins[ses.active].path));
  if (ses.wins[ses.active].path = '') or (d = '') then d := mfGetCurrentDir;
  MenuLoad(d);
  mode := mMenu;
end;

procedure TApp.MenuKey(const k: TKey);
var
  n, vis, page, i, idx: Integer;
  e: TEntry;
  c: Char;
  p: string;
begin
  n := Length(menuEntries);
  vis := ScrH - 3;
  if vis > 24 then vis := 24;
  vis := vis - 2;
  if vis < 1 then vis := 1;
  page := vis - 1;
  if page < 1 then page := 1;
  case k.kind of
    kEsc: begin mode := mNormal; Exit; end;
    kF: if k.n = 10 then begin mode := mNormal; Exit; end;
    kAlt: if k.ch = 'v' then begin mode := mNormal; Exit; end;
    kUp: if menuSel > 0 then Dec(menuSel);
    kDown: if menuSel < n - 1 then Inc(menuSel);
    kPgUp: begin menuSel := menuSel - page; if menuSel < 0 then menuSel := 0; end;
    kPgDn: begin menuSel := menuSel + page; if menuSel > n - 1 then menuSel := n - 1; end;
    kHome: menuSel := 0;
    kEnd: menuSel := n - 1;
    kChar: begin
      c := LC(k.ch);
      for i := 1 to n do begin
        idx := (menuSel + i) mod n;
        if (menuEntries[idx].name <> '') and (LowerCase(menuEntries[idx].name)[1] = c) then begin
          menuSel := idx;
          Break;
        end;
      end;
    end;
    kEnter: begin
      e := menuEntries[menuSel];
      if e.dir then begin
        if e.name = '..' then MenuLoad(ExtractFileDir(menuDir))
        else MenuLoad(IncludeTrailingPathDelimiter(menuDir) + e.name);
      end else begin
        p := IncludeTrailingPathDelimiter(menuDir) + e.name;
        mode := mNormal;
        idx := ses.files.IndexOf(p);
        if idx < 0 then idx := ses.files.Add(p);
        OpenInActive(idx);
      end;
      Exit;
    end;
  end;
  if menuSel < menuScroll then menuScroll := menuSel
  else if menuSel >= menuScroll + vis then menuScroll := menuSel + 1 - vis;
end;

{ ---------------------------------------------------------------- actions }

procedure TApp.OpenInActive(idx: Integer);
var
  nv: TViewer;
begin
  RememberPos(ses.active);
  try
    nv := OpenViewer(idx);
    nv.fileIdx := idx;
    ses.wins[ses.active].Free;
    ses.wins[ses.active] := nv;
  except
    on E: Exception do msg := ses.files[idx] + ': ' + E.Message;
  end;
end;

{ Q / Esc: go to the next file in the list, close a split window, or exit. }
procedure TApp.QuitNext;
var
  next: Integer;
  t: TViewer;
begin
  if Length(ses.wins) = 2 then begin
    RememberPos(ses.active);
    ses.wins[ses.active].Free;
    if ses.active = 0 then ses.wins[0] := ses.wins[1];
    SetLength(ses.wins, 1);
    ses.active := 0;
    Exit;
  end;
  next := ses.wins[0].fileIdx + 1;
  while next < ses.files.Count do begin
    try
      t := OpenViewer(next);
      t.Free;
      OpenInActive(next);
      Exit;
    except
      Inc(next);
    end;
  end;
  quit := qClear;
end;

function TApp.OpenViewer(idx: Integer): TViewer;
var
  note: string;
begin
  Result := ses.OpenViewer(idx, note);
  if note <> '' then msg := note;
end;

procedure TApp.RememberPos(w: Integer);
begin
  ses.RememberPos(w);
end;

procedure TApp.Finish;
begin
  ses.SavePersistent;
end;

procedure TApp.Tick(var changed: Boolean);
begin
  ses.Tick(changed);
end;

procedure TApp.NewFind(const text: string; ci: Boolean);
begin
  msg := ses.NewFind(text, ci);
end;

procedure TApp.NewRegex(const pat: string; ci: Boolean);
begin
  msg := ses.NewRegex(pat, ci);
end;

procedure TApp.NewBytes(const arg: string);
var
  s: string;
begin
  s := ses.NewBytes(arg);
  msg := s;
end;

procedure TApp.DoFind(fwd: Boolean);
begin
  msg := ses.DoFind(fwd);
end;

procedure TApp.GotoStr(const s: string);
var
  r: string;
begin
  r := ses.GotoStr(s);
  if r <> '' then msg := r;
end;

procedure TApp.CmdMem(const arg: string);
begin
  msg := ses.CmdMem(arg);
end;

procedure TApp.ToggleFollow;
var
  v: TViewer;
begin
  v := ses.wins[ses.active];
  v.follow := not v.follow;
  if v.follow then v.GoEnd(ses.opts);
  if v.follow then msg := 'Follow on' else msg := 'Follow off';
end;

procedure TApp.CmdOpen(const spec: string; insert: Boolean);
var
  found: TStringList;
  i, cur, at: Integer;
begin
  if spec = '' then begin OpenMenu; Exit; end;
  found := TStringList.Create;
  try
    ExpandSpec(spec, found);
    if found.Count = 0 then begin msg := 'No files match ' + spec; Exit; end;
    cur := ses.wins[ses.active].fileIdx;
    if insert and (ses.files.Count > 0) then at := cur + 1 else at := 0;
    if insert then begin
      for i := 0 to found.Count - 1 do ses.files.Insert(at + i, found[i]);
    end else begin
      ses.files.Clear;
      ses.files.AddStrings(found);
    end;
  finally
    found.Free;
  end;
  OpenInActive(at);
end;

procedure TApp.CmdWrite(const name: string; append: Boolean);
var
  b: TByteArr;
  fs: TFileStream;
begin
  if name = '' then begin msg := 'Give a file name'; Exit; end;
  if not ses.wins[ses.active].Block(b) then begin
    msg := 'Mark a block first: Alt-M (top line) and Alt-B (bottom line)';
    Exit;
  end;
  try
    if append then begin
      if mfFileExists(name) then begin
        fs := mfOpenStream(name, fmOpenReadWrite);
        fs.Seek(0, soEnd);
      end else fs := mfOpenStream(name, fmCreate);
    end else begin
      if mfFileExists(name) then begin
        msg := name + ' exists - use append (Alt-O) or another name';
        Exit;
      end;
      fs := mfOpenStream(name, fmCreate);
    end;
    try
      fs.WriteBuffer(b[0], Length(b));
    finally
      fs.Free;
    end;
    if append then msg := IntToStr(Length(b)) + ' bytes appended to ' + name
    else msg := IntToStr(Length(b)) + ' bytes copied to ' + name;
  except
    on E: Exception do msg := name + ': ' + E.Message;
  end;
end;

procedure TApp.PrintMarked;
var
  b: TByteArr;
  tmp: string;
  fs: TFileStream;
  {$IFDEF WINDOWS}
  f: file;
  {$ENDIF}
begin
  if not ses.opts.printer then begin msg := 'Printer is off - press P to turn it on'; Exit; end;
  if not ses.wins[ses.active].Block(b) then begin
    msg := 'Mark a block first: Alt-M (top line) and Alt-B (bottom line)';
    Exit;
  end;
  try
    {$IFDEF WINDOWS}
    mfAssign(f, 'PRN');
    mfRewrite(f, 1);
    BlockWrite(f, b[0], Length(b));
    CloseFile(f);
    {$ELSE}
    tmp := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'list-print-' + IntToStr(GetProcessID) + '.tmp';
    fs := mfOpenStream(tmp, fmCreate);
    try
      fs.WriteBuffer(b[0], Length(b));
    finally
      fs.Free;
    end;
    fpSystem('lp ' + tmp + ' >/dev/null 2>&1; rm -f ' + tmp);
    {$ENDIF}
    msg := IntToStr(Length(b)) + ' bytes sent to printer';
  except
    on E: Exception do msg := 'Print failed: ' + E.Message;
  end;
end;

{ ---------------------------------------------------------------- command line }

procedure TApp.Exec(const s: string);
var
  t, cmd, arg, rest: string;
  p: Integer;
  n: Int64;
  c: Char;
  v: TViewer;
begin
  t := Trim(s);
  if t = '' then Exit;
  v := ses.wins[ses.active];
  c := t[1];
  rest := Copy(t, 2, MaxInt);
  case c of
    '/': begin NewFind(rest, True); Exit; end;
    '\': begin NewFind(rest, False); Exit; end;
    '#': begin GotoStr(rest); Exit; end;
    '$': begin GotoStr(t); Exit; end;
    '+', '-': begin
      n := StrToInt64Def(Trim(rest), -1);
      if n < 0 then msg := 'Bad number: ' + rest
      else if c = '+' then v.Down(n, ses.opts) else v.Up(n, ses.opts);
      Exit;
    end;
    '0'..'9': begin GotoStr(t); Exit; end;
  end;
  p := Pos(' ', t);
  if p = 0 then begin cmd := LowerCase(t); arg := ''; end
  else begin cmd := LowerCase(Copy(t, 1, p - 1)); arg := Trim(Copy(t, p + 1, MaxInt)); end;
  if (cmd = 'goto') or (cmd = 'go') or (cmd = 'g') or (cmd = 'line') or (cmd = 'skip') then GotoStr(arg)
  else if (cmd = 'find') or (cmd = 'f') then NewFind(arg, True)
  else if (cmd = 'exact') or (cmd = 'fe') then NewFind(arg, False)
  else if (cmd = 're') or (cmd = 'regex') then NewRegex(arg, True)
  else if cmd = 'rex' then NewRegex(arg, False)
  else if (cmd = 'bytes') or (cmd = 'hexfind') or (cmd = 'xfind') then NewBytes(arg)
  else if (cmd = 'follow') or (cmd = 'tail') then ToggleFollow
  else if cmd = 'remember' then begin
    ses.opts.remember := not ses.opts.remember;
    if ses.opts.remember then msg := 'Remember positions on' else msg := 'Remember positions off';
  end
  else if (cmd = 'next') or (cmd = 'findnext') then DoFind(True)
  else if (cmd = 'prev') or (cmd = 'findprev') then DoFind(False)
  else if cmd = 'hex' then v.ToggleHex
  else if cmd = 'text' then begin if v.hex then v.ToggleHex; end
  else if cmd = 'wrap' then PlainKey('w')
  else if cmd = 'tabs' then ses.opts.tabs := not ses.opts.tabs
  else if cmd = 'ruler' then ses.opts.ruler := not ses.opts.ruler
  else if cmd = 'junk' then ses.opts.junk := not ses.opts.junk
  else if cmd = 'ansi' then AltKey('q')
  else if cmd = 'md' then begin
    ses.opts.md := not ses.opts.md;
    if ses.opts.md then msg := 'Markdown shown formatted (.md files)' else msg := 'Markdown shown raw';
  end
  else if cmd = 'mouse' then begin
    ses.opts.mouse := not ses.opts.mouse;
    if ses.opts.mouse then msg := 'Mouse on: wheel scrolls, drag selects and copies (Shift+drag: the terminal''s own selection)' else msg := 'Mouse off: the terminal selects text (on: wheel scrolls, drag selects and copies)';
  end
  else if cmd = 'hibit' then begin
    if arg = '7' then ses.opts.hibit := 1 else if arg = '*' then ses.opts.hibit := 2 else ses.opts.hibit := 0;
  end
  else if (cmd = 'open') or (cmd = 'o') or (cmd = 'get') then CmdOpen(arg, False)
  else if (cmd = 'insert') or (cmd = 'i') then CmdOpen(arg, True)
  else if (cmd = 'files') or (cmd = 'menu') then OpenMenu
  else if cmd = 'nextfile' then QuitNext
  else if cmd = 'firstfile' then PlainKey('1')
  else if (cmd = 'quit') or (cmd = 'q') then QuitNext
  else if (cmd = 'exit') or (cmd = 'x') or (cmd = 'bye') then quit := qClear
  else if cmd = 'copy' then CmdWrite(arg, False)
  else if cmd = 'append' then CmdWrite(arg, True)
  else if cmd = 'print' then PrintMarked
  else if cmd = 'mark' then begin
    if (arg = 'top') or (arg = 't') then AltKey('m')
    else if (arg = 'bottom') or (arg = 'bot') or (arg = 'b') then AltKey('b')
    else AltKey('u');
  end
  else if cmd = 'unmark' then AltKey('u')
  else if (cmd = 'bookmark') or (cmd = 'bm') then AltKey('m')
  else if cmd = 'recall' then AltKey('y')
  else if (cmd = 'windows') or (cmd = 'win') then AltKey('w')
  else if cmd = 'rows' then AltKey('e')
  else if cmd = 'save' then AltKey('c')
  else if (cmd = 'mem') or (cmd = 'maxmem') then CmdMem(arg)
  else if (cmd = 'toggles') or (cmd = 'show') then mode := mToggles
  else if (cmd = 'dos') or (cmd = 'shell') or (cmd = 'sh') then shellReq := True
  else if (cmd = 'help') or (cmd = '?') then begin mode := mHelp; helpPage := 0; end
  else msg := 'Unknown command: ' + cmd + '  (F1 for help)';
end;

end.
