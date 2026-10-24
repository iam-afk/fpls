unit tfmtfpc;

{$mode objfpc}{$H+}

interface

uses
  fpcunit, testregistry;

type
  TFpcFormatTest = class(TTestCase)
  published
    procedure TestPortSourcesStayValidAndIdempotent;
    procedure TestUnitLayout;
    procedure TestClassLayout;
    procedure TestStatements;
    procedure TestCase;
    procedure TestTry;
    procedure TestWrapping;
    procedure TestUsesWithConditionals;
    procedure TestTP7StyleIsUnchanged;
  end;

implementation

uses
  SysUtils, tp7lex, tp7parse, tp7fmt, tp7enc, tutil;

const
  Header = 'unit u;'#10#10'{$mode objfpc}{$H+}'#10#10;

function Fmt(const Src: string; Width: Integer = MaxWidth): string;
begin
  Result := FormatSource(Src, DefaultDefines, Width);
end;

function Tokens(const Src: string): string;
var
  All: TTokens;
  T: TToken;
begin
  Result := '';
  All := Lex(Src, DetectDialect(Src));
  for T in All do
    if not (T.Kind in Trivia + [tkEOF]) then
      Result := Result + T.Text + ' ';
  FreeTokens(All);
end;

procedure TFpcFormatTest.TestPortSourcesStayValidAndIdempotent;
var
  Dir, Path, Src, Once: string;
  R: TParseResult;
begin
  for Dir in PortDirs do
    for Path in PasFiles(Dir) do
    begin
      Src := ReadSource(Path);
      Once := Fmt(Src);
      AssertEquals(Path, Tokens(Src), Tokens(Once));
      AssertEquals(Path, Once, Fmt(Once));
      R := Parse(Once);
      try
        AssertTrue(Path, R.Diags = nil);
      finally
        R.Free;
      end;
    end;
end;

procedure TFpcFormatTest.TestUnitLayout;
begin
  AssertEquals(Header + 'interface'#10#10'uses'#10'  SysUtils;'#10#10'function F: Integer;'#10 +
    'procedure P;'#10#10'implementation'#10#10'function F: Integer;'#10'begin'#10'  Result := 1;'#10'end;'#10#10 +
    'procedure P;'#10'begin'#10'end;'#10#10'initialization'#10'  F;'#10#10'finalization'#10'  P;'#10'end.'#10,
    Fmt('unit u;'#10#10'{$mode objfpc}{$H+}'#10#10'interface uses SysUtils; function F: Integer; procedure P;'#10 +
    'implementation function F: Integer; begin Result:=1 end; procedure P; begin end;'#10 +
    'initialization F; finalization P; end.'#10));
end;

procedure TFpcFormatTest.TestClassLayout;
begin
  AssertEquals(Header + 'interface'#10#10'type'#10'  TFoo = class(TBase, IBar)'#10'  strict private'#10 +
    '    FX: array[0..1] of Integer;'#10'  public'#10'    constructor Create; override;'#10 +
    '    class function Make: TFoo; static;'#10'    property X[I: Integer]: Integer read GetX write SetX; default;'#10 +
    '  end;'#10#10'  EFoo = class(Exception);'#10'  TFooClass = class of TFoo;'#10#10'implementation'#10#10'end.'#10,
    Fmt(Header + 'interface type TFoo=class(TBase,IBar) strict private FX:array [0..1] of Integer; public ' +
    'constructor Create;override; class function Make:TFoo;static; property X[I:Integer]:Integer read GetX ' +
    'write SetX;default; end;'#10#10'EFoo=class(Exception); TFooClass=class of TFoo; implementation end.'#10));
end;

procedure TFpcFormatTest.TestStatements;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'var'#10'  S: string;'#10#10 +
    '  procedure Inner;'#10'  begin'#10'  end;'#10#10'begin'#10'  for S in L do'#10'    Inner;'#10 +
    '  with A as TB do'#10'    X += 1;'#10'  raise EFoo.Create(''x'');'#10'end;'#10#10'end.'#10,
    Fmt(Header + 'interface implementation procedure P; var S: string;'#10#10'procedure Inner; begin end;'#10#10 +
    'begin for S in L do Inner; with A as TB do X+=1; raise EFoo.Create(''x'') end; end.'#10));
end;

procedure TFpcFormatTest.TestCase;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10'  case X of'#10 +
    '    1:'#10'      Y := 1;'#10'    2, 3:'#10'      begin'#10'        Y := 2;'#10'      end;'#10'  else'#10 +
    '    Y := 0;'#10'  end;'#10'end;'#10#10'end.'#10,
    Fmt(Header + 'interface implementation procedure P; begin case X of 1: Y:=1; 2,3: begin Y:=2 end else Y:=0 ' +
    'end end; end.'#10));
end;

procedure TFpcFormatTest.TestTry;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10'  try'#10 +
    '    X := 1;'#10'  except'#10'    on E: EFoo do'#10'      Log(E.Message);'#10'    on EBar do'#10'      ;'#10 +
    '  end;'#10'  try'#10'    X := 2;'#10'  finally'#10'    Free;'#10'  end;'#10'end;'#10#10'end.'#10,
    Fmt(Header + 'interface implementation procedure P; begin try X:=1 except on E:EFoo do Log(E.Message); ' +
    'on EBar do; end; try X:=2 finally Free end end; end.'#10));
end;

procedure TFpcFormatTest.TestWrapping;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10 +
    '  if (Alpha = 1) and'#10'    (Beta = 2) then'#10'    S := ''abc'' +'#10'      ''def'';'#10'end;'#10#10'end.'#10,
    Fmt(Header + 'interface implementation procedure P; begin if (Alpha = 1) and (Beta = 2) then ' +
    'S := ''abc'' + ''def'' end; end.'#10, 20));
end;

procedure TFpcFormatTest.TestUsesWithConditionals;
begin
  AssertEquals('program p;'#10#10'{$mode objfpc}'#10#10'uses'#10'{$IFDEF UNIX}'#10'  cthreads,'#10'{$ENDIF}'#10 +
    '  Classes, SysUtils;'#10#10'begin'#10'end.'#10,
    Fmt('program p;'#10#10'{$mode objfpc}'#10#10'uses'#10'{$IFDEF UNIX}'#10'  cthreads,'#10'{$ENDIF}'#10 +
    '  Classes,'#10'  SysUtils;'#10#10'begin'#10'end.'#10));
end;

procedure TFpcFormatTest.TestTP7StyleIsUnchanged;
begin
  AssertEquals('program p;'#10#10'type'#10'  A = array [0..1] of Integer;'#10#10'begin'#10'  case X of'#10 +
    '    1: Y := 1;'#10'  end;'#10'end.'#10, Fmt('program p; type A=array[0..1] of Integer; begin case X of 1: Y:=1 end ' +
    'end.'#10));
end;

initialization
  RegisterTest(TFpcFormatTest);
end.
