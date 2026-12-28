unit tlex;
{$mode objfpc}
{$H+}

interface

uses
  fpcunit, testregistry;

type
  TLexerTest = class(TTestCase)
  published
    procedure TestRoundtripSamples;
    procedure TestRoundtripRandomGarbage;
    procedure TestCommentsDoNotNestAndDoNotMix;
    procedure TestNoSlashSlashComments;
    procedure TestDirectives;
    procedure TestNumbers;
    procedure TestStrings;
    procedure TestSymbols;
    procedure TestLowerText;
    procedure TestSingleCharTokensAreIndependent;
    procedure TestKeywordsCaseInsensitiveAndDirectivesAreIdents;
    procedure TestAsmLabels;
    procedure TestErrorsAreTokens;
    procedure TestNewlinesAndPositions;
    procedure TestCtrlZ;
    procedure TestObjFpcRoundtripPortSources;
    procedure TestObjFpcRoundtripRandomGarbage;
    procedure TestObjFpcKeywords;
    procedure TestObjFpcComments;
    procedure TestObjFpcNumbersAndEscapedNames;
    procedure TestObjFpcSymbols;
    procedure TestDetectDialect;
    procedure TestFpcAndDelphiModes;
  end;

implementation

uses
  SysUtils, fpenc, fplex, tutil;

function Describe(const Src: string; SignificantOnly, WithText: Boolean; Dialect: TDialect = dlTP7): string;
var
  All: TTokens;
  T: TToken;
begin
  Result := '';
  All := Lex(Src, Dialect);
  for T in All do
  begin
    if SignificantOnly and (T.Kind in Trivia + [tkEOF]) then
      Continue;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + TokenKindNames[T.Kind];
    if WithText then
      Result := Result + '(' + T.Text + ')';
  end;
  FreeTokens(All);
end;

function Kinds(const Src: string): string;
begin
  Result := Describe(Src, True, True);
end;

function FpcKinds(const Src: string): string;
begin
  Result := Describe(Src, True, True, dlObjFpc);
end;

function FpcKindsOnly(const Src: string): string;
begin
  Result := Describe(Src, False, False, dlObjFpc);
end;

function KindsOnly(const Src: string): string;
begin
  Result := Describe(Src, False, False);
end;

function SignificantKinds(const Src: string): string;
begin
  Result := Describe(Src, True, False);
end;

procedure TLexerTest.TestRoundtripSamples;
var
  Dir, Path, Src: string;
  Tokens: TTokens;
  T: TToken;
  Count: Integer;
begin
  Count := 0;
  for Dir in SampleDirs do
    for Path in PasFiles(Dir) do
    begin
      Inc(Count);
      Src := ReadSource(Path);
      Tokens := Lex(Src);
      AssertEquals(Path, Src, JoinText(Tokens));
      for T in Tokens do
        AssertFalse(Path + ' ' + T.Text, T.Kind = tkError);
      FreeTokens(Tokens);
    end;
  AssertTrue(Count > 0);
end;

procedure TLexerTest.TestRoundtripRandomGarbage;
const
  Alphabet: array [0..40] of string = ('{', '}', '(', ')', '*', '''', '#', '$', '@', '.', ':', ';', ',', '^', '<', '>',
      '=', '+', '-', '/', ' ', #9, #13, #10, #26, 'a', 'Z', '0', '9', '_', '"', '!', '?', '\', '%', '&', '~', '`', '|',
      'ё', 'Ж');
var
  K, J: Integer;
  S: string;
begin
  RandSeed := 7;
  for K := 1 to 3000 do
  begin
    S := '';
    for J := 1 to Random(41) do
      S := S + Alphabet[Random(Length(Alphabet))];
    AssertTrue(S, RoundtripOk(S));
  end;
end;

procedure TLexerTest.TestCommentsDoNotNestAndDoNotMix;
begin
  AssertEquals('COMMENT WS IDENT EOF', KindsOnly('{ { } x'));
  AssertEquals('IDENT(x)', Kinds('{ (* } x'));
  AssertEquals('IDENT(x)', Kinds('(* { *) x'));
  AssertEquals('IDENT(x)', Kinds('(* } *) x'));
end;

procedure TLexerTest.TestNoSlashSlashComments;
begin
  AssertEquals('IDENT(a) SYM(/) SYM(/) IDENT(b)', Kinds('a // b'));
end;

procedure TLexerTest.TestDirectives;
begin
  AssertEquals('DIRECTIVE DIRECTIVE COMMENT EOF', KindsOnly('{$IFDEF X}(*$I+*){ $notdirective}'));
  AssertEquals('DIRECTIVE EOF', KindsOnly('{$A+,B-,D+,E-}'));
end;

procedure TLexerTest.TestNumbers;
begin
  AssertEquals('INT(1) SYM(..) INT(10)', Kinds('1..10'));
  AssertEquals('REAL(1.5)', Kinds('1.5'));
  AssertEquals('REAL(1.5e-3) REAL(2E+4) REAL(3e2)', Kinds('1.5e-3 2E+4 3e2'));
  AssertEquals('HEX($FF) HEX($0d)', Kinds('$FF $0d'));
  AssertEquals('IDENT(a) SYM([) INT(1) SYM(]) SYM(.) IDENT(x)', Kinds('a[1].x'));
end;

procedure TLexerTest.TestStrings;
begin
  AssertEquals('STRING(''it''''s'')', Kinds('''it''''s'''));
  AssertEquals('STRING('''')', Kinds(''''''));
  AssertEquals('CHARCODE(#39)', Kinds('#39'));
  AssertEquals('STRING(''a'') CHARCODE(#13) CHARCODE(#10) STRING(''b'') CHARCODE(#$41)', Kinds('''a''#13#10''b''#$41'));
  AssertEquals('STRING(''ПРОГРАММА'')', Kinds('''ПРОГРАММА'''));
  AssertEquals('IDENT WS SYM WS ERROR', Copy(KindsOnly('x := ''abc'#10'z'), 1, 21));
end;

procedure TLexerTest.TestSymbols;
begin
  AssertEquals('SYM(:=) SYM(<=) SYM(>=) SYM(<>) SYM(..) SYM(^) SYM(@) SYM((.) SYM(.)) SYM(:) SYM(;)',
      Kinds(':= <= >= <> .. ^ @ (. .) : ;'));
  AssertEquals('IDENT(a) SYM(:=) IDENT(b)', Kinds('a:=b'));
  AssertEquals('SYM(() IDENT(a) SYM())', Kinds('(a)'));
  AssertEquals('ERROR((*))', Kinds('(*)'));
end;

procedure TLexerTest.TestLowerText;
var
  S, Lower: string;
begin
  AssertEquals('', LowerText(''));
  AssertEquals('az_42'#0'xy', LowerText('Az_42'#0'XY'));
  AssertEquals('abc_ёжя', LowerText('ABC_ЁЖЯ'));
  AssertEquals('яname', LowerText('яName'));
  S := 'lower';
  Lower := LowerText(S);
  Lower[1] := 'L';
  AssertEquals('lower', S);
end;

procedure TLexerTest.TestSingleCharTokensAreIndependent;
var
  Tokens: TTokens;
begin
  Tokens := Lex('x+x');
  try
    Tokens[0].Text[1] := 'X';
    AssertEquals('x', Tokens[2].Text);
    AssertEquals(3, Tokens[2].Col);
  finally
    FreeTokens(Tokens);
  end;
end;

procedure TLexerTest.TestKeywordsCaseInsensitiveAndDirectivesAreIdents;
begin
  AssertEquals('KW KW KW KW KW', SignificantKinds('BEGIN Begin end String STRING'));
  AssertEquals('IDENT IDENT IDENT IDENT IDENT IDENT IDENT',
      SignificantKinds('far near forward external absolute virtual interrupt'));
  AssertEquals('IDENT(Nextchar)', Kinds('Nextchar'));
end;

procedure TLexerTest.TestAsmLabels;
begin
  AssertEquals('ASMLABEL(@@loop) SYM(:) IDENT(jmp) ASMLABEL(@@loop)', Kinds('@@loop: jmp @@loop'));
  AssertEquals('SYM(@) IDENT(x)', Kinds('@x'));
end;

procedure TLexerTest.TestErrorsAreTokens;
begin
  AssertEquals('IDENT ERROR IDENT ERROR IDENT', SignificantKinds('a " b ! c'));
  AssertEquals('ERROR({never closed)', Kinds('{never closed'));
  AssertEquals('ERROR($)', Kinds('$'));
end;

procedure TLexerTest.TestNewlinesAndPositions;
const
  Src = 'a'#13#10'b'#13'c'#10'd {x'#10'y} e';
var
  Tokens: TTokens;
  T: TToken;
  Positions: string;
begin
  Tokens := Lex(Src);
  Positions := '';
  for T in Tokens do
    if T.Kind = tkIdent then
      Positions := Positions + Format('%s%d:%d ', [T.Text, T.Line, T.Col]);
  AssertEquals('a1:1 b2:1 c3:1 d4:1 e5:4 ', Positions);
  AssertEquals(5, Tokens[High(Tokens)].Line);
  FreeTokens(Tokens);
end;

procedure TLexerTest.TestCtrlZ;
begin
  AssertEquals('KW SYM NL CTRLZ EOF', KindsOnly('end.'#13#10#26));
  AssertEquals('IDENT ERROR IDENT EOF', KindsOnly('a'#26'b'));
end;

procedure TLexerTest.TestObjFpcRoundtripPortSources;
var
  Dir, Path, Src: string;
  Tokens: TTokens;
  T: TToken;
  Count: Integer;
begin
  Count := 0;
  for Dir in PortDirs do
    for Path in PasFiles(Dir) do
    begin
      Inc(Count);
      Src := ReadSource(Path);
      AssertTrue(Path, DetectDialect(Src) = dlObjFpc);
      Tokens := Lex(Src, dlObjFpc);
      AssertEquals(Path, Src, JoinText(Tokens));
      for T in Tokens do
        AssertFalse(Path + ' ' + T.Text, T.Kind = tkError);
      FreeTokens(Tokens);
    end;
  AssertTrue(Count > 20);
end;

procedure TLexerTest.TestObjFpcRoundtripRandomGarbage;
const
  Alphabet: array [0..44] of string = ('{', '}', '(', ')', '*', '''', '#', '$', '@', '.', ':', ';', ',', '^', '<', '>',
      '=', '+', '-', '/', ' ', #9, #13, #10, #26, 'a', 'Z', '0', '9', '_', '"', '!', '?', '\', '%', '&', '~', '`', '|',
      'ё', 'Ж', '1', '7', '//', '(*');
var
  K, J: Integer;
  S: string;
begin
  RandSeed := 7;
  for K := 1 to 3000 do
  begin
    S := '';
    for J := 1 to Random(41) do
      S := S + Alphabet[Random(Length(Alphabet))];
    AssertTrue(S, RoundtripOk(S, dlObjFpc));
  end;
end;

procedure TLexerTest.TestObjFpcKeywords;
begin
  AssertEquals('KW(class) KW(try) KW(Except) KW(otherwise) KW(operator) KW(property) KW(is) KW(as)',
      FpcKinds('class try Except otherwise operator property is as'));
  AssertEquals('IDENT IDENT IDENT IDENT IDENT IDENT IDENT IDENT',
      SignificantKinds('class try except otherwise operator property is as'));
  AssertEquals('IDENT(inline) IDENT(absolute) IDENT(Self) IDENT(Result) IDENT(out) IDENT(on) IDENT(exit)',
      FpcKinds('inline absolute Self Result out on exit'));
  AssertEquals('KW(inline)', Kinds('inline'));
end;

procedure TLexerTest.TestObjFpcComments;
begin
  AssertEquals('IDENT WS COMMENT NL IDENT EOF', FpcKindsOnly('a // b { c'#10'd'));
  AssertEquals('COMMENT WS IDENT EOF', FpcKindsOnly('{ { } } x'));
  AssertEquals('COMMENT WS IDENT EOF', FpcKindsOnly('(* (* *) *) x'));
  AssertEquals('IDENT(x)', FpcKinds('{ (* } x'));
  AssertEquals('IDENT(x)', FpcKinds('(* { *) x'));
  AssertEquals('ERROR({ { })', FpcKinds('{ { }'));
  AssertEquals('DIRECTIVE EOF', FpcKindsOnly('{$IFDEF X {c} }'));
  AssertEquals('COMMENT EOF', FpcKindsOnly('//$mode'));
end;

procedure TLexerTest.TestObjFpcNumbersAndEscapedNames;
begin
  AssertEquals('BIN(%1010) OCT(&17) HEX($FF) INT(10)', FpcKinds('%1010 &17 $FF 10'));
  AssertEquals('IDENT(&begin) SYM(:=) IDENT(&Type)', FpcKinds('&begin := &Type'));
  AssertEquals('ERROR(%) IDENT(x) ERROR(&) SYM(+)', FpcKinds('%x &+'));
  AssertEquals('ERROR(%) INT(1)', Kinds('%1'));
end;

procedure TLexerTest.TestObjFpcSymbols;
begin
  AssertEquals('SYM(**) SYM(><) SYM(+=) SYM(-=) SYM(*=) SYM(/=) SYM(>=) SYM(:=) SYM(..)',
      FpcKinds('** >< += -= *= /= >= := ..'));
  AssertEquals('SYM(*) SYM(*) SYM(>) SYM(<) SYM(+) SYM(=)', Kinds('** >< +='));
  AssertEquals('IDENT(a) SYM(/) IDENT(b) SYM(*) SYM(-) INT(1)', FpcKinds('a/b*-1'));
end;

procedure TLexerTest.TestDetectDialect;
var
  Src: string;
begin
  for Src in Strs(['{$mode objfpc}', 'unit u;'#10'{$MODE ObjFPC}{$H+}', 'unit u; interface {$mode  objfpc}',
      '// c'#10'{ c { nested } }'#10'{$Mode objfpc}'#10'unit a.b;', #$EF#$BB#$BF'{$mode objfpc}',
      'program p(input, output); (*$mode objfpc*)']) do
    AssertTrue(Src, DetectDialect(Src) = dlObjFpc);
  AssertTrue(DetectDialect('{$mode delphi}') = dlDelphi);
  AssertTrue(DetectDialect('{$MODE DelphiUnicode}') = dlDelphi);
  AssertTrue(DetectDialect('{$mode fpc}') = dlFpc);
  AssertTrue(DetectDialect('unit u;') = dlTP7);
  AssertTrue(DetectDialect('unit u;', dlFpc) = dlFpc);
  AssertTrue(DetectDialect('unit u; {$mode objfpc}', dlFpc) = dlObjFpc);
  for Src in Strs(['', 'program p;', '{$mode objfpc fpc}', '{$mode foo}', '{ $mode objfpc}',
      'program p; uses crt; {$mode objfpc}', 'program p; var x: integer; {$mode objfpc}', '''{$mode objfpc}''',
      '{$modeswitch objfpc}']) do
    AssertTrue(Src, DetectDialect(Src) = dlTP7);
end;

procedure TLexerTest.TestFpcAndDelphiModes;
begin
  AssertEquals('IDENT IDENT IDENT IDENT KW KW KW KW',
      Describe('class try is as operator property initialization otherwise', True, False, dlFpc));
  AssertEquals('KW KW KW KW IDENT KW KW KW',
      Describe('class try is as operator property initialization otherwise', True, False, dlDelphi));
  AssertEquals('COMMENT EOF', Describe('{ { } }', False, False, dlFpc));
  AssertEquals('COMMENT WS ERROR EOF', Describe('{ { } }', False, False, dlDelphi));
  AssertEquals('COMMENT EOF', Describe('// x', False, False, dlDelphi));
  AssertEquals('BIN OCT SYM', Describe('%1 &7 **', True, False, dlFpc));
end;

initialization
  RegisterTest(TLexerTest);
end.
