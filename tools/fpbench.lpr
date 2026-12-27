program fpbench;
{$mode objfpc}
{$H+}

uses
  SysUtils, BaseUnix, Linux, fpchain, fpos, fpparse, fpsema;

const
  Warmup = 5;
  Runs = 51;

type
  TSeries = array [1..Runs] of Int64;
  TWork = record
    Tokens, Refs, Decls, Unresolved: SizeInt;
  end;

function NowNs: Int64;
var
  T: TTimeSpec;
begin
  if clock_gettime(CLOCK_MONOTONIC, @T) <> 0 then
    RaiseLastOSError;
  Result := Int64(T.tv_sec) * 1000000000 + T.tv_nsec;
end;

procedure Report(const Name: string; Values: TSeries);
var
  I, J: Integer;
  V: Int64;
begin
  for I := 2 to Runs do
  begin
    V := Values[I];
    J := I;
    while (J > 1) and (Values[J - 1] > V) do
    begin
      Values[J] := Values[J - 1];
      Dec(J);
    end;
    Values[J] := V;
  end;
  WriteLn(Name:12, Values[1] / 1e6:11:3, Values[(Runs + 1) div 2] / 1e6:11:3, Values[(Runs * 9 + 9) div 10] / 1e6:11:3);
end;

procedure Benchmark(const Path, Src: string; Prov: TProvider);
var
  I: Integer;
  Start, Parsed, Bound, Checked, Done: Int64;
  IncFile: TInclude;
  Parsing, Binding, Cleanup, Total: TSeries;
  Res: TParseResult;
  B: TBinder;
  Work, Expected: TWork;
begin
  for I := 1 - Warmup to Runs do
  begin
    Start := NowNs;
    Res := Parse(Src, DefaultDefines, Prov.IncludeResolver(Path), Path, Prov.DefaultDialect);
    try
      Parsed := NowNs;
      B := TBinder.Create(Res, Prov);
      try
        B.Normalize := True;
        B.Run;
        Bound := NowNs;
        if (Res.Diags <> nil) or (B.MissingUnits <> nil) or (Prov.Errors.Count <> 0)
            or ((Prov.FpcLib <> nil) and (Prov.FpcLib.Errors.Count <> 0)) then
          raise Exception.CreateFmt('Incomplete analysis: %d syntax errors, %d missing units, check toolchain and paths',
              [Length(Res.Diags), Length(B.MissingUnits)]);
        for IncFile in Res.Includes do
          if not IncFile.Resolved then
            raise Exception.Create('Missing include: ' + IncFile.Name);
        Work.Tokens := Length(Res.Tokens);
        Work.Refs := B.Refs.Count;
        Work.Decls := B.Decls.Count;
        Work.Unresolved := Length(B.Unresolved);
        Checked := NowNs;
      finally
        B.Free;
      end;
    finally
      Res.Free;
    end;
    Done := NowNs;
    if I = 1 - Warmup then
      Expected := Work
    else if (Work.Tokens <> Expected.Tokens) or (Work.Refs <> Expected.Refs) or (Work.Decls <> Expected.Decls)
        or (Work.Unresolved <> Expected.Unresolved) then
      raise Exception.Create('Analysis counts changed between runs');
    if I > 0 then
    begin
      Parsing[I] := Parsed - Start;
      Binding[I] := Bound - Parsed;
      Cleanup[I] := Done - Checked;
      Total[I] := Parsing[I] + Binding[I] + Cleanup[I];
    end;
  end;
  WriteLn('tokens=', Work.Tokens, ' refs=', Work.Refs, ' declarations=', Work.Decls, ' unresolved=', Work.Unresolved);
  WriteLn('ms':12, 'min':11, 'median':11, 'p90':11);
  Report('parse', Parsing);
  Report('bind', Binding);
  Report('cleanup', Cleanup);
  Report('total', Total);
end;

procedure Run;
var
  Path, Chain: string;
  T: TToolchain;
  Prov: TProvider;
begin
  if (ParamCount <> 1) and ((ParamCount <> 3) or (ParamStr(2) <> '--toolchain')) then
    raise Exception.Create('usage: fpbench FILE [--toolchain DIR]');
  Path := AbsPath(ParamStr(1));
  if not FileExists(Path) then
    raise Exception.Create('File not found: ' + Path);
  Chain := ParamStr(3);
  T := CommandLineToolchain(Chain);
  if (T.Kind = tcFpc) and (T.Dir = '') then
    raise Exception.Create('Free Pascal installation not found; specify --toolchain DIR');
  WriteLn(Path, ' toolchain=', T.Dir, ' warmup=', Warmup, ' runs=', Runs);
  Prov := TProvider.Create(Concat([DirName(Path)], Tp7UnitDirs(T)), T.Tpl);
  try
    if T.Kind = tcFpc then
      Prov.UseFpc(T.Dir);
    Benchmark(Path, ReadToolchainSource(T, Path), Prov);
  finally
    Prov.Free;
  end;
end;

begin
  DefaultSystemCodePage := CP_UTF8;
  try
    Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.Message);
      ExitCode := 1;
    end;
  end;
end.
