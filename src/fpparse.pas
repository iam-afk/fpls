unit fpparse;
{$mode objfpc}
{$H+}

interface

uses
  Classes, Contnrs, SysUtils, fplex;

type
  TNodeKind = (nkFile, nkProgram, nkProgramHeader, nkUnit, nkInterface, nkImplementation, nkInitSection, nkUsesClause,
      nkLabelSection, nkConstSection, nkConstDecl, nkTypeSection, nkTypeDecl, nkVarSection, nkVarDecl, nkAbsolute,
      nkRoutine, nkParams, nkParamGroup, nkDirectives, nkBlock, nkCompound, nkAsm, nkInline, nkNamedType, nkPointerType,
      nkArrayType, nkRecordType, nkFieldList, nkFieldDecl, nkVariantPart, nkVariant, nkLabels, nkSetType, nkFileType,
      nkStringType, nkProcType, nkEnumType, nkSubrangeType, nkPackedType, nkObjectType, nkHeritage, nkSection,
      nkStmtList, nkEmpty, nkAssign, nkProcCall, nkInherited, nkIf, nkWhile, nkRepeat, nkFor, nkCase, nkCaseBranch,
      nkCaseElse, nkWith, nkGoto, nkLabeled, nkBinary, nkUnary, nkParen, nkSetCtor, nkLiteral, nkStringLit,
      nkDesignator, nkName, nkField, nkIndex, nkDeref, nkArgs, nkArg, nkAggregate, nkDeclName, nkFinalSection,
      nkClassType, nkClassOf, nkHelperType, nkTypeAlias, nkSpecialize, nkGenericParams, nkProperty, nkPropSpec, nkHints,
      nkTry, nkExcept, nkExceptHandler, nkRaise, nkForIn, nkIgnored, nkError);
  TDirectiveKind = (dkIfdef, dkIfndef, dkIfopt, dkElse, dkEndif, dkDefine, dkUndef, dkInclude, dkLink, dkSwitch, dkIf,
      dkElseIf, dkIfEnd, dkOther);
  TNode = class;
  TNodes = array of TNode;
  TKids = array of TObject;
  TNode = class
  public
    Kind: TNodeKind;
    Kids: TKids;
    function Tokens: TTokens;
    function Walk: TNodes;
    function Nodes(AKind: TNodeKind): TNodes;
    function First(AKind: TNodeKind): TNode;
    function Text: string;
    function Sexp: string;
    function Dump(Depth: Integer = 0): string;
  end;
  TDiag = record
    Token: TToken;
    Message: string;
  end;
  TDiags = array of TDiag;
  TInclude = record
    Token: TToken;
    Name: string;
    Path: string;
    Resolved: Boolean;
  end;
  TIncludes = array of TInclude;
  TIncludeResolver = function(const Name, FromPath: string; out Path, Text: string): Boolean of object;
  TParseResult = class
  private
    FNodes, FTokens: TParseArena;
    FDocSig: TTokens;
    FDocSigDone: Boolean;
  public
    Tree: TNode;
    Tokens: TTokens;
    Sig: TTokens;
    Diags: TDiags;
    Includes: TIncludes;
    Source: string;
    Dialect: TDialect;
    MacroNames: TStringArray;
    ScopedEnums: TTokens;
    Approximate: Boolean;
    MaybeNames: TStringList;
    constructor Create;
    destructor Destroy; override;
    function DocSig: TTokens;
  end;

const
  NodeKindNames: array [TNodeKind] of string = ('File', 'Program', 'ProgramHeader', 'Unit', 'Interface',
      'Implementation', 'InitSection', 'UsesClause', 'LabelSection', 'ConstSection', 'ConstDecl', 'TypeSection',
      'TypeDecl', 'VarSection', 'VarDecl', 'Absolute', 'Routine', 'Params', 'ParamGroup', 'Directives', 'Block',
      'Compound', 'Asm', 'Inline', 'NamedType', 'PointerType', 'ArrayType', 'RecordType', 'FieldList', 'FieldDecl',
      'VariantPart', 'Variant', 'Labels', 'SetType', 'FileType', 'StringType', 'ProcType', 'EnumType', 'SubrangeType',
      'PackedType', 'ObjectType', 'Heritage', 'Section', 'StmtList', 'Empty', 'Assign', 'ProcCall', 'Inherited', 'If',
      'While', 'Repeat', 'For', 'Case', 'CaseBranch', 'CaseElse', 'With', 'Goto', 'Labeled', 'Binary', 'Unary', 'Paren',
      'SetCtor', 'Literal', 'StringLit', 'Designator', 'Name', 'Field', 'Index', 'Deref', 'Args', 'Arg', 'Aggregate',
      'DeclName', 'FinalSection', 'ClassType', 'ClassOf', 'HelperType', 'TypeAlias', 'Specialize', 'GenericParams',
      'Property', 'PropSpec', 'Hints', 'Try', 'Except', 'ExceptHandler', 'Raise', 'ForIn', 'Ignored', 'Error');
  DefaultDefines: array [0..2] of string = ('VER70', 'MSDOS', 'CPU86');
  { fpc -va of FPC 3.2.2, x86_64-linux, -Mobjfpc; macros with a value are defined too }
  ObjFpcDefines: array [0..80] of string = ('FPC_VERSION', 'FPC_RELEASE', 'FPC_PATCH', 'FPC_FULLVERSION',
      'FPC_STACKALIGNMENT', 'CONSOLE', 'CPU64', 'CPUAMD64', 'CPUATHLON64', 'CPUINT64', 'CPUX64', 'CPUX86_64',
      'CPUX86_HAS_CMOV', 'CPUX86_HAS_SSE2', 'CPUX86_HAS_SSEUNIT', 'ENDIAN_LITTLE', 'FPC', 'FPC_ABI_DEFAULT',
      'FPC_DYNARRAYCOPY_FIXED', 'FPC_HAS_CEXTENDED', 'FPC_HAS_CONSTREF', 'FPC_HAS_CPSTRING',
      'FPC_HAS_FEATURE_ANSISTRINGS', 'FPC_HAS_FEATURE_CLASSES', 'FPC_HAS_FEATURE_COMMANDARGS',
      'FPC_HAS_FEATURE_CONSOLEIO', 'FPC_HAS_FEATURE_DYNARRAYS', 'FPC_HAS_FEATURE_DYNLIBS', 'FPC_HAS_FEATURE_EXCEPTIONS',
      'FPC_HAS_FEATURE_EXITCODE', 'FPC_HAS_FEATURE_FILEIO', 'FPC_HAS_FEATURE_HEAP', 'FPC_HAS_FEATURE_INITFINAL',
      'FPC_HAS_FEATURE_OBJECTIVEC1', 'FPC_HAS_FEATURE_OBJECTS', 'FPC_HAS_FEATURE_PROCESSES', 'FPC_HAS_FEATURE_RANDOM',
      'FPC_HAS_FEATURE_RESOURCES', 'FPC_HAS_FEATURE_RTTI', 'FPC_HAS_FEATURE_SOFTFPU', 'FPC_HAS_FEATURE_STACKCHECK',
      'FPC_HAS_FEATURE_SUPPORT', 'FPC_HAS_FEATURE_TEXTIO', 'FPC_HAS_FEATURE_THREADING',
      'FPC_HAS_FEATURE_UNICODESTRINGS', 'FPC_HAS_FEATURE_VARIANTS', 'FPC_HAS_FEATURE_WIDESTRINGS',
      'FPC_HAS_INDIRECT_ENTRY_INFORMATION', 'FPC_HAS_INTERNAL_ABS_INT64', 'FPC_HAS_INTERNAL_ABS_LONG',
      'FPC_HAS_INTERNAL_BSF', 'FPC_HAS_INTERNAL_BSR', 'FPC_HAS_INTERNAL_ROX', 'FPC_HAS_INTERNAL_SAR', 'FPC_HAS_MEMBAR',
      'FPC_HAS_OPERATOR_ENUMERATOR', 'FPC_HAS_RESSTRINITS', 'FPC_HAS_RIP_RELATIVE', 'FPC_HAS_TYPE_DOUBLE',
      'FPC_HAS_TYPE_EXTENDED', 'FPC_HAS_TYPE_SINGLE', 'FPC_HAS_UNICODESTRING', 'FPC_HAS_WINLIKERESOURCES',
      'FPC_LINK_STATIC', 'FPC_LITTLE_ENDIAN', 'FPC_OBJFPC', 'FPC_RTTI_PACKSET1', 'FPC_SETBASE_USED',
      'FPC_STATICRIPFIXED', 'FPC_VARIANTCOPY_FIXED', 'FPC_WIDESTRING_EQUAL_UNICODESTRING', 'FPUSSE64', 'HASUNIX',
      'INTERNAL_BACKTRACE', 'LINUX', 'REGCALL', 'STR_CONCAT_PROCS', 'UNIX', 'VER3', 'VER3_2', 'VER3_2_2');
  RoutineDirectives: array [0..8] of string = ('forward', 'external', 'far', 'near', 'interrupt', 'assembler', 'export',
      'virtual', 'override');
  { procedure directives of FPC 3.2.2 (compiler/pdecsub.pas, proc_direcdata) and hints }
  FpcRoutineDirectives: array [0..50] of string = ('abstract', 'alias', 'assembler', 'cdecl', 'compilerproc', 'cppdecl',
      'cvar', 'deprecated', 'dispid', 'dynamic', 'enumerator', 'experimental', 'export', 'external', 'far', 'far16',
      'final', 'forward', 'hardfloat', 'inline', 'interrupt', 'iocheck', 'local', 'message', 'ms_abi_cdecl',
      'ms_abi_default', 'mwpascal', 'near', 'noreturn', 'nostackframe', 'oldfpccall', 'overload', 'override', 'pascal',
      'platform', 'public', 'register', 'reintroduce', 'rtlproc', 'safecall', 'saveregisters', 'softfloat', 'static',
      'stdcall', 'syscall', 'sysv_abi_cdecl', 'sysv_abi_default', 'unimplemented', 'varargs', 'vectorcall', 'virtual');
  MaxIncludeDepth = 8;
  MaxNesting = 1000;

procedure ParseDirective(const Text: string; out Kind: TDirectiveKind; out Arg: string);

procedure Prepare(const Src: string; const Defines: array of string; Include: TIncludeResolver; const Path: string;
    Owned: TObjectList; out Tokens, Sig: TTokens; out Diags: TDiags; out Includes: TIncludes; var Dialect: TDialect;
    Res: TParseResult = nil; Substitute: Boolean = False; TokenArena: TParseArena = nil);

function DialectDefines(Dialect: TDialect; const Defines: array of string): TStringArray;

function Parse(const Src: string): TParseResult;

function Parse(const Src: string; const Defines: array of string; Include: TIncludeResolver = nil;
    const Path: string = ''; Default: TDialect = dlTP7; Substitute: Boolean = False): TParseResult;

function ParseLibrary(const Src: string; Include: TIncludeResolver; const Path: string;
    Default: TDialect): TParseResult;

function Reconstruct(R: TParseResult): string;

procedure RoutineNames(R: TNode; out Owner, Decl: TNode);

function FieldListOf(T: TNode): TNode;

implementation

uses
  fpenc;

type
  ENestingTooDeep = class(Exception);
  TStop = (stNever, stDeclaration, stAggregate, stParams, stBracket, stArgs);

const
  DeclKw: array [0..12] of string = ('const', 'type', 'var', 'label', 'procedure', 'function', 'constructor',
      'destructor', 'implementation', 'interface', 'unit', 'program', 'uses');
  RelOps: array [0..5] of string = ('=', '<>', '<', '>', '<=', '>=');
  FpcDeclKw: array [0..5] of string = ('resourcestring', 'threadvar', 'initialization', 'finalization', 'operator',
      'exports');
  Visibilities: array [0..3] of string = ('private', 'protected', 'public', 'published');
  HintWords: array [0..3] of string = ('deprecated', 'platform', 'experimental', 'unimplemented');
  CallConventions: array [0..15] of string = ('cdecl', 'cppdecl', 'far16', 'hardfloat', 'interrupt', 'ms_abi_cdecl',
      'ms_abi_default', 'mwpascal', 'oldfpccall', 'pascal', 'register', 'safecall', 'softfloat', 'stdcall',
      'sysv_abi_cdecl', 'sysv_abi_default');
  PropSpecifiers: array [0..9] of string = ('index', 'read', 'write', 'stored', 'default', 'nodefault', 'implements',
      'dispid', 'readonly', 'writeonly');

procedure AddKid(var Kids: TKids; Kid: TObject);
begin
  if Kid = nil then
    Exit;
  SetLength(Kids, Length(Kids) + 1);
  Kids[High(Kids)] := Kid;
end;

procedure AddToken(var Tokens: TTokens; T: TToken);
begin
  SetLength(Tokens, Length(Tokens) + 1);
  Tokens[High(Tokens)] := T;
end;

{ TNode }
procedure CollectTokens(N: TNode; var Acc: TTokens; var Count: SizeInt);
var
  K: TObject;
begin
  for K in N.Kids do
    if K is TNode then
      CollectTokens(TNode(K), Acc, Count)
    else
    begin
      if Count = Length(Acc) then
        SetLength(Acc, 2 * Count + 16);
      Acc[Count] := TToken(K);
      Inc(Count);
    end;
end;

function TNode.Tokens: TTokens;
var
  Count: SizeInt;
begin
  Result := nil;
  Count := 0;
  CollectTokens(Self, Result, Count);
  SetLength(Result, Count);
end;

function TNode.Walk: TNodes;
var
  Stack: TNodes;
  Top, Count, J: SizeInt;
  N: TNode;
begin
  Result := nil;
  Count := 0;
  Stack := [Self];
  Top := 1;
  while Top > 0 do
  begin
    Dec(Top);
    N := Stack[Top];
    if Count = Length(Result) then
      SetLength(Result, 2 * Count + 16);
    Result[Count] := N;
    Inc(Count);
    for J := High(N.Kids) downto 0 do
      if N.Kids[J] is TNode then
      begin
        if Top = Length(Stack) then
          SetLength(Stack, 2 * Top + 16);
        Stack[Top] := TNode(N.Kids[J]);
        Inc(Top);
      end;
  end;
  SetLength(Result, Count);
end;

function TNode.Nodes(AKind: TNodeKind): TNodes;
var
  N: TNode;
begin
  Result := nil;
  for N in Walk do
    if N.Kind = AKind then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := N;
    end;
end;

function TNode.First(AKind: TNodeKind): TNode;
var
  N: TNode;
begin
  for N in Walk do
    if N.Kind = AKind then
      Exit(N);
  Result := nil;
end;

function TNode.Text: string;
var
  T: TToken;
begin
  Result := '';
  for T in Tokens do
    if Result = '' then
      Result := T.Text
    else
      Result := Result + ' ' + T.Text;
end;

function TNode.Sexp: string;
var
  K: TObject;
begin
  Result := '(' + NodeKindNames[Kind];
  for K in Kids do
    if K is TNode then
      Result := Result + ' ' + TNode(K).Sexp
    else if TToken(K).Kind = tkString then
      Result := Result + ' ' + PyRepr(TToken(K).Text)
    else
      Result := Result + ' ' + TToken(K).Text;
  Result := Result + ')';
end;

function TNode.Dump(Depth: Integer): string;
var
  Pad: string;
  K: TObject;
begin
  Pad := StringOfChar(' ', 2 * Depth);
  Result := Pad + NodeKindNames[Kind];
  for K in Kids do
    if K is TNode then
      Result := Result + LineEnding + TNode(K).Dump(Depth + 1)
    else
      Result := Result + LineEnding + Pad + '  ' + TokenKindNames[TToken(K).Kind] + ' ' + PyRepr(TToken(K).Text);
end;

{ TParseResult }
constructor TParseResult.Create;
begin
  FNodes := TParseArena.Create(TNode);
  FTokens := TParseArena.Create(TToken);
end;

destructor TParseResult.Destroy;
begin
  MaybeNames.Free;
  FNodes.Free;
  FTokens.Free;
  inherited Destroy;
end;

function TParseResult.DocSig: TTokens;
var
  T: TToken;
begin
  if not FDocSigDone then
  begin
    if Includes = nil then
      FDocSig := Sig
    else
      for T in Sig do
        if T.Via = nil then
          AddToken(FDocSig, T);
    FDocSigDone := True;
  end;
  Result := FDocSig;
end;

{ directives and conditional compilation }
function IsSwitchList(const S: string): Boolean;
var
  I: SizeInt;

function Pair: Boolean;
begin
  Result := (I < Length(S)) and (S[I] in ['A'..'Z', 'a'..'z']) and (S[I + 1] in ['+', '-']);
  if Result then
    Inc(I, 2);
end;

procedure SkipSpace;
var
  L: SizeInt;
begin
  repeat
    L := SpaceLen(S, I);
    Inc(I, L);
  until L = 0;
end;
begin
  I := 1;
  if not Pair then
    Exit(False);
  while I <= Length(S) do
  begin
    SkipSpace;
    if (I > Length(S)) or (S[I] <> ',') then
      Exit(False);
    Inc(I);
    SkipSpace;
    if not Pair then
      Exit(False);
  end;
  Result := True;
end;

procedure ParseDirective(const Text: string; out Kind: TDirectiveKind; out Arg: string);
var
  Inner, Name, Rest: string;
  I, Start: SizeInt;
begin
  if (Text <> '') and (Text[1] = '{') then
    Inner := Copy(Text, 3, Length(Text) - 3)
  else
    Inner := Copy(Text, 4, Length(Text) - 5);
  I := 1;
  while SpaceLen(Inner, I) > 0 do
    Inc(I, SpaceLen(Inner, I));
  Start := I;
  while (I <= Length(Inner)) and (Inner[I] in ['A'..'Z', 'a'..'z']) do
    Inc(I);
  Kind := dkOther;
  Arg := '';
  if I = Start then
    Exit;
  Name := UpperCase(Copy(Inner, Start, I - Start));
  Rest := StripSpace(Copy(Inner, I, MaxInt));
  if (Name = 'IFDEF') or (Name = 'IFNDEF') or (Name = 'DEFINE') or (Name = 'UNDEF') then
  begin
    if Name = 'IFDEF' then
      Kind := dkIfdef
    else if Name = 'IFNDEF' then
      Kind := dkIfndef
    else if Name = 'DEFINE' then
      Kind := dkDefine
    else
      Kind := dkUndef;
    Arg := UpperText(FirstWord(Rest));
  end
  else if Name = 'IFOPT' then
  begin
    Kind := dkIfopt;
    Arg := UpperText(StringReplace(Rest, ' ', '', [rfReplaceAll]));
  end
  else if Name = 'ELSE' then
    Kind := dkElse
  else if Name = 'ENDIF' then
    Kind := dkEndif
  else if (Name = 'IF') or (Name = 'ELSEIF') then
  begin
    if Name = 'IF' then
      Kind := dkIf
    else
      Kind := dkElseIf;
    Arg := Rest;
  end
  else if Name = 'IFEND' then
    Kind := dkIfEnd
  else if (Name = 'INCLUDE') or ((Name = 'I') and (Rest <> '') and not (Rest[1] in ['+', '-'])) then
  begin
    Kind := dkInclude;
    Arg := Rest;
  end
  else if (Name = 'L') and (Rest <> '') and not (Rest[1] in ['+', '-']) then
  begin
    Kind := dkLink;
    Arg := Rest;
  end
  else if (Length(Name) = 1) and IsSwitchList(Name + Rest) then
  begin
    Kind := dkSwitch;
    Arg := Name + Rest;
  end
  else
    Arg := Rest;
end;

function DialectDefines(Dialect: TDialect; const Defines: array of string): TStringArray;
var
  D, X: string;
  Default: Boolean;
begin
  Result := nil;
  if Dialect <> dlTP7 then
    for D in ObjFpcDefines do
      if D <> 'FPC_OBJFPC' then
        Result := Concat(Result, [D]);
  case Dialect of
    dlObjFpc: Result := Concat(Result, ['FPC_OBJFPC']);
    dlDelphi: Result := Concat(Result, ['FPC_DELPHI']);
  end;
  for D in Defines do
  begin
    Default := False;
    if Dialect <> dlTP7 then
      for X in DefaultDefines do
        Default := Default or (UpperText(D) = X);
    if not Default then
      Result := Concat(Result, [D]);
  end;
end;

type
  TPreKind = (pkUnknown, pkInt, pkStr, pkBool);
  TPreVal = record
    Kind: TPreKind;
    I: Int64;
    S: string;
  end;

function PreUnknown: TPreVal;
begin
  Result.Kind := pkUnknown;
  Result.I := 0;
  Result.S := '';
end;

function PreInt(V: Int64): TPreVal;
begin
  Result := PreUnknown;
  Result.Kind := pkInt;
  Result.I := V;
end;

function PreBool(V: Boolean): TPreVal;
begin
  Result := PreUnknown;
  Result.Kind := pkBool;
  Result.I := Ord(V);
end;

{ the preprocessor expressions of FPC 3.2.2 (compiler/scanner.pas): defined(), macros with a value, numbers,
  strings; declared(), constants of the program and sizeof() of other types need the symbol table: unknown }
function EvalCondition(const Expr: string; Defs, Macros: TStringList; Dialect: TDialect; out Approx: Boolean): TPreVal;
const
  Sizes: array [0..30] of string = ('BYTE=1', 'SHORTINT=1', 'CHAR=1', 'ANSICHAR=1', 'BOOLEAN=1', 'WORD=2', 'SMALLINT=2',
      'WIDECHAR=2', 'LONGINT=4', 'LONGWORD=4', 'CARDINAL=4', 'DWORD=4', 'SINGLE=4', 'INT64=8', 'QWORD=8', 'DOUBLE=8',
      'POINTER=8', 'SIZEINT=8', 'SIZEUINT=8', 'PTRINT=8', 'PTRUINT=8', 'NATIVEINT=8', 'NATIVEUINT=8', 'COMP=8',
      'CURRENCY=8', 'EXTENDED=10', 'VALREAL=10', 'TMETHOD=16', 'REAL=8', 'CODEPOINTER=8', 'INTEGER=0');
  Values: array [0..4] of string = ('FPC_VERSION=3', 'FPC_RELEASE=2', 'FPC_PATCH=2', 'FPC_FULLVERSION=30202',
      'FPC_STACKALIGNMENT=16');
var
  P: SizeInt;
  Tok: string;
  TokKind: Char;

procedure Next;
var
  Start: SizeInt;
begin
  while (P <= Length(Expr)) and (Expr[P] in [' ', #9, #13, #10]) do
    Inc(P);
  Tok := '';
  TokKind := #0;
  if P > Length(Expr) then
    Exit;
  Start := P;
  case Expr[P] of
    'A'..'Z', 'a'..'z', '_': begin
      while (P <= Length(Expr)) and (Expr[P] in ['A'..'Z', 'a'..'z', '_', '0'..'9']) do
        Inc(P);
      TokKind := 'i';
    end;
    '0'..'9', '$', '%', '&': begin
      Inc(P);
      while (P <= Length(Expr)) and (Expr[P] in ['0'..'9', 'A'..'F', 'a'..'f']) do
        Inc(P);
      TokKind := 'n';
    end;
    '''': begin
      Inc(P);
      while (P <= Length(Expr)) and (Expr[P] <> '''') do
        Inc(P);
      Inc(P);
      TokKind := 's';
    end;
    '<', '>': begin
      Inc(P);
      if (P <= Length(Expr)) and (Expr[P] in ['=', '>']) then
        Inc(P);
      TokKind := 'o';
    end;
    else
      Inc(P);
      TokKind := 'o';
  end;
  Tok := Copy(Expr, Start, P - Start);
end;

function IsWord(const W: string): Boolean;
begin
  Result := (TokKind = 'i') and SameText(Tok, W);
end;

function Lookup(const Table: array of string; const Key: string; out V: Int64): Boolean;
var
  E: string;
begin
  for E in Table do
    if Copy(E, 1, Pos('=', E) - 1) = Key then
    begin
      V := StrToInt64(Copy(E, Pos('=', E) + 1, MaxInt));
      Exit(True);
    end;
  Result := False;
end;

function Truth(const V: TPreVal; out B: Boolean): Boolean;
begin
  Result := V.Kind = pkBool;
  B := V.I <> 0;
end;

function Compare(const A, B: TPreVal; const Op: string): TPreVal;
var
  C: Integer;
begin
  if (A.Kind = pkUnknown) or (B.Kind = pkUnknown) or (A.Kind <> B.Kind) then
    Exit(PreUnknown);
  if A.Kind = pkStr then
    C := CompareStr(A.S, B.S)
  else if A.I < B.I then
    C := -1
  else if A.I > B.I then
    C := 1
  else
    C := 0;
  if Op = '=' then
    Result := PreBool(C = 0)
  else if Op = '<>' then
    Result := PreBool(C <> 0)
  else if Op = '<' then
    Result := PreBool(C < 0)
  else if Op = '>' then
    Result := PreBool(C > 0)
  else if Op = '<=' then
    Result := PreBool(C <= 0)
  else
    Result := PreBool(C >= 0);
end;

function Expression: TPreVal; forward;

function Factor: TPreVal;
var
  Name: string;
  V: Int64;
  B: Boolean;
begin
  Result := PreUnknown;
  if IsWord('not') then
  begin
    Next;
    Result := Factor();
    if Truth(Result, B) then
      Result := PreBool(not B)
    else
      Result := PreUnknown;
  end
  else if IsWord('defined') or IsWord('undefined') then
  begin
    B := IsWord('defined');
    Next;
    if Tok = '(' then
      Next;
    Name := UpperText(Tok);
    Next;
    if Tok = ')' then
      Next;
    Result := PreBool((Defs.IndexOf(Name) >= 0) = B);
  end
  else if IsWord('sizeof') or IsWord('declared') or IsWord('high') or IsWord('low') or IsWord('ord')
      or IsWord('option') then
  begin
    Name := UpperText(Tok);
    Next;
    if Tok = '(' then
    begin
      Next;
      if (Name = 'SIZEOF') and (TokKind = 'i') and Lookup(Sizes, UpperText(Tok), V) then
      begin
        if V = 0 then
          if Dialect = dlFpc then
            V := 2
          else
            V := 4;
        Result := PreInt(V);
      end
      else if Name = 'DECLARED' then
        Result := PreBool(False);
      Approx := True;
      while (Tok <> ')') and (Tok <> '') do
        Next;
      Next;
    end;
  end
  else if IsWord('true') or IsWord('false') then
  begin
    Result := PreBool(IsWord('true'));
    Next;
  end
  else if TokKind = 'i' then
  begin
    if Lookup(Values, UpperText(Tok), V) then
      Result := PreInt(V)
    else if (Macros <> nil) and (Macros.IndexOfName(UpperText(Tok)) >= 0)
        and TryStrToInt64(Macros.Values[UpperText(Tok)], V) then
      Result := PreInt(V)
    else
      Approx := True;
    Next;
  end
  else if TokKind = 'n' then
  begin
    Result := PreInt(StrToInt64Def(Tok, 0));
    Next;
  end
  else if TokKind = 's' then
  begin
    Result := PreUnknown;
    Result.Kind := pkStr;
    Result.S := Copy(Tok, 2, Length(Tok) - 2);
    Next;
  end
  else if Tok = '(' then
  begin
    Next;
    Result := Expression;
    if Tok = ')' then
      Next;
  end
  else
    Next;
end;

function Term: TPreVal;
var
  R: TPreVal;
  A, B: Boolean;
  Op: string;
begin
  Result := Factor();
  while IsWord('and') or IsWord('div') or IsWord('mod') or (Tok = '*') do
  begin
    Op := LowerCase(Tok);
    Next;
    R := Factor();
    if Op = 'and' then
    begin
      if (Truth(Result, A) and not A) or (Truth(R, B) and not B) then
        Result := PreBool(False)
      else if Truth(Result, A) and Truth(R, B) then
        Result := PreBool(True)
      else
        Result := PreUnknown;
    end
    else if (Result.Kind = pkInt) and (R.Kind = pkInt) and not ((Op <> '*') and (R.I = 0)) then
    begin
      if Op = '*' then
        Result := PreInt(Result.I * R.I)
      else if Op = 'div' then
        Result := PreInt(Result.I div R.I)
      else
        Result := PreInt(Result.I mod R.I);
    end
    else
      Result := PreUnknown;
  end;
end;

function Simple: TPreVal;
var
  R: TPreVal;
  A, B: Boolean;
  Op: string;
begin
  Result := Term;
  while IsWord('or') or IsWord('xor') or (Tok = '+') or (Tok = '-') do
  begin
    Op := LowerCase(Tok);
    Next;
    R := Term;
    if Op = 'or' then
    begin
      if (Truth(Result, A) and A) or (Truth(R, B) and B) then
        Result := PreBool(True)
      else if Truth(Result, A) and Truth(R, B) then
        Result := PreBool(False)
      else
        Result := PreUnknown;
    end
    else if Op = 'xor' then
    begin
      if Truth(Result, A) and Truth(R, B) then
        Result := PreBool(A <> B)
      else
        Result := PreUnknown;
    end
    else if (Result.Kind = pkInt) and (R.Kind = pkInt) then
    begin
      if Op = '+' then
        Result := PreInt(Result.I + R.I)
      else
        Result := PreInt(Result.I - R.I);
    end
    else
      Result := PreUnknown;
  end;
end;

function Expression: TPreVal;
var
  Op: string;
begin
  Result := Simple;
  while (Tok = '=') or (Tok = '<>') or (Tok = '<') or (Tok = '>') or (Tok = '<=') or (Tok = '>=') do
  begin
    Op := Tok;
    Next;
    Result := Compare(Result, Simple, Op);
  end;
end;
begin
  Approx := False;
  P := 1;
  Tok := '';
  Next;
  Result := Expression;
  if Tok <> '' then
    Result := PreUnknown;
  if Result.Kind <> pkBool then
    Approx := True;
end;

procedure Prepare(const Src: string; const Defines: array of string; Include: TIncludeResolver; const Path: string;
    Owned: TObjectList; out Tokens, Sig: TTokens; out Diags: TDiags; out Includes: TIncludes; var Dialect: TDialect;
    Res: TParseResult; Substitute: Boolean; TokenArena: TParseArena);
type
  TCond = record
    ParentActive, Taken, Approx: Boolean;
    Opener: TToken;
  end;
var
  Defs: TStringList;
  Switches: array ['A'..'Z'] of Char;
  Scoped: Boolean;
  Stack: array of TCond;
  Active: Boolean;
  LeadingStart: SizeInt;
  D: string;
  C: TCond;
  TokCount, SigCount: SizeInt;
  WordMacros, MacroVals: TStringList;
  Given: TStringArray;
  Global, ModeSet: Boolean;
  Lx: TLexer;

procedure AddDiag(T: TToken; const Msg: string);
begin
  SetLength(Diags, Length(Diags) + 1);
  Diags[High(Diags)].Token := T;
  Diags[High(Diags)].Message := Msg;
end;

procedure AddInclude(T: TToken; const Name, IncPath: string; Resolved: Boolean);
begin
  SetLength(Includes, Length(Includes) + 1);
  Includes[High(Includes)].Token := T;
  Includes[High(Includes)].Name := Name;
  Includes[High(Includes)].Path := IncPath;
  Includes[High(Includes)].Resolved := Resolved;
end;

procedure AddMacro(const Text: string);
var
  Body, Name, Value: string;
  P: SizeInt;
  Toks: TTokens;
  Single: Boolean;
begin
  if Copy(Text, 1, 1) = '{' then
    Body := Copy(Text, 3, Length(Text) - 3)
  else
    Body := Copy(Text, 4, Length(Text) - 5);
  P := Pos(':=', Body);
  Name := UpperText(StripSpace(Copy(Body, 1, P - 1)));
  Name := StripSpace(Copy(Name, Length('DEFINE') + 1, MaxInt));
  Value := StripSpace(Copy(Body, P + 2, MaxInt));
  if Name = '' then
    Exit;
  if Res <> nil then
    Res.MacroNames := Concat(Res.MacroNames, [LowerText(Name)]);
  if MacroVals = nil then
  begin
    MacroVals := TStringList.Create;
    MacroVals.CaseSensitive := True;
  end;
  MacroVals.Values[Name] := Value;
  if not Substitute then
    Exit;
  if WordMacros = nil then
  begin
    WordMacros := TStringList.Create;
    WordMacros.CaseSensitive := True;
    WordMacros.Sorted := True;
    WordMacros.Duplicates := dupIgnore;
  end;
  Toks := Lex(Value);
  Single := Length(Toks) = 2;
  FreeTokens(Toks);
  if (Value <> '') and (Value[1] in ['A'..'Z', 'a'..'z', '_']) and Single then
    WordMacros.Add(Name)
  else
  begin
    P := WordMacros.IndexOf(Name);
    if P >= 0 then
      WordMacros.Delete(P);
  end;
end;

function InApprox: Boolean;
var
  C: TCond;
begin
  for C in Stack do
    if C.Approx then
      Exit(True);
  Result := False;
end;

procedure Expand(T: TToken);
var
  Name, V: string;
begin
  Name := UpperText(T.Text);
  if WordMacros.IndexOf(Name) < 0 then
    Exit;
  V := MacroVals.Values[Name];
  if V = '' then
    Exit;
  T.Text := V;
  if IsReserved(V, Dialect) then
    T.Kind := tkKW;
end;

procedure Reclassify(T: TToken);
begin
  if T.Kind in [tkIdent, tkKW] then
    if IsReserved(T.Text, Dialect) then
      T.Kind := tkKW
    else
      T.Kind := tkIdent;
end;

procedure SwitchMode(T: TToken; Mode: TDialect);
var
  D: string;
  J: SizeInt;
begin
  if not Global then
    Exit;
  if ModeSet then
  begin
    AddDiag(T, 'mode switch is not allowed here');
    Exit;
  end;
  ModeSet := True;
  for D in DialectDefines(Dialect, Given) do
    if Defs.IndexOf(UpperText(D)) >= 0 then
      Defs.Delete(Defs.IndexOf(UpperText(D)));
  for D in DialectDefines(Mode, Given) do
    Defs.Add(UpperText(D));
  Dialect := Mode;
  for J := 0 to TokCount - 1 do
    Reclassify(Tokens[J]);
  for J := 0 to SigCount - 1 do
    Reclassify(Sig[J]);
end;

procedure AddTok(T: TToken);
begin
  if TokCount = Length(Tokens) then
    SetLength(Tokens, 2 * TokCount + 64);
  Tokens[TokCount] := T;
  Inc(TokCount);
end;

procedure AddSig(T: TToken);
begin
  if SigCount = Length(Sig) then
    SetLength(Sig, 2 * SigCount + 64);
  Sig[SigCount] := T;
  Inc(SigCount);
end;

function InChain(const P: string; const Chain: TStringArray): Boolean;
var
  S: string;
begin
  for S in Chain do
    if (S <> '') and SameFileName(ExpandFileName(P), ExpandFileName(S)) then
      Exit(True);
  Result := False;
end;

procedure ApplySwitches(const Arg: string);
var
  I: SizeInt;
begin
  I := 1;
  while I < Length(Arg) do
    if (Arg[I] in ['A'..'Z', 'a'..'z']) and (Arg[I + 1] in ['+', '-']) then
    begin
      Switches[UpCase(Arg[I])] := Arg[I + 1];
      Inc(I, 2);
    end
    else
      Inc(I);
end;

procedure Feed(Lx: TLexer; const Chain: TStringArray; Via: TToken);
var
  Own, Cond, Got: Boolean;
  Val: TPreVal;
  Approx: Boolean;
  T: TToken;
  Kind: TDirectiveKind;
  Arg, IncPath, IncText: string;
  Sub: TLexer;
  Mode: TDialect;
  Count: SizeInt;
begin
  Own := Via = nil;
  Count := 0;
  repeat
    Lx.Dialect := Dialect;
    if not Own and (TokenArena <> nil) then
      Lx.SkipLayout(Count);
    T := Lx.Next;
    T.Idx := Count;
    Inc(Count);
    if Own then
      AddTok(T)
    else
    begin
      if TokenArena = nil then
        Owned.Add(T);
      if T.Kind = tkEOF then
        Break;
    end;
    T.Leading := nil;
    if not Own then
    begin
      T.Via := Via;
      T.FileName := Chain[High(Chain)];
    end;
    if T.Kind = tkDirective then
    begin
      ParseDirective(T.Text, Kind, Arg);
      if (Dialect = dlTP7) and (Kind in [dkIf, dkElseIf, dkIfEnd]) then
        Kind := dkOther
      else if Kind = dkIfEnd then
        Kind := dkEndif;
      case Kind of
        dkIfdef, dkIfndef, dkIfopt, dkIf: begin
          T.Active := Active;
          if Kind = dkIfdef then
            Cond := Defs.IndexOf(Arg) >= 0
          else if Kind = dkIfndef then
            Cond := Defs.IndexOf(Arg) < 0
          else if Kind = dkIf then
          begin
            Val := EvalCondition(Arg, Defs, MacroVals, Dialect, Approx);
            Cond := (Val.Kind = pkBool) and (Val.I <> 0);
            if Active and (Res <> nil) and Approx then
              Res.Approximate := True;
          end
          else
            Cond := (Length(Arg) = 2) and (Arg[1] in ['A'..'Z']) and (Switches[Arg[1]] = Arg[2]);
          SetLength(Stack, Length(Stack) + 1);
          Stack[High(Stack)].ParentActive := Active;
          Stack[High(Stack)].Taken := Active and Cond;
          Stack[High(Stack)].Opener := T;
          Stack[High(Stack)].Approx := (Kind = dkIf) and Approx;
          Active := Active and Cond;
        end;
        dkElseIf:
          if Stack = nil then
          begin
            AddDiag(T, '{$ELSEIF} without {$IF}');
            T.Active := Active;
          end
          else
          begin
            T.Active := Stack[High(Stack)].ParentActive;
            Val := EvalCondition(Arg, Defs, MacroVals, Dialect, Approx);
            Stack[High(Stack)].Approx := Stack[High(Stack)].Approx or Approx;
            if Stack[High(Stack)].ParentActive and not Stack[High(Stack)].Taken and (Res <> nil) and Approx then
              Res.Approximate := True;
            Active := Stack[High(Stack)].ParentActive and not Stack[High(Stack)].Taken and (Val.Kind = pkBool)
                and (Val.I <> 0);
            Stack[High(Stack)].Taken := Stack[High(Stack)].Taken or Active;
          end;
        dkElse:
          if Stack = nil then
          begin
            AddDiag(T, '{$ELSE} without {$IFDEF}');
            T.Active := Active;
          end
          else
          begin
            T.Active := Stack[High(Stack)].ParentActive;
            Active := Stack[High(Stack)].ParentActive and not Stack[High(Stack)].Taken;
            Stack[High(Stack)].Taken := Stack[High(Stack)].Taken or Active;
          end;
        dkEndif:
          if Stack = nil then
          begin
            AddDiag(T, '{$ENDIF} without {$IFDEF}');
            T.Active := Active;
          end
          else
          begin
            T.Active := Stack[High(Stack)].ParentActive;
            Active := Stack[High(Stack)].ParentActive;
            SetLength(Stack, Length(Stack) - 1);
          end;
        else
          T.Active := Active;
          if Active then
            case Kind of
              dkDefine: begin
                if (Dialect <> dlTP7) and (Pos(':=', T.Text) > 0) then
                  AddMacro(T.Text);
                if Pos(':=', Arg) > 0 then
                  Arg := Copy(Arg, 1, Pos(':=', Arg) - 1);
                Defs.Add(Arg);
              end;
              dkUndef:
                if Defs.IndexOf(Arg) >= 0 then
                  Defs.Delete(Defs.IndexOf(Arg));
              dkInclude: begin
                Got := Assigned(Include) and (Length(Chain) <= MaxIncludeDepth)
                    and Include(Arg, Chain[High(Chain)], IncPath, IncText);
                if Got and InChain(IncPath, Chain) then
                  Got := False;
                if not Got then
                  if Own then
                    AddInclude(T, Arg, '', False)
                  else
                    AddInclude(Via, Arg, '', False)
                else
                begin
                  if Own then
                    AddInclude(T, Arg, IncPath, True)
                  else
                    AddInclude(Via, Arg, IncPath, True);
                  Sub := TLexer.Create(IncText, Dialect, TokenArena);
                  try
                    if Own then
                      Feed(Sub, Concat(Chain, [IncPath]), T)
                    else
                      Feed(Sub, Concat(Chain, [IncPath]), Via);
                  finally
                    Sub.Free;
                  end;
                  Continue;
                end;
              end;
              dkSwitch: ApplySwitches(Arg);
              dkOther:
                if ModeDirective(T.Text, Mode) then
                  SwitchMode(T, Mode)
                else if (Dialect <> dlTP7) and (Pos('SCOPEDENUMS', UpperText(T.Text)) in [3, 4]) then
                  Scoped := (Pos(' ON', UpperText(T.Text)) > 0) or (Pos('+', T.Text) > 0);
            end;
      end;
      Continue;
    end;
    T.Active := Active;
    if Substitute and Active and (T.Kind = tkIdent) and (WordMacros <> nil) then
      Expand(T);
    if not Active and (T.Kind = tkIdent) and (Res <> nil) and InApprox then
    begin
      if Res.MaybeNames = nil then
      begin
        Res.MaybeNames := TStringList.Create;
        Res.MaybeNames.Sorted := True;
        Res.MaybeNames.Duplicates := dupIgnore;
        Res.MaybeNames.CaseSensitive := True;
      end;
      Res.MaybeNames.Add(LowerText(T.Text));
    end;
    if (T.Kind = tkEOF) or (Active and not (T.Kind in Trivia)) then
    begin
      if Own then
      begin
        if T.Idx > LeadingStart then
          T.Leading := Copy(Tokens, LeadingStart, T.Idx - LeadingStart);
        LeadingStart := TokCount;
      end;
      if Scoped and (Res <> nil) and (T.Text = '(') then
        AddToken(Res.ScopedEnums, T);
      if Global and not ContinuesHeader(T) then
        Global := False;
      AddSig(T);
    end;
  until T.Kind = tkEOF;
end;
begin
  Tokens := nil;
  Sig := nil;
  Diags := nil;
  Includes := nil;
  Stack := nil;
  LeadingStart := 0;
  TokCount := 0;
  SigCount := 0;
  Given := nil;
  for D in Defines do
    Given := Concat(Given, [D]);
  Global := True;
  ModeSet := False;
  Active := True;
  WordMacros := nil;
  MacroVals := nil;
  Defs := TStringList.Create;
  try
    Defs.CaseSensitive := True;
    Defs.Sorted := True;
    Defs.Duplicates := dupIgnore;
    for D in DialectDefines(Dialect, Given) do
      Defs.Add(UpperText(D));
    FillChar(Switches, SizeOf(Switches), 0);
    Scoped := False;
    ApplySwitches('A+B-D+E+F-G-I+L+N-O-P-Q-R-S+T-V+X+Y+');
    Lx := TLexer.Create(Src, Dialect, TokenArena);
    try
      Feed(Lx, [Path], nil);
    finally
      Lx.Free;
    end;
  finally
    Defs.Free;
    WordMacros.Free;
    MacroVals.Free;
  end;
  SetLength(Tokens, TokCount);
  SetLength(Sig, SigCount);
  for C in Stack do
    AddDiag(C.Opener, 'conditional directive is never closed with {$ENDIF}');
end;

{ helpers on the tree }
procedure RoutineNames(R: TNode; out Owner, Decl: TNode);
var
  K: TKids;
  B: Integer;
begin
  K := R.Kids;
  Owner := nil;
  Decl := nil;
  B := 1;
  while (B < Length(K)) and (K[B] is TToken) do
    Inc(B);
  if (Length(K) > B + 2) and (K[B] is TNode) and (TNode(K[B]).Kind = nkName) and (K[B + 1] is TToken)
      and (TToken(K[B + 1]).Text = '.') then
  begin
    Owner := TNode(K[B]);
    if K[B + 2] is TNode then
      Decl := TNode(K[B + 2]);
  end
  else if (Length(K) > B) and (K[B] is TNode) then
    Decl := TNode(K[B]);
end;

function FieldListOf(T: TNode): TNode;
var
  K: TObject;
begin
  for K in T.Kids do
    if (K is TNode) and (TNode(K).Kind = nkFieldList) then
      Exit(TNode(K));
  Result := nil;
end;

{ the parser }
type
  TParser = class
  private
    T: TTokens;
    I: SizeInt;
    Depth: Integer;
    Arena: TParseArena;
    LibraryExports: Boolean;
    function FlatBody: TNode;
  public
    Diags: TDiags;
    Dialect: TDialect;
    ClassDepth: Integer;
    PendingEq: Boolean;
    function Fpc: Boolean;
    function DeclKwAt: Boolean;
    function AtMember: Boolean;
    function AtVarModifier: Boolean;
    procedure Hints(var Kids: TKids);
    function GenericParams: TNode;
    function SpecializeType: TNode;
    function Heritage: TNode;
    function ClassTypeSpec: TNode;
    function HelperType: TNode;
    function PropertyDecl: TNode;
    function TryStmt: TNode;
    function RaiseStmt: TNode;
    function DesignatorFrom(First: TNode): TNode;
    function Power: TNode;
    function Shift: Boolean;
    function AtCtrlChar: Boolean;
    constructor Create(const ASig: TTokens; const ADiags: TDiags; AArena: TParseArena; ADialect: TDialect);
    function NewNode(Kind: TNodeKind; const Kids: array of TObject): TNode;
    procedure Enter;
    procedure Leave;
    function Cur: TToken;
    function La(K: SizeInt): TToken;
    function Take: TToken;
    function Eof: Boolean;
    function Kw(const Names: array of string; K: SizeInt = 0): Boolean;
    function Sym(const S: array of string; K: SizeInt = 0): Boolean;
    function Ident(K: SizeInt = 0): Boolean;
    function Idn(const Names: array of string; K: SizeInt = 0): Boolean;
    function Lbr(K: SizeInt = 0): Boolean;
    function Rbr(K: SizeInt = 0): Boolean;
    procedure AddDiag(Token: TToken; const Msg: string);
    procedure Diag(const Msg: string);
    function WantKw(var Kids: TKids; const Name: string): Boolean;
    function WantSym(var Kids: TKids; const S: array of string): Boolean;
    procedure Semi(var Kids: TKids);
    function Stopped(Stop: TStop): Boolean;
    function ErrorSkip(Stop: TStop = stNever; AtLeastOne: Boolean = True): TNode;
    function DeclName: TNode;
    function Name: TNode;
    function QualifiedName: TNode;
    function ParseFile: TNode;
    function ProgramFile: TNode;
    function UsesClause: TNode;
    function UnitFile: TNode;
    procedure Declarations(var Kids: TKids; InInterface: Boolean);
    function LabelSection: TNode;
    function ConstSection: TNode;
    function TypeSection: TNode;
    function VarSection: TNode;
    function ConstValue: TNode;
    function LooksLikeAggregate: Boolean;
    function NestedAggregate: Boolean;
    function Aggregate: TNode;
    function Params(const Close: string = ')'): TNode;
    function Routine(InInterface: Boolean): TNode;
    function InlineCode: TNode;
    function Block: TNode;
    function TypeSpec: TNode;
    function LooksLikeEnum: Boolean;
    function LooksLikeRange: Boolean;
    function GenericOwner: Boolean;
    procedure TakeTypeArgs(var Kids: TKids);
    function ObjectType: TNode;
    function FieldList(Methods: Boolean = False): TNode;
    function VariantPart: TNode;
    function LabelList: TNode;
    function Compound: TNode;
    function AsmBlock: TNode;
    function AtStop(const Stops: array of string): Boolean;
    function StmtList(const Stops: array of string): TNode;
    function Statement: TNode;
    function Inherited_: TNode;
    function CaseStmt: TNode;
    function Expr: TNode;
    function SimpleExpr: TNode;
    function Term: TNode;
    function Factor: TNode;
    function SetCtor: TNode;
    function Designator: TNode;
  end;

constructor TParser.Create(const ASig: TTokens; const ADiags: TDiags; AArena: TParseArena; ADialect: TDialect);
begin
  T := ASig;
  Dialect := ADialect;
  Diags := ADiags;
  Arena := AArena;
end;

function TParser.Fpc: Boolean;
begin
  Result := Dialect <> dlTP7;
end;

function TParser.DeclKwAt: Boolean;
begin
  Result := Kw(DeclKw) or (Fpc and Kw(FpcDeclKw));
end;

function TParser.AtVarModifier: Boolean;
begin
  Result := (ClassDepth = 0)
      and (Idn(['cvar', 'external', 'export']) or (Idn(['public']) and (Sym([';'], 1) or Idn(['name'], 1))))
      and not Sym(['=', ':', ','], 1);
end;

function TParser.AtMember: Boolean;
begin
  Result := (ClassDepth > 0) and (Idn(Visibilities) or Idn(['strict'])) and not Sym(['=', ':', ','], 1);
end;

procedure TParser.Hints(var Kids: TKids);
var
  H: TKids;
begin
  if not Fpc then
    Exit;
  H := nil;
  while Idn(HintWords) or Kw(['library']) do
  begin
    if Idn(['deprecated']) and (La(1).Kind = tkString) then
      AddKid(H, Take);
    AddKid(H, Take);
  end;
  if H <> nil then
    AddKid(Kids, NewNode(nkHints, H));
end;

function TParser.GenericParams: TNode;
var
  K: TKids;
  P: SizeInt;
begin
  K := nil;
  AddKid(K, Take);
  while not Eof and not Sym(['>', '>=']) do
  begin
    P := I;
    AddKid(K, DeclName);
    if Sym([':']) then
    begin
      AddKid(K, Take);
      while Ident or Kw(['class', 'record', 'constructor', 'interface', 'object']) do
      begin
        if Idn(['specialize']) then
          AddKid(K, SpecializeType)
        else if Ident then
          AddKid(K, QualifiedName)
        else
          AddKid(K, Take);
        if not Sym([',']) then
          Break;
        AddKid(K, Take);
      end;
    end;
    if Sym([',', ';']) then
      AddKid(K, Take)
    else if (I = P) or Sym(['>=']) then
      Break;
  end;
  if Sym(['>=']) then
  begin
    AddKid(K, Take);
    PendingEq := True;
  end
  else
    WantSym(K, ['>']);
  Result := NewNode(nkGenericParams, K);
end;

function TParser.SpecializeType: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  AddKid(K, QualifiedName);
  if WantSym(K, ['<']) then
  begin
    while True do
    begin
      AddKid(K, TypeSpec());
      if not Sym([',']) then
        Break;
      AddKid(K, Take);
    end;
    WantSym(K, ['>']);
  end;
  Result := NewNode(nkSpecialize, K);
end;

function TParser.Heritage: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  while True do
  begin
    if Idn(['specialize']) then
      AddKid(K, SpecializeType)
    else
      AddKid(K, QualifiedName);
    if not Sym([',']) then
      Break;
    AddKid(K, Take);
  end;
  WantSym(K, [')']);
  Result := NewNode(nkHeritage, K);
end;

function TParser.ClassTypeSpec: TNode;
var
  K, G: TKids;
begin
  K := nil;
  AddKid(K, Take);
  if Idn(['sealed', 'abstract']) then
    AddKid(K, Take);
  if Sym(['(']) then
    AddKid(K, Heritage);
  if Sym([';']) then
    Exit(NewNode(nkClassType, K));
  if Lbr and (La(1).Kind in [tkString, tkIdent]) and Rbr(2) then
  begin
    G := nil;
    AddKid(G, Take);
    AddKid(G, Take);
    AddKid(G, Take);
    AddKid(K, NewNode(nkLiteral, G));
  end;
  Inc(ClassDepth);
  AddKid(K, FieldList(True));
  Dec(ClassDepth);
  WantKw(K, 'end');
  Result := NewNode(nkClassType, K);
end;

function TParser.HelperType: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  AddKid(K, Take);
  if Sym(['(']) then
    AddKid(K, Heritage);
  if Idn(['for']) or Kw(['for']) then
    AddKid(K, Take)
  else
    Diag('expected ''for''');
  AddKid(K, QualifiedName);
  Inc(ClassDepth);
  AddKid(K, FieldList(True));
  Dec(ClassDepth);
  WantKw(K, 'end');
  Result := NewNode(nkHelperType, K);
end;

function TParser.PropertyDecl: TNode;
var
  K, S: TKids;
  W: string;
begin
  K := nil;
  if Kw(['class']) then
    AddKid(K, Take);
  if Kw(['property']) then
    AddKid(K, Take);
  AddKid(K, DeclName);
  if Lbr then
    AddKid(K, Params(']'));
  if Sym([':']) then
  begin
    AddKid(K, Take);
    AddKid(K, TypeSpec());
  end;
  while Idn(PropSpecifiers) do
  begin
    S := nil;
    W := Cur.Lower;
    AddKid(S, Take);
    if (W = 'read') or (W = 'write') then
      AddKid(S, Designator)
    else if W = 'implements' then
    begin
      AddKid(S, QualifiedName);
      while Sym([',']) do
      begin
        AddKid(S, Take);
        AddKid(S, QualifiedName);
      end;
    end
    else if (W = 'index') or (W = 'stored') or (W = 'default') or (W = 'dispid') then
      if not Sym([';']) then
        AddKid(S, Expr);
    AddKid(K, NewNode(nkPropSpec, S));
  end;
  Hints(K);
  Semi(K);
  if Idn(['default']) and Sym([';'], 1) then
  begin
    AddKid(K, Take);
    AddKid(K, Take);
  end;
  while Idn(HintWords) do
  begin
    Hints(K);
    Semi(K);
  end;
  Result := NewNode(nkProperty, K);
end;

function TParser.TryStmt: TNode;
var
  K, E, H: TKids;
  P: SizeInt;
begin
  K := nil;
  AddKid(K, Take);
  AddKid(K, StmtList(['except', 'finally']));
  if Kw(['finally']) then
  begin
    AddKid(K, Take);
    AddKid(K, StmtList(['end']));
  end
  else if Kw(['except']) then
  begin
    E := nil;
    AddKid(E, Take);
    if Idn(['on']) then
    begin
      while Idn(['on']) do
      begin
        P := I;
        H := nil;
        AddKid(H, Take);
        if Ident and Sym([':'], 1) then
        begin
          AddKid(H, DeclName);
          AddKid(H, Take);
        end;
        AddKid(H, QualifiedName);
        WantKw(H, 'do');
        AddKid(H, Statement());
        AddKid(E, NewNode(nkExceptHandler, H));
        if Sym([';']) then
          AddKid(E, Take)
        else if not Kw(['end', 'else']) then
          Diag('expected '';''');
        if I = P then
          Break;
      end;
      if Kw(['else']) then
      begin
        AddKid(E, Take);
        AddKid(E, StmtList(['end']));
      end;
    end
    else
      AddKid(E, StmtList(['end']));
    AddKid(K, NewNode(nkExcept, E));
  end
  else
    Diag('expected ''except'' or ''finally''');
  WantKw(K, 'end');
  Result := NewNode(nkTry, K);
end;

function TParser.RaiseStmt: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  if not (Sym([';']) or Kw(['end', 'else', 'except', 'finally', 'until'])) then
  begin
    AddKid(K, Expr);
    if Idn(['at']) then
    begin
      AddKid(K, Take);
      AddKid(K, Expr);
      if Sym([',']) then
      begin
        AddKid(K, Take);
        AddKid(K, Expr);
      end;
    end;
  end;
  Result := NewNode(nkRaise, K);
end;

function TParser.NewNode(Kind: TNodeKind; const Kids: array of TObject): TNode;
var
  K: TObject;
  Count: SizeInt;
begin
  Result := TNode(Arena.Allocate);
  Result.Kind := Kind;
  SetLength(Result.Kids, Length(Kids));
  Count := 0;
  for K in Kids do
    if K <> nil then
    begin
      Result.Kids[Count] := K;
      Inc(Count);
    end;
  if Count <> Length(Kids) then
    SetLength(Result.Kids, Count);
end;

procedure TParser.Enter;
begin
  Inc(Depth);
  if Depth > MaxNesting then
    raise ENestingTooDeep.Create('nesting too deep');
end;

procedure TParser.Leave;
begin
  Dec(Depth);
end;

function TParser.Cur: TToken;
begin
  Result := T[I];
end;

function TParser.La(K: SizeInt): TToken;
begin
  if I + K < High(T) then
    Result := T[I + K]
  else
    Result := T[High(T)];
end;

function TParser.Take: TToken;
begin
  Result := T[I];
  if Result.Kind <> tkEOF then
    Inc(I);
end;

function TParser.Eof: Boolean;
begin
  Result := Cur.Kind = tkEOF;
end;

function InNames(const S: string; const Names: array of string): Boolean;
var
  J: SizeInt;
begin
  for J := 0 to High(Names) do
    if (Length(S) = Length(Names[J])) and SameText(S, Names[J]) then
      Exit(True);
  Result := False;
end;

function TParser.Kw(const Names: array of string; K: SizeInt): Boolean;
var
  Tok: TToken;
begin
  Tok := La(K);
  Result := (Tok.Kind = tkKW) and InNames(Tok.Text, Names);
end;

function TParser.Sym(const S: array of string; K: SizeInt): Boolean;
var
  Tok: TToken;
  J: SizeInt;
begin
  Tok := La(K);
  if Tok.Kind <> tkSym then
    Exit(False);
  for J := 0 to High(S) do
    if Tok.Text = S[J] then
      Exit(True);
  Result := False;
end;

function TParser.Ident(K: SizeInt): Boolean;
begin
  Result := La(K).Kind = tkIdent;
end;

function TParser.Idn(const Names: array of string; K: SizeInt): Boolean;
var
  Tok: TToken;
begin
  Tok := La(K);
  Result := (Tok.Kind = tkIdent) and InNames(Tok.Text, Names);
end;

function TParser.Lbr(K: SizeInt): Boolean;
begin
  Result := Sym(['[', '(.'], K);
end;

function TParser.Rbr(K: SizeInt): Boolean;
begin
  Result := Sym([']', '.)'], K);
end;

procedure TParser.AddDiag(Token: TToken; const Msg: string);
begin
  SetLength(Diags, Length(Diags) + 1);
  Diags[High(Diags)].Token := Token;
  Diags[High(Diags)].Message := Msg;
end;

procedure TParser.Diag(const Msg: string);
begin
  AddDiag(Cur, Msg);
end;

function TParser.WantKw(var Kids: TKids; const Name: string): Boolean;
begin
  Result := Kw([Name]);
  if Result then
    AddKid(Kids, Take)
  else
    Diag('expected ''' + Name + '''');
end;

function TParser.WantSym(var Kids: TKids; const S: array of string): Boolean;
begin
  Result := Sym(S);
  if Result then
    AddKid(Kids, Take)
  else
    Diag('expected ''' + S[0] + '''');
end;

procedure TParser.Semi(var Kids: TKids);
begin
  if Sym([';']) then
    AddKid(Kids, Take)
  else
    Diag('expected '';''');
end;

function TParser.Stopped(Stop: TStop): Boolean;
begin
  case Stop of
    stDeclaration: Result := Kw(['begin', 'end', 'asm', 'const', 'type', 'var', 'label', 'procedure', 'function',
        'implementation', 'constructor', 'destructor']) or (Fpc and (Kw(FpcDeclKw) or Kw(['class'])));
    stAggregate: Result := Sym([')', ';']);
    stParams: Result := Sym([')', ';']) or Kw(['begin', 'var']);
    stBracket: Result := Rbr or Sym([';']);
    stArgs: Result := Sym([')', ';']);
    else Result := False;
  end;
end;

function TParser.ErrorSkip(Stop: TStop; AtLeastOne: Boolean): TNode;
var
  K: TKids;
begin
  K := nil;
  while not Eof and not Stopped(Stop) do
  begin
    AddKid(K, Take);
    AtLeastOne := False;
  end;
  if AtLeastOne and not Eof then
    AddKid(K, Take);
  Result := NewNode(nkError, K);
end;

function TParser.DeclName: TNode;
begin
  if Ident then
    Exit(NewNode(nkDeclName, [Take]));
  Diag('identifier expected');
  Result := NewNode(nkError, []);
end;

function TParser.Name: TNode;
begin
  if Ident then
    Exit(NewNode(nkName, [Take]));
  Diag('identifier expected');
  Result := NewNode(nkError, []);
end;

function TParser.QualifiedName: TNode;
var
  K: TKids;
  Kid: TObject;
begin
  K := nil;
  for Kid in Name.Kids do
    AddKid(K, Kid);
  while Sym(['.']) and Ident(1) do
  begin
    AddKid(K, Take);
    AddKid(K, Take);
  end;
  Result := NewNode(nkName, K);
end;

function TParser.ParseFile: TNode;
var
  K, Ignored: TKids;
begin
  K := nil;
  if Kw(['unit']) then
    AddKid(K, UnitFile)
  else
    AddKid(K, ProgramFile);
  if not Eof and Fpc then
  begin
    Ignored := nil;
    while not Eof do
      AddKid(Ignored, Take);
    AddKid(K, NewNode(nkIgnored, Ignored));
  end
  else if not Eof then
  begin
    Diag('unexpected text after the end of the file');
    AddKid(K, ErrorSkip(stNever, False));
  end;
  Result := NewNode(nkFile, K);
end;

function TParser.ProgramFile: TNode;
var
  K, H: TKids;
begin
  K := nil;
  if Kw(['program']) or (Fpc and Kw(['library'])) then
  begin
    H := nil;
    AddKid(H, Take);
    AddKid(H, DeclName);
    if Sym(['(']) then
    begin
      AddKid(H, Take);
      while not Eof and not Sym([')']) and not Sym([';']) do
        AddKid(H, Take);
      WantSym(H, [')']);
    end;
    Semi(H);
    AddKid(K, NewNode(nkProgramHeader, H));
  end;
  if Kw(['uses']) then
    AddKid(K, UsesClause);
  AddKid(K, Block);
  WantSym(K, ['.']);
  Result := NewNode(nkProgram, K);
end;

function TParser.UsesClause: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  while True do
  begin
    if Fpc then
      AddKid(K, QualifiedName)
    else
      AddKid(K, Name);
    if Fpc and Kw(['in']) and (La(1).Kind = tkString) then
    begin
      AddKid(K, Take);
      AddKid(K, Take);
    end;
    if not Sym([',']) then
      Break;
    AddKid(K, Take);
  end;
  Semi(K);
  Result := NewNode(nkUsesClause, K);
end;

function TParser.UnitFile: TNode;
var
  K, Sub: TKids;
  C: TNode;
begin
  K := nil;
  AddKid(K, Take);
  AddKid(K, DeclName);
  if Fpc and (K[High(K)] is TNode) and (TNode(K[High(K)]).Kind = nkDeclName) then
    while Sym(['.']) and Ident(1) do
    begin
      AddKid(TNode(K[High(K)]).Kids, Take);
      AddKid(TNode(K[High(K)]).Kids, Take);
    end;
  Hints(K);
  Semi(K);
  Sub := nil;
  WantKw(Sub, 'interface');
  if Kw(['uses']) then
    AddKid(Sub, UsesClause);
  Declarations(Sub, True);
  AddKid(K, NewNode(nkInterface, Sub));
  Sub := nil;
  WantKw(Sub, 'implementation');
  if Kw(['uses']) then
    AddKid(Sub, UsesClause);
  Declarations(Sub, False);
  AddKid(K, NewNode(nkImplementation, Sub));
  if Fpc and Kw(['initialization', 'finalization']) then
  begin
    if Kw(['initialization']) then
    begin
      Sub := nil;
      AddKid(Sub, Take);
      AddKid(Sub, StmtList(['end', 'finalization']));
      AddKid(K, NewNode(nkInitSection, Sub));
    end;
    if Kw(['finalization']) then
    begin
      Sub := nil;
      AddKid(Sub, Take);
      AddKid(Sub, StmtList(['end']));
      AddKid(K, NewNode(nkFinalSection, Sub));
    end;
    WantKw(K, 'end');
  end
  else if Kw(['begin']) then
  begin
    C := Compound;
    AddKid(K, NewNode(nkInitSection, [C]));
  end
  else
  begin
    Sub := nil;
    WantKw(Sub, 'end');
    AddKid(K, NewNode(nkInitSection, Sub));
  end;
  WantSym(K, ['.']);
  Result := NewNode(nkUnit, K);
end;

procedure TParser.Declarations(var Kids: TKids; InInterface: Boolean);
var
  P: SizeInt;
begin
  while True do
  begin
    P := I;
    if Kw(['label']) then
      AddKid(Kids, LabelSection)
    else if Kw(['const']) then
      AddKid(Kids, ConstSection)
    else if Kw(['type']) then
      AddKid(Kids, TypeSection)
    else if Kw(['var']) then
      AddKid(Kids, VarSection)
    else if Kw(['procedure', 'function', 'constructor', 'destructor']) then
      AddKid(Kids, Routine(InInterface))
    else if Fpc and Kw(['resourcestring']) then
      AddKid(Kids, ConstSection)
    else if Fpc and Kw(['threadvar']) then
      AddKid(Kids, VarSection)
    else if Fpc and Kw(['property']) then
    begin
      AddKid(Kids, PropertyDecl);
      while Ident and Sym([':', '['], 1) do
        AddKid(Kids, PropertyDecl);
    end
    else if Fpc and (Kw(['operator'])
        or (Kw(['class']) and (Kw(['procedure', 'function', 'constructor', 'destructor', 'operator'], 1)
        or Idn(['operator'], 1))) or (Idn(['generic']) and Kw(['procedure', 'function', 'class'], 1))) then
      AddKid(Kids, Routine(InInterface))
    else
    begin
      if not (Kw(['begin', 'end', 'asm', 'implementation', 'interface'])
          or (Fpc and Kw(['initialization', 'finalization'])) or Eof) then
      begin
        Diag('declaration expected');
        AddKid(Kids, ErrorSkip(stDeclaration));
        if I = P then
          Break;
        Continue;
      end;
      Break;
    end;
    if I = P then
      Break;
  end;
end;

function TParser.LabelSection: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  while Cur.Kind in [tkInt, tkIdent] do
  begin
    AddKid(K, Take);
    if Sym([',']) then
      AddKid(K, Take)
    else
      Break;
  end;
  Semi(K);
  Result := NewNode(nkLabelSection, K);
end;

function TParser.ConstSection: TNode;
var
  K, D: TKids;
begin
  K := nil;
  AddKid(K, Take);
  while Ident and not AtMember do
  begin
    D := nil;
    AddKid(D, DeclName);
    if Sym([':']) then
    begin
      AddKid(D, Take);
      AddKid(D, TypeSpec());
      WantSym(D, ['=']);
      AddKid(D, ConstValue);
    end
    else
    begin
      WantSym(D, ['=']);
      AddKid(D, Expr);
    end;
    Hints(D);
    Semi(D);
    while Fpc and AtVarModifier do
    begin
      while not Eof and not Sym([';']) and not DeclKwAt and not Kw(['begin']) do
        AddKid(D, Take);
      Semi(D);
    end;
    AddKid(K, NewNode(nkConstDecl, D));
  end;
  Result := NewNode(nkConstSection, K);
end;

function TParser.TypeSection: TNode;
var
  K, D: TKids;
begin
  K := nil;
  AddKid(K, Take);
  while Ident and not AtMember do
  begin
    D := nil;
    if Fpc and Idn(['generic']) and Ident(1) then
      AddKid(D, Take);
    AddKid(D, DeclName);
    if Fpc and Sym(['<']) then
      AddKid(D, GenericParams);
    if PendingEq then
      PendingEq := False
    else
      WantSym(D, ['=']);
    AddKid(D, TypeSpec());
    Hints(D);
    Semi(D);
    while Fpc and Idn(HintWords) and not Sym(['='], 1) do
    begin
      Hints(D);
      Semi(D);
    end;
    AddKid(K, NewNode(nkTypeDecl, D));
  end;
  Result := NewNode(nkTypeSection, K);
end;

function TParser.VarSection: TNode;
var
  K, D, A: TKids;
begin
  K := nil;
  AddKid(K, Take);
  while Ident do
  begin
    D := nil;
    AddKid(D, DeclName);
    while Sym([',']) do
    begin
      AddKid(D, Take);
      AddKid(D, DeclName);
    end;
    WantSym(D, [':']);
    AddKid(D, TypeSpec());
    Hints(D);
    if Fpc and AtVarModifier then
      while not Eof and not Sym([';']) and not DeclKwAt and not Kw(['begin']) do
        AddKid(D, Take);
    if Fpc and Sym(['=']) then
    begin
      AddKid(D, Take);
      AddKid(D, ConstValue);
    end;
    if Idn(['absolute']) then
    begin
      A := nil;
      AddKid(A, Take);
      AddKid(A, Expr);
      if Sym([':']) then
      begin
        AddKid(A, Take);
        AddKid(A, Expr);
      end;
      AddKid(D, NewNode(nkAbsolute, A));
    end;
    Hints(D);
    Semi(D);
    while Fpc and AtVarModifier do
    begin
      while not Eof and not Sym([';']) and not DeclKwAt and not Kw(['begin']) do
        AddKid(D, Take);
      Semi(D);
    end;
    AddKid(K, NewNode(nkVarDecl, D));
  end;
  Result := NewNode(nkVarSection, K);
end;

function TParser.ConstValue: TNode;
begin
  Enter;
  if Sym(['(']) and (LooksLikeAggregate or (Fpc and (Sym([')'], 1) or (Sym(['('], 1) and NestedAggregate)))) then
    Result := Aggregate
  else
    Result := Expr;
  Leave;
end;

function TParser.NestedAggregate: Boolean;
var
  Save: SizeInt;
begin
  Save := I;
  Inc(I);
  Result := LooksLikeAggregate or (Sym(['('], 1) and NestedAggregate());
  I := Save;
end;

function TParser.LooksLikeAggregate: Boolean;
var
  D, J: SizeInt;
  Tk: TToken;
begin
  D := 0;
  J := I;
  while J < Length(T) do
  begin
    Tk := T[J];
    if Tk.Kind = tkEOF then
      Exit(False);
    if Tk.Kind = tkSym then
      if Tk.Text = '(' then
        Inc(D)
      else if Tk.Text = ')' then
      begin
        Dec(D);
        if D = 0 then
          Exit(False);
      end
      else if (D = 1) and ((Tk.Text = ',') or (Tk.Text = ';') or (Tk.Text = ':')) then
        Exit(True);
    Inc(J);
  end;
  Result := False;
end;

function TParser.Aggregate: TNode;
var
  K: TKids;
  P: SizeInt;
begin
  K := nil;
  AddKid(K, Take);
  while not Eof and not Sym([')']) do
  begin
    P := I;
    if Ident and Sym([':'], 1) then
    begin
      AddKid(K, Take);
      AddKid(K, Take);
    end;
    AddKid(K, ConstValue);
    if Sym([',', ';']) then
      AddKid(K, Take)
    else if not Sym([')']) then
    begin
      Diag('expected '','' or '')''');
      if I = P then
        AddKid(K, ErrorSkip(stAggregate));
    end;
  end;
  WantSym(K, [')']);
  Result := NewNode(nkAggregate, K);
end;

function TParser.Params(const Close: string): TNode;
var
  K, G: TKids;
  P: SizeInt;
begin
  K := nil;
  AddKid(K, Take);
  while not Eof and not Sym([Close]) do
  begin
    P := I;
    G := nil;
    if Kw(['var', 'const']) or (Fpc and Idn(['out', 'constref']) and Ident(1)) then
      AddKid(G, Take);
    AddKid(G, DeclName);
    while Sym([',']) do
    begin
      AddKid(G, Take);
      AddKid(G, DeclName);
    end;
    if Sym([':']) then
    begin
      AddKid(G, Take);
      AddKid(G, TypeSpec());
    end;
    if Fpc and Sym(['=']) then
    begin
      AddKid(G, Take);
      AddKid(G, ConstValue);
    end;
    AddKid(K, NewNode(nkParamGroup, G));
    if Sym([';']) then
    begin
      AddKid(K, Take);
      if Fpc and Sym([Close]) then
        Diag('identifier expected');
    end
    else if not Sym([Close]) then
    begin
      Diag('expected '';'' or '')''');
      AddKid(K, ErrorSkip(stParams));
    end;
    if I = P then
      AddKid(K, ErrorSkip);
  end;
  WantSym(K, [Close]);
  Result := NewNode(nkParams, K);
end;

function TParser.Routine(InInterface: Boolean): TNode;
var
  K, D, Owner: TKids;
  FirstName: TNode;
  Directive: string;
  Fwd, IsOperator: Boolean;
  Last, Dot: TObject;
begin
  Enter;
  K := nil;
  if Fpc and Idn(['generic']) then
    AddKid(K, Take);
  if Fpc and Kw(['class']) then
    AddKid(K, Take);
  IsOperator := Kw(['operator']) or (Fpc and Idn(['operator']));
  AddKid(K, Take);
  if IsOperator and ((Cur.Kind = tkSym)
      or Kw(['in', 'and', 'or', 'xor', 'not', 'div', 'mod', 'shl', 'shr', 'is', 'as'])) then
    FirstName := NewNode(nkDeclName, [Take])
  else
    FirstName := DeclName;
  if (FirstName.Kind = nkDeclName) and Fpc and Sym(['<']) and GenericOwner then
  begin
    Owner := FirstName.Kids;
    TakeTypeArgs(Owner);
    FirstName := NewNode(nkDeclName, Owner);
  end;
  if (FirstName.Kind = nkDeclName) and Sym(['.']) and (Ident(1) or (IsOperator and (La(1).Kind = tkSym))) then
  begin
    Owner := FirstName.Kids;
    AddKid(Owner, Take);
    AddKid(Owner, Take);
    if Fpc and Sym(['<']) and GenericOwner then
      TakeTypeArgs(Owner);
    while Fpc and Sym(['.']) and (Ident(1) or (IsOperator and (La(1).Kind = tkSym))) do
    begin
      AddKid(Owner, Take);
      AddKid(Owner, Take);
      if Sym(['<']) and GenericOwner then
        TakeTypeArgs(Owner);
    end;
    Last := Owner[High(Owner)];
    Dot := Owner[High(Owner) - 1];
    SetLength(Owner, Length(Owner) - 2);
    AddKid(K, NewNode(nkName, Owner));
    AddKid(K, Dot);
    AddKid(K, NewNode(nkDeclName, [Last]));
  end
  else
    AddKid(K, FirstName);
  if Fpc and (ClassDepth > 0) and Sym(['=']) and Ident(1) then
  begin
    AddKid(K, Take);
    AddKid(K, Name);
    Semi(K);
    Result := NewNode(nkRoutine, K);
    Leave;
    Exit;
  end;
  if Fpc and Sym(['<']) then
    AddKid(K, GenericParams);
  if Sym(['(']) then
    AddKid(K, Params);
  if IsOperator and Ident and Sym([':'], 1) then
    AddKid(K, DeclName);
  if Sym([':']) then
  begin
    AddKid(K, Take);
    AddKid(K, TypeSpec());
  end;
  if not (Fpc and Idn(FpcRoutineDirectives) and not Sym([';'])) then
    Semi(K);
  D := nil;
  Fwd := False;
  while True do
    if Fpc then
    begin
      if Idn(FpcRoutineDirectives) and not ((ClassDepth > 0) and Idn(['public'])) then
      begin
        Directive := Cur.Lower;
        AddKid(D, Take);
        if (Directive = 'forward') or (Directive = 'external') then
          Fwd := True;
        while not Eof and not Sym([';']) and not DeclKwAt and not Kw(['begin']) do
          AddKid(D, Take);
        Semi(D);
      end
      else if Lbr then
      begin
        while not Eof and not Rbr and not Sym([';']) do
        begin
          if Idn(['external', 'internproc', 'internconst', 'forward']) then
            Fwd := True;
          AddKid(D, Take);
        end;
        if Rbr then
          AddKid(D, Take)
        else
          Diag('expected '']''');
        if not (Idn(FpcRoutineDirectives) and not Sym([';'])) then
          Semi(D);
      end
      else
        Break;
    end
    else if Idn(RoutineDirectives) then
    begin
      Directive := Cur.Lower;
      AddKid(D, Take);
      if (Directive = 'forward') or (Directive = 'external') then
        Fwd := True;
      if Directive = 'external' then
        while not Eof and not Sym([';']) and not Kw(['begin']) do
          AddKid(D, Take);
      Semi(D);
    end
    else if Kw(['inline']) then
    begin
      AddKid(D, InlineCode);
      Semi(D);
      Fwd := True;
    end
    else
      Break;
  if D <> nil then
    AddKid(K, NewNode(nkDirectives, D));
  if not InInterface and not Fwd then
  begin
    AddKid(K, Block);
    Semi(K);
  end;
  Result := NewNode(nkRoutine, K);
  Leave;
end;

function TParser.InlineCode: TNode;
var
  K: TKids;
  D: Integer;
  Tk: TToken;
begin
  K := nil;
  AddKid(K, Take);
  if Sym(['(']) then
  begin
    D := 0;
    while not Eof do
    begin
      Tk := Take;
      AddKid(K, Tk);
      if (Tk.Kind = tkSym) and (Tk.Text = '(') then
        Inc(D)
      else if (Tk.Kind = tkSym) and (Tk.Text = ')') then
      begin
        Dec(D);
        if D = 0 then
          Break;
      end;
    end;
  end;
  Result := NewNode(nkInline, K);
end;

{ Only for library exports. Keep the tokens and block marker, but no statement tree. }
function TParser.FlatBody: TNode;
var
  J, Level, N: SizeInt;
  S: string;
begin
  Result := nil;
  Level := 1;
  for J := I + 1 to High(T) - 1 do
    if T[J].Kind = tkKW then
    begin
      S := T[J].Text;
      if SameText(S, 'end') then
      begin
        Dec(Level);
        if Level = 0 then
        begin
          if (T[J + 1].Kind <> tkSym) or (T[J + 1].Text <> ';') then
            Exit;
          Result := NewNode(nkCompound, []);
          SetLength(Result.Kids, J - I + 1);
          for N := I to J do
            Result.Kids[N - I] := T[N];
          I := J + 1;
          Exit;
        end;
      end
      else if InNames(S, ['begin', 'try', 'case']) then
        Inc(Level)
      else if SameText(S, 'asm') or InNames(S, DeclKw) or InNames(S, FpcDeclKw) then
        Exit;
    end;
end;

function TParser.Block: TNode;
var
  K: TKids;
  Body: TNode;
begin
  K := nil;
  Declarations(K, False);
  if Kw(['begin']) then
  begin
    Body := nil;
    if LibraryExports and (Diags = nil) then
      Body := FlatBody;
    if Body = nil then
      Body := Compound;
    AddKid(K, Body);
  end
  else if Kw(['asm']) then
    AddKid(K, AsmBlock)
  else
    Diag('''begin'' expected');
  Result := NewNode(nkBlock, K);
end;

function TParser.TypeSpec: TNode;
var
  K: TKids;
  Caret, Tk: TToken;
  Sub: TNode;
begin
  Result := nil;
  Enter;
  K := nil;
  if Kw(['packed']) or (Fpc and Kw(['bitpacked'])) then
  begin
    Tk := Take;
    Sub := TypeSpec();
    Result := NewNode(nkPackedType, [Tk, Sub]);
  end
  else if Fpc and Kw(['class']) and Kw(['of'], 1) then
  begin
    AddKid(K, Take);
    AddKid(K, Take);
    AddKid(K, QualifiedName);
    Result := NewNode(nkClassOf, K);
  end
  else if Fpc and Kw(['class', 'record', 'type']) and Idn(['helper'], 1) then
    Result := HelperType
  else if Fpc and Kw(['class', 'interface', 'dispinterface']) then
    Result := ClassTypeSpec
  else if Fpc and Kw(['type']) then
  begin
    Tk := Take;
    Sub := TypeSpec();
    Result := NewNode(nkTypeAlias, [Tk, Sub]);
  end
  else if Fpc and Idn(['specialize']) and Ident(1) then
    Result := SpecializeType
  else if Sym(['^']) then
  begin
    Caret := Take;
    if Kw(['string']) or (Fpc and Kw(['file'])) then
    begin
      Tk := Take;
      Sub := NewNode(nkName, [Tk]);
    end
    else
      Sub := QualifiedName;
    Result := NewNode(nkPointerType, [Caret, Sub]);
  end
  else if Kw(['array']) then
  begin
    AddKid(K, Take);
    if Lbr then
    begin
      AddKid(K, Take);
      while True do
      begin
        AddKid(K, TypeSpec());
        if not Sym([',']) then
          Break;
        AddKid(K, Take);
      end;
      if Rbr then
        AddKid(K, Take)
      else
        Diag('expected '']''');
    end
    else if not Kw(['of']) then
      Diag('expected ''[''');
    WantKw(K, 'of');
    if Fpc and Kw(['const']) then
    begin
      Tk := Take;
      AddKid(K, NewNode(nkNamedType, [NewNode(nkName, [Tk])]));
    end
    else
      AddKid(K, TypeSpec());
    Result := NewNode(nkArrayType, K);
  end
  else if Kw(['record']) then
  begin
    AddKid(K, Take);
    if Fpc then
      Inc(ClassDepth);
    AddKid(K, FieldList(True));
    if Fpc then
      Dec(ClassDepth);
    WantKw(K, 'end');
    Result := NewNode(nkRecordType, K);
  end
  else if Kw(['set']) then
  begin
    AddKid(K, Take);
    WantKw(K, 'of');
    AddKid(K, TypeSpec());
    Result := NewNode(nkSetType, K);
  end
  else if Kw(['file']) then
  begin
    AddKid(K, Take);
    if Kw(['of']) then
    begin
      AddKid(K, Take);
      AddKid(K, TypeSpec());
    end;
    Result := NewNode(nkFileType, K);
  end
  else if Kw(['string']) then
  begin
    AddKid(K, Take);
    if Lbr then
    begin
      AddKid(K, Take);
      AddKid(K, Expr);
      if Rbr then
        AddKid(K, Take)
      else
        Diag('expected '']''');
    end;
    Result := NewNode(nkStringType, K);
  end
  else if Kw(['object']) then
    Result := ObjectType
  else if Kw(['procedure', 'function']) then
  begin
    AddKid(K, Take);
    if Sym(['(']) then
      AddKid(K, Params);
    if Sym([':']) then
    begin
      AddKid(K, Take);
      AddKid(K, TypeSpec());
    end;
    if Fpc then
    begin
      if Kw(['of']) and Kw(['object'], 1) then
      begin
        AddKid(K, Take);
        AddKid(K, Take);
      end
      else if Kw(['is']) and Idn(['nested'], 1) then
      begin
        AddKid(K, Take);
        AddKid(K, Take);
      end;
      while Idn(CallConventions) or Idn(['varargs', 'far', 'near'])
          or (Sym([';']) and (Idn(CallConventions, 1) or Idn(['varargs', 'far', 'near'], 1))) do
      begin
        if Sym([';']) then
          AddKid(K, Take);
        AddKid(K, Take);
      end;
    end;
    Result := NewNode(nkProcType, K);
  end
  else if Sym(['(']) and LooksLikeEnum then
  begin
    AddKid(K, Take);
    while True do
    begin
      AddKid(K, DeclName);
      if Fpc and Sym(['=', ':=']) then
      begin
        AddKid(K, Take);
        AddKid(K, Expr);
      end;
      if not Sym([',']) then
        Break;
      AddKid(K, Take);
    end;
    WantSym(K, [')']);
    Result := NewNode(nkEnumType, K);
  end
  else if Ident and not Sym(['..'], 1)
      and not (Fpc and Sym(['(', '.', '['], 1) and (not Ident(2) or LooksLikeRange)) then
  begin
    Sub := QualifiedName;
    if Fpc and Sym(['<']) then
    begin
      AddKid(K, Sub);
      AddKid(K, Take);
      while True do
      begin
        AddKid(K, TypeSpec());
        if not Sym([',']) then
          Break;
        AddKid(K, Take);
      end;
      WantSym(K, ['>']);
      Result := NewNode(nkSpecialize, K);
      Leave;
      Exit;
    end;
    AddKid(K, Sub);
    if Fpc and Sym(['(']) then
    begin
      AddKid(K, Take);
      AddKid(K, Expr);
      WantSym(K, [')']);
    end;
    Result := NewNode(nkNamedType, K);
  end
  else if (Cur.Kind in [tkInt, tkHex, tkBin, tkOct, tkReal, tkString, tkCharCode, tkIdent]) or Sym(['+', '-', '(']) then
  begin
    AddKid(K, SimpleExpr);
    WantSym(K, ['..']);
    AddKid(K, SimpleExpr);
    Result := NewNode(nkSubrangeType, K);
  end
  else
  begin
    Diag('type expected');
    Result := NewNode(nkError, []);
  end;
  Leave;
end;

function TParser.GenericOwner: Boolean;
var
  J: SizeInt;
begin
  J := I + 1;
  while (J < High(T)) and ((T[J].Kind = tkIdent) or ((T[J].Kind = tkSym) and (T[J].Text = ','))) do
    Inc(J);
  Result := (J + 1 < High(T)) and (T[J].Kind = tkSym) and (T[J].Text = '>') and (T[J + 1].Kind = tkSym)
      and (T[J + 1].Text = '.');
end;

procedure TParser.TakeTypeArgs(var Kids: TKids);
begin
  repeat
    AddKid(Kids, Take);
  until Eof or Sym(['>']);
  AddKid(Kids, Take);
end;

function TParser.LooksLikeRange: Boolean;
var
  D, J: SizeInt;
  Tk: TToken;
begin
  D := 0;
  J := I;
  while J < High(T) do
  begin
    Tk := T[J];
    if Tk.Kind = tkSym then
      if (Tk.Text = '(') or (Tk.Text = '[') then
        Inc(D)
      else if (Tk.Text = ')') or (Tk.Text = ']') then
      begin
        Dec(D);
        if D < 0 then
          Exit(False);
      end
      else if (D = 0) and (Tk.Text = '..') then
        Exit(True)
      else if (D = 0) and ((Tk.Text = ';') or (Tk.Text = '=') or (Tk.Text = ',')) then
        Exit(False);
    if (Tk.Kind = tkKW) and (D = 0) then
      Exit(False);
    Inc(J);
  end;
  Result := False;
end;

function TParser.LooksLikeEnum: Boolean;
var
  J: SizeInt;
  Nxt: TToken;
begin
  J := I + 1;
  if J > High(T) then
    J := High(T);
  if T[J].Kind <> tkIdent then
    Exit(False);
  if J + 1 > High(T) then
    Nxt := T[High(T)]
  else
    Nxt := T[J + 1];
  Result := (Nxt.Kind = tkSym)
      and ((Nxt.Text = ',') or (Nxt.Text = ')') or ((Dialect <> dlTP7) and ((Nxt.Text = '=') or (Nxt.Text = ':='))));
end;

function TParser.ObjectType: TNode;
var
  K, H: TKids;
begin
  K := nil;
  AddKid(K, Take);
  if Sym(['(']) then
  begin
    H := nil;
    AddKid(H, Take);
    AddKid(H, QualifiedName);
    WantSym(H, [')']);
    AddKid(K, NewNode(nkHeritage, H));
  end;
  if Fpc then
    Inc(ClassDepth);
  AddKid(K, FieldList(True));
  if Fpc then
    Dec(ClassDepth);
  WantKw(K, 'end');
  Result := NewNode(nkObjectType, K);
end;

function TParser.FieldList(Methods: Boolean): TNode;
var
  K, F: TKids;
  P: SizeInt;
  Tk: TToken;
begin
  K := nil;
  while True do
  begin
    P := I;
    if Kw(['case']) then
    begin
      AddKid(K, VariantPart);
      Break;
    end
    else if Methods and Kw(['procedure', 'function', 'constructor', 'destructor']) then
      AddKid(K, Routine(True))
    else if Methods and Fpc and ((Kw(['class'])
        and (Kw(['procedure', 'function', 'constructor', 'destructor', 'operator'], 1) or Idn(['operator'], 1)))
        or Kw(['operator']) or (Idn(['generic']) and Kw(['procedure', 'function', 'class'], 1))) then
      AddKid(K, Routine(True))
    else if Methods and Fpc and (Kw(['property']) or (Kw(['class']) and Kw(['property'], 1))) then
      AddKid(K, PropertyDecl)
    else if Methods and Fpc and (Kw(['var']) or (Kw(['class']) and Kw(['var'], 1))) then
    begin
      F := nil;
      if Kw(['class']) then
        AddKid(F, Take);
      AddKid(F, Take);
      AddKid(K, NewNode(nkSection, F));
    end
    else if Methods and Fpc and Kw(['const']) then
      AddKid(K, ConstSection)
    else if Methods and Fpc and Kw(['type']) then
      AddKid(K, TypeSection)
    else if Methods and Fpc and AtMember then
    begin
      F := nil;
      if Idn(['strict']) then
        AddKid(F, Take);
      if Idn(Visibilities) then
        AddKid(F, Take)
      else
        Diag('expected ''private'' or ''protected''');
      AddKid(K, NewNode(nkSection, F));
    end
    else if Methods and not Fpc and Idn(['private', 'public']) and not Sym([':', ','], 1) then
    begin
      Tk := Take;
      AddKid(K, NewNode(nkSection, [Tk]));
    end
    else if Ident then
    begin
      F := nil;
      AddKid(F, DeclName);
      while Sym([',']) do
      begin
        AddKid(F, Take);
        AddKid(F, DeclName);
      end;
      WantSym(F, [':']);
      AddKid(F, TypeSpec());
      Hints(F);
      if Fpc and Sym([';']) and Idn(['static'], 1) then
      begin
        AddKid(F, Take);
        AddKid(F, Take);
      end;
      AddKid(K, NewNode(nkFieldDecl, F));
      if Sym([';']) then
        AddKid(K, Take);
    end
    else if Sym([';']) then
      AddKid(K, Take)
    else
      Break;
    if I = P then
      Break;
  end;
  Result := NewNode(nkFieldList, K);
end;

function TParser.VariantPart: TNode;
var
  K, V: TKids;
  P: SizeInt;
begin
  K := nil;
  AddKid(K, Take);
  if Ident and Sym([':'], 1) then
  begin
    AddKid(K, DeclName);
    AddKid(K, Take);
  end;
  AddKid(K, TypeSpec());
  WantKw(K, 'of');
  while not Eof and not Kw(['end']) and not Sym([')']) do
  begin
    P := I;
    V := nil;
    AddKid(V, LabelList);
    WantSym(V, [':']);
    WantSym(V, ['(']);
    AddKid(V, FieldList);
    WantSym(V, [')']);
    AddKid(K, NewNode(nkVariant, V));
    if Sym([';']) then
      AddKid(K, Take);
    if I = P then
      AddKid(K, ErrorSkip);
  end;
  Result := NewNode(nkVariantPart, K);
end;

function TParser.LabelList: TNode;
var
  K: TKids;
begin
  K := nil;
  while True do
  begin
    AddKid(K, Expr);
    if Sym(['..']) then
    begin
      AddKid(K, Take);
      AddKid(K, Expr);
    end;
    if not Sym([',']) then
      Break;
    AddKid(K, Take);
  end;
  Result := NewNode(nkLabels, K);
end;

function TParser.Compound: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  AddKid(K, StmtList(['end']));
  WantKw(K, 'end');
  Result := NewNode(nkCompound, K);
end;

function TParser.AsmBlock: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  while not Eof and not Kw(['end']) do
    AddKid(K, Take);
  WantKw(K, 'end');
  if Fpc and Lbr then
  begin
    while not Eof and not Rbr and not Sym([';']) do
      AddKid(K, Take);
    if Rbr then
      AddKid(K, Take);
  end;
  Result := NewNode(nkAsm, K);
end;

function TParser.AtStop(const Stops: array of string): Boolean;
begin
  Result := Eof or Kw(Stops) or DeclKwAt;
end;

function TParser.StmtList(const Stops: array of string): TNode;
var
  K: TKids;
  P: SizeInt;
  Last: TNode;
begin
  K := nil;
  while not AtStop(Stops) do
  begin
    P := I;
    Last := Statement();
    AddKid(K, Last);
    if (Last.Kind = nkError) and (Length(Last.Kids) = 1) and (Last.Kids[0] is TToken)
        and SameText(TToken(Last.Kids[0]).Text, 'else') then
      Continue;
    if Sym([';']) then
      AddKid(K, Take)
    else if AtStop(Stops) then
      Break
    else if I = P then
    begin
      Diag('statement expected');
      AddKid(K, ErrorSkip);
    end
    else
      Diag('expected '';''');
  end;
  if DeclKwAt and not Eof and not (Fpc and Kw(Stops)) then
    Diag('unexpected ''' + Cur.Text + ''' inside a statement list (missing ''end''?)');
  Result := NewNode(nkStmtList, K);
end;

function TParser.Statement: TNode;
var
  Tk, A, B: TToken;
  W, Msg: string;
  K: TKids;
  S, D, E: TNode;
begin
  Enter;
  Tk := Cur;
  K := nil;
  Result := nil;
  if (Tk.Kind in [tkInt, tkIdent]) and Sym([':'], 1) then
  begin
    A := Take;
    B := Take;
    S := Statement();
    Result := NewNode(nkLabeled, [A, B, S]);
  end
  else if Tk.Kind = tkKW then
  begin
    W := Tk.Lower;
    if W = 'begin' then
      Result := Compound
    else if W = 'if' then
    begin
      AddKid(K, Take);
      AddKid(K, Expr);
      WantKw(K, 'then');
      if Kw(['else']) then
        AddKid(K, NewNode(nkEmpty, []))
      else
        AddKid(K, Statement());
      if Kw(['else']) then
      begin
        AddKid(K, Take);
        if Fpc and Kw(['else']) then
          AddKid(K, NewNode(nkEmpty, []))
        else
          AddKid(K, Statement());
      end;
      Result := NewNode(nkIf, K);
    end
    else if W = 'while' then
    begin
      AddKid(K, Take);
      AddKid(K, Expr);
      WantKw(K, 'do');
      AddKid(K, Statement());
      Result := NewNode(nkWhile, K);
    end
    else if W = 'repeat' then
    begin
      AddKid(K, Take);
      AddKid(K, StmtList(['until']));
      WantKw(K, 'until');
      AddKid(K, Expr);
      Result := NewNode(nkRepeat, K);
    end
    else if (W = 'for') and Fpc and Ident(1) and Kw(['in'], 2) then
    begin
      AddKid(K, Take);
      AddKid(K, Name);
      AddKid(K, Take);
      AddKid(K, Expr);
      WantKw(K, 'do');
      AddKid(K, Statement());
      Result := NewNode(nkForIn, K);
    end
    else if W = 'for' then
    begin
      AddKid(K, Take);
      AddKid(K, Name);
      WantSym(K, [':=']);
      AddKid(K, Expr);
      if Kw(['to', 'downto']) then
        AddKid(K, Take)
      else
        Diag('expected ''to'' or ''downto''');
      AddKid(K, Expr);
      WantKw(K, 'do');
      AddKid(K, Statement());
      Result := NewNode(nkFor, K);
    end
    else if W = 'case' then
      Result := CaseStmt
    else if W = 'with' then
    begin
      AddKid(K, Take);
      if Fpc then
        AddKid(K, Expr)
      else
        AddKid(K, Designator);
      while Sym([',']) do
      begin
        AddKid(K, Take);
        if Fpc then
          AddKid(K, Expr)
        else
          AddKid(K, Designator);
      end;
      WantKw(K, 'do');
      AddKid(K, Statement());
      Result := NewNode(nkWith, K);
    end
    else if W = 'goto' then
    begin
      AddKid(K, Take);
      if Cur.Kind in [tkInt, tkIdent] then
        AddKid(K, Take)
      else
        Diag('label expected');
      Result := NewNode(nkGoto, K);
    end
    else if W = 'asm' then
      Result := AsmBlock
    else if W = 'inline' then
      Result := InlineCode
    else if W = 'inherited' then
    begin
      Result := Inherited_;
      if Fpc and Sym([':=', '+=', '-=', '*=', '/=']) then
      begin
        A := Take;
        E := Expr;
        Result := NewNode(nkAssign, [Result, A, E]);
      end;
    end
    else if Fpc and (W = 'try') then
      Result := TryStmt
    else if Fpc and (W = 'raise') then
      Result := RaiseStmt
    else if Fpc and ((W = 'except') or (W = 'finally')) then
      Result := NewNode(nkEmpty, [])
    else if (W = 'end') or (W = 'until') or (W = 'else') then
    begin
      if W = 'else' then
      begin
        Msg := 'unexpected ''else''';
        if (I > 0) and (T[I - 1].Text = ';') then
          Msg := Msg + ' (the '';'' before ''else'' ended the if statement: remove it)';
        Diag(Msg);
        A := Take;
        Result := NewNode(nkError, [A]);
      end
      else
        Result := NewNode(nkEmpty, []);
    end
    else
    begin
      Diag('statement expected');
      if not DeclKwAt then
      begin
        A := Take;
        Result := NewNode(nkError, [A]);
      end
      else
        Result := NewNode(nkEmpty, []);
    end;
  end
  else if (Tk.Kind = tkIdent) or (Fpc and (Tk.Kind = tkSym) and (Tk.Text = '(')) then
  begin
    if Tk.Kind = tkIdent then
      D := Designator
    else
      D := Factor();
    if Sym([':=']) or (Fpc and Sym(['+=', '-=', '*=', '/='])) then
    begin
      A := Take;
      E := Expr;
      Result := NewNode(nkAssign, [D, A, E]);
    end
    else
      Result := NewNode(nkProcCall, [D]);
  end
  else if ((Tk.Kind = tkSym) and (Tk.Text = ';')) or (Tk.Kind = tkEOF) then
    Result := NewNode(nkEmpty, [])
  else
  begin
    Diag('statement expected');
    A := Take;
    Result := NewNode(nkError, [A]);
  end;
  Leave;
end;

function TParser.Inherited_: TNode;
var
  K: TKids;
begin
  K := nil;
  AddKid(K, Take);
  if Ident then
    AddKid(K, Designator);
  Result := NewNode(nkInherited, K);
end;

function TParser.CaseStmt: TNode;
var
  K, B, E: TKids;
  P: SizeInt;
begin
  K := nil;
  AddKid(K, Take);
  AddKid(K, Expr);
  WantKw(K, 'of');
  while not Eof and not Kw(['end', 'else']) and not (Fpc and Kw(['otherwise'])) and not DeclKwAt do
  begin
    P := I;
    B := nil;
    AddKid(B, LabelList);
    WantSym(B, [':']);
    AddKid(B, Statement());
    AddKid(K, NewNode(nkCaseBranch, B));
    if Sym([';']) then
      AddKid(K, Take)
    else if not (Kw(['end', 'else']) or (Fpc and Kw(['otherwise']))) then
      Diag('expected '';''');
    if I = P then
      AddKid(K, ErrorSkip);
  end;
  if Kw(['else']) or (Fpc and Kw(['otherwise'])) then
  begin
    E := nil;
    AddKid(E, Take);
    AddKid(E, StmtList(['end']));
    AddKid(K, NewNode(nkCaseElse, E));
  end;
  WantKw(K, 'end');
  Result := NewNode(nkCase, K);
end;

function TParser.Expr: TNode;
var
  Op: TToken;
  R: TNode;
begin
  Enter;
  Result := SimpleExpr;
  while Kw(['in']) or Sym(RelOps) do
  begin
    Op := Take;
    R := SimpleExpr;
    Result := NewNode(nkBinary, [Result, Op, R]);
  end;
  Leave;
end;

function TParser.SimpleExpr: TNode;
var
  Op: TToken;
  R: TNode;
begin
  if Sym(['+', '-']) then
  begin
    Op := Take;
    R := Term;
    Result := NewNode(nkUnary, [Op, R]);
  end
  else
    Result := Term;
  while Sym(['+', '-']) or Kw(['or', 'xor']) do
  begin
    Op := Take;
    R := Term;
    Result := NewNode(nkBinary, [Result, Op, R]);
  end;
end;

function TParser.AtCtrlChar: Boolean;
begin
  Result := Fpc and Sym(['^']) and (La(1).Leading = nil) and (La(1).Pos = Cur.Pos + 1) and (Length(La(1).Text) = 1)
      and (La(1).Kind in [tkIdent, tkSym, tkInt]);
end;

function TParser.Shift: Boolean;
begin
  Result := Fpc and ((Sym(['<']) and Sym(['<'], 1)) or (Sym(['>']) and Sym(['>'], 1))) and (La(1).Leading = nil)
      and (La(1).Pos = Cur.Pos + 1);
end;

function TParser.Term: TNode;
var
  Op, Op2: TToken;
  R: TNode;
begin
  if Fpc then
    Result := Power
  else
    Result := Factor();
  while Sym(['*', '/']) or Kw(['div', 'mod', 'and', 'shl', 'shr'])
      or (Fpc and (Kw(['as', 'is']) or Sym(['><']) or Shift)) do
  begin
    if Shift then
    begin
      Op := Take;
      Op2 := Take;
      R := Power;
      Result := NewNode(nkBinary, [Result, Op, Op2, R]);
      Continue;
    end;
    Op := Take;
    if Fpc then
      R := Power
    else
      R := Factor();
    Result := NewNode(nkBinary, [Result, Op, R]);
  end;
end;

function TParser.Power: TNode;
var
  Op: TToken;
  R: TNode;
begin
  Result := Factor();
  while Sym(['**']) do
  begin
    Op := Take;
    R := Factor();
    Result := NewNode(nkBinary, [Result, Op, R]);
  end;
end;

function TParser.Factor: TNode;
var
  Tk, Op: TToken;
  W: string;
  K: TKids;
  R: TNode;
begin
  Enter;
  Tk := Cur;
  K := nil;
  Result := nil;
  case Tk.Kind of
    tkKW: begin
      W := Tk.Lower;
      if W = 'not' then
      begin
        Op := Take;
        R := Factor();
        Result := NewNode(nkUnary, [Op, R]);
      end
      else if W = 'nil' then
      begin
        Op := Take;
        Result := NewNode(nkLiteral, [Op]);
      end
      else if W = 'inherited' then
        Result := Inherited_
      else if Fpc and ((W = 'string') or (W = 'file')) then
      begin
        Op := Take;
        Result := DesignatorFrom(NewNode(nkName, [Op]));
      end;
    end;
    tkSym:
      if AtCtrlChar then
      begin
        AddKid(K, Take);
        AddKid(K, Take);
        while ((Cur.Kind in [tkString, tkCharCode]) or AtCtrlChar) and (Cur.Leading = nil) do
          if AtCtrlChar then
          begin
            AddKid(K, Take);
            AddKid(K, Take);
          end
          else
            AddKid(K, Take);
        Result := NewNode(nkStringLit, K);
      end
      else if (Tk.Text = '@') or (Tk.Text = '+') or (Tk.Text = '-') then
      begin
        Op := Take;
        R := Factor();
        Result := NewNode(nkUnary, [Op, R]);
      end
      else if Tk.Text = '(' then
      begin
        AddKid(K, Take);
        AddKid(K, Expr);
        WantSym(K, [')']);
        Result := NewNode(nkParen, K);
        if Fpc and (Sym(['.', '^']) or Lbr) then
          Result := DesignatorFrom(Result);
      end
      else if (Tk.Text = '[') or (Tk.Text = '(.') then
        Result := SetCtor;
    tkInt, tkHex, tkBin, tkOct, tkReal: begin
      Op := Take;
      Result := NewNode(nkLiteral, [Op]);
    end;
    tkString, tkCharCode: begin
      AddKid(K, Take);
      while ((Cur.Kind in [tkString, tkCharCode]) or AtCtrlChar) and (Cur.Leading = nil) do
        if AtCtrlChar then
        begin
          AddKid(K, Take);
          AddKid(K, Take);
        end
        else
          AddKid(K, Take);
      Result := NewNode(nkStringLit, K);
    end;
    tkIdent:
      if Fpc and Idn(['specialize']) and Ident(1) then
        Result := DesignatorFrom(SpecializeType)
      else
        Result := Designator;
  end;
  if Result = nil then
  begin
    Diag('expression expected');
    Result := NewNode(nkError, []);
  end;
  Leave;
end;

function TParser.SetCtor: TNode;
var
  K: TKids;
  P: SizeInt;
begin
  K := nil;
  AddKid(K, Take);
  while not Eof and not Rbr do
  begin
    P := I;
    AddKid(K, Expr);
    if Sym(['..']) then
    begin
      AddKid(K, Take);
      AddKid(K, Expr);
    end;
    if Sym([',']) then
      AddKid(K, Take)
    else if not Rbr then
    begin
      Diag('expected '','' or '']''');
      AddKid(K, ErrorSkip(stBracket));
    end;
    if I = P then
      AddKid(K, ErrorSkip);
  end;
  if Rbr then
    AddKid(K, Take)
  else
    Diag('expected '']''');
  Result := NewNode(nkSetCtor, K);
end;

function TParser.Designator: TNode;
begin
  Result := DesignatorFrom(Name);
end;

function SegmentedMemory(const K: TKids): Boolean;
var
  Base: TToken;
begin
  if TNode(K[0]).Kind <> nkName then
    Exit(False);
  Base := TToken(TNode(K[0]).Kids[0]);
  if (Length(K) = 2) and (Base.Lower = 'system') and (TNode(K[1]).Kind = nkField) then
    Base := TToken(TNode(K[1]).Kids[1])
  else if Length(K) <> 1 then
    Exit(False);
  Result := InNames(Base.Text, ['mem', 'memw', 'meml']);
end;

function TParser.DesignatorFrom(First: TNode): TNode;
var
  K, Sub: TKids;
  Arg: TNode;
  P: SizeInt;
  A, B: TToken;
begin
  if not Sym(['.', '[', '(.', '^', '(']) then
    Exit(NewNode(nkDesignator, [First]));
  K := nil;
  AddKid(K, First);
  while True do
    if Fpc and Sym(['.']) and Idn(['specialize'], 1) and Ident(2) then
    begin
      A := Take;
      AddKid(K, NewNode(nkField, [A, SpecializeType]));
    end
    else if Sym(['.']) and Ident(1) then
    begin
      A := Take;
      B := Take;
      AddKid(K, NewNode(nkField, [A, B]));
    end
    else if Lbr then
    begin
      Sub := nil;
      AddKid(Sub, Take);
      if Fpc and Rbr then
        Diag('expression expected');
      while not Eof and not Rbr do
      begin
        P := I;
        AddKid(Sub, Expr);
        if Sym([':']) and not Fpc and (Length(Sub) = 2) and SegmentedMemory(K) then
        begin
          AddKid(Sub, Take);
          AddKid(Sub, Expr);
          if not Rbr and not Eof then
          begin
            Diag('expected '']''');
            AddKid(Sub, ErrorSkip(stBracket, False));
          end;
          Break;
        end;
        if Sym([',']) then
          AddKid(Sub, Take)
        else if not Rbr then
        begin
          Diag('expected '','' or '']''');
          AddKid(Sub, ErrorSkip(stBracket));
        end;
        if I = P then
          AddKid(Sub, ErrorSkip);
      end;
      if Rbr then
        AddKid(Sub, Take)
      else
        Diag('expected '']''');
      AddKid(K, NewNode(nkIndex, Sub));
    end
    else if Sym(['^']) then
    begin
      A := Take;
      AddKid(K, NewNode(nkDeref, [A]));
    end
    else if Sym(['(']) then
    begin
      Sub := nil;
      AddKid(Sub, Take);
      while not Eof and not Sym([')']) do
      begin
        P := I;
        Arg := NewNode(nkArg, [Expr]);
        while Sym([':']) do
        begin
          AddKid(Arg.Kids, Take);
          AddKid(Arg.Kids, Expr);
        end;
        AddKid(Sub, Arg);
        if Sym([',']) then
          AddKid(Sub, Take)
        else if not Sym([')']) then
        begin
          Diag('expected '','' or '')''');
          AddKid(Sub, ErrorSkip(stArgs));
        end;
        if I = P then
          AddKid(Sub, ErrorSkip);
      end;
      WantSym(Sub, [')']);
      AddKid(K, NewNode(nkArgs, Sub));
    end
    else
      Break;
  Result := NewNode(nkDesignator, K);
end;

{ entry points }
function Parse(const Src: string): TParseResult;
begin
  Result := Parse(Src, DefaultDefines);
end;

function ParseCore(const Src: string; const Defines: array of string; Include: TIncludeResolver; const Path: string;
    Default: TDialect; Substitute, LibraryExports: Boolean): TParseResult;
var
  Sig: TTokens;
  Diags: TDiags;
  Includes: TIncludes;
  P: TParser;
  J: SizeInt;
  Flat: TKids;
begin
  Result := TParseResult.Create;
  try
    Result.Source := Src;
    Result.Dialect := Default;
    Prepare(Src, Defines, Include, Path, nil, Result.Tokens, Sig, Diags, Includes, Result.Dialect, Result, Substitute,
        Result.FTokens);
    Result.FTokens.ClearIdentCache;
    Result.Sig := Sig;
    Result.Includes := Includes;
    P := TParser.Create(Sig, Diags, Result.FNodes, Result.Dialect);
    try
      try
        P.LibraryExports := LibraryExports and P.Fpc and P.Kw(['unit']);
        Result.Tree := P.ParseFile;
      except
        on ENestingTooDeep do
        begin
          P.AddDiag(Sig[0], 'nesting too deep');
          Flat := nil;
          for J := 0 to High(Sig) - 1 do
            AddKid(Flat, Sig[J]);
          Result.Tree := P.NewNode(nkFile, [P.NewNode(nkError, Flat)]);
        end;
      end;
      Result.Diags := P.Diags;
    finally
      P.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function Parse(const Src: string; const Defines: array of string; Include: TIncludeResolver; const Path: string;
    Default: TDialect; Substitute: Boolean): TParseResult;
begin
  Result := ParseCore(Src, Defines, Include, Path, Default, Substitute, False);
end;

function ParseLibrary(const Src: string; Include: TIncludeResolver; const Path: string;
    Default: TDialect): TParseResult;
begin
  Result := ParseCore(Src, DefaultDefines, Include, Path, Default, True, True);
end;

function Reconstruct(R: TParseResult): string;
var
  Parts: TStringList;
  T, L: TToken;
begin
  Parts := TStringList.Create;
  try
    for T in Concat(R.Tree.Tokens, [R.Sig[High(R.Sig)]]) do
    begin
      for L in T.Leading do
        Parts.Add(L.Text);
      Parts.Add(T.Text);
    end;
    Parts.LineBreak := '';
    Parts.SkipLastLineBreak := True;
    Result := Parts.Text;
  finally
    Parts.Free;
  end;
end;

end.
