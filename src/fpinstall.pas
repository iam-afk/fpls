unit fpinstall;
{$mode objfpc}
{$H+}

interface

uses
  Classes, Contnrs, SysUtils, fpmaps, fplex;

type
  TFpcInstall = class
  private
    FPackages: TStrMap;
    FTrees: TStrMap;
    FArena: TObjectList;
    FCpu, FOs: string;
    function PackageOf(const AUnit: string): string;
    function Tree(const Package: string): TStrMap;
    function Rank(const RelPath: string): Integer;
  public
    Root, Target, Version, SourceDir, UnitsDir: string;
    constructor Create(const ARoot: string; const AVersion: string = '3.2.2'; const ATarget: string = 'x86_64-linux');
    destructor Destroy; override;
    function UnitSource(const AUnit: string): string;
    function IncludeFile(const Name, FromPath: string): string;
    function Include(const Name, FromPath: string; out Path, Text: string): Boolean;
    function PackageOfPath(const Path: string): string;
    function DefaultDialect(const Path: string): TDialect;
    function UnitNames: TStringArray;
  end;

function FpcSourceDir(const Root: string; const Version: string = '3.2.2';
    const Shared: string = '/usr/share/fpcsrc'): string;

function ReadFpcSource(const Path: string): string;

function StrList(const A: array of string): TStringArray;

implementation

uses
  fpenc, fpos;

const
  OsDirs: array [0..45] of string = ('aix', 'amicommon', 'amiga', 'android', 'aros', 'atari', 'beos', 'bsd', 'darwin',
      'dragonfly', 'dummy', 'embedded', 'emx', 'freebsd', 'freertos', 'gba', 'go32v2', 'haiku', 'iphonesim', 'java',
      'linux', 'macos', 'macosx', 'morphos', 'msdos', 'nativent', 'nds', 'netbsd', 'netware', 'netwlibc', 'openbsd',
      'os2', 'os2commn', 'palmos', 'qnx', 'solaris', 'symbian', 'unix', 'wasi', 'watcom', 'wii', 'win', 'win16',
      'win32', 'win64', 'wince');
  CpuDirs: array [0..18] of string = ('aarch64', 'arm', 'avr', 'i386', 'i8086', 'jvm', 'm68k', 'mips', 'mipsel',
      'powerpc', 'powerpc64', 'riscv32', 'riscv64', 'sparc', 'sparc64', 'wasm32', 'x86', 'x86_64', 'xtensa');
  UnixOses: array [0..10] of string = ('aix', 'android', 'beos', 'darwin', 'dragonfly', 'freebsd', 'haiku', 'linux',
      'netbsd', 'openbsd', 'solaris');
  NotHere = 1000;

type
  TPath = class
  public
    Value: string;
    Rank: Integer;
  end;

function StrList(const A: array of string): TStringArray;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(A));
  for I := 0 to High(A) do
    Result[I] := A[I];
end;

function InList(const S: string; const L: array of string): Boolean;
var
  X: string;
begin
  for X in L do
    if X = S then
      Exit(True);
  Result := False;
end;

function ReadFpcSource(const Path: string): string;
var
  Raw: RawByteString;
  Skip: SizeInt;
begin
  Raw := ReadFileBytes(Path);
  Skip := 0;
  if Copy(Raw, 1, 3) = #$EF#$BB#$BF then
    Skip := 3;
  Result := '';
  SetLength(Result, Length(Raw) - Skip);
  if Result <> '' then
    Move(Raw[Skip + 1], Result[1], Length(Result));
end;

function FpcSourceDir(const Root, Version, Shared: string): string;
begin
  Result := JoinPath(Root, 'source');
  if not IsDir(JoinPath(Result, 'rtl')) and IsDir(JoinPath(JoinPath(Shared, Version), 'rtl')) then
    Result := JoinPath(Shared, Version);
end;

constructor TFpcInstall.Create(const ARoot, AVersion, ATarget: string);
var
  P: SizeInt;
begin
  Root := ExcludeTrailingPathDelimiter(ARoot);
  Version := AVersion;
  Target := ATarget;
  SourceDir := FpcSourceDir(Root, Version);
  UnitsDir := JoinPath(JoinPath(Root, 'units'), Target);
  P := Pos('-', Target);
  FCpu := Copy(Target, 1, P - 1);
  FOs := Copy(Target, P + 1, MaxInt);
  FArena := TObjectList.Create(True);
end;

destructor TFpcInstall.Destroy;
begin
  FPackages.Free;
  FTrees.Free;
  FArena.Free;
  inherited;
end;

function TFpcInstall.PackageOf(const AUnit: string): string;
var
  Pkgs, Files: TStringArray;
  Pkg, F, Root_, Ext: string;
  Holder: TPath;
begin
  if FPackages = nil then
  begin
    FPackages := TStrMap.Create;
    if ListDir(UnitsDir, Pkgs) then
      for Pkg in Pkgs do
        if ListDir(JoinPath(UnitsDir, Pkg), Files) then
          for F in Files do
          begin
            SplitExt(F, Root_, Ext);
            if (LowerCase(Ext) = '.ppu') and not FPackages.Has(LowerCase(Root_)) then
            begin
              Holder := TPath.Create;
              Holder.Value := Pkg;
              FArena.Add(Holder);
              FPackages.Put(LowerCase(Root_), Holder);
            end;
          end;
  end;
  Holder := TPath(FPackages.Get(LowerCase(AUnit)));
  if Holder = nil then
    Result := ''
  else
    Result := Holder.Value;
end;

function TFpcInstall.Rank(const RelPath: string): Integer;
var
  Parts: TStringArray;
  Part: string;
  OsRank, CpuRank: Integer;
begin
  Parts := LowerCase(RelPath).Split(['/']);
  OsRank := 2;
  CpuRank := 2;
  for Part in Copy(Parts, 0, Length(Parts) - 1) do
  begin
    if Part = FOs then
      OsRank := 0
    else if (Part = 'unix') and InList(FOs, UnixOses) then
    begin
      if OsRank > 1 then
        OsRank := 1;
    end
    else if InList(Part, OsDirs) then
      Exit(NotHere);
    if Part = FCpu then
      CpuRank := 0
    else if (Part = 'x86') and ((FCpu = 'x86_64') or (FCpu = 'i386')) then
    begin
      if CpuRank > 1 then
        CpuRank := 1;
    end
    else if InList(Part, CpuDirs) then
      Exit(NotHere);
  end;
  Result := OsRank * 3 + CpuRank;
end;

function TFpcInstall.Tree(const Package: string): TStrMap;
var
  Base: string;

procedure Walk(const Dir, Rel: string);
var
  Names: TStringArray;
  Name, Full, RelName: string;
  Old, P: TPath;
  R: Integer;
begin
  if not ListDir(Dir, Names) then
    Exit;
  SortStrings(Names);
  for Name in Names do
  begin
    Full := JoinPath(Dir, Name);
    if Rel = '' then
      RelName := Name
    else
      RelName := Rel + '/' + Name;
    if IsDir(Full) then
    begin
      if not IsLink(Full) then
        Walk(Full, RelName);
      Continue;
    end;
    R := Rank(RelName);
    if R = NotHere then
      Continue;
    R := R * 100 + Length(RelName.Split(['/']));
    Old := TPath(Result.Get(LowerCase(Name)));
    if (Old = nil) or (R < Old.Rank) then
    begin
      P := TPath.Create;
      P.Value := Full;
      P.Rank := R;
      FArena.Add(P);
      Result.Put(LowerCase(Name), P);
    end;
  end;
end;
begin
  if FTrees = nil then
    FTrees := TStrMap.Create;
  Result := TStrMap(FTrees.Get(Package));
  if Result <> nil then
    Exit;
  Result := TStrMap.Create;
  FArena.Add(Result);
  FTrees.Put(Package, Result);
  if Package = 'rtl' then
    Base := JoinPath(SourceDir, 'rtl')
  else
    Base := JoinPath(JoinPath(SourceDir, 'packages'), Package);
  Walk(Base, '');
end;

function TFpcInstall.UnitSource(const AUnit: string): string;
var
  Pkg, Ext: string;
  P, Best: TPath;
begin
  Result := '';
  Pkg := PackageOf(AUnit);
  if Pkg = '' then
    Exit;
  Best := nil;
  for Ext in StrList(['.pp', '.pas', '.p']) do
  begin
    P := TPath(Tree(Pkg).Get(LowerCase(AUnit) + Ext));
    if (P <> nil) and ((Best = nil) or (P.Rank < Best.Rank)) then
      Best := P;
  end;
  if Best <> nil then
    Result := Best.Value;
end;

function TFpcInstall.IncludeFile(const Name, FromPath: string): string;
var
  Clean, Dir, Candidate, Ext, Pkg: string;
  P: TPath;
  Exts: TStringArray;
begin
  Result := '';
  Clean := Name;
  if (Length(Clean) >= 2) and (Clean[1] = '''') and (Clean[Length(Clean)] = '''') then
    Clean := Copy(Clean, 2, Length(Clean) - 2);
  if Clean = '' then
    Exit;
  if ExtOf(Clean) = '' then
    Exts := StrList(['', '.inc', '.pp', '.pas'])
  else
    Exts := StrList(['']);
  Dir := DirName(FromPath);
  for Ext in Exts do
  begin
    Candidate := JoinPath(Dir, Clean + Ext);
    if IsFile(Candidate) then
      Exit(Candidate);
    Candidate := JoinPath(Dir, LowerCase(Clean + Ext));
    if IsFile(Candidate) then
      Exit(Candidate);
  end;
  Pkg := PackageOfPath(FromPath);
  if Pkg = '' then
    Exit;
  for Ext in Exts do
  begin
    P := TPath(Tree(Pkg).Get(LowerCase(BaseName(Clean) + Ext)));
    if P <> nil then
      Exit(P.Value);
  end;
end;

function TFpcInstall.PackageOfPath(const Path: string): string;
var
  Rel: string;
begin
  Result := '';
  if Copy(AbsPath(Path), 1, Length(SourceDir) + 1) <> SourceDir + '/' then
    Exit;
  Rel := Copy(AbsPath(Path), Length(SourceDir) + 2, MaxInt);
  if Copy(Rel, 1, 4) = 'rtl/' then
    Result := 'rtl'
  else if Copy(Rel, 1, 9) = 'packages/' then
    Result := Copy(Rel, 10, Pos('/', Copy(Rel, 10, MaxInt)) - 1);
end;

function TFpcInstall.DefaultDialect(const Path: string): TDialect;
var
  Pkg, Make: string;
begin
  Result := dlFpc;
  Pkg := PackageOfPath(Path);
  if (Pkg = '') or (Pkg = 'rtl') then
    Exit;
  Make := JoinPath(JoinPath(JoinPath(SourceDir, 'packages'), Pkg), 'fpmake.pp');
  if not IsFile(Make) then
    Exit;
  Make := LowerCase(ReadFpcSource(Make));
  if (Pos('options.add(''-s2', Make) > 0) or (Pos('options.add(''-mobjfpc', Make) > 0) then
    Result := dlObjFpc
  else if (Pos('options.add(''-sd', Make) > 0) or (Pos('options.add(''-mdelphi', Make) > 0) then
    Result := dlDelphi;
end;

function TFpcInstall.UnitNames: TStringArray;
var
  I: Integer;
begin
  PackageOf('system');
  Result := nil;
  SetLength(Result, FPackages.Count);
  for I := 0 to FPackages.Count - 1 do
    Result[I] := FPackages.KeyAt(I);
end;

function TFpcInstall.Include(const Name, FromPath: string; out Path, Text: string): Boolean;
var
  Macro: string;
begin
  Path := '';
  Text := '';
  if (Length(Name) > 2) and (Name[1] = '%') and (Name[Length(Name)] = '%') then
  begin
    Macro := UpperCase(Copy(Name, 2, Length(Name) - 2));
    if Macro = 'FPCVERSION' then
      Text := '''' + Version + ''''
    else if Macro = 'FPCTARGET' then
      Text := '''' + FCpu + ''''
    else if Macro = 'FPCTARGETCPU' then
      Text := '''' + FCpu + ''''
    else if Macro = 'FPCTARGETOS' then
      Text := '''' + FOs + ''''
    else if Macro = 'LINE' then
      Text := '0'
    else
      Text := '''''';
    Path := Name;
    Exit(True);
  end;
  Path := IncludeFile(Name, FromPath);
  Result := Path <> '';
  if Result then
    Text := ReadFpcSource(Path);
end;

end.
