unit tfpc;
{$mode objfpc}
{$H+}

interface

uses
  fpcunit, testregistry, fpinstall;

type
  TFpcInstallTest = class(TTestCase)
  private
    FInst: TFpcInstall;
    function Rel(const Path: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestUnitSources;
    procedure TestIncludes;
    procedure TestDefaultDialect;
    procedure TestUnitsOfThePortParseCleanly;
  end;

implementation

uses
  SysUtils, fplex, fpparse, tparse, tutil;

procedure TFpcInstallTest.SetUp;
begin
  if FpcDir = '' then
    Ignore('no Free Pascal 3.2.2 with sources (FPLS_FPC)');
  FInst := TFpcInstall.Create(FpcDir);
end;

procedure TFpcInstallTest.TearDown;
begin
  FInst.Free;
end;

function TFpcInstallTest.Rel(const Path: string): string;
begin
  Result := Path;
  if Copy(Path, 1, Length(FInst.SourceDir) + 1) = FInst.SourceDir + '/' then
    Result := Copy(Path, Length(FInst.SourceDir) + 2, MaxInt);
end;

procedure TFpcInstallTest.TestUnitSources;
begin
  AssertEquals('rtl/linux/system.pp', Rel(FInst.UnitSource('system')));
  AssertEquals('rtl/unix/sysutils.pp', Rel(FInst.UnitSource('SysUtils')));
  AssertEquals('rtl/objpas/objpas.pp', Rel(FInst.UnitSource('objpas')));
  AssertEquals('packages/fcl-json/src/fpjson.pp', Rel(FInst.UnitSource('fpjson')));
  AssertEquals('packages/rtl-objpas/src/inc/strutils.pp', Rel(FInst.UnitSource('strutils')));
  AssertEquals('packages/fcl-fpcunit/src/consoletestrunner.pas', Rel(FInst.UnitSource('consoletestrunner')));
  AssertEquals('packages/regexpr/src/regexpr.pas', Rel(FInst.UnitSource('regexpr')));
  AssertEquals('', FInst.UnitSource('nosuchunit'));
end;

procedure TFpcInstallTest.TestIncludes;
var
  Path, Text: string;
begin
  AssertEquals('rtl/objpas/sysutils/sysutilh.inc',
      Rel(FInst.IncludeFile('sysutilh.inc', FInst.UnitSource('sysutils'))));
  AssertEquals('rtl/x86_64/math.inc', Rel(FInst.IncludeFile('math.inc', FInst.UnitSource('system'))));
  AssertEquals('rtl/inc/systemh.inc', Rel(FInst.IncludeFile('systemh', FInst.UnitSource('system'))));
  AssertEquals('rtl/linux/x86_64/syscallh.inc', Rel(FInst.IncludeFile('syscallh.inc', FInst.UnitSource('unix'))));
  AssertEquals('', FInst.IncludeFile('nosuchfile.inc', FInst.UnitSource('system')));
  AssertTrue(FInst.Include('%FPCVERSION%', '', Path, Text));
  AssertEquals('''3.2.2''', Text);
  AssertTrue(FInst.Include('%FPCTARGETOS%', '', Path, Text));
  AssertEquals('''linux''', Text);
end;

procedure TFpcInstallTest.TestDefaultDialect;
begin
  AssertTrue(FInst.DefaultDialect(FInst.UnitSource('system')) = dlFpc);
  AssertTrue(FInst.DefaultDialect(FInst.UnitSource('fpjson')) = dlFpc);
  AssertTrue(FInst.DefaultDialect(FInst.UnitSource('dbcoll')) = dlObjFpc);
  AssertTrue(FInst.DefaultDialect('/elsewhere/x.pas') = dlFpc);
end;

procedure TFpcInstallTest.TestUnitsOfThePortParseCleanly;
const
  Units: array [0..21] of string = ('system', 'objpas', 'sysutils', 'classes', 'contnrs', 'fpcunit', 'testregistry',
      'consoletestrunner', 'fpjson', 'jsonparser', 'regexpr', 'baseunix', 'unix', 'unixtype', 'syncobjs', 'math',
      'strutils', 'sha1', 'cthreads', 'rtlconsts', 'typinfo', 'types');
var
  U, Path: string;
  R: TParseResult;
begin
  for U in Units do
  begin
    Path := FInst.UnitSource(U);
    AssertTrue(U, Path <> '');
    R := Parse(ReadFpcSource(Path), [], @FInst.Include, Path, FInst.DefaultDialect(Path));
    try
      AssertTrue(U, R.Dialect <> dlTP7);
      AssertEquals(U, '', Diags(R));
      AssertEquals(U, 0, Count(R, nkError));
    finally
      R.Free;
    end;
  end;
end;

initialization
  RegisterTest(TFpcInstallTest);
end.
