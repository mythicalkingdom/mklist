unit uScreen;
{$mode objfpc}{$H+}
{$POINTERMATH ON}
{ The screen of the terminal viewer: mktui's TuiScreen (UTF-8, diffed output). Cells are drawn with a CP437 byte (shown as its
  Unicode glyph) or a Unicode character (ScrPutU); colours are the 16 VGA colours the viewer uses. ScrPuts takes UTF-8. }

interface

uses TuiCell, TuiScreen, TuiTerm, uCP437;

{ the terminal on (raw mode, alternate screen) and off }
function ScrOpen(mouse: Boolean): Boolean;
procedure ScrClose;
{ the mouse reports (the wheel) on or off }
procedure ScrMouse(on: Boolean);
{ the terminal has another size: follow it; True when it changed }
function ScrCheckResize: Boolean;
{ the terminal shows something else (after a shell): the next flush redraws everything }
procedure ScrInvalidate;
procedure ScrSetCursor(x, y: Integer; visible: Boolean);

function ScrW: Integer;
function ScrH: Integer;
procedure ScrClear(fg, bg: Byte);
procedure ScrPut(x, y: Integer; ch: Byte; fg, bg: Byte);
{ a Unicode character: itself when it is one column wide, else the nearest CP437 character (ch) }
procedure ScrPutU(x, y: Integer; u: Cardinal; ch: Byte; fg, bg: Byte);
function ScrPutsN(x, y: Integer; const s: string; maxCols: Integer; fg, bg: Byte): Integer;
function ScrPuts(x, y: Integer; const s: string; fg, bg: Byte): Integer;
procedure ScrFill(x, y, w: Integer; ch: Byte; fg, bg: Byte);
{ put a text on the clipboard of the terminal (the escape sequence OSC 52); False when it is too long and was cut }
function ScrCopy(const text: string): Boolean;
procedure ScrFlush;

implementation

uses base64;

var
  scr: TTuiScreen;
  curX, curY: Integer;
  curOn: Boolean;

function Size(out c, r: Integer): Boolean;
begin
  Result := TuiTermSize(c, r);
  if (not Result) or (c < 1) or (r < 1) then begin c := 80; r := 25; end;
end;

function ScrOpen(mouse: Boolean): Boolean;
var
  c, r: Integer;
begin
  Size(c, r);
  if scr <> nil then scr.Free;
  scr := TTuiScreen.Create(c, r, TuiTermDepth);
  scr.Mouse := mouse;
  Result := scr.Open;
  curOn := False;
end;

procedure ScrClose;
begin
  if scr <> nil then scr.Close;
end;

procedure ScrMouse(on: Boolean);
begin
  if on then TuiKeysOn else TuiKeysOff;
end;

function ScrCheckResize: Boolean;
var
  c, r: Integer;
begin
  Result := False;
  if scr = nil then Exit;
  Size(c, r);
  if (c <> scr.Cols) or (r <> scr.Rows) then begin scr.Resize(c, r); Result := True; end;
end;

procedure ScrInvalidate;
begin
  if scr <> nil then scr.Invalidate;
end;

procedure ScrSetCursor(x, y: Integer; visible: Boolean);
begin
  curX := x; curY := y; curOn := visible;
end;

function ScrW: Integer;
begin
  if scr = nil then Result := 80 else Result := scr.Cols;
end;

function ScrH: Integer;
begin
  if scr = nil then Result := 25 else Result := scr.Rows;
end;

{ VGA colour (bit0 blue, bit1 green, bit2 red, bit3 bright) -> palette index (ANSI order) }
function Col(n: Byte): TTuiColour;
begin
  Result := TuiIndex(((n and 1) shl 2) or (n and 2) or ((n and 4) shr 2) or (n and 8));
end;

procedure ScrClear(fg, bg: Byte);
var
  x, y: Integer;
  f, b: TTuiColour;
begin
  f := Col(fg and 15); b := Col(bg and 7);
  for y := 0 to scr.Rows - 1 do
    for x := 0 to scr.Cols - 1 do scr.Next.Blank(x, y, f, b, 0);
end;

procedure ScrPut(x, y: Integer; ch: Byte; fg, bg: Byte);
begin
  if scr = nil then Exit;
  if (x < 0) or (y < 0) or (x >= scr.Cols) or (y >= scr.Rows) then Exit;
  scr.Next.Put(x, y, Cp437Uni[ch], Col(fg and 15), Col(bg and 7), 0);
end;

procedure ScrPutU(x, y: Integer; u: Cardinal; ch: Byte; fg, bg: Byte);
begin
  if scr = nil then Exit;
  if (x < 0) or (y < 0) or (x >= scr.Cols) or (y >= scr.Rows) then Exit;
  if (u < 32) or (u = $7F) or ((u >= $80) and (u < $A0)) or (TuiCharWidth(u) <> 1) then ScrPut(x, y, ch, fg, bg)
  else scr.Next.Put(x, y, u, Col(fg and 15), Col(bg and 7), 0);
end;

{ Write at most maxCols characters; returns the next x. }
function ScrPutsN(x, y: Integer; const s: string; maxCols: Integer; fg, bg: Byte): Integer;
var
  i, k, cols, m: Integer;
  cp: Cardinal;
  b: Byte;
begin
  i := 1;
  cols := 0;
  while (i <= Length(s)) and (cols < maxCols) do begin
    k := Utf8Decode(@s[i], Length(s) - i + 1, cp);
    if k = 0 then begin
      b := Byte(s[i]);
      k := 1;
      ScrPut(x + cols, y, b, fg, bg);
    end else if cp < 128 then
      ScrPut(x + cols, y, Byte(cp), fg, bg)
    else begin
      m := UniToCp437(cp);
      if m < 0 then b := 63 else b := m;
      ScrPutU(x + cols, y, cp, b, fg, bg);
    end;
    Inc(cols);
    Inc(i, k);
  end;
  Result := x + cols;
end;

function ScrPuts(x, y: Integer; const s: string; fg, bg: Byte): Integer;
begin
  Result := ScrPutsN(x, y, s, MaxInt, fg, bg);
end;

procedure ScrFill(x, y, w: Integer; ch: Byte; fg, bg: Byte);
var
  i: Integer;
begin
  for i := 0 to w - 1 do ScrPut(x + i, y, ch, fg, bg);
end;

function ScrCopy(const text: string): Boolean;
const
  MAXCOPY = 70000;      { terminals take about 100 KB of base64 }
var
  s: string;
begin
  s := text;
  Result := Length(s) <= MAXCOPY;
  if not Result then s := Copy(s, 1, MAXCOPY);
  TuiWrite(#27']52;c;' + EncodeStringBase64(s) + #7);
end;

procedure ScrFlush;
begin
  if scr = nil then Exit;
  scr.SetCursor(curX, curY, curOn);
  scr.Flush;
end;

end.
