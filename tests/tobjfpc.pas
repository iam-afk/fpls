unit tobjfpc;
{$mode objfpc}
{$H+}

interface

uses
  fpcunit, testregistry, fplex, fpparse, tparse;

type
  TObjFpcParserTest = class(TParserTestBase)
  private
    function Fpc(const Src: string): TParseResult;
    function FpcStmt(const Body: string): TNode;
  published
    procedure TestPortSourcesParseCleanly;
    procedure TestSampleParsesCleanly;
    procedure TestDialectAndDefines;
    procedure TestMacroRedefinition;
    procedure TestRepeatedIdentifiers;
    procedure TestUnitSections;
    procedure TestLibraryBodies;
    procedure TestLibraryBodyFallback;
    procedure TestClassForms;
    procedure TestSectionsAndMembers;
    procedure TestProperties;
    procedure TestRoutineHeaders;
    procedure TestOperatorsAndGenerics;
    procedure TestTryAndRaise;
    procedure TestStatements;
    procedure TestPrecedence;
    procedure TestErrorsTheCompilerAlsoReports;
    procedure TestMoreFreePascalSyntax;
    procedure TestControlCharacters;
    procedure TestConditionalExpressions;
    procedure TestModes;
    procedure TestModeSwitch;
    procedure TestTP7IsUnaffected;
    procedure TestFuzzNeverRaisesAndStaysLossless;
  end;

implementation

uses
  SysUtils, fpenc, tutil;

const
  Header = '{$mode objfpc}{$H+}'#10;

function FpcProg(const Body: string; const Decls: string = ''): string;
begin
  Result := 'program t;'#10 + Header + Decls + #10'begin'#10 + Body + #10'end.'#10;
end;

function FpcUnit(const Intf: string; const Impl: string = ''; const Tail: string = 'end.'): string;
begin
  Result := 'unit u;'#10 + Header + 'interface'#10 + Intf + #10'implementation'#10 + Impl + #10 + Tail + #10;
end;

function TObjFpcParserTest.Fpc(const Src: string): TParseResult;
begin
  Result := Check(Src);
  AssertTrue('dialect', Result.Dialect = dlObjFpc);
  AssertEquals('', Diags(Result));
  AssertEquals(0, Count(Result, nkError));
end;

function TObjFpcParserTest.FpcStmt(const Body: string): TNode;
begin
  Result := Fpc(FpcProg(Body)).Tree.First(nkCompound).First(nkStmtList);
end;

procedure TObjFpcParserTest.TestPortSourcesParseCleanly;
var
  Dir, Path: string;
  Files: Integer;
begin
  Files := 0;
  for Dir in PortDirs do
    for Path in PasFiles(Dir) do
    begin
      Inc(Files);
      Fpc(ReadSource(Path));
      FResults.Clear;
    end;
  AssertTrue(Files > 20);
end;

procedure TObjFpcParserTest.TestSampleParsesCleanly;
var
  R: TParseResult;
begin
  R := Fpc(ReadSource(ExpandFileName(ExtractFilePath(ParamStr(0)) + '../tests/samples/objfpc.pas')));
  AssertEquals(5, Count(R, nkClassType));
  AssertEquals(1, Count(R, nkClassOf));
  AssertEquals(2, Count(R, nkHelperType));
  AssertEquals(1, Count(R, nkTypeAlias));
  AssertEquals(5, Count(R, nkProperty));
  AssertEquals(2, Count(R, nkTry));
  AssertEquals(2, Count(R, nkExceptHandler));
  AssertEquals(2, Count(R, nkRaise));
  AssertEquals(1, Count(R, nkForIn));
  AssertEquals(2, Count(R, nkSpecialize));
  AssertEquals(3, Count(R, nkGenericParams));
  AssertEquals(1, Count(R, nkInitSection));
  AssertEquals(1, Count(R, nkFinalSection));
  AssertEquals(1, Count(R, nkHints));
end;

procedure TObjFpcParserTest.TestDialectAndDefines;
var
  R: TParseResult;
begin
  R := Fpc(FpcProg('{$IFDEF FPC}x := 1;{$ENDIF}{$IFDEF MSDOS}y := 2;{$ENDIF}{$IFDEF VER3_2_2}z := 3;{$ENDIF}'));
  AssertEquals('x := 1 ; z := 3 ;', R.Tree.First(nkStmtList).Text);
  R := P(Prog('{$IFDEF FPC}x := 1;{$ENDIF}{$IFDEF MSDOS}y := 2;{$ENDIF}'));
  AssertTrue(R.Dialect = dlTP7);
  AssertEquals('y := 2 ;', R.Tree.First(nkStmtList).Text);
  R := PD(FpcProg('{$IFDEF A}x := 1;{$ENDIF}{$IFDEF CPU86}y := 2;{$ENDIF}'), ['VER70', 'MSDOS', 'CPU86', 'A']);
  AssertEquals('x := 1 ;', R.Tree.First(nkStmtList).Text);
end;

procedure TObjFpcParserTest.TestMacroRedefinition;
var
  R: TParseResult;
  Src: string;
begin
  Src := FpcProg('{$define WordName := First}wordname; {$define WORDNAME := Second}WordName; '
      + '{$define wordname := 42}WordName; {$if WordName = 42}Other;{$endif}');
  R := Keep(Parse(Src, DefaultDefines, nil, '', dlFpc, True));
  AssertEquals('', Diags(R));
  AssertEquals('First ; Second ; WordName ; Other ;', R.Tree.First(nkStmtList).Text);
  R := Fpc(Src);
  AssertEquals('wordname ; WordName ; WordName ; Other ;', R.Tree.First(nkStmtList).Text);
end;

procedure TObjFpcParserTest.TestRepeatedIdentifiers;
var
  Stmts: TNode;
  T: TTokens;
begin
  Stmts := FpcStmt('Alpha := Alpha + AlPha + Alxxa + Alpha;');
  AssertEquals('Alpha := Alpha + AlPha + Alxxa + Alpha ;', Stmts.Text);
  T := Stmts.Tokens;
  T[0].Text[1] := 'Z';
  AssertEquals('Zlpha := Alpha + AlPha + Alxxa + Alpha ;', Stmts.Text);
end;

procedure TObjFpcParserTest.TestLibraryBodies;
var
  Src: string;
  Full, Lib: TParseResult;
begin
  Src := FpcUnit('procedure A; procedure B;', 'procedure A;'#10'  procedure Nested; begin X := 1 end;'#10
      + 'begin try case X of 1: begin WriteLn(''end;'') end; end; finally Nested end; end;'#10
      + 'procedure B; begin {$ifdef MSDOS}end;{$endif} repeat X := 2 until True end;');
  Full := Fpc(Src);
  Lib := CheckInvariants(Keep(ParseLibrary(Src, nil, '', dlFpc)));
  AssertEquals('', Diags(Lib));
  AssertEquals(5, Count(Lib, nkRoutine));
  AssertEquals(3, Count(Lib, nkBlock));
  AssertEquals(0, Count(Lib, nkStmtList));
  AssertEquals(2, Count(Full, nkAssign));
  AssertEquals(Full.Tree.Text, Lib.Tree.Text);
  AssertEquals(DeclNames(Full), DeclNames(Lib));
end;

procedure TObjFpcParserTest.TestLibraryBodyFallback;
var
  Src: string;
  Full, Lib: TParseResult;
begin
  Src := FpcUnit('', 'procedure A; begin asm nop end; end; procedure B; asm nop end;');
  Full := Fpc(Src);
  Lib := Keep(ParseLibrary(Src, nil, '', dlFpc));
  AssertEquals(Full.Tree.Sexp, Lib.Tree.Sexp);
  Src := FpcUnit('', 'procedure A; begin X := 1; procedure B; begin end;');
  Full := P(Src);
  Lib := Keep(ParseLibrary(Src, nil, '', dlFpc));
  AssertTrue(Full.Diags <> nil);
  AssertEquals(Diags(Full), Diags(Lib));
  AssertEquals(Full.Tree.Sexp, Lib.Tree.Sexp);
end;

procedure TObjFpcParserTest.TestUnitSections;
var
  R: TParseResult;
begin
  R := Fpc(FpcUnit('', '', 'initialization'#10'  x := 1;'#10'finalization'#10'  x := 2;'#10'end.'));
  AssertEquals('initialization x := 1 ;', R.Tree.First(nkInitSection).Text);
  AssertEquals('finalization x := 2 ;', R.Tree.First(nkFinalSection).Text);
  R := Fpc(FpcUnit('', '', 'finalization'#10'  x := 2;'#10'end.'));
  AssertEquals(0, Count(R, nkInitSection));
  AssertEquals(1, Count(R, nkFinalSection));
  R := Fpc('unit a.b.c;'#10 + Header + 'interface'#10'uses x.y, z;'#10'implementation'#10'end.');
  AssertEquals('a . b . c', R.Tree.First(nkUnit).First(nkDeclName).Text);
  AssertEquals('uses x . y , z ;', R.Tree.First(nkUsesClause).Text);
  Fpc(FpcProg('', 'uses a in ''a.pas'', b;'));
  Fpc('library l;'#10 + Header + 'begin'#10'end.');
end;

procedure TObjFpcParserTest.TestClassForms;
var
  R: TParseResult;
  C: TNode;
begin
  R := Fpc(FpcProg('', 'type'#10'  TA = class;'#10'  EB = class(Exception);'#10'  TC = class of TA;'#10
      + '  TA = class sealed(TObject, IFoo, specialize IBar<Integer>)'#10'  end;'#10
      + '  IFoo = interface(IUnknown) [''{00000000-0000-0000-0000-000000000000}''] procedure P; end;'));
  AssertEquals(4, Count(R, nkClassType));
  AssertEquals(1, Count(R, nkClassOf));
  C := R.Tree.Nodes(nkClassType)[2];
  AssertEquals('( TObject , IFoo , specialize IBar < Integer > )', C.First(nkHeritage).Text);
  AssertEquals('class', R.Tree.Nodes(nkClassType)[0].Text);
  AssertEquals('class ( Exception )', R.Tree.Nodes(nkClassType)[1].Text);
  R := Fpc(FpcProg('', 'type'#10'  TH = class helper(TBase) for TObject procedure P; end;'#10
      + '  TR = record helper for TPoint end;'#10'  TI = type helper for Integer end;'#10'  TN = type Integer;'));
  AssertEquals(3, Count(R, nkHelperType));
  AssertEquals(1, Count(R, nkTypeAlias));
end;

procedure TObjFpcParserTest.TestSectionsAndMembers;
var
  R: TParseResult;
  FL: TNode;
begin
  R := Fpc(FpcProg('', 'type'#10'  TA = class'#10'  strict private'#10'    F: Integer;'#10'  protected'#10
      + '    const C = 1;'#10'    type TI = Integer;'#10'  public'#10'    class var N: Integer;'#10
      + '    var M: Integer;'#10'  published'#10'    class procedure P; static;'#10'    class function F2: Integer;'#10
      + '  end;'));
  FL := FieldListOf(R.Tree.First(nkClassType));
  AssertEquals('Section FieldDecl Section ConstSection TypeSection Section Section FieldDecl Section FieldDecl '
      + 'Section Routine Routine', NodeKinds(FL));
  AssertEquals('strict private', FL.Nodes(nkSection)[0].Text);
  AssertEquals('class var', FL.Nodes(nkSection)[3].Text);
  Fpc(FpcProg('', 'type'#10'  TA = record'#10'  private'#10'    F: Integer;'#10'  public'#10
      + '    function Get: Integer;'#10'    case Integer of 0: (X: Integer); 1: (Y: Byte);'#10'  end;'));
  Fpc(FpcProg('', 'type'#10'  TA = object(TB)'#10'  protected'#10'    F: Integer;'#10'  end;'));
end;

procedure TObjFpcParserTest.TestProperties;
var
  R: TParseResult;
  Props: TNodes;
begin
  R := Fpc(FpcProg('', 'type'#10'  TA = class'#10
      + '    property Items[I: Integer; const S: string]: Integer read GetItem write SetItem; default;'#10
      + '    property Size: Integer index 3 read FRec.X stored False default 0;'#10
      + '    class property Total: Integer read FCount;'#10'    property Name;'#10
      + '    property Intf: IFoo read FIntf implements IFoo, IBar;'#10'  end;'));
  Props := R.Tree.Nodes(nkProperty);
  AssertEquals(5, Length(Props));
  AssertEquals('DeclName Params NamedType PropSpec PropSpec', NodeKinds(Props[0]));
  AssertEquals('default ;', Copy(Props[0].Text, Length(Props[0].Text) - 8, 9));
  AssertEquals('index 3', Props[1].Nodes(nkPropSpec)[0].Text);
  AssertEquals('read FRec . X', Props[1].Nodes(nkPropSpec)[1].Text);
  AssertEquals('class property Total : Integer read FCount ;', Props[2].Text);
  AssertEquals('property Name ;', Props[3].Text);
  AssertEquals('implements IFoo , IBar', Props[4].Nodes(nkPropSpec)[1].Text);
end;

procedure TObjFpcParserTest.TestRoutineHeaders;
var
  R: TParseResult;
  Rt: TNode;
begin
  R := Fpc(FpcUnit('procedure A(out X: Integer; constref S: string; Y: Integer = 1; const Z: array of const);'#10
      + 'function B: Integer; inline; overload;'#10'procedure C; cdecl; external ''c'' name ''c_c'';'#10
      + 'procedure D; [public, alias: ''D_D'']; compilerproc;'#10'function E(out: Integer): Integer; deprecated ''x'';',
      'procedure TA.TB.M; begin end;'#10'procedure F; external name ''f'';'#10'procedure G; forward;'#10
      + 'procedure G; begin end;'));
  Rt := R.Tree.Nodes(nkRoutine)[0];
  AssertEquals('out X : Integer', Rt.First(nkParams).Nodes(nkParamGroup)[0].Text);
  AssertEquals('Y : Integer = 1', Rt.First(nkParams).Nodes(nkParamGroup)[2].Text);
  AssertEquals('inline ; overload ;', R.Tree.Nodes(nkRoutine)[1].First(nkDirectives).Text);
  AssertEquals('cdecl ; external ''c'' name ''c_c'' ;', R.Tree.Nodes(nkRoutine)[2].First(nkDirectives).Text);
  AssertEquals('[ public , alias : ''D_D'' ] ; compilerproc ;', R.Tree.Nodes(nkRoutine)[3].First(nkDirectives).Text);
  AssertEquals('out : Integer', R.Tree.Nodes(nkRoutine)[4].First(nkParams).Nodes(nkParamGroup)[0].Text);
  Rt := R.Tree.Nodes(nkRoutine)[5];
  AssertEquals('TA . TB', TNode(Rt.Kids[1]).Text);
  AssertEquals('M', TNode(Rt.Kids[3]).Text);
  AssertEquals(2, Count(R, nkBlock));
end;

procedure TObjFpcParserTest.TestOperatorsAndGenerics;
var
  R: TParseResult;
begin
  R := Fpc(FpcUnit('operator + (const A, B: TP): TP;'#10'operator := (X: Integer) R: TP;'#10
      + 'operator in (X: Integer; const S: TS): Boolean;'#10'generic function Max<T>(A, B: T): T;'#10
      + 'type'#10'  generic TBox<T; K: class, constructor> = class F: T; end;'#10'  TIB = specialize TBox<Integer, TA>;'#10
      + '  TR = record class operator +(const A, B: TR): TR; end;',
      'class operator TR.+(const A, B: TR): TR; begin end;'#10
      + 'function Two: Integer; begin Result := specialize Max<Integer>(1, 2); end;'));
  AssertEquals('u + A B := X R in X S Max T A B TBox T K F TIB TR + A B + A B Two', DeclNames(R));
  AssertEquals('< T ; K : class , constructor >', R.Tree.Nodes(nkGenericParams)[1].Text);
  AssertEquals(2, Count(R, nkSpecialize));
end;

procedure TObjFpcParserTest.TestTryAndRaise;
var
  S: TNode;
begin
  S := FpcStmt('try'#10'  x := 1'#10'except'#10'  on E: EFoo do y := 2;'#10'  on EBar do;'#10'else'#10
      + '  raise'#10'end');
  AssertEquals('StmtList Except', NodeKinds(S.First(nkTry)));
  AssertEquals('ExceptHandler ExceptHandler StmtList', NodeKinds(S.First(nkTry).First(nkExcept)));
  AssertEquals('on E : EFoo do y := 2', S.First(nkTry).First(nkExcept).Nodes(nkExceptHandler)[0].Text);
  S := FpcStmt('try try x := 1 finally y := 2 end except z := 3 end');
  AssertEquals(2, Length(S.Nodes(nkTry)));
  S := FpcStmt('raise EFoo.Create(''x'') at Addr, Frame; raise');
  AssertEquals('raise EFoo . Create ( ''x'' ) at Addr , Frame', S.Nodes(nkRaise)[0].Text);
  AssertEquals('raise', S.Nodes(nkRaise)[1].Text);
end;

procedure TObjFpcParserTest.TestStatements;
var
  S: TNode;
begin
  S := FpcStmt('for C in S do Inc(N); for I := 1 to 2 do;');
  AssertEquals('for C in S do Inc ( N )', S.First(nkForIn).Text);
  AssertEquals(1, Length(S.Nodes(nkFor)));
  S := FpcStmt('x += 1; x -= 1; x *= 2; x /= 2');
  AssertEquals(4, Length(S.Nodes(nkAssign)));
  S := FpcStmt('case x of 1: y := 1; otherwise y := 2; z := 3 end');
  AssertEquals('otherwise y := 2 ; z := 3', S.First(nkCaseElse).Text);
  S := FpcStmt('(O as TA).F := 1; (O as TA).Free; W := string.Join('','', A); S := string(P)');
  AssertEquals('Assign ProcCall Assign Assign', NodeKinds(S));
  FpcStmt('asm'#10'  mov rax, 1'#10'end [''rax'', ''rbx'']');
  FpcStmt('X := %101 + &17 + $F; Exit(X)');
end;

procedure TObjFpcParserTest.TestPrecedence;

function Shape(const E: string): string;
begin
  Result := FpcStmt('x := ' + E).First(nkAssign).Nodes(nkBinary)[0].Sexp;
end;
begin
  AssertTrue(Pos('(Binary (Designator (Name b)) as', Shape('a + b as T')) > 0);
  AssertTrue(Pos('(Binary (Designator (Name a)) = (Binary', Shape('a = b is T')) > 0);
  AssertTrue(Pos('(Binary (Binary (Designator (Name a)) ** (Designator (Name b))) *', Shape('a ** b * c')) > 0);
  AssertTrue(Pos('(Binary (Designator (Name a)) + (Binary (Designator (Name b)) ><', Shape('a + b >< c')) > 0);
end;

procedure TObjFpcParserTest.TestErrorsTheCompilerAlsoReports;
begin
  AssertEquals('5: expression expected; ', Diags(Check(FpcProg('x := A[]'))));
  AssertEquals('3: identifier expected; ', Diags(Check(FpcProg('', 'procedure P(A: Integer;); begin end;'))));
  AssertTrue(Diags(Check(FpcProg('if (A = 1) (B = 2) then'))) <> '');
end;

procedure TObjFpcParserTest.TestMoreFreePascalSyntax;
var
  R: TParseResult;
  S: TNode;
begin
  S := FpcStmt('with A as TB do X := 1; with (A as TB), C do; inherited Items[I] := V; if A then if B then X := 1 '
      + 'else else Y := 2; X := (A << 2) + (B >> C)');
  AssertEquals(2, Length(S.Nodes(nkWith)));
  AssertEquals('Inherited', NodeKindNames[TNode(S.Nodes(nkAssign)[1].Kids[0]).Kind]);
  AssertEquals('( A < < 2 ) + ( B > > C )', S.Nodes(nkAssign)[4].Nodes(nkBinary)[0].Text);
  AssertEquals(4, Length(S.Nodes(nkAssign)[4].Nodes(nkBinary)[1].Kids));
  R := Fpc(FpcUnit('type'#10'  generic TBox<T>=class F: T; end;'#10'  P = ^file;'#10
      + '  TCb = procedure(X: Integer); cdecl; deprecated;'#10'  TV = function: Integer; cdecl; varargs;'#10
      + 'const'#10'  C: array[0..0] of TR = ((A: 1; B: 2));'#10'  E: TR = ();'#10'  Ch = #&15#%1010;'#10
      + 'var'#10'  V: Integer cvar; external;'#10'  W: Integer platform = 1;'#10
      + 'property'#10'  Zero: Integer read GetZero;'#10'  One: Integer read GetOne;',
      'procedure TList<T>.TItem.Insert; begin end;'#10'procedure P; [external name ''p'']; '#10
      + 'function F: Integer; [public, alias: ''F_F''] compilerproc; begin Result := TV.specialize Get<Integer>(1); end;',
      'end.'#10'garbage after the end'));
  AssertEquals(2, Count(R, nkProperty));
  AssertEquals('TList < T > . TItem', TNode(R.Tree.Nodes(nkRoutine)[0].Kids[1]).Text);
  AssertEquals(2, Count(R, nkBlock));
  AssertEquals('garbage after the end', R.Tree.First(nkIgnored).Text);
end;

procedure TObjFpcParserTest.TestControlCharacters;
var
  S: TNode;
begin
  S := FpcStmt('S := ^M^J''text''#13^G; case C of ^A: P^ := ^[; end; Q := P^');
  AssertEquals('^ M ^ J ''text'' #13 ^ G', S.Nodes(nkStringLit)[0].Text);
  AssertEquals('^ A', S.Nodes(nkStringLit)[1].Text);
  AssertEquals('^ [', S.Nodes(nkStringLit)[2].Text);
  AssertEquals(3, Length(S.Nodes(nkStringLit)));
end;

procedure TObjFpcParserTest.TestConditionalExpressions;

function Active(const Cond: string; Dialect: string = 'objfpc'): Boolean;
var
  R: TParseResult;
begin
  R := Check('program t;'#10'{$mode ' + Dialect + '}'#10'begin'#10'{$IF ' + Cond + '}x := 1;{$ENDIF}'#10'end.');
  AssertEquals(Cond, '', Diags(R));
  Result := R.Tree.First(nkStmtList).Text <> '';
end;
begin
  AssertTrue(Active('defined(FPC) and defined(CPU64)'));
  AssertFalse(Active('defined(MSDOS) or undefined(UNIX)'));
  AssertTrue(Active('FPC_FULLVERSION >= 30200'));
  AssertFalse(Active('FPC_FULLVERSION > 30202'));
  AssertTrue(Active('(FPC_VERSION = 3) and not (FPC_RELEASE < 2)'));
  AssertTrue(Active('sizeof(integer) = 4'));
  AssertTrue(Active('sizeof(integer) = 2', 'fpc'));
  AssertTrue(Active('SizeOf(Pointer) = 8'));
  AssertFalse(Active('declared(Foo)'));
  AssertTrue(Active('not declared(Foo)'));
  AssertTrue(Active('declared(Foo) or defined(FPC)'));
  AssertFalse(Active('SizeOf(TMyRecord) > 0'));
  AssertEquals('y := 2 ;',
      Fpc(FpcProg('{$IF defined(MSDOS)}x := 1;{$ELSEIF FPC_FULLVERSION = 30202}y := 2;'
      + '{$ELSE}z := 3;{$IFEND}')).Tree.First(nkStmtList).Text);
  AssertEquals('x := 1 ;', P(Prog('{$IF defined(MSDOS)}x := 1;{$ENDIF}')).Tree.First(nkStmtList).Text);
end;

procedure TObjFpcParserTest.TestModes;
var
  R: TParseResult;
begin
  R := Check('unit u;'#10'{$mode fpc}'#10'interface'#10'var class, try: Integer;'#10'operator + (A, B: T): T;'#10
      + 'implementation'#10'end.');
  AssertTrue(R.Dialect = dlFpc);
  AssertEquals('', Diags(R));
  R := Check('unit u;'#10'{$mode delphi}'#10'interface'#10'type'#10'  TR = record'#10
      + '    class operator Add(const A, B: TR): TR;'#10'  end;'#10'  TL = TList<Integer>;'#10'var operator: Integer;'#10
      + 'implementation'#10'end.');
  AssertTrue(R.Dialect = dlDelphi);
  AssertEquals('', Diags(R));
  R := PD('unit u;'#10'interface'#10'{$IFDEF FPC_OBJFPC}x{$ENDIF}'#10'implementation'#10'end.', []);
  AssertTrue(R.Dialect = dlTP7);
  R := Keep(Parse('unit u;'#10'interface'#10'var class: Integer;'#10'implementation'#10'end.', [], nil, '', dlFpc));
  AssertTrue(R.Dialect = dlFpc);
  AssertEquals('', Diags(R));
end;

procedure TObjFpcParserTest.TestModeSwitch;
const
  Body = 'program t;'#10'var try: Integer;'#10'begin'#10'end.';
var
  R: TParseResult;

function FpcDefault(const Src: string): TParseResult;
begin
  Result := CheckInvariants(Keep(Parse(Src, [], nil, '', dlFpc)));
end;
begin
  R := FpcDefault('{$ifdef NOPE}try{$endif}{$mode objfpc}program t; begin try finally end end.');
  AssertEquals('', Diags(R));
  R := FpcDefault('{$ifdef NOPE}{$mode objfpc}{$endif}'#10 + Body);
  AssertTrue(R.Dialect = dlFpc);
  AssertEquals('', Diags(R));
  R := FpcDefault('{$ifdef NOPE}{$mode objfpc}{$endif}{$mode delphi}'#10 + Body);
  AssertTrue(R.Dialect = dlDelphi);
  R := FpcDefault('{$if FPC_FULLVERSION >= 30000}{$mode objfpc}{$endif}'#10'program t;'#10'begin'#10'end.');
  AssertTrue(R.Dialect = dlObjFpc);
  R := FpcDefault('{$ifdef FPC}{$mode objfpc}{$endif}'#10'program t;'#10'begin'#10'end.');
  AssertTrue(R.Dialect = dlObjFpc);
  R := Check('{$ifdef FPC}{$mode objfpc}{$endif}'#10 + Body);
  AssertTrue(R.Dialect = dlTP7);
  AssertEquals('', Diags(R));
  R := FpcDefault('{$mode objfpc}'#10'program t;'#10'{$mode delphi}'#10'begin'#10'end.');
  AssertTrue(R.Dialect = dlObjFpc);
  AssertEquals('3: mode switch is not allowed here; ', Diags(R));
  R := FpcDefault('program t;'#10'uses x;'#10'{$mode objfpc}'#10'var try: Integer;'#10'begin'#10'end.');
  AssertTrue(R.Dialect = dlFpc);
  AssertEquals('', Diags(R));
  R := Check('{$mode delphi}'#10'program t;'#10'{$ifndef FPC_DELPHI}x{$endif}{$ifdef VER70}x{$endif}'#10
      + '{$ifdef FPC_OBJFPC}x{$endif}{$ifndef FPC}x{$endif}'#10'begin'#10'end.');
  AssertEquals('', Diags(R));
  R := Check('library l;'#10'{$mode objfpc}'#10'begin'#10'end.');
  AssertTrue(R.Tokens[0].Kind = tkKW);
  AssertTrue(R.Tokens[2].Kind = tkIdent);
end;

procedure TObjFpcParserTest.TestTP7IsUnaffected;
var
  R: TParseResult;
begin
  R := Check(Prog('try := 1; class := try; except.x := operator', 'var try, class, operator: Integer;'));
  AssertTrue(R.Dialect = dlTP7);
  AssertEquals('', Diags(R));
  R := Check(Prog('x := a // b'));
  AssertTrue(Diags(R) <> '');
  R := Check(Prog('', 'procedure p; inline($90);'));
  AssertEquals('', Diags(R));
end;

procedure TObjFpcParserTest.TestFuzzNeverRaisesAndStaysLossless;
const
  Pieces: array [0..59] of string = ('begin', 'end', 'if', 'then', 'else', 'try', 'except', 'finally', 'raise', 'on',
      'do', 'for', 'in', 'class', 'of', 'interface', 'record', 'helper', 'type', 'property', 'read', 'write', 'default',
      'private', 'strict', 'public', 'procedure', 'function', 'operator', 'generic', 'specialize', '<', '>', 'var',
      'const', 'out', 'initialization', 'finalization', 'unit', 'implementation', 'x', 'Foo', '1', '%10', '&7', '''s''',
      ':=', '+=', ':', ';', ',', '.', '(', ')', '[', ']', '^', '//c'#10, '{a{b}}', ' ');
var
  K, J: Integer;
  Src: string;
begin
  RandSeed := 13;
  for K := 1 to 3000 do
  begin
    Src := Header;
    for J := 1 to Random(41) do
      Src := Src + ' ' + Pieces[Random(Length(Pieces))];
    AssertTrue(Check(Src).Dialect = dlObjFpc);
    FResults.Clear;
  end;
end;

initialization
  RegisterTest(TObjFpcParserTest);
end.
