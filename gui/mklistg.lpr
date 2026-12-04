program mklistg;
{$mode objfpc}{$H+}
{$IFDEF MSWINDOWS}{$APPTYPE GUI}{$ENDIF}  { no console window on Windows }
{ mklistg - the graphical mklist (Lazarus / LCL, BGRABitmap) on the mklist viewer core }
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, bgracontrols, uMain;

{$R *.res}

var
  MainForm: TMainForm;

begin
  RequireDerivedFormResource := False;
  Application.Title := 'mklistg';
  Application.Initialize;
  ParseCommandLine(CmdLineGlobal);
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
