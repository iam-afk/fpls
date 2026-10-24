unit tchain;

{$mode objfpc}{$H+}

interface

uses
  fpcunit, testregistry;

type
  TToolchainTest = class(TTestCase)
  private
    D: string;
    function Put(const Rel: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTurboPascalByTplInBinWithUnits;
    procedure TestTurboPascalByCompilerWithoutTpl;
    procedure TestTheTplItself;
    procedure TestFreePascal;
    procedure TestNeitherAndDefault;
  end;

implementation

uses
  SysUtils, tp7lex, tp7chain, tp7os, tutil;

procedure TToolchainTest.SetUp;
begin
  D := MakeTempDir;
end;

procedure TToolchainTest.TearDown;
begin
  RemoveTree(D);
end;

function TToolchainTest.Put(const Rel: string): string;
begin
  Result := JoinPath(D, Rel);
  WriteText(Result, 'x');
end;

procedure TToolchainTest.TestTurboPascalByTplInBinWithUnits;
var
  T: TToolchain;
  Tpl: string;
begin
  Tpl := Put('tp/bin/Turbo.Tpl');
  Put('tp/units/GRAPH.TPU');
  T := DetectToolchain(JoinPath(D, 'tp') + '/');
  AssertTrue(T.Kind = tcTP7);
  AssertEquals(JoinPath(D, 'tp'), T.Dir);
  AssertEquals(Tpl, T.Tpl);
  AssertEquals(JoinPath(D, 'tp/units') + ' ' + JoinPath(D, 'tp') + ' ' + JoinPath(D, 'tp/units'),
    string.Join(' ', Tp7UnitDirs(T)));
  AssertTrue(ToolchainDialect(T) = dlTP7);
end;

procedure TToolchainTest.TestTurboPascalByCompilerWithoutTpl;
var
  T: TToolchain;
begin
  Put('tp/TPC.EXE');
  T := DetectToolchain(JoinPath(D, 'tp'));
  AssertTrue(T.Kind = tcTP7);
  AssertEquals('', T.Tpl);
  Put('bp/BIN/TURBO.EXE');
  AssertTrue(DetectToolchain(JoinPath(D, 'bp')).Kind = tcTP7);
end;

procedure TToolchainTest.TestTheTplItself;
var
  T: TToolchain;
  Tpl: string;
begin
  Tpl := Put('tp/BIN/TURBO.TPL');
  Put('tp/UNITS/GRAPH.TPU');
  T := DetectToolchain(Tpl);
  AssertTrue(T.Kind = tcTP7);
  AssertEquals('', T.Dir);
  AssertEquals(Tpl, T.Tpl);
  AssertEquals(JoinPath(D, 'tp/UNITS'), string.Join(' ', Tp7UnitDirs(T)));
  AssertTrue(DetectToolchain(Put('tp/BIN/OTHER.TPL')).Kind = tcNone);
end;

procedure TToolchainTest.TestFreePascal;
var
  T: TToolchain;
begin
  Put('fpc/source/rtl/linux/system.pp');
  Put('fpc/units/x86_64-linux/rtl/system.ppu');
  T := DetectToolchain(JoinPath(D, 'fpc'));
  AssertTrue(T.Kind = tcFpc);
  AssertEquals(JoinPath(D, 'fpc'), T.Dir);
  AssertEquals(0, Length(Tp7UnitDirs(T)));
  AssertTrue(ToolchainDialect(T) = dlFpc);
end;

procedure TToolchainTest.TestNeitherAndDefault;
var
  T: TToolchain;
begin
  Put('empty/readme.txt');
  AssertTrue(DetectToolchain(JoinPath(D, 'empty')).Kind = tcNone);
  AssertTrue(DetectToolchain(JoinPath(D, 'missing')).Kind = tcNone);
  AssertTrue(DetectToolchain('').Kind = tcNone);
  T := ToolchainOrDefault(JoinPath(D, 'empty'));
  AssertTrue(T.Kind = tcFpc);
  AssertEquals(DefaultFpcDir, T.Dir);
end;

initialization
  RegisterTest(TToolchainTest);

end.
