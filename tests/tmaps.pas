unit tmaps;
{$mode objfpc}
{$H+}

interface

uses
  fpcunit, testregistry;

type
  TStrMapTest = class(TTestCase)
  published
    procedure TestRemoveKeepsOrderAndLookup;
    procedure TestReuseHash;
  end;

implementation

uses
  SysUtils, fpmaps;

procedure TStrMapTest.TestReuseHash;
var
  M: TStrMap;
  H: LongWord;
  I: Integer;
begin
  H := StrHash('value');
  M := TStrMap.Create;
  try
    AssertTrue(M.GetHashed('value', H) = nil);
    M.Put('value', Self);
    for I := 1 to 100 do
      M.Put(IntToStr(I), M);
    AssertTrue(M.GetHashed('value', H) = Self);
    M.Remove('value');
    AssertTrue(M.GetHashed('value', H) = nil);
  finally
    M.Free;
  end;
end;

procedure TStrMapTest.TestRemoveKeepsOrderAndLookup;
var
  M: TStrMap;
  I: Integer;
  Keys: string;
begin
  M := TStrMap.Create;
  try
    for I := 0 to 99 do
      M.Put('k' + IntToStr(I), TObject(PtrUInt(I + 1)));
    for I := 0 to 99 do
      if I mod 3 = 0 then
        M.Remove('k' + IntToStr(I));
    M.Remove('missing');
    AssertEquals(66, M.Count);
    for I := 0 to 99 do
      AssertEquals('k' + IntToStr(I), I mod 3 <> 0, M.Has('k' + IntToStr(I)));
    AssertTrue(M.Get('k5') = TObject(PtrUInt(6)));
    Keys := '';
    for I := 0 to 4 do
      Keys := Keys + M.KeyAt(I) + ' ';
    AssertEquals('k1 k2 k4 k5 k7 ', Keys);
    M.Put('k0', nil);
    AssertEquals('k0', M.KeyAt(M.Count - 1));
  finally
    M.Free;
  end;
end;

initialization
  RegisterTest(TStrMapTest);
end.
