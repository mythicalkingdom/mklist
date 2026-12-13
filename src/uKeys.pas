unit uKeys;
{$mode objfpc}{$H+}
{ Keyboard input: the keys of mktui's TuiTerm / TuiKeys (xterm, VT, Linux console and rxvt sequences; Windows 10 console with
  virtual terminal input) as the simple TKey events the viewer uses.  A lone Esc is delivered as Esc after a short wait.  The
  terminal itself is opened by uScreen (ScrOpen). }

interface

type
  TKeyKind = (kNone, kChar, kAlt, kF, kUp, kDown, kLeft, kRight, kPgUp, kPgDn, kHome, kEnd,
              kEnter, kEsc, kBack, kDel, kTab, kCtrl,
              kMouseDown, kMouseDrag, kMouseUp);   { the left button: x, y = the cell, n = 1 or 2 clicks }
  TKey = record
    kind: TKeyKind;
    ch: Char;        { kChar: the character (a single byte of a UTF-8 sequence for non-ASCII);
                       kAlt: the lower-case letter; kCtrl: the lower-case letter }
    n: Integer;      { kF: the function key number; kMouseDown: the number of clicks (2 = a double click) }
    x, y: Integer;   { kMouse...: the screen cell, 0 based }
  end;

procedure KeysInit;
procedure KeysDone;
{ Non-blocking: returns True with the next key if one is ready. }
function KeyRead(out k: TKey): Boolean;
{ True if more input is waiting (it may still be an incomplete sequence). }
function KeyPending: Boolean;
{ Discard all pending input. }
procedure KeysFlush;

implementation

uses TuiKeys, TuiTerm;

var
  la: TTuiKey;          { one event read ahead (KeyPending) }
  haveLa: Boolean;
  bytesQ: string;       { the rest of a UTF-8 character: its bytes are delivered one by one }
  synth: TKey;          { a key repeated: one turn of the mouse wheel is three Up or Down keys }
  synthN: Integer;

procedure KeysInit;
begin
  haveLa := False;
  bytesQ := '';
  synthN := 0;
end;

procedure KeysDone;
begin
end;

function Utf8Of(u: LongWord): string;
begin
  if u < $80 then Result := Chr(u)
  else if u < $800 then Result := Chr($C0 or (u shr 6)) + Chr($80 or (u and $3F))
  else if u < $10000 then Result := Chr($E0 or (u shr 12)) + Chr($80 or ((u shr 6) and $3F)) + Chr($80 or (u and $3F))
  else Result := Chr($F0 or (u shr 18)) + Chr($80 or ((u shr 12) and $3F)) + Chr($80 or ((u shr 6) and $3F)) + Chr($80 or (u and $3F));
end;

function Lower(c: LongWord): Char;
begin
  if (c >= Ord('A')) and (c <= Ord('Z')) then Inc(c, 32);
  Result := Chr(c and $FF);
end;

{ one terminal event as a TKey; False for the events the viewer does not use }
function Convert(const e: TTuiKey; out k: TKey): Boolean;
var
  s: string;
  i: Integer;
begin
  Result := True;
  k.kind := kNone; k.ch := #0; k.n := 0; k.x := 0; k.y := 0;
  case e.Kind of
    kkChar:
      if (e.Mods and kmCtrl) <> 0 then begin
        if (e.Ch < 128) and (Lower(e.Ch) in ['a'..'z']) then begin k.kind := kCtrl; k.ch := Lower(e.Ch); end
        else Result := False;
      end else if (e.Mods and kmAlt) <> 0 then begin
        if e.Ch < 128 then begin k.kind := kAlt; k.ch := Lower(e.Ch); end else Result := False;
      end else if e.Ch < 128 then begin
        k.kind := kChar; k.ch := Chr(e.Ch);
      end else begin
        s := Utf8Of(e.Ch);
        k.kind := kChar; k.ch := s[1];
        bytesQ := Copy(s, 2, Length(s));
      end;
    kkKey:
      case e.Code of
        TuiKeys.kUp: k.kind := kUp;
        TuiKeys.kDown: k.kind := kDown;
        TuiKeys.kLeft: k.kind := kLeft;
        TuiKeys.kRight: k.kind := kRight;
        TuiKeys.kPgUp: k.kind := kPgUp;
        TuiKeys.kPgDn: k.kind := kPgDn;
        TuiKeys.kHome: k.kind := kHome;
        TuiKeys.kEnd: k.kind := kEnd;
        TuiKeys.kDel: k.kind := kDel;
        TuiKeys.kBack: k.kind := kBack;
        TuiKeys.kEnter: k.kind := kEnter;
        TuiKeys.kTab: k.kind := kTab;
        TuiKeys.kEsc: k.kind := kEsc;
        TuiKeys.kF1..TuiKeys.kF12: begin k.kind := kF; k.n := e.Code - TuiKeys.kF1 + 1; end;
      else
        Result := False;
      end;
    kkMouse:
      if (e.Act = maWheelUp) or (e.Act = maWheelDown) then begin
        { the wheel: three lines, a page with Shift or Ctrl }
        if (e.Mods and (kmShift or kmCtrl)) <> 0 then begin
          if e.Act = maWheelUp then k.kind := kPgUp else k.kind := kPgDn;
        end else begin
          if e.Act = maWheelUp then k.kind := kUp else k.kind := kDown;
          synth := k; synthN := 2;
        end;
      end else if e.Btn = 1 then begin
        case e.Act of
          maDown: begin k.kind := kMouseDown; k.n := e.Clicks; end;
          maDrag: k.kind := kMouseDrag;
          maUp: k.kind := kMouseUp;
        else
          Result := False;
        end;
        k.x := e.MX; k.y := e.MY;
      end else Result := False;
    kkPaste: begin
      { pasted text: typed in, without the control characters }
      s := '';
      for i := 1 to Length(e.Text) do if (Byte(e.Text[i]) >= 32) and (Byte(e.Text[i]) <> 127) then s := s + e.Text[i];
      if s = '' then Result := False
      else begin k.kind := kChar; k.ch := s[1]; bytesQ := Copy(s, 2, Length(s)); end;
    end;
  else
    Result := False;
  end;
end;

function KeyRead(out k: TKey): Boolean;
var
  e: TTuiKey;
begin
  k.kind := kNone; k.ch := #0; k.n := 0; k.x := 0; k.y := 0;
  if synthN > 0 then begin
    k := synth; Dec(synthN);
    Exit(True);
  end;
  if bytesQ <> '' then begin
    k.kind := kChar; k.ch := bytesQ[1];
    Delete(bytesQ, 1, 1);
    Exit(True);
  end;
  repeat
    if haveLa then begin e := la; haveLa := False; end
    else if not TuiReadKey(e, 0) then Exit(False);
    if Convert(e, k) then Exit(True);
  until False;
end;

function KeyPending: Boolean;
begin
  if (bytesQ <> '') or haveLa or (synthN > 0) then Exit(True);
  haveLa := TuiReadKey(la, 0);
  Result := haveLa;
end;

procedure KeysFlush;
var
  e: TTuiKey;
begin
  bytesQ := '';
  synthN := 0;
  haveLa := False;
  while TuiReadKey(e, 0) do ;
end;

end.
