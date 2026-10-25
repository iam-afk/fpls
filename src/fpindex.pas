unit fpindex;
{$mode objfpc}
{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, fpmaps;

const
  MaxIndexFiles = 5000;

type
  TDirEntry = record
    Name, Full: string;
    Dir, Link: Boolean;
  end;
  TDirEntries = array of TDirEntry;
  TDirInfo = class
    MTimeNs: Int64;
    Entries: TDirEntries;
  end;
  TPaths = class
    Paths: TStringArray;
  end;
  TPathList = record
    Key: string;
    Paths: TStringArray;
  end;
  TPathLists = array of TPathList;
  TProjectIndex = class
  private
    FDirs: TStrMap;
    FUnits: TStrMap;
    FFiles: TStrMap;
    FSources: TStringArray;
    FChecked: Double;
    FLock: TCriticalSection;
    procedure Rebuild;
    function Ranked(const Paths: TStringArray; const Near: string): TStringArray;
  public
    Roots: TStringArray;
    MaxFiles: Integer;
    Throttle: Double;
    Generation: Integer;
    Truncated: Boolean;
    constructor Create(const ARoots: array of string; AMaxFiles: Integer = MaxIndexFiles; AThrottle: Double = 1.0);
    destructor Destroy; override;
    procedure Invalidate;
    procedure Refresh(Force: Boolean = False);
    function FindUnit(const Name, Ext: string; const Near: string = ''): string;
    function FindUnitAll(const Name, Ext: string; const Near: string = ''): TStringArray;
    function FindFile(const Rel: string; const Near: string = ''): string;
    function UnitNames: TStringArray;
    function Sources: TStringArray;
    function Duplicates: TPathLists;
  end;

function Distance(const Path, Near: string): Integer;

implementation

uses
  fpenc, fpos;

function NormPath(const P: string): string;
begin
  Result := NormCase(AbsPath(P));
end;

procedure FreeValues(M: TStrMap);
var
  I: Integer;
begin
  if M <> nil then
    for I := 0 to M.Count - 1 do
      M.At(I).Free;
  M.Free;
end;

procedure AddPath(M: TStrMap; const Key, Path: string);
var
  L: TPaths;
begin
  L := TPaths(M.Get(Key));
  if L = nil then
  begin
    L := TPaths.Create;
    M.Put(Key, L);
  end;
  SetLength(L.Paths, Length(L.Paths) + 1);
  L.Paths[High(L.Paths)] := Path;
end;

function PathsOf(M: TStrMap; const Key: string): TStringArray;
var
  L: TPaths;
begin
  L := TPaths(M.Get(Key));
  if L = nil then
    Result := nil
  else
    Result := L.Paths;
end;

function CompareLowered(const A, B: string): Integer;
begin
  Result := CompareStr(LowerText(A), LowerText(B));
end;

function SplitSep(const S: string): TStringArray;
begin
  Result := S.Split([DirectorySeparator]);
end;

function Distance(const Path, Near: string): Integer;
var
  A, B: TStringArray;
  I: Integer;
begin
  if Near = '' then
    Exit(0);
  A := SplitSep(NormPath(DirName(Path)));
  B := SplitSep(NormPath(DirName(AbsPath(Near))));
  I := 0;
  while (I < Length(A)) and (I < Length(B)) and (A[I] = B[I]) do
    Inc(I);
  Result := (Length(A) - I) + (Length(B) - I);
end;

constructor TProjectIndex.Create(const ARoots: array of string; AMaxFiles: Integer; AThrottle: Double);
var
  R: string;
begin
  Roots := nil;
  for R in ARoots do
  begin
    SetLength(Roots, Length(Roots) + 1);
    Roots[High(Roots)] := AbsPath(R);
  end;
  MaxFiles := AMaxFiles;
  Throttle := AThrottle;
  FLock := TCriticalSection.Create;
  FDirs := TStrMap.Create;
end;

destructor TProjectIndex.Destroy;
begin
  FreeValues(FDirs);
  FreeValues(FUnits);
  FreeValues(FFiles);
  FLock.Free;
  inherited Destroy;
end;

procedure TProjectIndex.Invalidate;
begin
  FChecked := 0;
end;

procedure TProjectIndex.Refresh(Force: Boolean);
var
  Now: Double;
  Changed, Fresh: Boolean;
  Seen: TStrMap;
  Stack, Names: TStringArray;
  Count, I: Integer;
  D, Key, N: string;
  St: TStamp;
  Info: TDirInfo;
begin
  Now := MonotonicSeconds;
  FLock.Acquire;
  try
    if not Force and (FChecked <> 0) and (Now - FChecked < Throttle) then
      Exit;
    FChecked := Now;
    if FChecked = 0 then
      FChecked := 1e-9;
    Changed := False;
    Seen := TStrMap.Create;
    Count := 0;
    Stack := Copy(Roots);
    Truncated := False;
    while Stack <> nil do
    begin
      D := Stack[High(Stack)];
      SetLength(Stack, Length(Stack) - 1);
      St := Stamp(D);
      if not St.Exists then
        Continue;
      Key := NormPath(D);
      if Seen.Has(Key) then
        Continue;
      Info := TDirInfo(FDirs.Get(Key));
      Fresh := Info = nil;
      if Fresh then
        Info := TDirInfo.Create;
      Seen.Put(Key, Info);
      if Fresh or (Info.MTimeNs <> St.MTimeNs) then
      begin
        if not ListDir(D, Names) then
          Names := nil;
        SortStrings(Names);
        Info.MTimeNs := St.MTimeNs;
        Info.Entries := nil;
        SetLength(Info.Entries, Length(Names));
        for I := 0 to High(Names) do
          with Info.Entries[I] do
          begin
            Name := Names[I];
            Full := JoinPath(D, Names[I]);
            Dir := IsDir(Full);
            Link := Dir and IsLink(Full);
          end;
        Changed := True;
      end;
      for I := 0 to High(Info.Entries) do
      begin
        N := Info.Entries[I].Name;
        if (Copy(N, 1, 1) = '.') or (N = 'node_modules') or (N = '__pycache__') then
          Continue;
        if Info.Entries[I].Dir then
        begin
          if not Info.Entries[I].Link then
          begin
            SetLength(Stack, Length(Stack) + 1);
            Stack[High(Stack)] := Info.Entries[I].Full;
          end;
          Continue;
        end;
        Inc(Count);
        if Count > MaxFiles then
        begin
          Truncated := True;
          Stack := nil;
          Break;
        end;
      end;
    end;
    for I := 0 to FDirs.Count - 1 do
      if not Seen.Has(FDirs.KeyAt(I)) then
      begin
        FDirs.At(I).Free;
        Changed := True;
      end;
    FDirs.Free;
    FDirs := Seen;
    if Changed or (FUnits = nil) then
    begin
      Rebuild;
      Inc(Generation);
    end;
  finally
    FLock.Release;
  end;
end;

procedure TProjectIndex.Rebuild;
var
  Keys: TStringArray;
  Key, Root, Ext, T: string;
  K, I, J: Integer;
  E: TDirEntry;
  L: TPaths;

function Before(const A, B: string): Boolean;
var
  XA, XB: Boolean;
begin
  XA := LowerText(ExtOf(A)) <> '.pas';
  XB := LowerText(ExtOf(B)) <> '.pas';
  if XA <> XB then
    Exit(not XA);
  Result := CompareStr(LowerText(A), LowerText(B)) < 0;
end;
begin
  FreeValues(FUnits);
  FreeValues(FFiles);
  FUnits := TStrMap.Create;
  FFiles := TStrMap.Create;
  FSources := nil;
  Keys := nil;
  SetLength(Keys, FDirs.Count);
  for K := 0 to FDirs.Count - 1 do
    Keys[K] := FDirs.KeyAt(K);
  SortStrings(Keys);
  for Key in Keys do
    for E in TDirInfo(FDirs.Get(Key)).Entries do
    begin
      if Copy(E.Name, 1, 1) = '.' then
        Continue;
      SplitExt(E.Name, Root, Ext);
      Ext := LowerText(Ext);
      if ((Ext = '.pas') or (Ext = '.tpu')) and IsFile(E.Full) then
        AddPath(FUnits, LowerText(Root), E.Full);
      if (Ext = '.pas') and IsFile(E.Full) then
      begin
        SetLength(FSources, Length(FSources) + 1);
        FSources[High(FSources)] := E.Full;
      end;
      if (Ext = '.inc') or (Ext = '.pas') then
        AddPath(FFiles, LowerText(E.Name), E.Full);
    end;
  for K := 0 to FUnits.Count - 1 do
  begin
    L := TPaths(FUnits.At(K));
    for I := 1 to High(L.Paths) do
    begin
      T := L.Paths[I];
      J := I - 1;
      while (J >= 0) and Before(T, L.Paths[J]) do
      begin
        L.Paths[J + 1] := L.Paths[J];
        Dec(J);
      end;
      L.Paths[J + 1] := T;
    end;
  end;
end;

function TProjectIndex.Ranked(const Paths: TStringArray; const Near: string): TStringArray;
var
  Dist: array of Integer;
  I, J, TD: Integer;
  T: string;

function Before(DA: Integer; const A: string; DB: Integer; const B: string): Boolean;
var
  XA, XB: Boolean;
begin
  if DA <> DB then
    Exit(DA < DB);
  XA := LowerText(ExtOf(A)) <> '.pas';
  XB := LowerText(ExtOf(B)) <> '.pas';
  if XA <> XB then
    Exit(not XA);
  Result := CompareStr(LowerText(A), LowerText(B)) < 0;
end;
begin
  Result := Copy(Paths);
  Dist := nil;
  SetLength(Dist, Length(Result));
  for I := 0 to High(Result) do
    Dist[I] := Distance(Result[I], Near);
  for I := 1 to High(Result) do
  begin
    T := Result[I];
    TD := Dist[I];
    J := I - 1;
    while (J >= 0) and Before(TD, T, Dist[J], Result[J]) do
    begin
      Result[J + 1] := Result[J];
      Dist[J + 1] := Dist[J];
      Dec(J);
    end;
    Result[J + 1] := T;
    Dist[J + 1] := TD;
  end;
end;

function EndsWithText(const S, Suffix: string): Boolean;
begin
  Result := (Length(S) >= Length(Suffix)) and (Copy(S, Length(S) - Length(Suffix) + 1, MaxInt) = Suffix);
end;

function TProjectIndex.FindUnit(const Name, Ext: string; const Near: string): string;
var
  All: TStringArray;
begin
  All := FindUnitAll(Name, Ext, Near);
  if All = nil then
    Result := ''
  else
    Result := All[0];
end;

function TProjectIndex.FindUnitAll(const Name, Ext: string; const Near: string): TStringArray;
var
  P: string;
  Hits: TStringArray;
begin
  Refresh;
  Hits := nil;
  for P in PathsOf(FUnits, LowerText(Name)) do
    if EndsWithText(LowerText(P), Ext) then
    begin
      SetLength(Hits, Length(Hits) + 1);
      Hits[High(Hits)] := P;
    end;
  Result := Ranked(Hits, Near);
end;

function TProjectIndex.FindFile(const Rel: string; const Near: string): string;
var
  Slashed, Base, Tail, P: string;
  Parts: TStringArray;
begin
  Refresh;
  Slashed := StringReplace(Rel, '\', '/', [rfReplaceAll]);
  Parts := Slashed.Split(['/']);
  Base := LowerText(Parts[High(Parts)]);
  Tail := LowerText(Slashed);
  for P in Ranked(PathsOf(FFiles, Base), Near) do
    if EndsWithText(LowerText(StringReplace(P, '\', '/', [rfReplaceAll])), Tail) then
      Exit(P);
  Result := '';
end;

function TProjectIndex.UnitNames: TStringArray;
var
  Root, Ext: string;
  I: Integer;
begin
  Refresh;
  Result := nil;
  SetLength(Result, FUnits.Count);
  for I := 0 to FUnits.Count - 1 do
  begin
    SplitExt(BaseName(TPaths(FUnits.At(I)).Paths[0]), Root, Ext);
    Result[I] := Root;
  end;
  SortStrings(Result, @CompareLowered);
end;

function TProjectIndex.Sources: TStringArray;
begin
  Refresh;
  Result := Copy(FSources);
end;

procedure AddDuplicates(var L: TPathLists; const Key: string; const Paths: TStringArray);
var
  P: string;
begin
  if (L = nil) or (L[High(L)].Key <> Key) then
  begin
    SetLength(L, Length(L) + 1);
    L[High(L)].Key := Key;
  end;
  for P in Paths do
  begin
    SetLength(L[High(L)].Paths, Length(L[High(L)].Paths) + 1);
    L[High(L)].Paths[High(L[High(L)].Paths)] := P;
  end;
end;

function TProjectIndex.Duplicates: TPathLists;
const
  Exts: array [0..1] of string = ('.pas', '.tpu');
var
  I: Integer;
  P, Ext: string;
  Same: TStringArray;
begin
  Refresh;
  Result := nil;
  for I := 0 to FUnits.Count - 1 do
    for Ext in Exts do
    begin
      Same := nil;
      for P in TPaths(FUnits.At(I)).Paths do
        if EndsWithText(LowerText(P), Ext) then
        begin
          SetLength(Same, Length(Same) + 1);
          Same[High(Same)] := P;
        end;
      if Length(Same) > 1 then
        AddDuplicates(Result, FUnits.KeyAt(I), Same);
    end;
end;

end.
