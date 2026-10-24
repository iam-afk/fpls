unit tp7chain;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, tp7lex;

type
  TToolchainKind = (tcNone, tcTP7, tcFpc);

  TToolchain = record
    Kind: TToolchainKind;
    Dir, Tpl: string;
  end;

function ListCi(const Dir, Name: string): string;
function FindTpl(const Bases: TStringArray): string;
function DefaultFpcDir: string;
function DetectToolchain(const Path: string): TToolchain;
function ToolchainOrDefault(const Path: string): TToolchain;
function CommandLineToolchain(const Path: string): TToolchain;
function Tp7UnitDirs(const T: TToolchain): TStringArray;
function ReadToolchainSource(const T: TToolchain; const Path: string): string;
function ToolchainDialect(const T: TToolchain): TDialect;

implementation

uses
  tp7enc, tp7os, tp7fpc;

function ListCi(const Dir, Name: string): string;
var
  Names: TStringArray;
  N: string;
begin
  Result := '';
  if not ListDir(Dir, Names) then
    Exit;
  for N in Names do
    if LowerText(N) = LowerText(Name) then
      Exit(JoinPath(Dir, N));
end;

function FindIn(const Base, Name: string): string;
var
  D, P: string;
  K: Integer;
begin
  for K := 0 to 1 do
  begin
    if K = 0 then
      D := Base
    else
      D := ListCi(Base, 'bin');
    if (D <> '') and IsDir(D) then
    begin
      P := ListCi(D, Name);
      if (P <> '') and IsFile(P) then
        Exit(P);
    end;
  end;
  Result := '';
end;

function FindTpl(const Bases: TStringArray): string;
var
  Base: string;
begin
  for Base in Bases do
  begin
    Result := FindIn(Base, 'turbo.tpl');
    if Result <> '' then
      Exit;
  end;
  Result := '';
end;

function IsFpcDir(const D: string): Boolean;
begin
  Result := IsDir(JoinPath(JoinPath(D, 'source'), 'rtl')) and IsDir(JoinPath(D, 'units'));
end;

function DefaultFpcDir: string;
const
  Places: array[0..2] of string = ('/usr/lib/fpc/3.2.2', '/usr/local/lib/fpc/3.2.2', '/usr/lib64/fpc/3.2.2');
var
  D: string;
begin
  for D in Places do
    if IsFpcDir(D) then
      Exit(D);
  Result := '';
end;

function DetectToolchain(const Path: string): TToolchain;
var
  D: string;
begin
  Result.Kind := tcNone;
  Result.Dir := '';
  Result.Tpl := '';
  if Path = '' then
    Exit;
  if IsFile(Path) and (LowerText(BaseName(Path)) = 'turbo.tpl') then
  begin
    Result.Kind := tcTP7;
    Result.Tpl := Path;
    Exit;
  end;
  if not IsDir(Path) then
    Exit;
  D := ExcludeTrailingPathDelimiter(Path);
  if D = '' then
    D := Path;
  if IsFpcDir(D) then
  begin
    Result.Kind := tcFpc;
    Result.Dir := D;
  end
  else if (FindIn(D, 'turbo.tpl') <> '') or (FindIn(D, 'tpc.exe') <> '') or (FindIn(D, 'turbo.exe') <> '') then
  begin
    Result.Kind := tcTP7;
    Result.Dir := D;
    Result.Tpl := FindIn(D, 'turbo.tpl');
  end;
end;

function ToolchainOrDefault(const Path: string): TToolchain;
begin
  Result := DetectToolchain(Path);
  if Result.Kind = tcNone then
  begin
    Result.Kind := tcFpc;
    Result.Dir := DefaultFpcDir;
  end;
end;

function CommandLineToolchain(const Path: string): TToolchain;
begin
  Result := ToolchainOrDefault(Path);
  if (Path <> '') and (DetectToolchain(Path).Kind = tcNone) then
  begin
    WriteLn(StdErr, 'error: ', Path,
      ' is neither Turbo Pascal (TURBO.TPL, TPC.EXE) nor Free Pascal (source/rtl, units)');
    Halt(1);
  end;
end;

function Tp7UnitDirs(const T: TToolchain): TStringArray;
var
  U, TplDir: string;
begin
  Result := nil;
  if T.Kind <> tcTP7 then
    Exit;
  if T.Dir <> '' then
  begin
    U := ListCi(T.Dir, 'units');
    if U <> '' then
      Result := Concat(Result, [U]);
    Result := Concat(Result, [T.Dir]);
  end;
  if T.Tpl <> '' then
  begin
    TplDir := DirName(T.Tpl);
    if LowerText(BaseName(TplDir)) = 'bin' then
    begin
      U := ListCi(DirName(TplDir), 'units');
      if U <> '' then
        Result := Concat(Result, [U]);
    end;
  end;
end;

function ReadToolchainSource(const T: TToolchain; const Path: string): string;
begin
  if T.Kind = tcFpc then
    Result := ReadFpcSource(Path)
  else
    Result := ReadSource(Path);
end;

function ToolchainDialect(const T: TToolchain): TDialect;
begin
  if T.Kind = tcFpc then
    Result := dlFpc
  else
    Result := dlTP7;
end;

end.
