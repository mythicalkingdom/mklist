unit uTheme;
{$mode objfpc}{$H+}
{ colours and the screen scale shared by the main window and the dialogs }

interface

uses
  Classes, SysUtils, Graphics, Forms, Math, BGRABitmapTypes;

type
  TTheme = record
    Bg, Panel, Text, Muted, Accent, AccentSoft, Line, Hover: TColor;
    Sel, Find, Code, Warn: TColor;
    Pal: array[0..15] of TColor;      { the 16 text-mode (VGA) colours, tuned for this background }
    SansName, MonoName: String;
  end;

var
  Sc: Double = 1.0;          { screen scale: PixelsPerInch / 96 (HiDPI) }

function S_(N: Integer): Integer;          { a size in 96 dpi pixels, scaled to this screen }
function Pix(C: TColor): TBGRAPixel;
function LightTheme: TTheme;
function DarkTheme: TTheme;

implementation

function S_(N: Integer): Integer;
begin
  Result := Round(N * Sc);
end;

function Pix(C: TColor): TBGRAPixel;
begin
  Result := ColorToBGRA(ColorToRGB(C));
end;

function RGB_(V: Cardinal): TColor;
begin
  Result := RGBToColor((V shr 16) and $FF, (V shr 8) and $FF, V and $FF);
end;

function LightTheme: TTheme;
const
  P: array[0..15] of Cardinal = ($26262B, $2B4FC2, $1E7F2E, $137F8A, $C0392B, $9B3FB0, $8A6100, $6B6B72,
                                 $8B877E, $3B5BC9, $2A9D3C, $1A9AA8, $D9534F, $B04EC8, $A07800, $000000);
var
  I: Integer;
begin
  Result.Bg := RGBToColor($FD, $FC, $F9);
  Result.Panel := RGBToColor($F3, $F1, $EC);
  Result.Text := RGBToColor($26, $26, $2B);
  Result.Muted := RGBToColor($8B, $87, $7E);
  Result.Accent := RGBToColor($3B, $5B, $C9);
  Result.AccentSoft := RGBToColor($E3, $E9, $FB);
  Result.Line := RGBToColor($E4, $E0, $D8);
  Result.Hover := RGBToColor($EA, $E7, $E0);
  Result.Sel := RGBToColor($C9, $D8, $FA);
  Result.Find := RGBToColor($FF, $E8, $8A);
  Result.Code := RGBToColor($EE, $EB, $E3);
  Result.Warn := RGBToColor($B0, $2A, $2A);
  for I := 0 to 15 do Result.Pal[I] := RGB_(P[I]);
  Result.SansName := 'sans';
  Result.MonoName := 'DejaVu Sans Mono';
end;

function DarkTheme: TTheme;
const
  P: array[0..15] of Cardinal = ($3B3B42, $6F8DFF, $5FD068, $4AD0D0, $FF6B6B, $D27BE0, $D9A441, $CFCFCF,
                                 $7A7A82, $8FA8FF, $8CF08F, $7AE8E8, $FF8F8F, $E79CF2, $F0E06A, $FFFFFF);
var
  I: Integer;
begin
  Result.Bg := RGBToColor($1B, $1C, $20);
  Result.Panel := RGBToColor($23, $24, $29);
  Result.Text := RGBToColor($DC, $DA, $D3);
  Result.Muted := RGBToColor($86, $85, $80);
  Result.Accent := RGBToColor($8C, $A8, $FF);
  Result.AccentSoft := RGBToColor($2C, $34, $52);
  Result.Line := RGBToColor($33, $34, $3A);
  Result.Hover := RGBToColor($2C, $2D, $33);
  Result.Sel := RGBToColor($34, $42, $6E);
  Result.Find := RGBToColor($6B, $5A, $10);
  Result.Code := RGBToColor($2A, $2C, $33);
  Result.Warn := RGBToColor($FF, $8A, $80);
  for I := 0 to 15 do Result.Pal[I] := RGB_(P[I]);
  Result.SansName := 'sans';
  Result.MonoName := 'DejaVu Sans Mono';
end;

end.
