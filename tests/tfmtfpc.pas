unit tfmtfpc;
{$mode objfpc}
{$H+}

interface

uses
  fpcunit, testregistry;

type
  TFpcFormatTest = class(TTestCase)
  published
    procedure TestPortSourcesAreFormatted;
    procedure TestUnitLayout;
    procedure TestClassLayout;
    procedure TestStatements;
    procedure TestCase;
    procedure TestTry;
    procedure TestWrapping;
    procedure TestWrappingAtoms;
    procedure TestManualBreaks;
    procedure TestLineComments;
    procedure TestAsmRegisters;
    procedure TestAsmIndent;
    procedure TestTextAfterEnd;
    procedure TestElseIfAcrossConditional;
    procedure TestUsesWithConditionals;
    procedure TestTP7StyleIsUnchanged;
    procedure TestTP7ManualBreaks;
    procedure TestCaseBranchAfterConditional;
    procedure TestLongConstantWrapsInLinearTime;
  end;

implementation

uses
  SysUtils, fplex, fpparse, fpfmt, fpenc, tutil;

const
  Header = 'unit u;'#10'{$mode objfpc}'#10'{$H+}'#10#10;
  ProgHead = 'program p;'#10'{$mode objfpc}'#10'{$H+}'#10#10;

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

procedure TFpcFormatTest.TestPortSourcesAreFormatted;
var
  Dir, Path, Src: string;
  R: TParseResult;
begin
  for Dir in PortDirs do
    for Path in PasFiles(Dir) do
    begin
      Src := ReadSource(Path);
      AssertEquals(Path, Src, Fmt(Src));
      R := Parse(Src);
      try
        AssertTrue(Path, R.Diags = nil);
      finally
        R.Free;
      end;
    end;
end;

procedure TFpcFormatTest.TestUnitLayout;
begin
  AssertEquals(Header + 'interface'#10#10'uses'#10'  SysUtils;'#10#10'function F: Integer;'#10#10'procedure P;'#10#10
      + 'implementation'#10#10'function F: Integer;'#10'begin'#10'  Result := 1;'#10'end;'#10#10'procedure P;'#10
      + 'begin'#10'end;'#10#10'initialization'#10'  F;'#10#10'finalization'#10'  P;'#10'end.'#10,
      Fmt('unit u;'#10#10'{$mode objfpc}{$H+}'#10#10'interface uses SysUtils; function F: Integer; procedure P;'#10
      + 'implementation function F: Integer; begin Result:=1 end; procedure P; begin end;'#10
      + 'initialization F; finalization P; end.'#10));
end;

procedure TFpcFormatTest.TestClassLayout;
begin
  AssertEquals(Header + 'interface'#10#10'type'#10'  TFoo = class(TBase, IBar)'#10'  strict private'#10
      + '    FX: array [0..1] of Integer;'#10'  public'#10'    constructor Create; override;'#10
      + '    class function Make: TFoo; static;'#10'    property X[I: Integer]: Integer read GetX write SetX; default;'#10
      + '  end;'#10'  EFoo = class(Exception);'#10'  TFooClass = class of TFoo;'#10#10'implementation'#10#10'end.'#10,
      Fmt(Header + 'interface type TFoo=class(TBase,IBar) strict private FX:array[0..1] of Integer; public '
      + 'constructor Create;override; class function Make:TFoo;static; property X[I:Integer]:Integer read GetX '
      + 'write SetX;default; end;'#10#10'EFoo=class(Exception); TFooClass=class of TFoo; implementation end.'#10));
end;

procedure TFpcFormatTest.TestStatements;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'var'#10'  S: string;'#10#10
      + 'procedure Inner;'#10'begin'#10'end;'#10'begin'#10'  for S in L do'#10'    Inner;'#10
      + '  with A as TB do'#10'    X += 1;'#10'  raise EFoo.Create(''x'');'#10'end;'#10#10'end.'#10,
      Fmt(Header + 'interface implementation procedure P; var S: string;'#10#10'procedure Inner; begin end;'#10#10
      + 'begin for S in L do Inner; with A as TB do X+=1; raise EFoo.Create(''x'') end; end.'#10));
end;

procedure TFpcFormatTest.TestCase;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10'  case X of'#10
      + '    1: Y := 1;'#10'    2, 3: begin'#10'      Y := 2;'#10'    end;'#10'    4: Y := 4;'#10'    else Y := 0;'#10
      + '  end;'#10'end;'#10#10'end.'#10,
      Fmt(Header + 'interface implementation procedure P; begin case X of 1:'#10'Y:=1; 2,3: begin Y:=2 end; 4: Y:=4 '
      + 'else Y:=0 end end; end.'#10));
end;

procedure TFpcFormatTest.TestTry;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10'  try'#10
      + '    X := 1;'#10'  except'#10'    on E: EFoo do'#10'      Log(E.Message);'#10'    on EBar do;'#10'  end;'#10
      + '  try'#10'    X := 2;'#10'  finally'#10'    Free;'#10'  end;'#10'end;'#10#10'end.'#10,
      Fmt(Header + 'interface implementation procedure P; begin try X:=1 except on E:EFoo do Log(E.Message); '
      + 'on EBar do; end; try X:=2 finally Free end end; end.'#10));
end;

procedure TFpcFormatTest.TestWrapping;
begin
  AssertEquals(Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10
      + '  if (Alpha = 1)'#10'      and (Beta = 2) then'#10'    S := ''abc'''#10'        + ''def'';'#10'end;'#10#10
      + 'end.'#10, Fmt(Header + 'interface implementation procedure P; begin if (Alpha = 1) and (Beta = 2) then '
      + 'S := ''abc'' + ''def'' end; end.'#10, 20));
end;

procedure TFpcFormatTest.TestWrappingAtoms;
const
  Braces = '{outer {inner} tail, still + protected}';
  Stars = '(*outer (*inner*) tail, still + protected*)';
var
  S: string;
begin
  S := Fmt(ProgHead + 'begin Print(Alpha, ' + Braces + ' Beta, Gamma); Print(Alpha, ' + Stars
      + ' Beta, Gamma); end.'#10, 30);
  AssertTrue(Pos(Braces, S) > 0);
  AssertTrue(Pos(Stars, S) > 0);
  AssertEquals(S, Fmt(S, 30));
  AssertEquals(ProgHead + 'begin'#10'  Print(''Москва'', ''Казань'','#10'      ''Омск'', ''Тула'');'#10'end.'#10,
      Fmt(ProgHead + 'begin Print(''Москва'', ''Казань'', ''Омск'', ''Тула''); end.'#10, 28));
end;

procedure TFpcFormatTest.TestManualBreaks;
const
  Head = Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10;
  Tail = 'end;'#10#10'end.'#10;
begin
  AssertEquals(Head + '  X := F(A,'#10'      B) + G(C);'#10 + Tail,
      Fmt(Head + '  X := F(A,'#10'      B) + G(C);'#10 + Tail));
  AssertEquals(Head + '  X := F([A,'#10'      G([B,'#10'          C]),'#10'      D]);'#10 + Tail,
      Fmt(Head + '  X := F([A,'#10'      G([B,'#10'          C]),'#10'      D]);'#10 + Tail));
  AssertEquals(Head + '  X := F(A, B) + G(C);'#10 + Tail, Fmt(Head + '  X := F(A,'#10'    B) + G(C);'#10 + Tail));
  AssertEquals(Head + '  X := F(A, B) + G(C);'#10 + Tail, Fmt(Head + '  X := F(A,'#10'B) + G(C);'#10 + Tail));
  AssertEquals(Head + '  if (Alpha = 1)'#10'      and (Beta = 2) then'#10'    S := 1;'#10 + Tail,
      Fmt(Head + '  if (Alpha = 1) and (Beta'#10'      = 2) then S := 1;'#10 + Tail, 24));
end;

procedure TFpcFormatTest.TestLineComments;
const
  Head = Header + 'interface'#10#10'implementation'#10#10'procedure P;'#10'begin'#10;
  Tail = 'end;'#10#10'end.'#10;
  Arr = 'const'#10'  A: array [0..2] of string = (''a'', // x'#10'      ''b'', // y'#10'      ''c'');'#10#10;
  Variant = 'type'#10'  TS = record'#10'    case Integer of'#10'      0: ('#10'        A: Integer // count'#10
      + '      );'#10'  end;'#10#10;
begin
  AssertEquals(Head + '  X := F(1, // first'#10'      2);'#10 + Tail,
      Fmt(Head + '  X := F(1, // first'#10'      2);'#10 + Tail));
  AssertEquals(Head + '  X := F(1, // first'#10'      2);'#10 + Tail,
      Fmt(Head + '  X := F(1, // first'#10'2);'#10 + Tail));
  AssertEquals(Head + '  X := F(A // c'#10'      );'#10 + Tail, Fmt(Head + '  X := F(A // c'#10'  );'#10 + Tail));
  AssertEquals(Head + '  B := (X > 0) and // first'#10'      (Y = 1);'#10 + Tail,
      Fmt(Head + '  B := (X > 0) and // first'#10'      (Y = 1);'#10 + Tail));
  AssertEquals(Head + '  X := F(A,'#10'      B); // one, two, three'#10 + Tail,
      Fmt(Head + '  X := F(A, B); // one, two, three'#10 + Tail, 30));
  AssertEquals(Header + 'interface'#10#10 + Arr + 'implementation'#10#10'end.'#10,
      Fmt(Header + 'interface'#10#10 + Arr + 'implementation'#10#10'end.'#10));
  AssertEquals(Header + 'interface'#10#10 + Variant + 'implementation'#10#10'end.'#10,
      Fmt(Header + 'interface'#10#10'type'#10'  TS = record'#10'    case Integer of'#10'      0: ('#10
      + '        A: Integer; // count'#10'      );'#10'  end;'#10#10'implementation'#10#10'end.'#10));
end;

procedure TFpcFormatTest.TestAsmRegisters;
const
  Src = ProgHead + 'begin'#10'  if X then'#10'    asm'#10'      nop'#10
      + '    end [''eax'',''ecx'']'#10'  else'#10'    Y := 1;'#10'end.'#10;
begin
  AssertEquals(StringReplace(Src, '''eax'',''ecx''', '''eax'', ''ecx''', []), Fmt(Src));
end;

procedure TFpcFormatTest.TestAsmIndent;
const
  Notes = '  more }'#10'{$ifdef NEVER}'#10'         mov eax,b'#10'{$endif}'#10;
var
  S: string;
begin
  S := Fmt(ProgHead + 'begin if x then asm // keep'#10'nop'#10'   @loop: dec ax'#10'jnz @loop'#10'{ info'#10
      + Notes + 'end [''eax'',''ecx''] else y:=1; end.'#10);
  AssertEquals(ProgHead + 'begin'#10'  if x then'#10'    asm // keep'#10'      nop'#10'    @loop: dec ax'#10
      + '      jnz @loop'#10'      { info'#10 + Notes + '    end [''eax'', ''ecx'']'#10'  else'#10'    y := 1;'#10
      + 'end.'#10, S);
  AssertEquals(S, Fmt(S));
end;

procedure TFpcFormatTest.TestTextAfterEnd;
begin
  AssertEquals(ProgHead + 'begin'#10'end. // done'#10#10'{ notes }'#10'end.'#10,
      Fmt(ProgHead + 'begin'#10'end. // done'#10#10'{ notes }'#10'end.'#10));
end;

procedure TFpcFormatTest.TestElseIfAcrossConditional;
begin
  AssertEquals(ProgHead + 'begin'#10'  if A then'#10'    B'#10'  else'#10
      + '{$ifdef X}'#10'  C;'#10'{$else}'#10'    if D then'#10'      E;'#10'{$endif}'#10'end.'#10,
      Fmt(ProgHead + 'begin'#10'  if A then B else'#10'  {$ifdef X}'#10
      + '  C;'#10'  {$else}'#10'  if D then E;'#10'  {$endif}'#10'end.'#10));
end;

procedure TFpcFormatTest.TestUsesWithConditionals;
begin
  AssertEquals(ProgHead + 'uses'#10'{$IFDEF UNIX}'#10'  cthreads,'#10'{$ENDIF}'#10
      + '  Classes, SysUtils, Math;'#10#10'begin'#10'end.'#10,
      Fmt(ProgHead + 'uses'#10'{$IFDEF UNIX}'#10'  cthreads,'#10'{$ENDIF}'#10
      + '  Classes,   SysUtils,'#10'  Math;'#10#10'begin'#10'end.'#10));
end;

procedure TFpcFormatTest.TestTP7StyleIsUnchanged;
begin
  AssertEquals('program p;'#10#10'type'#10'  A = array [0..1] of Integer;'#10#10'begin'#10'  case X of'#10
      + '    1: Y := 1;'#10'  end;'#10'end.'#10,
      Fmt('program p; type A=array[0..1] of Integer; begin case X of 1: Y:=1 end ' + 'end.'#10));
end;

procedure TFpcFormatTest.TestTP7ManualBreaks;
const
  Head = 'program p;'#10#10'begin'#10;
begin
  AssertEquals(Head + '  X := F(A,'#10'      B) + G(C);'#10'end.'#10,
      Fmt(Head + '  X := F(A,'#10'      B) + G(C);'#10'end.'#10));
  AssertEquals(Head + '  X := F(A, B) + G(C);'#10'end.'#10, Fmt(Head + '  X := F(A,'#10'    B) + G(C);'#10'end.'#10));
  AssertEquals(Head + '  X := F(A,'#10'      B) + G(C);'#10'end.'#10,
      Fmt(Head + '  X := F(A,'#10'      B) + G(C);'#10'end.'#10, 0));
end;

procedure TFpcFormatTest.TestCaseBranchAfterConditional;
const
  Src = 'program p;'#10#10'begin'#10'  case X of'#10'    1:'#10'{$IFNDEF A}'#10'      F(X);'#10'{$ELSE}'#10
      + '      Y := 2;'#10'{$ENDIF}'#10'    2: Z := 1;'#10'  end;'#10'end.'#10;
begin
  AssertEquals(Src, Fmt(Src));
  AssertEquals(StringReplace(Src, 'program p;'#10#10, ProgHead, []),
      Fmt(StringReplace(Src, 'program p;'#10#10, ProgHead, [])));
end;

procedure TFpcFormatTest.TestLongConstantWrapsInLinearTime;
var
  Src, Out_: string;
  I: Integer;
  Start: QWord;
begin
  Src := Header + 'interface'#10#10'const'#10'  Map: array [0..2999] of TR = (';
  for I := 0 to 2999 do
  begin
    if I > 0 then
      Src := Src + ','#10;
    Src := Src + '  (Code: ' + IntToStr(I) + '; Flag: umfNoInfo; Reserved: 0)';
  end;
  Src := Src + ');'#10#10'implementation'#10#10'end.'#10;
  Start := GetTickCount64;
  Out_ := Fmt(Src);
  AssertTrue('took ' + IntToStr(GetTickCount64 - Start) + ' ms', GetTickCount64 - Start < 5000);
  AssertEquals(Out_, Fmt(Out_));
end;

initialization
  RegisterTest(TFpcFormatTest);
end.
