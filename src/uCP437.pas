unit uCP437;
{$mode objfpc}{$H+}
{$POINTERMATH ON}
{ IBM PC code page 437 <-> Unicode.  Cells hold CP437 bytes (and the Unicode character); text that is
  UTF-8 in a file is mapped to CP437 bytes for display (characters outside CP437 show as '?'). }

interface

var
  { code page 437 -> Unicode: 0..127 are the PC's glyphs (smiley, card suits ...); 128..255 come from MKCp437 }
  Cp437Uni: array[0..255] of Word;


{ Decode one UTF-8 sequence from p (avail bytes). Returns its length, or 0 if invalid. }
function Utf8Decode(p: PByte; avail: Int64; out cp: Cardinal): Integer;
{ CP437 byte for a Unicode code point, or -1 if there is none. }
function UniToCp437(cp: Cardinal): Integer;
function IsZeroWidth(cp: Cardinal): Boolean;
{ Number of characters (not bytes) in a UTF-8 string. }
function Utf8Len(const s: string): Integer;

implementation

uses MKCp437, MKFold;

const
  Cp437Low: array[0..127] of Word = (
    $0020, $263A, $263B, $2665, $2666, $2663, $2660, $2022,
    $25D8, $25CB, $25D9, $2642, $2640, $266A, $266B, $263C,
    $25BA, $25C4, $2195, $203C, $00B6, $00A7, $25AC, $21A8,
    $2191, $2193, $2192, $2190, $221F, $2194, $25B2, $25BC,
    $0020, $0021, $0022, $0023, $0024, $0025, $0026, $0027,
    $0028, $0029, $002A, $002B, $002C, $002D, $002E, $002F,
    $0030, $0031, $0032, $0033, $0034, $0035, $0036, $0037,
    $0038, $0039, $003A, $003B, $003C, $003D, $003E, $003F,
    $0040, $0041, $0042, $0043, $0044, $0045, $0046, $0047,
    $0048, $0049, $004A, $004B, $004C, $004D, $004E, $004F,
    $0050, $0051, $0052, $0053, $0054, $0055, $0056, $0057,
    $0058, $0059, $005A, $005B, $005C, $005D, $005E, $005F,
    $0060, $0061, $0062, $0063, $0064, $0065, $0066, $0067,
    $0068, $0069, $006A, $006B, $006C, $006D, $006E, $006F,
    $0070, $0071, $0072, $0073, $0074, $0075, $0076, $0077,
    $0078, $0079, $007A, $007B, $007C, $007D, $007E, $2302
  );

var
  Rev: array[0..65535] of Byte;

function Utf8Decode(p: PByte; avail: Int64; out cp: Cardinal): Integer;
var
  b: Byte;
begin
  Result := 0;
  cp := 0;
  if avail < 1 then Exit;
  b := p[0];
  if b < $80 then begin cp := b; Exit(1); end;
  if (b < $C2) then Exit;
  if b < $E0 then begin
    if (avail < 2) or ((p[1] and $C0) <> $80) then Exit;
    cp := ((b and $1F) shl 6) or (p[1] and $3F);
    Exit(2);
  end;
  if b < $F0 then begin
    if (avail < 3) or ((p[1] and $C0) <> $80) or ((p[2] and $C0) <> $80) then Exit;
    cp := ((b and $0F) shl 12) or ((p[1] and $3F) shl 6) or (p[2] and $3F);
    if (cp < $800) or ((cp >= $D800) and (cp <= $DFFF)) then Exit(0);
    Exit(3);
  end;
  if b < $F5 then begin
    if (avail < 4) or ((p[1] and $C0) <> $80) or ((p[2] and $C0) <> $80) or ((p[3] and $C0) <> $80) then Exit;
    cp := ((b and $07) shl 18) or ((p[1] and $3F) shl 12) or ((p[2] and $3F) shl 6) or (p[3] and $3F);
    if (cp < $10000) or (cp > $10FFFF) then Exit(0);
    Exit(4);
  end;
end;

function UniToCp437(cp: Cardinal): Integer;
var
  f: String;
begin
  Result := -1;
  if cp > 65535 then Exit;
  if Rev[cp] <> 0 then Exit(Rev[cp]);
  { no such character: the nearest one CP437 has (an accented letter as the letter, typographic punctuation
    as ASCII, ...), when that is one character }
  f := FoldChar(LongInt(cp));
  if Length(f) = 1 then Result := Ord(f[1]);
end;

function IsZeroWidth(cp: Cardinal): Boolean;
begin
  Result := ((cp >= $0300) and (cp <= $036F)) or ((cp >= $200B) and (cp <= $200F)) or
            ((cp >= $2060) and (cp <= $2064)) or ((cp >= $FE00) and (cp <= $FE0F)) or (cp = $FEFF);
end;

function Utf8Len(const s: string): Integer;
var
  i, k: Integer;
  cp: Cardinal;
begin
  Result := 0;
  i := 1;
  while i <= Length(s) do begin
    k := Utf8Decode(@s[i], Length(s) - i + 1, cp);
    if k = 0 then k := 1;
    Inc(i, k);
    Inc(Result);
  end;
end;

var
  i: Integer;
  u: String;
  cp: Cardinal;
initialization
  for i := 0 to 127 do Cp437Uni[i] := Cp437Low[i];
  for i := 128 to 255 do begin
    u := Cp437ToUtf8(i);
    if Utf8Decode(@u[1], Length(u), cp) > 0 then Cp437Uni[i] := cp else Cp437Uni[i] := $20;
  end;
  FillChar(Rev, SizeOf(Rev), 0);
  for i := 255 downto 1 do
    if Cp437Uni[i] <> 0 then Rev[Cp437Uni[i]] := i;
  for i := 32 to 126 do Rev[i] := i;
  Rev[$00A0] := 32;
end.
