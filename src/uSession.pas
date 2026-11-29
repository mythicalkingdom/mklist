unit uSession;
{$mode objfpc}{$H+}
{ The part of the viewer that has no screen: the open files (one TViewer each), the options, the current search,
  remembered positions and the command history, and the operations on them. The terminal front end (uApp) and
  the GUI front end use it; each shows the status messages these functions return. }

interface

uses SysUtils, Classes, RegExpr, uOpts, uViewer, uSpool;

type
  TSession = class
  public
    opts: TOpts;
    files: TStringList;       { the file list (owned by the caller) }
    spool: TSpool;            { standard input, when it is a pipe }
    forceHex: Boolean;
    wins: array of TViewer;   { the open views: windows in the terminal, tabs in the GUI }
    active: Integer;
    hasFind: Boolean;
    find: TFind;
    positions, history: TStringList;
    constructor Create(AFiles: TStringList; AHex: Boolean; AMem: Int64; ASpool: TSpool);
    { open files[idx] in a new viewer; note is a message to show (e.g. a binary file opened in hex) }
    function OpenViewer(idx: Integer; out note: string): TViewer;
    procedure RememberPos(w: Integer);
    procedure SavePersistent;          { remember where every view is, and save positions and history }
    procedure SetFind(const f: TFind);
    function NewFind(const text: string; ci: Boolean): string;
    function NewRegex(const pat: string; ci: Boolean): string;
    function NewBytes(const arg: string): string;
    function DoFind(fwd: Boolean): string;
    function GotoStr(const s: string): string;
    function CmdMem(const arg: string): string;
    procedure Tick(var changed: Boolean);
  end;

{ Expand a file spec (wildcards and directories) into a sorted list of paths; returns the count. }
function ExpandSpec(const spec: string; files: TStringList): Integer;

implementation

{ DOS-style wildcard match (* and ?), case-insensitive. }
function Wild(const pat, name: string; pi, ni: Integer): Boolean;
begin
  if pi > Length(pat) then Exit(ni > Length(name));
  if pat[pi] = '*' then begin
    Result := False;
    while ni <= Length(name) + 1 do begin
      if Wild(pat, name, pi + 1, ni) then Exit(True);
      Inc(ni);
    end;
    Exit;
  end;
  if ni > Length(name) then Exit(False);
  if (pat[pi] = '?') or (LowerCase(pat[pi]) = LowerCase(name[ni])) then
    Result := Wild(pat, name, pi + 1, ni + 1)
  else
    Result := False;
end;

procedure SortStrings(sl: TStringList);
begin
  sl.CaseSensitive := False;
  sl.Sort;
end;

{ Expand a file spec (wildcards and directories) into a sorted list of paths; returns the count. }
function ExpandSpec(const spec: string; files: TStringList): Integer;
var
  sr: TSearchRec;
  dir, pat, nm: string;
  tmp: TStringList;
  i: Integer;
begin
  tmp := TStringList.Create;
  try
    if (Pos('*', spec) > 0) or (Pos('?', spec) > 0) or DirectoryExists(spec) then begin
      if DirectoryExists(spec) then begin dir := IncludeTrailingPathDelimiter(spec); pat := '*'; end
      else begin dir := ExtractFilePath(spec); pat := ExtractFileName(spec); end;
      if FindFirst(dir + '*', faAnyFile, sr) = 0 then begin
        repeat
          nm := sr.Name;
          if ((sr.Attr and faDirectory) = 0) and Wild(pat, nm, 1, 1) then tmp.Add(dir + nm);
        until FindNext(sr) <> 0;
        FindClose(sr);
      end;
      SortStrings(tmp);
    end else
      tmp.Add(spec);
    for i := 0 to tmp.Count - 1 do files.Add(tmp[i]);
    Result := tmp.Count;
  finally
    tmp.Free;
  end;
end;

function PosKey(const p: string): string;
begin
  Result := ExpandFileName(p);
end;

constructor TSession.Create(AFiles: TStringList; AHex: Boolean; AMem: Int64; ASpool: TSpool);
var
  d: string;
begin
  inherited Create;
  OptsDefault(opts);
  OptsLoad(opts);
  if AMem > 0 then opts.maxMem := AMem;
  files := AFiles;
  spool := ASpool;
  forceHex := AHex;
  active := 0;
  positions := TStringList.Create;
  history := TStringList.Create;
  d := ConfigDir;
  if d <> '' then begin
    d := IncludeTrailingPathDelimiter(d);
    if FileExists(d + 'positions.txt') then try positions.LoadFromFile(d + 'positions.txt'); except end;
    if FileExists(d + 'history.txt') then try history.LoadFromFile(d + 'history.txt'); except end;
  end;
end;

function TSession.OpenViewer(idx: Integer; out note: string): TViewer;
var
  v: TViewer;
  i, p: Integer;
  key: string;
  off: Int64;
begin
  note := '';
  v := TViewer.Create;
  try
    v.OpenFile(files[idx], opts.maxMem);
  except
    v.Free;
    raise;
  end;
  if (spool <> nil) and (spool.path = files[idx]) then begin
    v.MakeStream('(stdin)');
    Exit(v);
  end;
  if opts.remember then begin
    key := PosKey(v.path);
    for i := positions.Count - 1 downto 0 do begin
      p := Pos(#9, positions[i]);
      if (p > 0) and (Copy(positions[i], p + 1, MaxInt) = key) then begin
        off := StrToInt64Def(Copy(positions[i], 1, p - 1), 0);
        if off > 0 then begin
          if off > v.fileLen - 1 then off := v.fileLen - 1;
          if off < 0 then off := 0;
          v.GotoOff(off, opts);
        end;
        Break;
      end;
    end;
  end;
  if v.LooksBinary and not forceHex then begin
    v.ToggleHex;
    note := 'Binary file - hex mode (Alt-H for text)';
  end;
  if forceHex and not v.hex then v.ToggleHex;
  Result := v;
end;

{ Note where the user was in view w so the next session can return there. }
procedure TSession.RememberPos(w: Integer);
var
  v: TViewer;
  key: string;
  i, p: Integer;
begin
  v := wins[w];
  if (not opts.remember) or v.isStream or (v.path = '') then Exit;
  key := PosKey(v.path);
  for i := positions.Count - 1 downto 0 do begin
    p := Pos(#9, positions[i]);
    if (p > 0) and (Copy(positions[i], p + 1, MaxInt) = key) then positions.Delete(i);
  end;
  positions.Add(IntToStr(v.CurTopOff) + #9 + key);
  while positions.Count > 300 do positions.Delete(0);
end;

procedure TSession.SavePersistent;
var
  d: string;
  i: Integer;
  h: TStringList;
begin
  for i := 0 to High(wins) do RememberPos(i);
  d := ConfigDir;
  if d = '' then Exit;
  try
    ForceDirectories(d);
    d := IncludeTrailingPathDelimiter(d);
    positions.SaveToFile(d + 'positions.txt');
    h := TStringList.Create;
    try
      for i := history.Count - 200 to history.Count - 1 do
        if i >= 0 then h.Add(history[i]);
      h.SaveToFile(d + 'history.txt');
    finally
      h.Free;
    end;
  except
  end;
end;

procedure TSession.Tick(var changed: Boolean);
var
  i: Integer;
begin
  for i := 0 to High(wins) do
    if wins[i].Refresh(opts) then changed := True;
end;

{ Install a new search, releasing a previous regex. }
procedure TSession.SetFind(const f: TFind);
var
  i: Integer;
begin
  if hasFind and (find.re <> nil) then find.re.Free;
  find := f;
  hasFind := True;
  for i := 0 to High(wins) do wins[i].lastMatch := -1;
end;

function TSession.NewFind(const text: string; ci: Boolean): string;
begin
  if text <> '' then SetFind(MakeFind(text, ci));
  Result := DoFind(True);
end;

function TSession.NewRegex(const pat: string; ci: Boolean): string;
var
  f: TFind;
begin
  if pat = '' then Exit(DoFind(True));
  try
    f := MakeRegex(pat, ci);
  except
    on E: Exception do Exit('Bad regex: ' + E.Message);
  end;
  SetFind(f);
  Result := DoFind(True);
end;

{ Search for raw bytes given as hex, e.g. "41 42 0D 0A", "0x41,0x42" or "41420d0a". }
function TSession.NewBytes(const arg: string): string;
var
  digits, tok, s: string;
  i, p: Integer;
  bytes: string;
  ok: Boolean;
begin
  digits := '';
  tok := '';
  s := arg + ' ';
  for i := 1 to Length(s) do begin
    if (s[i] = ' ') or (s[i] = ',') or (s[i] = #9) then begin
      if (Length(tok) > 1) and (tok[1] = '0') and ((tok[2] = 'x') or (tok[2] = 'X')) then Delete(tok, 1, 2);
      digits := digits + tok;
      tok := '';
    end else tok := tok + s[i];
  end;
  ok := (digits <> '') and (Length(digits) mod 2 = 0);
  for i := 1 to Length(digits) do
    if not (digits[i] in ['0'..'9', 'a'..'f', 'A'..'F']) then ok := False;
  if not ok then Exit('Give whole hex bytes, e.g. bytes 41 42 0D 0A');
  bytes := '';
  p := 1;
  while p < Length(digits) do begin
    bytes := bytes + Chr(StrToInt('$' + Copy(digits, p, 2)));
    Inc(p, 2);
  end;
  SetFind(MakeFind(bytes, False));
  Result := DoFind(True);
end;

function TSession.DoFind(fwd: Boolean): string;
var
  v: TViewer;
  top, bot, from, start, p: Int64;
  hadLast, wrapped, hit: Boolean;
  mlen: Integer;
begin
  Result := '';
  if not hasFind then Exit('No search text - use / or \ to search');
  v := wins[active];
  v.follow := False;
  top := v.CurTopOff;
  bot := v.botOff;
  if bot < top + 1 then bot := top + 1;
  hadLast := (v.lastMatch >= 0) and (v.lastMatch >= top) and (v.lastMatch < bot);
  if hadLast then from := v.lastMatch else from := top;
  wrapped := False;
  if fwd then begin
    start := from;
    if hadLast then Inc(start);
    hit := v.Search(find, start, True, p, mlen);
    if not hit then begin wrapped := True; hit := v.Search(find, 0, True, p, mlen); end;
  end else begin
    hit := v.Search(find, from, False, p, mlen);
    if not hit then begin wrapped := True; hit := v.Search(find, v.fileLen, False, p, mlen); end;
  end;
  if hit then begin
    v.lastMatch := p;
    v.lastLen := mlen;
    v.Reveal(p, opts);
    if wrapped then Result := '*** Search wrapped ***';
  end else
    Result := '*** Text not found ***';
end;

{ Returns '' when the jump was made, else a message. }
function TSession.GotoStr(const s: string): string;
var
  t, h: string;
  v: TViewer;
  n, off: Int64;
begin
  Result := '';
  v := wins[active];
  v.follow := False;
  t := Trim(s);
  h := '';
  if (t <> '') and (t[1] = '$') then h := Copy(t, 2, MaxInt)
  else if (Length(t) > 2) and (t[1] = '0') and ((t[2] = 'x') or (t[2] = 'X')) then h := Copy(t, 3, MaxInt);
  if h <> '' then begin
    off := StrToInt64Def('$' + h, -1);
    if off < 0 then Exit('Bad offset: ' + t);
    if off > v.fileLen - 1 then off := v.fileLen - 1;
    if off < 0 then off := 0;
    v.GotoOff(off, opts);
  end else begin
    n := StrToInt64Def(t, -1);
    if n < 0 then Exit('Bad line number: ' + t);
    if n > 0 then Dec(n);
    v.GotoLine(n, opts);
  end;
end;

function TSession.CmdMem(const arg: string): string;
var
  n: Int64;
  i: Integer;
begin
  if arg = '' then Exit('Max memory per file: ' + FmtSize(opts.maxMem) + '  (mem SIZE to change, Alt-C saves)');
  if ParseSize(arg, n) then begin
    opts.maxMem := n;
    for i := 0 to High(wins) do wins[i].SetLimit(n);
    Result := 'Max memory per file: ' + FmtSize(opts.maxMem);
  end else
    Result := 'Bad size: ' + arg + ' (try 512K, 1M, 8M)';
end;

end.
