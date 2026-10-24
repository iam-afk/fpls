unit tsemafpc;

{$mode objfpc}{$H+}

interface

uses
  fpcunit, testregistry, tp7lex, tp7parse, tp7sema;

type
  TFpcSemaTest = class(TTestCase)
  private
    FDir: string;
    FProv: TProvider;
    FRes: TParseResult;
    FBinder: TBinder;
    procedure Bind(const Src: string; const Path: string = '');
    procedure Unit_(const Name, Src: string);
    function Names(const Toks: TTokens): string;
    function Target(const Text: string; N: Integer = 1): TSym;
    function DeclLine(const Text: string; N: Integer = 1): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestPortSourcesHaveNoUnknownNames;
    procedure TestClassMembersInMethods;
    procedure TestOverloads;
    procedure TestHelpersNestedTypesAndGenerics;
    procedure TestStatementScopes;
    procedure TestUnknownNamesAreStillReported;
    procedure TestMacrosAndApproximateConditionsMakeNamesUncertain;
    procedure TestUnitNames;
  end;

implementation

uses
  SysUtils, tp7enc, tp7os, tutil;

const
  Header = '{$mode objfpc}{$H+}'#10;

procedure TFpcSemaTest.SetUp;
begin
  if FpcDir = '' then
    Ignore('no Free Pascal 3.2.2 with sources (TP7LS_FPC)');
  FDir := MakeTempDir;
end;

procedure TFpcSemaTest.TearDown;
begin
  FBinder.Free;
  FRes.Free;
  FProv.Free;
  FBinder := nil;
  FRes := nil;
  FProv := nil;
  if FDir <> '' then
    RemoveTree(FDir);
end;

procedure TFpcSemaTest.Unit_(const Name, Src: string);
begin
  WriteText(JoinPath(FDir, Name), Src);
end;

procedure TFpcSemaTest.Bind(const Src: string; const Path: string);
var
  P: string;
begin
  FBinder.Free;
  FRes.Free;
  FProv.Free;
  FBinder := nil;
  FRes := nil;
  P := Path;
  if P = '' then
    P := JoinPath(FDir, 'main.pas');
  FProv := TProvider.Create([FDir]);
  FProv.UseFpc(FpcDir);
  FRes := Parse(Src, DefaultDefines, FProv.IncludeResolver(P), P, FProv.DefaultDialect);
  if FRes.Diags <> nil then
    Fail(FRes.Diags[0].Message);
  FBinder := TBinder.Create(FRes, FProv);
  FBinder.Path := P;
  FBinder.Run;
end;

function TFpcSemaTest.Names(const Toks: TTokens): string;
var
  T: TToken;
begin
  Result := '';
  for T in Toks do
    Result := Result + LowerText(T.Text) + ' ';
  Result := Trim(Result);
end;

function TFpcSemaTest.Target(const Text: string; N: Integer): TSym;
var
  T: TToken;
begin
  for T in FRes.Sig do
    if SameText(T.Text, Text) then
    begin
      Dec(N);
      if N = 0 then
        Exit(TSym(FBinder.Refs.Get(T)));
    end;
  Fail('no occurrence of ' + Text);
  Result := nil;
end;

function TFpcSemaTest.DeclLine(const Text: string; N: Integer): Integer;
var
  S: TSym;
begin
  S := Target(Text, N);
  AssertNotNull(Text + ' #' + IntToStr(N), S);
  AssertNotNull(Text + ' declared', S.Tok);
  Result := S.Tok.Line;
end;

procedure TFpcSemaTest.TestPortSourcesHaveNoUnknownNames;
var
  Dir, Path: string;
  Files: Integer;
begin
  Files := 0;
  for Dir in PortDirs do
    for Path in PasFiles(Dir) do
    begin
      Inc(Files);
      FBinder.Free;
      FRes.Free;
      FProv.Free;
      FBinder := nil;
      FRes := nil;
      FProv := TProvider.Create(PortDirs);
      FProv.UseFpc(FpcDir);
      FRes := Parse(ReadSource(Path), DefaultDefines, FProv.IncludeResolver(Path), Path, FProv.DefaultDialect);
      FBinder := TBinder.Create(FRes, FProv);
      FBinder.Path := Path;
      FBinder.Run;
      AssertEquals(Path, '', Names(FBinder.Unresolved));
      AssertEquals(Path, '', Names(FBinder.Uncertain));
    end;
  AssertTrue(Files > 20);
end;

procedure TFpcSemaTest.TestClassMembersInMethods;
begin
  Bind('program p;'#10 + Header +
    'type'#10 +
    '  TBase = class'#10 +
    '    constructor Create(A: Integer); virtual;'#10 +
    '  end;'#10 +
    '  TFoo = class(TBase)'#10 +
    '  private'#10 +
    '    FX: Integer;'#10 +
    '    function GetX: Integer;'#10 +
    '  public'#10 +
    '    constructor Create(A: Integer); override;'#10 +
    '    property X: Integer read GetX write FX;'#10 +
    '  end;'#10 +
    'constructor TBase.Create(A: Integer); begin end;'#10 +
    'constructor TFoo.Create(A: Integer);'#10 +
    'begin'#10 +
    '  inherited Create(A);'#10 +
    '  FX := A;'#10 +
    '  Self.FX := X + Length(ClassName);'#10 +
    'end;'#10 +
    'function TFoo.GetX: Integer; begin Result := FX; end;'#10 +
    'var F: TFoo;'#10 +
    'begin'#10 +
    '  F := TFoo.Create(1);'#10 +
    '  WriteLn(F.X);'#10 +
    '  F.Free;'#10 +
    'end.');
  AssertEquals('', Names(FBinder.Unresolved));
  AssertEquals('', Names(FBinder.Uncertain));
  AssertEquals(9, DeclLine('FX', 2));
  AssertEquals(9, DeclLine('FX', 3));
  AssertEquals(13, DeclLine('X', 2));
  AssertEquals(5, DeclLine('Create', 5));
  AssertEquals(12, DeclLine('Create', 6));
  AssertEquals(9, DeclLine('FX', 5));
  AssertEquals('TObject', Target('ClassName').Owner.Name);
  AssertEquals('TObject', Target('Free').Owner.Name);
  AssertTrue(Target('GetX', 2).HasBody);
end;

procedure TFpcSemaTest.TestOverloads;
begin
  Unit_('u.pas', 'unit u;'#10 + Header + 'interface'#10 +
    'function Sum(A: Integer): Integer;'#10 +
    'function Sum(A, B: Integer): Integer;'#10 +
    'function Sum(const S: string): Integer;'#10 +
    'implementation'#10 +
    'function Sum(A, B: Integer): Integer; begin Result := A + B; end;'#10 +
    'function Sum(A: Integer): Integer; begin Result := A; end;'#10 +
    'function Sum(const S: string): Integer; begin Result := Length(S); end;'#10 +
    'end.');
  Bind('program p;'#10 + Header + 'uses u;'#10 + 'begin'#10 + '  WriteLn(Sum(1), Sum(1, 2));'#10 + 'end.');
  AssertEquals('', Names(FBinder.Unresolved));
  AssertEquals(4, DeclLine('Sum', 1));
  AssertEquals(5, DeclLine('Sum', 2));
  Bind('unit u;'#10 + Header + 'interface'#10 +
    'function Sum(A: Integer): Integer;'#10 +
    'function Sum(A, B: Integer): Integer;'#10 +
    'implementation'#10 +
    'function Sum(A, B: Integer): Integer; begin Result := A + B; end;'#10 +
    'function Sum(A: Integer): Integer; begin Result := Sum(A, 0); end;'#10 +
    'end.', JoinPath(FDir, 'u.pas'));
  AssertEquals('', Names(FBinder.Unresolved));
  AssertEquals(0, Length(FBinder.Dups));
  AssertEquals(5, Target('Sum', 3).Tok.Line);
  AssertEquals(4, Target('Sum', 4).Tok.Line);
  AssertEquals(5, Target('Sum', 5).Tok.Line);
end;

procedure TFpcSemaTest.TestHelpersNestedTypesAndGenerics;
begin
  Bind('unit u;'#10 + Header + 'interface'#10 +
    'type'#10 +
    '  TFoo = class'#10 +
    '  type'#10 +
    '    TInner = record V: Integer; end;'#10 +
    '  public'#10 +
    '    function Make: TInner;'#10 +
    '    procedure Run;'#10 +
    '  end;'#10 +
    '  generic TBox<T> = class'#10 +
    '    FValue: T;'#10 +
    '    function Get: T;'#10 +
    '  end;'#10 +
    'implementation'#10 +
    'type'#10 +
    '  TFooHelper = class helper for TFoo'#10 +
    '    procedure Twice;'#10 +
    '  end;'#10 +
    'function TFoo.Make: TInner; begin Result.V := 1; end;'#10 +
    'procedure TFoo.Run; begin Twice; end;'#10 +
    'procedure TFooHelper.Twice; begin Run; Run; end;'#10 +
    'function TBox.Get: T; begin Result := FValue; end;'#10 +
    'end.');
  AssertEquals('', Names(FBinder.Unresolved));
  AssertEquals('', Names(FBinder.Uncertain));
  AssertEquals(7, DeclLine('TInner', 3));
  AssertEquals(7, DeclLine('V', 2));
  AssertEquals(19, DeclLine('Twice', 2));
  AssertEquals(19, DeclLine('Twice', 3));
  AssertEquals(10, DeclLine('Run', 3));
  AssertEquals(12, DeclLine('T', 4));
  AssertEquals(13, DeclLine('FValue', 2));
end;

procedure TFpcSemaTest.TestStatementScopes;
begin
  Bind('program p;'#10 + Header + 'uses SysUtils, Classes;'#10 +
    'var L: TStringList; S: string; O: TObject;'#10 +
    'function F: Integer;'#10 +
    'begin'#10 +
    '  Result := 0;'#10 +
    '  for S in L do'#10 +
    '    Inc(Result);'#10 +
    'end;'#10 +
    'begin'#10 +
    '  try'#10 +
    '    with O as TStringList do Add(S);'#10 +
    '  except'#10 +
    '    on E: EConvertError do WriteLn(E.Message);'#10 +
    '    on Exception do raise;'#10 +
    '  end;'#10 +
    'end.');
  AssertEquals('', Names(FBinder.Unresolved));
  AssertEquals('', Names(FBinder.Uncertain));
  AssertEquals(15, DeclLine('E', 2));
  AssertEquals('Exception', Target('Message').Owner.Name);
  AssertEquals('TStringList', Target('Add').Owner.Name);
  AssertTrue(Target('Result').Kind = skVar);
  AssertEquals(4, DeclLine('S', 2));
end;

procedure TFpcSemaTest.TestUnknownNamesAreStillReported;
begin
  Bind('program p;'#10 + Header + 'uses Classes;'#10 + 'var L: TStringList;'#10 + 'begin'#10 +
    '  Undeclared := L.NoSuchMember;'#10 + '  L.Add(Missing);'#10 + 'end.');
  AssertEquals('undeclared missing', Names(FBinder.Unresolved));
  AssertEquals('nosuchmember', Names(FBinder.Uncertain));
end;

procedure TFpcSemaTest.TestMacrosAndApproximateConditionsMakeNamesUncertain;
begin
  Bind('program p;'#10 + Header + '{$macro on}{$define Name := WriteLn}'#10 + 'begin'#10 + '  Name(1); Other;'#10 +
    'end.');
  AssertEquals('', Names(FBinder.Unresolved));
  AssertEquals('name other', Names(FBinder.Uncertain));
  Bind('program p;'#10 + Header + 'const C = 1;'#10 + '{$if C = 1}var X: Integer;{$endif}'#10 + 'begin'#10 +
    '  X := 1;'#10 + 'end.');
  AssertEquals('', Names(FBinder.Unresolved));
  AssertEquals('x', Names(FBinder.Uncertain));
  Unit_('u.pas', 'unit u;'#10 + Header + 'interface'#10 + 'const C = 1;'#10 +
    '{$if C = 1}var X: Integer;{$endif}'#10 + 'implementation'#10 + 'end.');
  Bind('program p;'#10 + Header + 'uses u;'#10 + 'begin'#10 + '  X := Y;'#10 + 'end.');
  AssertEquals('y', Names(FBinder.Unresolved));
  AssertEquals('x', Names(FBinder.Uncertain));
end;

procedure TFpcSemaTest.TestUnitNames;
begin
  Unit_('a.b.pas', 'unit a.b;'#10 + Header + 'interface'#10 + 'const K = 1;'#10 + 'implementation'#10 + 'end.');
  Bind('program p;'#10 + Header + 'uses SysUtils, a.b;'#10 + 'var E: SysUtils.Exception;'#10 + 'begin'#10 +
    '  WriteLn(System.Pos(''a'', ''b''), K);'#10 + 'end.');
  AssertEquals('', Names(FBinder.Unresolved));
  AssertTrue(Target('System').Kind = skUnit);
  AssertEquals('Exception', Target('Exception').Name);
  AssertEquals(4, DeclLine('K'));
end;

initialization
  RegisterTest(TFpcSemaTest);
end.
