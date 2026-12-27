unit fplsp;
{$mode objfpc}
{$H+}

interface

uses
  Classes, Contnrs, SysUtils, fpjson, fplex, fpparse, fpsema, fpfmt, tp7stub, fpindex, tp7types, fpmaps, fpos,
      fpinstall, fpchain, fplspbase, fplspio, fplspdoc;

const
  DiagDelay = 0.15;
  DiagMaxDelay = 1.0;
  MaxScanBytes = 2000000;

type
  TBound = class
  public
    Key, Uri, Text: string;
    Res: TParseResult;
    Binder: TBinder;
    Prov: TProvider;
    Lines: TStringArray;
    constructor Create(const AKey, AUri, AText: string; ARes: TParseResult; ABinder: TBinder; AProv: TProvider);
    destructor Destroy; override;
  end;
  TKeyed = record
    Tok: TToken;
    Key: string;
    Sym: TSym;
    Decl: Boolean;
  end;
  TKeyeds = array of TKeyed;
  TDoc = class
  public
    Uri, Text, Path: string;
    Version: TJSONData;
    constructor Create(const AUri: string; AVersion: TJSONData; const AText: string);
    destructor Destroy; override;
  end;
  TPending = record
    Uri: string;
    First, Last: Double;
  end;
  TKeyText = record
    Key, Uri, Text: string;
  end;
  TKeyTexts = array of TKeyText;
  TServer = class;
  TSymAt = record
    Doc: TDoc;
    Prov: TProvider;
    Bound: TBound;
    Tok: TToken;
    Sym: TSym;
    Key: string;
  end;
  THandler = function(P: TJSONObject): TJSONData of object;
  THandlerFlag = (hfStaleOk, hfFpc, hfNotOnInclude);
  THandlerFlags = set of THandlerFlag;
  THandlerEntry = class
  public
    Fn: THandler;
    Flags: THandlerFlags;
  end;
  TReader = class(TThread)
  public
    Server: TServer;
    procedure Execute; override;
  end;
  TServer = class
  private
    FGraveBounds, FGraveProvs, FGraveMisc: TObjectList;
    FReports: TJSONArray;
    FReportLines: TStringArray;
    FReader: TReader;
    Handlers: TStrMap;
    procedure Bury;
    procedure DropProvider(P: TProvider);
    procedure AddReport(Tok: TToken; const Msg: string);
  public
    Channel: TTransport;
    Docs: TStrMap;
    Roots: TStringArray;
    Toolchain: TToolchain;
    ToolchainNote: string;
    Stubs: TStubStore;
    BoundCache: TStrMap;
    ProvCache: TObjectList;
    CanWatch: Boolean;
    Inlay: TJSONObject;
    TypeChecks: Boolean;
    Index: TProjectIndex;
    SymbolCache: TStrMap;
    Hierarchical: Boolean;
    Initialized, Shutdown: Boolean;
    Inbox: TInbox;
    Pending: array of TPending;
    ExitCode: Integer;
    HasExitCode: Boolean;
    constructor Create(ATransport: TTransport);
    destructor Destroy; override;
    procedure Reply(Id: TJSONData; Result: TJSONData);
    procedure ReplyError(Id: TJSONData; Code: Integer; const Message: string);
    procedure Notify(const Method: string; Params: TJSONData);
    procedure Cancel(Id: TJSONData);
    function IsCancelled(Id: TJSONData): Boolean;
    procedure CheckCancelled;
    function Run: Integer;
    function ReaderFinished: Boolean;
    function PendingIndex(const Uri: string): Integer;
    procedure SchedulePending(const Uri: string);
    procedure DropPending(const Uri: string);
    procedure ScheduleDiagnostics(Doc: TDoc);
    procedure FlushDiagnostics(Force: Boolean = False);
    procedure DispatchMsg(Msg: TJSONObject);
    function IsObjFpcDoc(P: TJSONObject): Boolean;
    function IsIncludeDoc(P: TJSONObject): Boolean;
    function IsFpc(Doc: TDoc): Boolean;
    function DialectOf(Doc: TDoc): TDialect;
    function Handle(const Method: string; P: TJSONObject; IsRequest: Boolean): TJSONData;
    function DocOf(P: TJSONObject; Required: Boolean = True): TDoc;
    function IsStub(const Path: string): Boolean;
    function ProviderFor(Doc: TDoc; IncludeSelf: Boolean = False; Texts: TStrMap = nil): TProvider;
    function BindDoc(Doc: TDoc; Prov: TProvider): TBound;
    function SyntaxBound(Doc: TDoc; Default: TDialect): TBound;
    function NewBound(const Key, Uri, Text: string; Prov: TProvider; WithIncludes: Boolean = False): TBound;
    function DocKey(Doc: TDoc): string;
    procedure Publish(Doc: TDoc);
    function SyntaxDiagnostics(Doc: TDoc; Prov: TProvider): TJSONArray;
    function FpcDiagnostics(Doc: TDoc; Prov: TProvider): TJSONArray;
    function Diagnose(Doc: TDoc): TJSONArray;
    function SemanticDiagnostics(Doc: TDoc; Bound: TBound; Prov: TProvider): TJSONArray;
    function UnusedItems(Doc: TDoc; Bound: TBound; Prov: TProvider): TObjectList;
    procedure RefreshDependents(Changed: TDoc; OnlyIncludes: Boolean = False);
    function Tpl: string;
    function FpcDir: string;
    function FpcProject: Boolean;
    function FormatText(Doc: TDoc): string;
    procedure AddHandler(const Method: string; Fn: THandler; Flags: THandlerFlags = []);
    function OnShutdown(P: TJSONObject): TJSONData;
    function OnDefinition(P: TJSONObject): TJSONData;
    function OnDeclaration(P: TJSONObject): TJSONData;
    function OnSemanticFull(P: TJSONObject): TJSONData;
    function OnSemanticRange(P: TJSONObject): TJSONData;
    function OnInitialize(P: TJSONObject): TJSONData;
    function OnInitialized(P: TJSONObject): TJSONData;
    function OnDidOpen(P: TJSONObject): TJSONData;
    function OnDidChange(P: TJSONObject): TJSONData;
    function OnDidSave(P: TJSONObject): TJSONData;
    function OnDidChangeWatchedFiles(P: TJSONObject): TJSONData;
    function OnDidClose(P: TJSONObject): TJSONData;
    function OnFormatting(P: TJSONObject): TJSONData;
    function StubTarget(Prov: TProvider; Sym: TSym; out Path: string; out Stub: TStub; out E: TStubEntry): Boolean;
    function StubHover(Prov: TProvider; Sym: TSym): string;
    function StubLocation(Prov: TProvider; Sym: TSym): TJSONData;
    function Locate(P: TJSONObject; Definition: Boolean): TJSONData;
    function Location(Doc: TDoc; Prov: TProvider; const Lines: TStringArray; const Path: string;
        DTok: TToken): TJSONData;
    function OnHover(P: TJSONObject): TJSONData;
    function ExprHover(P: TJSONObject): TJSONData;
    function OnCompletion(P: TJSONObject): TJSONData;
    function OnInlayHint(P: TJSONObject): TJSONData;
    function OnSignatureHelp(P: TJSONObject): TJSONData;
    function SignatureOf(Prov: TProvider; Sym: TSym; out NParams: Integer): TJSONObject;
    function Overloads(Prov: TProvider; Sym: TSym; ParamIndex: Integer): TJSONData;
    function OnTypeDefinition(P: TJSONObject): TJSONData;
    function SymbolAt(P: TJSONObject): TSymAt;
    function OnImplementation(P: TJSONObject): TJSONData;
    function ObjectTypes(Doc: TDoc; Bound: TBound): TObjectList;
    function HierarchyType(Bound: TBound; Sym: TSym): TSym;
    function HierItem(const Uri: string; const Lines: TStringArray; Sym: TSym): TJSONObject;
    function OnPrepareTypeHierarchy(P: TJSONObject): TJSONData;
    function ItemType(Item: TJSONObject; out Doc: TDoc; out Prov: TProvider; out Bound: TBound): TSym;
    function OnSupertypes(P: TJSONObject): TJSONData;
    function OnSubtypes(P: TJSONObject): TJSONData;
    function Candidates(Doc: TDoc): TKeyTexts;
    function Occurrences(Doc: TDoc; Bound: TBound; Sym: TSym; const Key: string; Family: Boolean): TObjectList;
    function OnDocumentHighlight(P: TJSONObject): TJSONData;
    function OnReferences(P: TJSONObject): TJSONData;
    function OnPrepareRename(P: TJSONObject): TJSONData;
    function OnRename(P: TJSONObject): TJSONData;
    function OnDocumentSymbol(P: TJSONObject): TJSONData;
    function OnSelectionRange(P: TJSONObject): TJSONData;
    function OnRangeFormatting(P: TJSONObject): TJSONData;
    function OnWorkspaceSymbol(P: TJSONObject): TJSONData;
    function OnCodeAction(P: TJSONObject): TJSONData;
    function Semantic(P: TJSONObject; Ranged: Boolean): TJSONData;
  end;

implementation

uses
  jsonparser, fpenc, fpdiff;

function SymKey(Sym: TSym; const Here: string): string;
begin
  if Sym.Kind = skUnit then
    Exit(#1'unit'#0 + LowerText(Sym.Name));
  if Sym.Implicit then
  begin
    if Sym.Owner <> nil then
      Exit(#1'self'#0 + SymKey(Sym.Owner, Here));
    Exit(#1'self'#0#1'none');
  end;
  if Sym.Tok = nil then
    Exit(#1'lib'#0 + SymKindNames[Sym.Kind] + #0 + LowerText(Sym.Name));
  if Sym.FileName <> '' then
    Result := PathKey(Sym.FileName)
  else
    Result := Here;
  Result := Result + #0 + IntToStr(Sym.Tok.Idx);
end;

constructor TBound.Create(const AKey, AUri, AText: string; ARes: TParseResult; ABinder: TBinder; AProv: TProvider);
begin
  Key := AKey;
  Uri := AUri;
  Text := AText;
  Res := ARes;
  Binder := ABinder;
  Prov := AProv;
  Lines := SplitLines(AText);
end;

destructor TBound.Destroy;
begin
  Binder.Free;
  Res.Free;
  inherited;
end;

function RefOrDecl(B: TBinder; Tok: TToken): TSym;
begin
  Result := TSym(B.Refs.Get(Tok));
  if Result = nil then
    Result := TSym(B.Decls.Get(Tok));
end;

function Keyed(B: TBound): TKeyeds;
var
  Tok: TToken;
  Sym: TSym;
  N: Integer;
begin
  Result := nil;
  N := 0;
  for Tok in B.Res.DocSig do
  begin
    if not (Tok.Kind in [tkIdent, tkInt]) then
      Continue;
    Sym := RefOrDecl(B.Binder, Tok);
    if (Sym = nil) and (Tok.Kind = tkInt) then
      Continue;
    if N = Length(Result) then
      SetLength(Result, 2 * N + 64);
    Result[N].Tok := Tok;
    Result[N].Sym := Sym;
    if Sym <> nil then
      Result[N].Key := SymKey(Sym, B.Key)
    else
      Result[N].Key := '';
    Result[N].Decl := B.Binder.Decls.Has(Tok);
    Inc(N);
  end;
  SetLength(Result, N);
end;

function DirectivesOf(N: TNode): TNode;
var
  K: TObject;
begin
  Result := nil;
  if N <> nil then
    for K in N.Kids do
      if IsKind(K, nkDirectives) then
        Exit(TNode(K));
end;

function IsVirtual(M: TSym): Boolean;
var
  Dirs: TNode;
  K: TObject;
begin
  Dirs := DirectivesOf(M.Node);
  if Dirs <> nil then
    for K in Dirs.Kids do
      if (K is TToken) and (LowerText(TToken(K).Text) = 'virtual') then
        Exit(True);
  Result := False;
end;

function VirtualChain(Binder: TBinder; M: TSym): TSyms;
var
  Ti, Anc: TTInfo;
  Up: TSym;
  Seen: Integer;
begin
  Result := [M];
  if (M.Owner = nil) or not IsVirtual(M) then
    Exit;
  Ti := Binder.TypeTi(M.Owner);
  if Ti <> nil then
    Anc := Ti.GetAncestor
  else
    Anc := nil;
  Seen := 0;
  while (Anc <> nil) and (Seen < 100) do
  begin
    Inc(Seen);
    Up := TSym(Anc.GetOwn.Get(LowerText(M.Name)));
    if (Up <> nil) and (Up.Kind = skRoutine) and (Up.Owner <> nil) and IsVirtual(Up) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Up;
    end
    else if Up <> nil then
      Break;
    Anc := Anc.GetAncestor;
  end;
end;

function ObjectNode(Sym: TSym): TNode;
begin
  if (Sym <> nil) and (Sym.Kind = skType) and (IsKind(Sym.TNode, nkObjectType) or IsKind(Sym.TNode, nkClassType)) then
    Result := TNode(Sym.TNode)
  else
    Result := nil;
end;

function AncestorSym(Binder: TBinder; Sym: TSym): TSym;
var
  Her: TNode;
begin
  Her := HeritageOf(ObjectNode(Sym));
  if (Her = nil) and IsKind(Sym.TNode, nkClassType) and IsTok(TNode(Sym.TNode).Kids[0], 'class')
      and (LowerText(Sym.Name) <> 'tobject') and (Sym.Scope <> nil) then
    Exit(Sym.Scope.Lookup('tobject'));
  if (Her = nil) or (Length(Her.Kids) < 2) or not (Her.Kids[1] is TNode) then
    Exit(nil);
  Result := Binder.TypeSym(Her.Kids[1], Sym.Scope);
end;

function WriteTargets(Res: TParseResult): TPtrMap;

function Head(D: TObject): TToken;
var
  Fields: TNodes;
  I: Integer;
  N: TNode;
begin
  if D is TToken then
    Exit(TToken(D));
  N := TNode(D);
  if N.Kind = nkDesignator then
  begin
    Fields := nil;
    for I := 1 to High(N.Kids) do
      if IsKind(N.Kids[I], nkField) and (Length(TNode(N.Kids[I]).Kids) > 1) then
      begin
        SetLength(Fields, Length(Fields) + 1);
        Fields[High(Fields)] := TNode(N.Kids[I]);
      end;
    if (Fields <> nil) and (Fields[High(Fields)].Kids[1] is TToken) then
      Exit(TToken(Fields[High(Fields)].Kids[1]));
    D := N.Kids[0];
  end;
  while (D is TNode) and (TNode(D).Kids <> nil) do
    D := TNode(D).Kids[0];
  if D is TToken then
    Result := TToken(D)
  else
    Result := nil;
end;
var
  N: TNode;
  T: TToken;
begin
  Result := TPtrMap.Create;
  for N in Res.Tree.Walk do
  begin
    if (N.Kind = nkAssign) and (N.Kids <> nil) then
      T := Head(N.Kids[0])
    else if (N.Kind = nkFor) and (Length(N.Kids) > 1) then
      T := Head(N.Kids[1])
    else
      Continue;
    if (T <> nil) and (T.Kind = tkIdent) then
      Result.Put(T, T);
  end;
end;

function ApplyTokenEdits(const Text: string; const Toks: TTokens; const New: string): string;
var
  Sorted: TTokens;
  I, J: Integer;
  X: TToken;
begin
  Sorted := Copy(Toks);
  for I := 1 to High(Sorted) do
  begin
    X := Sorted[I];
    J := I - 1;
    while (J >= 0) and (Sorted[J].Pos < X.Pos) do
    begin
      Sorted[J + 1] := Sorted[J];
      Dec(J);
    end;
    Sorted[J + 1] := X;
  end;
  Result := Text;
  for X in Sorted do
    Result := Copy(Result, 1, X.Pos - 1) + New + Copy(Result, X.Pos + Length(X.Text), MaxInt);
end;

function TypeNameNode(TN: TObject): TNode;
var
  N, Nxt: TNode;
  I: Integer;
begin
  while TN is TNode do
  begin
    N := TNode(TN);
    case N.Kind of
      nkNamedType:
        if (N.Kids <> nil) and (N.Kids[0] is TNode) then
          Exit(TNode(N.Kids[0]))
        else
          Exit(nil);
      nkPointerType:
        if (Length(N.Kids) > 1) and (N.Kids[1] is TNode) then
          Exit(TNode(N.Kids[1]))
        else
          Exit(nil);
      nkArrayType, nkPackedType, nkSetType, nkFileType: begin
        Nxt := nil;
        for I := High(N.Kids) downto 0 do
          if N.Kids[I] is TNode then
          begin
            Nxt := TNode(N.Kids[I]);
            Break;
          end;
        if (Nxt = nil) or (Nxt = N) then
          Exit(nil);
        TN := Nxt;
      end;
      else Exit(nil);
    end;
  end;
  Result := nil;
end;

function MethodLineOf(R: TNode): string;
var
  Owner, Decl, Dirs: TNode;
  Sig, Name: string;
  K: TObject;
begin
  RoutineNames(R, Owner, Decl);
  Sig := Compact(SignatureToks(R), 200);
  Name := '';
  if (Decl <> nil) and (Decl.Kids <> nil) then
    Name := TokText(Decl.Kids[0]);
  Result := StringReplace(RoutineHead(R) + ' ' + Name + SigText(Sig), ' :', ':', [rfReplaceAll]);
  Dirs := DirectivesOf(R);
  if Dirs <> nil then
    for K in Dirs.Kids do
      if (K is TToken) and (TToken(K).Kind = tkIdent) then
        Result := Result + '; ' + LowerText(TToken(K).Text);
  Result := Result + ';';
end;

function MembersText(Inner: TNode; Limit: Integer = 14): TStringArray;
var
  FL: TNode;
  K: TObject;
  N: TNode;
  IOf, I: Integer;
begin
  Result := nil;
  FL := FieldListOf(Inner);
  if FL <> nil then
    for K in FL.Kids do
    begin
      if not (K is TNode) then
        Continue;
      N := TNode(K);
      case N.Kind of
        nkFieldDecl: PushStr(Result, '  ' + Compact(N.Tokens, 120) + ';');
        nkRoutine: PushStr(Result, '  ' + MethodLineOf(N));
        nkSection: PushStr(Result, LowerText(Compact(N.Tokens)));
        nkProperty: PushStr(Result, '  ' + Compact(N.Tokens, 120));
        nkConstSection, nkTypeSection: PushStr(Result, '  ' + LowerText(KT(Kid(N, 0)).Text) + ' ...');
        nkVariantPart: begin
          IOf := -1;
          for I := 0 to High(N.Kids) do
            if (N.Kids[I] is TToken) and (LowerText(TToken(N.Kids[I]).Text) = 'of') then
            begin
              IOf := I;
              Break;
            end;
          if IOf >= 0 then
            PushStr(Result, '  ' + Compact(ToksOfKids(N.Kids, 0, IOf + 1), 120) + ' ...');
        end;
      end;
    end;
  if Length(Result) > Limit then
  begin
    SetLength(Result, Limit);
    PushStr(Result, '  ...');
  end;
end;

function LibLabel(K: TSymKind): string;
begin
  case K of
    skRoutine: Result := 'routine';
    skBuiltin: Result := 'standard routine';
    skVar: Result := 'var';
    skConst: Result := 'const';
    skType: Result := 'type';
    skField: Result := 'field';
    skEnum: Result := 'enumeration constant';
    skParam: Result := 'parameter';
    skUnit: Result := 'unit';
    skLabel: Result := 'label';
    else Result := '';
  end;
end;

function JoinLines(const A: TStringArray; const Sep: string = #10): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(A) do
  begin
    if I > 0 then
      Result := Result + Sep;
    Result := Result + A[I];
  end;
end;

function PropertyToks(N: TNode): TTokens;
var
  All: TTokens;
  I: Integer;
begin
  All := N.Tokens;
  Result := nil;
  for I := 0 to High(All) do
  begin
    if All[I].Text = ';' then
      Break;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := All[I];
  end;
end;

function PropertyTail(Sym: TSym): string;
begin
  if Sym.TNode <> nil then
    Result := ': ' + Compact(ToksOf(Sym.TNode), 200)
  else
    Result := '';
end;

function HoverMarkdown(Sym: TSym): string;
var
  Node, Inner, Her, Dirs: TNode;
  Owner, Text, Sig, Extra, Head, Enum: string;
  Parts: TTokens;
  K: TObject;
  Words: TStringArray;
begin
  if Sym.Kind = skUnit then
  begin
    if Sym.FileName <> '' then
      Extra := '*source: ' + BaseName(Sym.FileName) + '*'
    else
      Extra := '*standard library unit (no source)*';
    Exit('```pascal'#10'unit ' + Sym.Name + #10'```'#10 + Extra);
  end;
  if Sym.Implicit and (LowerText(Sym.Name) = 'result') then
  begin
    if Sym.TNode <> nil then
      Exit('```pascal'#10'Result: ' + Compact(ToksOf(Sym.TNode), 300) + #10'```'#10'*the value the function returns*');
    Exit('```pascal'#10'Result'#10'```'#10'*the value the function returns*');
  end;
  if Sym.Implicit then
  begin
    if Sym.Owner <> nil then
      Owner := Sym.Owner.Name
    else
      Owner := '?';
    Exit('```pascal'#10'Self: ' + Owner + #10'```'#10'*the object this method works on*');
  end;
  if Sym.Tok = nil then
  begin
    if Sym.Kind in [skVar, skConst, skType, skRoutine, skBuiltin] then
      Text := LibLabel(Sym.Kind) + ' ' + Sym.Name
    else
      Text := Sym.Name;
    if Sym.Home <> '' then
      Extra := '*unit ' + Sym.Home + '*'
    else
      Extra := '';
    Exit('```pascal'#10 + Text + #10'```'#10 + Extra);
  end;
  Node := Sym.Node;
  if Sym.Owner <> nil then
    Owner := Sym.Owner.Name + '.'
  else
    Owner := '';
  if (Sym.Kind = skRoutine) and (Node <> nil) and (Node.Kids <> nil) then
  begin
    Sig := Compact(SignatureToks(Node), 300);
    Text := StringReplace(RoutineHead(Node) + ' ' + Owner + Sym.Name + SigText(Sig), ' :', ':', [rfReplaceAll]);
    Dirs := DirectivesOf(Node);
    if (Dirs <> nil) and (Sym.Owner <> nil) then
    begin
      Words := nil;
      for K in Dirs.Kids do
        if (K is TToken) and (TToken(K).Kind = tkIdent) then
          PushStr(Words, LowerText(TToken(K).Text));
      if Words <> nil then
        Text := Text + '; ' + JoinLines(Words, '; ');
    end;
  end
  else if (Sym.MethodKind = 'property') and (Sym.Node <> nil) then
    Text := StringReplace(Compact(PropertyToks(Sym.Node), 300), Sym.Name + ' [', Sym.Name + '[', [])
  else if (Sym.MethodKind = 'property') and (Sym.Tok <> nil) then
    Text := 'property ' + Owner + Sym.Name + PropertyTail(Sym)
  else if (Sym.Kind in [skVar, skParam, skField]) and (Sym.TNode <> nil) then
  begin
    if Sym.Kind = skVar then
      Text := 'var '
    else
      Text := '';
    Text := Text + Sym.Name + ': ' + Compact(ToksOf(Sym.TNode), 300);
  end
  else if (Sym.Kind = skConst) and (Node <> nil) then
  begin
    Parts := ToksOfKids(Node.Kids, 1, Length(Node.Kids));
    if (Parts <> nil) and (Parts[High(Parts)].Text = ';') then
      SetLength(Parts, Length(Parts) - 1);
    Text := StringReplace('const ' + Sym.Name + ' ' + Compact(Parts, 300), ' :', ':', [rfReplaceAll]);
  end
  else if (Sym.Kind = skType) and (Sym.TNode is TNode) then
  begin
    Inner := TNode(Sym.TNode);
    while (Inner.Kind = nkPackedType) and (Length(Inner.Kids) > 1) and (Inner.Kids[1] is TNode) do
      Inner := TNode(Inner.Kids[1]);
    if Inner.Kind in [nkClassType, nkHelperType] then
    begin
      Head := '';
      for K in Inner.Kids do
        if IsKind(K, nkFieldList) then
          Break
        else if K is TToken then
          Head := Head + ' ' + LowerText(TToken(K).Text)
        else
          Head := Head + ' ' + Compact(TNode(K).Tokens);
      Text := 'type ' + Sym.Name + ' =' + StringReplace(Head, ' (', '(', [rfReplaceAll]);
      if FieldListOf(Inner) <> nil then
        Text := Text + #10 + JoinLines(MembersText(Inner)) + #10'end';
    end
    else if (Inner.Kind in [nkRecordType, nkObjectType]) and (FieldListOf(Inner) <> nil) then
    begin
      Her := HeritageOf(Inner);
      Head := LowerText(Inner.Tokens[0].Text);
      if Her <> nil then
        Head := Head + Compact(Her.Tokens);
      Text := 'type ' + Sym.Name + ' = ' + Head + #10 + JoinLines(MembersText(Inner)) + #10'end';
    end
    else
      Text := 'type ' + Sym.Name + ' = ' + Compact(ToksOf(Sym.TNode), 300);
  end
  else if (Sym.Kind = skType) and (Sym.TNode <> nil) then
    Text := 'type ' + Sym.Name + ' = ' + Compact(ToksOf(Sym.TNode), 300)
  else if Sym.Kind = skEnum then
  begin
    if Sym.TNode <> nil then
      Enum := Compact(ToksOf(Sym.TNode), 200)
    else
      Enum := '';
    Exit('```pascal'#10 + Sym.Name + #10'```'#10'*enumeration constant* of ' + Enum);
  end
  else if Sym.Kind = skLabel then
    Text := 'label ' + Sym.Name
  else
    Text := Sym.Name;
  if Sym.Kind = skParam then
    Extra := '*parameter*'
  else if Sym.MethodKind = 'property' then
    Extra := '*property*'
  else if Sym.Kind = skField then
    Extra := '*field*'
  else
    Extra := '';
  if (Sym.Owner <> nil) and (Sym.Kind in [skField, skRoutine, skType, skConst]) then
    if Sym.Kind = skRoutine then
      Extra := '*method of ' + Sym.Owner.Name + '*'
    else if Sym.MethodKind = 'property' then
      Extra := '*property of ' + Sym.Owner.Name + '*'
    else if Sym.Kind = skField then
      Extra := '*field of ' + Sym.Owner.Name + '*'
    else
      Extra := '*member of ' + Sym.Owner.Name + '*';
  Result := '```pascal'#10 + Text + #10'```';
  if Extra <> '' then
    Result := Result + #10 + Extra;
end;

function DiagJSON(const R: TLspRange; Severity: Integer; const Msg: string; Unnecessary: Boolean = False): TJSONObject;
begin
  Result := TJSONObject.Create(['range', RangeJSON(R), 'severity', Severity]);
  if Unnecessary then
    Result.Add('tags', TJSONArray.Create([1]));
  Result.Add('source', ServerName);
  Result.Add('message', Msg);
end;

function DiagnosticsFor(const Lines: TStringArray; Res: TParseResult): TJSONArray;
var
  D: TDiag;
  N, Len: Integer;
begin
  Result := TJSONArray.Create;
  for D in Res.Diags do
    Result.Add(DiagJSON(TokenRange(D.Token, Lines), 1, D.Message));
  if Res.Dialect = dlTP7 then
    for N := 0 to High(Lines) do
    begin
      Len := Utf8Length(Lines[N], 1, Length(Lines[N]));
      if Len > TpLineLimit then
        Result.Add(DiagJSON(MkRange(MkPos(N, Units(CharCopy(Lines[N], TpLineLimit))), MkPos(N, Units(Lines[N]))), 1,
            Format('line too long (%d characters): Turbo Pascal 7 accepts at most %d', [Len, TpLineLimit])));
    end;
end;

{ documents }
constructor TDoc.Create(const AUri: string; AVersion: TJSONData; const AText: string);
begin
  Uri := AUri;
  if AVersion <> nil then
    Version := AVersion.Clone
  else
    Version := nil;
  Text := AText;
  if not UriToPath(AUri, Path) then
    Path := '';
end;

destructor TDoc.Destroy;
begin
  Version.Free;
  inherited;
end;

procedure TReader.Execute;
var
  Msg: TJSONData;
  P: TJSONData;
begin
  repeat
    try
      Msg := Server.Channel.Read;
    except
      on E: Exception do
      begin
        Log('reader stopped: ' + E.Message);
        Msg := nil;
      end;
    end;
    if Msg = nil then
    begin
      Server.Inbox.Close;
      Exit;
    end;
    if (Msg is TJSONObject) and (TJSONObject(Msg).Get('method', '') = '$/cancelRequest') then
    begin
      P := TJSONObject(Msg).Find('params');
      if P is TJSONObject then
        Server.Cancel(TJSONObject(P).Find('id'))
      else
        Server.Cancel(nil);
      Msg.Free;
      Continue;
    end;
    Server.Inbox.Put(Msg);
  until False;
end;
{$PUSH}
{$Q-}
{$R-}

function TextHash(const S: string): string;
var
  H: QWord;
  C: Char;
begin
  H := QWord($CBF29CE484222325);
  for C in S do
    H := (H xor Ord(C)) * QWord($100000001B3);
  Result := IntToHex(H, 16);
end;
{$POP}

function BaseNoExt(const Path: string): string;
var
  Root, Ext: string;
begin
  SplitExt(BaseName(Path), Root, Ext);
  Result := Root;
end;

{ TServer: plumbing }
type
  TProvEntry = class
  public
    Key: string;
    Prov: TProvider;
  end;
  TSymbolsEntry = class
  public
    Stamp: string;
    Symbols: TJSONArray;
    destructor Destroy; override;
  end;
  TUnusedItem = class
  public
    Kind: string;
    Tok: TToken;
    Msg: string;
    Sym: TSym;
  end;

destructor TSymbolsEntry.Destroy;
begin
  Symbols.Free;
  inherited;
end;

constructor TServer.Create(ATransport: TTransport);
begin
  Channel := ATransport;
  Docs := TStrMap.Create;
  BoundCache := TStrMap.Create;
  ProvCache := TObjectList.Create(True);
  SymbolCache := TStrMap.Create;
  Inlay := TJSONObject.Create(['parameters', True, 'constants', True, 'endLabels', 25]);
  TypeChecks := True;
  Inbox := TInbox.Create;
  FGraveBounds := TObjectList.Create(True);
  FGraveProvs := TObjectList.Create(True);
  FGraveMisc := TObjectList.Create(True);
  Handlers := TStrMap.Create;
  AddHandler('initialize', @OnInitialize);
  AddHandler('initialized', @OnInitialized);
  AddHandler('shutdown', @OnShutdown);
  AddHandler('textDocument/didOpen', @OnDidOpen);
  AddHandler('textDocument/didChange', @OnDidChange);
  AddHandler('textDocument/didSave', @OnDidSave);
  AddHandler('workspace/didChangeWatchedFiles', @OnDidChangeWatchedFiles);
  AddHandler('textDocument/didClose', @OnDidClose);
  AddHandler('textDocument/formatting', @OnFormatting, [hfFpc, hfNotOnInclude]);
  AddHandler('textDocument/rangeFormatting', @OnRangeFormatting, [hfFpc, hfNotOnInclude]);
  AddHandler('textDocument/codeAction', @OnCodeAction, [hfStaleOk, hfNotOnInclude]);
  AddHandler('textDocument/definition', @OnDefinition, [hfFpc]);
  AddHandler('textDocument/declaration', @OnDeclaration, [hfFpc]);
  AddHandler('textDocument/hover', @OnHover, [hfFpc]);
  AddHandler('textDocument/completion', @OnCompletion, [hfFpc]);
  AddHandler('textDocument/inlayHint', @OnInlayHint, [hfFpc]);
  AddHandler('textDocument/signatureHelp', @OnSignatureHelp, [hfFpc]);
  AddHandler('textDocument/typeDefinition', @OnTypeDefinition, [hfFpc]);
  AddHandler('textDocument/implementation', @OnImplementation, [hfFpc]);
  AddHandler('textDocument/prepareTypeHierarchy', @OnPrepareTypeHierarchy, [hfFpc]);
  AddHandler('typeHierarchy/supertypes', @OnSupertypes);
  AddHandler('typeHierarchy/subtypes', @OnSubtypes);
  AddHandler('textDocument/documentHighlight', @OnDocumentHighlight, [hfFpc, hfStaleOk]);
  AddHandler('textDocument/references', @OnReferences, [hfFpc]);
  AddHandler('textDocument/prepareRename', @OnPrepareRename, [hfFpc]);
  AddHandler('textDocument/rename', @OnRename, [hfFpc]);
  AddHandler('textDocument/documentSymbol', @OnDocumentSymbol, [hfFpc]);
  AddHandler('textDocument/selectionRange', @OnSelectionRange, [hfFpc]);
  AddHandler('workspace/symbol', @OnWorkspaceSymbol);
  AddHandler('textDocument/semanticTokens/full', @OnSemanticFull, [hfFpc, hfStaleOk]);
  AddHandler('textDocument/semanticTokens/range', @OnSemanticRange, [hfFpc, hfStaleOk]);
end;

destructor TServer.Destroy;
var
  I: Integer;
begin
  for I := 0 to BoundCache.Count - 1 do
    FGraveBounds.Add(BoundCache.At(I));
  BoundCache.Free;
  for I := 0 to ProvCache.Count - 1 do
    FGraveProvs.Add(TProvEntry(ProvCache[I]).Prov);
  ProvCache.Free;
  Bury;
  for I := 0 to Docs.Count - 1 do
    Docs.At(I).Free;
  Docs.Free;
  for I := 0 to SymbolCache.Count - 1 do
    SymbolCache.At(I).Free;
  SymbolCache.Free;
  Inlay.Free;
  Stubs.Free;
  Index.Free;
  Inbox.Free;
  FGraveBounds.Free;
  FGraveProvs.Free;
  FGraveMisc.Free;
  for I := 0 to Handlers.Count - 1 do
    Handlers.At(I).Free;
  Handlers.Free;
  if FReader <> nil then
  begin
    FReader.WaitFor;
    FReader.Free;
  end;
  inherited;
end;

function TServer.Tpl: string;
begin
  Result := Toolchain.Tpl;
end;

function TServer.FpcDir: string;
begin
  if FpcProject then
    Result := Toolchain.Dir
  else
    Result := '';
end;

function TServer.FpcProject: Boolean;
begin
  Result := Toolchain.Kind = tcFpc;
end;

procedure TServer.Bury;
begin
  FGraveMisc.Clear;
  FGraveBounds.Clear;
  FGraveProvs.Clear;
end;

procedure TServer.DropProvider(P: TProvider);
var
  I: Integer;
begin
  for I := BoundCache.Count - 1 downto 0 do
    if TBound(BoundCache.At(I)).Prov = P then
    begin
      FGraveBounds.Add(BoundCache.At(I));
      BoundCache.Remove(BoundCache.KeyAt(I));
    end;
  FGraveProvs.Add(P);
end;

procedure TServer.Reply(Id: TJSONData; Result: TJSONData);
var
  M: TJSONObject;
begin
  M := TJSONObject.Create(['jsonrpc', '2.0']);
  try
    if Id <> nil then
      M.Add('id', Id.Clone)
    else
      M.Add('id', TJSONNull.Create);
    if Result = nil then
      Result := TJSONNull.Create;
    M.Add('result', Result);
    Channel.Send(M);
  finally
    M.Free;
  end;
end;

procedure TServer.ReplyError(Id: TJSONData; Code: Integer; const Message: string);
var
  M: TJSONObject;
begin
  M := TJSONObject.Create(['jsonrpc', '2.0']);
  try
    if Id <> nil then
      M.Add('id', Id.Clone)
    else
      M.Add('id', TJSONNull.Create);
    M.Add('error', TJSONObject.Create(['code', Code, 'message', Message]));
    Channel.Send(M);
  finally
    M.Free;
  end;
end;

procedure TServer.Notify(const Method: string; Params: TJSONData);
var
  M: TJSONObject;
begin
  M := TJSONObject.Create(['jsonrpc', '2.0', 'method', Method, 'params', Params]);
  try
    Channel.Send(M);
  finally
    M.Free;
  end;
end;

procedure TServer.Cancel(Id: TJSONData);
begin
  Inbox.Cancel(Id);
end;

function TServer.IsCancelled(Id: TJSONData): Boolean;
begin
  Result := Inbox.TakeCancelled(Id);
end;

procedure TServer.CheckCancelled;
begin
  if Inbox.CurrentCancelled then
    raise ERequestError.Create(RequestCancelled, 'request cancelled');
end;

function TServer.Run: Integer;
var
  Reader: TReader;
  Wait, Due, Now_: Double;
  P: TPending;
  Ms: Integer;
  Msg: TJSONData;
  Ended: Boolean;
begin
  Reader := TReader.Create(True);
  Reader.Server := Self;
  Reader.FreeOnTerminate := False;
  FReader := Reader;
  Reader.Start;
  while not HasExitCode do
  begin
    Ms := -1;
    if Pending <> nil then
    begin
      Now_ := MonotonicSeconds;
      Wait := 1e30;
      for P in Pending do
      begin
        Due := P.Last + DiagDelay;
        if P.First + DiagMaxDelay < Due then
          Due := P.First + DiagMaxDelay;
        if Due - Now_ < Wait then
          Wait := Due - Now_;
      end;
      if Wait < 0 then
        Wait := 0;
      Ms := Trunc(Wait * 1000) + 1;
    end;
    if not Inbox.Get(Ms, Msg, Ended) then
    begin
      FlushDiagnostics;
      Bury;
      Continue;
    end;
    if Ended then
    begin
      if Shutdown then
        Exit(0);
      Exit(1);
    end;
    try
      if Msg is TJSONObject then
        DispatchMsg(TJSONObject(Msg));
    finally
      Msg.Free;
      Bury;
    end;
  end;
  Result := ExitCode;
end;

function TServer.ReaderFinished: Boolean;
begin
  Result := (FReader = nil) or FReader.Finished;
end;

function TServer.PendingIndex(const Uri: string): Integer;
begin
  for Result := 0 to High(Pending) do
    if Pending[Result].Uri = Uri then
      Exit;
  Result := -1;
end;

procedure TServer.SchedulePending(const Uri: string);
var
  I: Integer;
  Now_: Double;
begin
  Now_ := MonotonicSeconds;
  I := PendingIndex(Uri);
  if I < 0 then
  begin
    SetLength(Pending, Length(Pending) + 1);
    I := High(Pending);
    Pending[I].Uri := Uri;
    Pending[I].First := Now_;
  end;
  Pending[I].Last := Now_;
end;

procedure TServer.DropPending(const Uri: string);
var
  I: Integer;
begin
  I := PendingIndex(Uri);
  if I >= 0 then
    Delete(Pending, I, 1);
end;

procedure TServer.ScheduleDiagnostics(Doc: TDoc);
begin
  SchedulePending(Doc.Uri);
end;

procedure TServer.FlushDiagnostics(Force: Boolean);
var
  Snapshot: array of TPending;
  P: TPending;
  Now_, Due: Double;
  Doc: TDoc;
begin
  Now_ := MonotonicSeconds;
  Snapshot := Copy(Pending);
  for P in Snapshot do
  begin
    Due := P.Last + DiagDelay;
    if P.First + DiagMaxDelay < Due then
      Due := P.First + DiagMaxDelay;
    if not Force and (Now_ < Due) then
      Continue;
    DropPending(P.Uri);
    Doc := TDoc(Docs.Get(P.Uri));
    if Doc <> nil then
      Publish(Doc);
  end;
end;

procedure TServer.DispatchMsg(Msg: TJSONObject);
var
  E: THandlerEntry;
  MethodData, Id, PD: TJSONData;
  Method: string;
  IsRequest: Boolean;
  P: TJSONObject;
  Res: TJSONData;
begin
  MethodData := Msg.Find('method');
  if (MethodData = nil) or (MethodData.JSONType = jtNull) then
    Exit;
  Method := MethodData.AsString;
  Id := Msg.Find('id');
  IsRequest := Id <> nil;
  if (Id <> nil) and (Id.JSONType = jtNull) then
    Id := nil;
  PD := Msg.Find('params');
  if (PD is TJSONObject) and Truthy(PD) then
    P := TJSONObject(PD)
  else
    P := TJSONObject.Create;
  Inbox.Start(Id);
  try
    try
      if Method = 'exit' then
      begin
        HasExitCode := True;
        if Shutdown then
          ExitCode := 0
        else
          ExitCode := 1;
        Exit;
      end;
      if not Initialized and (Method <> 'initialize') then
      begin
        if IsRequest then
          raise ERequestError.Create(ServerNotInitialized, 'server not initialized');
        Exit;
      end;
      if Initialized and (Method = 'initialize') then
        raise ERequestError.Create(InvalidRequest, 'server is already initialized');
      if Shutdown and IsRequest then
        raise ERequestError.Create(InvalidRequest, 'server is shutting down');
      if IsRequest and IsCancelled(Id) then
        raise ERequestError.Create(RequestCancelled, 'request cancelled');
      E := THandlerEntry(Handlers.Get(Method));
      if IsRequest and (E <> nil) and (hfStaleOk in E.Flags)
          and Inbox.ChangeWaiting(JStr(JObj(P, 'textDocument'), 'uri')) then
        raise ERequestError.Create(ContentModified, 'the document changed');
      Res := Handle(Method, P, IsRequest);
      if IsRequest then
        Reply(Id, Res)
      else
        Res.Free;
    except
      on E: ERequestError do
        if IsRequest then
          ReplyError(Id, E.Code, E.Message)
        else
          Log('notification ' + Method + ' failed: ' + E.Message);
      on E: Exception do
      begin
        Log('internal error in ' + Method + ': ' + E.ClassName + ': ' + E.Message);
        DumpExceptionBackTrace(StdErr);
        if IsRequest then
          ReplyError(Id, InternalError, E.ClassName + ': ' + E.Message);
      end;
    end;
  finally
    Inbox.Finish;
    if P <> PD then
      P.Free;
  end;
end;

function TServer.DocOf(P: TJSONObject; Required: Boolean): TDoc;
var
  TD: TJSONObject;
  Uri: string;
begin
  TD := JObj(P, 'textDocument');
  if TD = nil then
    raise Exception.Create('KeyError: ''textDocument''');
  if not JHas(TD, 'uri') then
    raise Exception.Create('KeyError: ''uri''');
  Uri := JStr(TD, 'uri');
  Result := TDoc(Docs.Get(Uri));
  if (Result = nil) and Required then
    raise ERequestError.Create(InvalidParams, 'document is not open: ' + Uri);
end;

function TServer.IsStub(const Path: string): Boolean;
begin
  Result := (Stubs <> nil) and Stubs.IsStub(Path);
end;

function IsIncludeFile(const Path: string): Boolean;
begin
  Result := LowerText(ExtOf(Path)) = '.inc';
end;

function TServer.DocKey(Doc: TDoc): string;
begin
  if Doc.Path <> '' then
    Result := PathKey(Doc.Path)
  else
    Result := Doc.Uri;
end;

function TServer.ProviderFor(Doc: TDoc; IncludeSelf: Boolean; Texts: TStrMap): TProvider;
var
  Dirs, Uniq, Seen: TStringArray;
  D, U, K, Key: string;
  I, J: Integer;
  Overlay: TStrMap;
  O: TDoc;
  Keys: TStringList;
  E, Stale: TProvEntry;
  Found, Fpc: Boolean;
begin
  Dirs := nil;
  Fpc := FpcProject;
  if (Doc.Path <> '') and not IsStub(Doc.Path) then
    PushStr(Dirs, DirName(Doc.Path));
  for D in Roots do
    PushStr(Dirs, D);
  for U in Tp7UnitDirs(Toolchain) do
    PushStr(Dirs, U);
  Uniq := nil;
  Seen := nil;
  for D in Dirs do
  begin
    K := NormCase(AbsPath(D));
    Found := False;
    for U in Seen do
      if U = K then
        Found := True;
    if not Found then
    begin
      PushStr(Seen, K);
      PushStr(Uniq, D);
    end;
  end;
  Overlay := TStrMap.Create;
  Keys := TStringList.Create;
  try
    for I := 0 to Docs.Count - 1 do
    begin
      O := TDoc(Docs.At(I));
      if (O.Path <> '') and (IncludeSelf or (O <> Doc)) then
        Overlay.Put(PathKey(O.Path), O);
    end;
    if Texts <> nil then
      for I := 0 to Texts.Count - 1 do
        Overlay.Put(Texts.KeyAt(I), Texts.At(I));
    for I := 0 to Overlay.Count - 1 do
      Keys.Add(Overlay.KeyAt(I));
    Keys.Sorted := False;
    Keys.CaseSensitive := True;
    Keys.Sort;
    Key := '';
    for K in Seen do
      Key := Key + K + #1;
    if Fpc then
      Key := Key + #2 + 'fpc:' + FpcDir + #2
    else
      Key := Key + #2 + Tpl + #2;
    for I := 0 to Keys.Count - 1 do
    begin
      if Overlay.Get(Keys[I]) is TDoc then
        D := TDoc(Overlay.Get(Keys[I])).Text
      else
        D := TTextHolder(Overlay.Get(Keys[I])).Text;
      Key := Key + Keys[I] + #0 + TextHash(D) + #1;
    end;
    Stale := nil;
    for J := 0 to ProvCache.Count - 1 do
    begin
      E := TProvEntry(ProvCache[J]);
      if E.Key <> Key then
        Continue;
      if E.Prov.StillValid then
      begin
        ProvCache.Extract(E);
        ProvCache.Add(E);
        Exit(E.Prov);
      end;
      Stale := E;
      Break;
    end;
    if Fpc then
    begin
      Result := TProvider.Create(Uniq, '', Index);
      Result.UseFpc(FpcDir);
    end
    else
      Result := TProvider.Create(Uniq, Tpl, Index);
    Result.Near := Doc.Path;
    for I := 0 to Overlay.Count - 1 do
      if Overlay.At(I) is TDoc then
        Result.SetOverlay(Overlay.KeyAt(I), TDoc(Overlay.At(I)).Text)
      else
        Result.SetOverlay(Overlay.KeyAt(I), TTextHolder(Overlay.At(I)).Text);
    if Stale <> nil then
    begin
      DropProvider(Stale.Prov);
      Stale.Prov := Result;
      ProvCache.Extract(Stale);
      ProvCache.Add(Stale);
    end
    else
    begin
      E := TProvEntry.Create;
      E.Key := Key;
      E.Prov := Result;
      ProvCache.Add(E);
    end;
    while ProvCache.Count > 6 do
    begin
      DropProvider(TProvEntry(ProvCache[0]).Prov);
      ProvCache.Delete(0);
    end;
  finally
    Keys.Free;
    Overlay.Free;
  end;
end;

function TServer.NewBound(const Key, Uri, Text: string; Prov: TProvider; WithIncludes: Boolean): TBound;
var
  Res: TParseResult;
  B: TBinder;
  Path: string;
begin
  if WithIncludes then
  begin
    if IsAbsPath(Key) then
      Path := Key
    else
      Path := '';
    Res := Parse(Text, DefaultDefines, Prov.IncludeResolver(Path), Path, Prov.DefaultDialect);
  end
  else
    Res := Parse(Text, DefaultDefines, nil, '', Prov.DefaultDialect);
  B := nil;
  try
    B := TBinder.Create(Res, Prov);
    B.Normalize := True;
    B.Run;
  except
    B.Free;
    Res.Free;
    raise;
  end;
  Result := TBound.Create(Key, Uri, Text, Res, B, Prov);
  FGraveBounds.Add(Result);
end;

function TServer.BindDoc(Doc: TDoc; Prov: TProvider): TBound;
var
  Got: TBound;
  Res: TParseResult;
  B: TBinder;
begin
  Got := TBound(BoundCache.Get(Doc.Uri));
  if (Got <> nil) and (Got.Prov = Prov) and (Got.Text = Doc.Text) then
    Exit(Got);
  Res := Parse(Doc.Text, DefaultDefines, Prov.IncludeResolver(Doc.Path), Doc.Path, Prov.DefaultDialect);
  B := nil;
  try
    B := TBinder.Create(Res, Prov);
    B.Normalize := True;
    B.Run;
  except
    B.Free;
    Res.Free;
    raise;
  end;
  Result := TBound.Create(DocKey(Doc), Doc.Uri, Doc.Text, Res, B, Prov);
  if Got <> nil then
    FGraveBounds.Add(Got);
  BoundCache.Put(Doc.Uri, Result);
end;

procedure TServer.Publish(Doc: TDoc);
var
  Diags: TJSONArray;
  V: TJSONData;
begin
  Diags := Diagnose(Doc);
  if Doc.Version <> nil then
    V := Doc.Version.Clone
  else
    V := TJSONNull.Create;
  Notify('textDocument/publishDiagnostics', TJSONObject.Create(['uri', Doc.Uri, 'version', V, 'diagnostics', Diags]));
end;

function InactiveHints(Res: TParseResult; const Lines: TStringArray): TJSONArray;
var
  Run: TTokens;
  Tok: TToken;

procedure Flush_;
var
  A, B: Integer;
begin
  A := 0;
  B := High(Run);
  while (B >= A) and (Run[B].Kind in [tkWS, tkNL]) do
    Dec(B);
  while (A <= B) and (Run[A].Kind in [tkWS, tkNL]) do
    Inc(A);
  if A <= B then
    Result.Add(DiagJSON(MkRange(TokenRange(Run[A], Lines).S, TokenRange(Run[B], Lines).E), 4,
        'inactive code: this branch of the conditional compilation is switched off', True));
  Run := nil;
end;
begin
  Result := TJSONArray.Create;
  Run := nil;
  for Tok in Res.Tokens do
    if Tok.Active or (Tok.Kind = tkEOF) then
      Flush_
    else
    begin
      SetLength(Run, Length(Run) + 1);
      Run[High(Run)] := Tok;
    end;
  Flush_;
end;

function TServer.FpcDiagnostics(Doc: TDoc; Prov: TProvider): TJSONArray;
var
  Bound: TBound;
  B: TBinder;
  Tok: TToken;
  Inc_: TInclude;
  Blind: Boolean;
  Seen: TPtrMap;
begin
  Bound := BindDoc(Doc, Prov);
  Result := DiagnosticsFor(Bound.Lines, Bound.Res);
  AddAll(Result, InactiveHints(Bound.Res, Bound.Lines));
  if Bound.Res.Diags <> nil then
    Exit;
  B := Bound.Binder;
  Blind := (B.MissingUnits <> nil) or (Prov.Errors.Count > 0)
      or ((Prov.FpcLib <> nil) and (Prov.FpcLib.Errors.Count > 0));
  for Inc_ in Bound.Res.Includes do
    if not Inc_.Resolved then
      Blind := True;
  if Blind then
    Exit;
  Seen := TPtrMap.Create;
  try
    for Tok in B.Unresolved do
      if not Seen.Has(Tok) and (Tok.Kind = tkIdent) and (Tok.FileName = '') then
      begin
        Seen.Put(Tok, Tok);
        Result.Add(DiagJSON(TokenRange(Tok, Bound.Lines), 1, Format('unknown identifier ''%s''', [Tok.Text])));
      end;
  finally
    Seen.Free;
  end;
end;

function TServer.SyntaxDiagnostics(Doc: TDoc; Prov: TProvider): TJSONArray;
var
  Res: TParseResult;
  Lines: TStringArray;
begin
  Res := Parse(Doc.Text, DefaultDefines, Prov.IncludeResolver(Doc.Path), Doc.Path, Prov.DefaultDialect);
  try
    Lines := SplitLines(Doc.Text);
    Result := DiagnosticsFor(Lines, Res);
    AddAll(Result, InactiveHints(Res, Lines));
  finally
    Res.Free;
  end;
end;

function TServer.Diagnose(Doc: TDoc): TJSONArray;
var
  Prov: TProvider;
  Bound: TBound;
  More: TJSONArray;
begin
  if IsStub(Doc.Path) or IsIncludeFile(Doc.Path) then
    Exit(TJSONArray.Create);
  Prov := ProviderFor(Doc);
  if IsFpc(Doc) and (FpcDir = '') then
    Exit(SyntaxDiagnostics(Doc, Prov));
  if IsFpc(Doc) then
    Exit(FpcDiagnostics(Doc, Prov));
  Bound := BindDoc(Doc, Prov);
  Result := DiagnosticsFor(Bound.Lines, Bound.Res);
  AddAll(Result, InactiveHints(Bound.Res, Bound.Lines));
  try
    More := SemanticDiagnostics(Doc, Bound, Prov);
    AddAll(Result, More);
  except
    on E: Exception do
      Log('semantic diagnostics failed: ' + E.ClassName + ': ' + E.Message);
  end;
end;

procedure TServer.AddReport(Tok: TToken; const Msg: string);
begin
  FReports.Add(DiagJSON(TokenRange(Tok, FReportLines), 1, Msg));
end;

function RoutineHasNoBodyByDesign(Node: TNode): Boolean;
var
  T: TToken;
  L: string;
begin
  for T in Node.Tokens do
  begin
    L := LowerText(T.Text);
    if (L = 'external') or (L = 'inline') then
      Exit(True);
  end;
  Result := False;
end;

function VisibleOutside(Sym: TSym; Bound: TBound): Boolean;
var
  Root, Impl: TNode;
  K: TObject;
  First: TToken;
begin
  if Sym.Implicit then
    Exit(False);
  if Sym.Tok = nil then
    Exit(True);
  if Sym.Kind in [skParam, skLabel] then
    Exit(False);
  if (Sym.FileName <> '') and (PathKey(Sym.FileName) <> Bound.Key) then
    Exit(True);
  Root := nil;
  if (Bound.Res.Tree.Kids <> nil) and (Bound.Res.Tree.Kids[0] is TNode) then
    Root := TNode(Bound.Res.Tree.Kids[0]);
  if (Root = nil) or (Root.Kind <> nkUnit) then
    Exit(False);
  Impl := nil;
  for K in Root.Kids do
    if IsKind(K, nkImplementation) then
    begin
      Impl := TNode(K);
      Break;
    end;
  First := nil;
  if Impl <> nil then
    First := FirstToken(Impl);
  Result := (First = nil) or (Sym.Tok.Idx < First.Idx);
end;

function SplitWords(const Text: string; Into: TStrMap): Boolean;
var
  I, Start, Len: SizeInt;
begin
  I := 1;
  while I <= Length(Text) do
    if Text[I] in ['A'..'Z', 'a'..'z', '_'] then
    begin
      Start := I;
      Inc(I);
      while IsWordAt(Text, I, Len) do
        Inc(I, Len);
      Into.Put(LowerText(Copy(Text, Start, I - Start)), Into);
    end
    else
      Inc(I);
  Result := True;
end;

function HiddenWords(Res: TParseResult; const AsmNodes: TNodes): TStrMap;
var
  Tok, T: TToken;
  N: TNode;
  Toks: TTokens;
begin
  Result := TStrMap.Create;
  for Tok in Res.DocSig do
    for T in Tok.Leading do
      if not T.Active then
        SplitWords(T.Text, Result);
  for N in AsmNodes do
  begin
    Toks := N.Tokens;
    if Toks <> nil then
      SplitWords(Copy(Res.Source, Toks[0].Pos, Toks[High(Toks)].Pos + Length(Toks[High(Toks)].Text) - Toks[0].Pos),
          Result);
  end;
end;

function TServer.UnusedItems(Doc: TDoc; Bound: TBound; Prov: TProvider): TObjectList;
var
  Res: TParseResult;
  B: TBinder;
  UsesNodes, AsmNodes: TNodes;
  N, Nm: TNode;
  Hidden, UsedUnits, UsedPaths: TStrMap;
  PIn, PEnum, PById, PSyms: TPtrMap;
  T, Tok: TToken;
  I: Integer;
  Sym: TSym;
  Info: TUnitInfo;
  K: TObject;
  Lbl: string;
  Skip: Boolean;

procedure Hint(ATok: TToken; const AMsg, AKind: string; ASym: TSym);
var
  It: TUnusedItem;
begin
  It := TUnusedItem.Create;
  It.Tok := ATok;
  It.Msg := AMsg;
  It.Kind := AKind;
  It.Sym := ASym;
  Result.Add(It);
end;
begin
  Result := TObjectList.Create(True);
  Res := Bound.Res;
  B := Bound.Binder;
  UsesNodes := nil;
  AsmNodes := nil;
  for N in Res.Tree.Walk do
    if N.Kind = nkUsesClause then
    begin
      SetLength(UsesNodes, Length(UsesNodes) + 1);
      UsesNodes[High(UsesNodes)] := N;
    end
    else if N.Kind = nkAsm then
    begin
      SetLength(AsmNodes, Length(AsmNodes) + 1);
      AsmNodes[High(AsmNodes)] := N;
    end;
  Hidden := HiddenWords(Res, AsmNodes);
  PIn := TPtrMap.Create;
  PSyms := TPtrMap.Create;
  PEnum := TPtrMap.Create;
  PById := TPtrMap.Create;
  UsedUnits := TStrMap.Create;
  UsedPaths := TStrMap.Create;
  try
    for N in UsesNodes do
      for T in N.Tokens do
        PIn.Put(T, T);
    for I := 0 to B.Refs.Count - 1 do
    begin
      Tok := TToken(B.Refs.KeyAt(I));
      if B.Decls.Has(Tok) or PIn.Has(Tok) then
        Continue;
      Sym := TSym(B.Refs.At(I));
      PSyms.Put(Sym, Sym);
      if Sym.Kind = skUnit then
        UsedUnits.Put(LowerText(Sym.Name), Sym)
      else if Sym.Lib and (Sym.Home <> '') then
        UsedUnits.Put(LowerText(Sym.Home), Sym)
      else if Sym.FileName <> '' then
        UsedPaths.Put(PathKey(Sym.FileName), Sym);
    end;
    for I := 0 to B.Refs.Count - 1 do
    begin
      Sym := TSym(B.Refs.At(I));
      if (Sym.Kind = skEnum) and (Sym.TypeTok <> nil) and not B.Decls.Has(B.Refs.KeyAt(I)) then
        PEnum.Put(Sym.TypeTok, Sym);
    end;
    for T in Res.Sig do
      if T.Via = nil then
        PById.Put(T, T);
    for I := 0 to B.Decls.Count - 1 do
    begin
      Tok := TToken(B.Decls.KeyAt(I));
      if not PById.Has(Tok) then
        Continue;
      Sym := TSym(B.Decls.At(I));
      if (Sym.Tok <> Tok) or not (Sym.Kind in [skVar, skConst, skType]) or Sym.Implicit then
        Continue;
      if PSyms.Has(Sym) or Hidden.Has(LowerText(Sym.Name)) or VisibleOutside(Sym, Bound) then
        Continue;
      if (Sym.Kind = skType) and PEnum.Has(Tok) then
        Continue;
      case Sym.Kind of
        skVar: Lbl := 'variable';
        skConst: Lbl := 'constant';
        else Lbl := 'type';
      end;
      Hint(Tok, Format('%s ''%s'' is declared but never used', [Lbl, Sym.Name]), SymKindNames[Sym.Kind], Sym);
    end;
    for N in UsesNodes do
      for K in N.Kids do
      begin
        if not IsKind(K, nkName) or (TNode(K).Kids = nil) then
          Continue;
        Nm := TNode(K);
        Tok := KT(Nm.Kids[0]);
        Info := Prov.Get(Tok.Text);
        if (Info = nil) or (LowerText(Info.Name) = 'system') then
          Continue;
        if UsedUnits.Has(LowerText(Info.Name)) or ((Info.Path <> '') and UsedPaths.Has(PathKey(Info.Path))) then
          Continue;
        Skip := False;
        for I := 0 to Info.Exports_.Count - 1 do
          if Hidden.Has(Info.Exports_.KeyAt(I)) then
          begin
            Skip := True;
            Break;
          end;
        if Skip then
          Continue;
        Hint(Tok, Format('unit ''%s'' is not used: no name declared in it appears in this file', [Info.Name]), 'unit',
            nil);
      end;
  finally
    UsedPaths.Free;
    UsedUnits.Free;
    PById.Free;
    PEnum.Free;
    PSyms.Free;
    PIn.Free;
    Hidden.Free;
  end;
end;

function TServer.SemanticDiagnostics(Doc: TDoc; Bound: TBound; Prov: TProvider): TJSONArray;
var
  Res: TParseResult;
  B: TBinder;
  Lines: TStringArray;
  Tok, T: TToken;
  Err, Name, Rest, Where, What: string;
  I, J: Integer;
  Inc_: TInclude;
  Included, Blind, IsMissing: Boolean;
  Seen: TPtrMap;
  D: TDup;
  Diagnostic: TDiag;
  Sym: TSym;
  Items: TObjectList;

procedure Add(ATok: TToken; Severity: Integer; const Msg: string);
begin
  Result.Add(DiagJSON(TokenRange(ATok, Lines), Severity, Msg));
end;
begin
  Result := TJSONArray.Create;
  Res := Bound.Res;
  B := Bound.Binder;
  if Res.Diags <> nil then
    Exit;
  Lines := Bound.Lines;
  for Diagnostic in B.Diags do
    Add(Diagnostic.Token, 1, Diagnostic.Message);
  for Tok in B.MissingUnits do
    Add(Tok, 1,
        Format('unit ''%s'' not found: there is no %s.pas or %s.tpu in the search path (Turbo Pascal: file not found)',
        [Tok.Text, Tok.Text, Tok.Text]));
  for I := 0 to Prov.Errors.Count - 1 do
  begin
    Err := Prov.Errors[I];
    J := Pos(':', Err);
    if J > 0 then
    begin
      Name := LowerText(StripSpace(Copy(Err, 1, J - 1)));
      Rest := StripSpace(Copy(Err, J + 1, MaxInt));
    end
    else
    begin
      Name := LowerText(StripSpace(Err));
      Rest := Err;
    end;
    Tok := nil;
    for T in Res.Sig do
      if (T.Kind = tkIdent) and (LowerText(T.Text) = Name) then
      begin
        Tok := T;
        Break;
      end;
    if Tok = nil then
      Continue;
    IsMissing := False;
    for T in B.MissingUnits do
      if T = Tok then
        IsMissing := True;
    if not IsMissing then
      Add(Tok, 2, Format('unit ''%s'' could not be read, so the names it declares are not checked (%s)',
          [Tok.Text, Rest]));
  end;
  Included := False;
  for Inc_ in Res.Includes do
    if not Inc_.Resolved then
    begin
      Included := True;
      Add(Inc_.Token, 1,
          Format('include file ''%s'' not found: there is no such file next to this one or in the search path (Turbo Pascal: file not found)',
          [StripSpace(Inc_.Name)]));
    end;
  Blind := (B.MissingUnits <> nil) or (Prov.Errors.Count > 0) or Included;
  if not Blind then
  begin
    Seen := TPtrMap.Create;
    try
      for Tok in B.Unresolved do
        if not Seen.Has(Tok) then
        begin
          Seen.Put(Tok, Tok);
          if Tok.Kind = tkInt then
            Add(Tok, 1, Format('label ''%s'' is not declared', [Tok.Text]))
          else
            Add(Tok, 1, Format('unknown identifier ''%s''', [Tok.Text]));
        end;
    finally
      Seen.Free;
    end;
  end;
  for D in B.Dups do
    if (LowerText(D.Tok.Text) = LowerText(D.Old.Name)) and (D.Old.Tok <> nil) and (D.Old.Tok <> D.Tok) then
    begin
      if D.Old.Tok.FileName <> '' then
        Where := Format('in %s, line %d', [BaseName(D.Old.Tok.FileName), D.Old.Tok.Line])
      else
        Where := Format('on line %d', [D.Old.Tok.Line]);
      Add(D.Tok, 1, Format('duplicate identifier ''%s'' (first declared %s)', [D.Tok.Text, Where]));
    end;
  if TypeChecks and not Blind then
  begin
    FReports := Result;
    FReportLines := Lines;
    try
      CheckTypes(Res, B, Prov, @AddReport);
    except
      on E: Exception do
        Log('type check failed: ' + E.ClassName + ': ' + E.Message);
    end;
    FReports := nil;
  end;
  if not Included then
  begin
    for I := 0 to B.Decls.Count - 1 do
    begin
      Sym := TSym(B.Decls.At(I));
      if (Sym.Kind = skRoutine) and (Sym.Tok <> nil) and (Pointer(Sym.Tok) = B.Decls.KeyAt(I)) and not Sym.Lib
          and (Sym.Tok.Via = nil) and not Sym.HasBody and (Sym.Node <> nil)
          and not RoutineHasNoBodyByDesign(Sym.Node) then
      begin
        if Sym.Owner <> nil then
          What := 'method'
        else
          What := 'routine';
        if Sym.Owner <> nil then
          Add(Sym.Tok, 1, Format('%s ''%s'' is declared but has no implementation in this file', [What, Sym.Name]))
        else
          Add(Sym.Tok, 2, Format('%s ''%s'' is declared but has no implementation in this file', [What, Sym.Name]));
      end;
    end;
    Items := UnusedItems(Doc, Bound, Prov);
    try
      for I := 0 to Items.Count - 1 do
        Result.Add(DiagJSON(TokenRange(TUnusedItem(Items[I]).Tok, Lines), 4, TUnusedItem(Items[I]).Msg, True));
    finally
      Items.Free;
    end;
  end;
end;

function UnitHead(const Text: string): Boolean;
var
  I, Len: SizeInt;
begin
  I := 1;
  repeat
    while (I <= Length(Text)) and (SpaceLen(Text, I) > 0) do
      Inc(I, SpaceLen(Text, I));
    if (I <= Length(Text)) and (Text[I] = '{') then
    begin
      while (I <= Length(Text)) and (Text[I] <> '}') do
        Inc(I);
      if I > Length(Text) then
        Exit(False);
      Inc(I);
    end
    else if Copy(Text, I, 2) = '(*' then
    begin
      Len := Pos('*)', Copy(Text, I + 2, MaxInt));
      if Len = 0 then
        Exit(False);
      I := I + 2 + Len + 1;
    end
    else
      Break;
  until False;
  Result := (LowerCase(Copy(Text, I, 4)) = 'unit') and not IsWordAt(Text, I + 4, Len);
end;

function ContainsWord(const Text, Word: string): Boolean;
var
  LT, LW: string;
  I, Len: SizeInt;
begin
  LT := LowerText(Text);
  LW := LowerText(Word);
  if LW = '' then
    Exit(False);
  I := Pos(LW, LT);
  while I > 0 do
  begin
    if (IsWordBefore(LT, I) <> IsWordAt(LW, 1, Len))
        and (IsWordAt(LT, I + Length(LW), Len) <> IsWordBefore(LW, Length(LW) + 1)) then
      Exit(True);
    I := Pos(LW, LT, I + 1);
  end;
  Result := False;
end;

function IncludesName(const Text, Name: string): Boolean;
var
  LT, LN, Seg: string;
  I, Q, J: SizeInt;
begin
  LT := LowerText(Text);
  LN := LowerText(Name);
  for I := 1 to Length(LT) - 2 do
  begin
    if not (LT[I] in ['{', '(', '*']) or (LT[I + 1] <> '$') or (LT[I + 2] <> 'i') then
      Continue;
    Q := I + 3;
    if Copy(LT, Q, 6) = 'nclude' then
      if (Q + 6 <= Length(LT)) and (SpaceLen(LT, Q + 6) > 0) then
        Q := Q + 6;
    if (Q > Length(LT)) or (SpaceLen(LT, Q) = 0) then
      Continue;
    while (Q <= Length(LT)) and (SpaceLen(LT, Q) > 0) do
      Inc(Q, SpaceLen(LT, Q));
    J := Q;
    while (J <= Length(LT)) and not (LT[J] in ['}', '*']) do
      Inc(J);
    Seg := Copy(LT, Q, J - Q);
    if Pos(LN, Seg) > 0 then
      Exit(True);
  end;
  Result := False;
end;

procedure TServer.RefreshDependents(Changed: TDoc; OnlyIncludes: Boolean);
var
  Name: string;
  I: Integer;
  D: TDoc;
  Hit: Boolean;
begin
  if Changed <> nil then
    Name := BaseNoExt(Changed.Path)
  else
    Name := '';
  if OnlyIncludes and (Name = '') then
    Exit;
  for I := 0 to Docs.Count - 1 do
  begin
    D := TDoc(Docs.At(I));
    if (D = Changed) or IsStub(D.Path) then
      Continue;
    if OnlyIncludes then
      Hit := IncludesName(D.Text, Name)
    else if Name = '' then
      Hit := True
    else
      Hit := ContainsWord(D.Text, Name);
    if Hit then
      ScheduleDiagnostics(D);
  end;
end;

function TServer.FormatText(Doc: TDoc): string;
var
  Prov: TProvider;
  Bound: TBound;
begin
  Prov := ProviderFor(Doc);
  Bound := SyntaxBound(Doc, Prov.DefaultDialect);
  if (Bound <> nil) and (Bound.Prov = Prov) and (Bound.Res.Diags = nil) and SyntaxCaseNormalized(Bound.Res) then
    Result := FormatParsed(Bound.Res)
  else
    Result := FormatSource(Doc.Text, DefaultDefines, MaxWidth, nil, True, Prov);
  if Prov.Errors.Count > 0 then
    Log('units that could not be loaded: ' + JoinLines(Prov.Errors.ToStringArray, '; '));
  if Prov.Warnings.Count > 0 then
    Log('unit loading notes: ' + JoinLines(Prov.Warnings.ToStringArray, '; '));
end;

{ TServer: lifecycle and documents }
function TServer.DialectOf(Doc: TDoc): TDialect;
begin
  if FpcProject then
    Result := DetectDialect(Doc.Text, dlFpc)
  else
    Result := DetectDialect(Doc.Text);
end;

function TServer.IsFpc(Doc: TDoc): Boolean;
begin
  Result := DialectOf(Doc) <> dlTP7;
end;

function TServer.IsObjFpcDoc(P: TJSONObject): Boolean;
var
  TD: TJSONObject;
  Doc: TDoc;
begin
  TD := JObj(P, 'textDocument');
  if (TD = nil) or not JHas(TD, 'uri') then
    Exit(False);
  Doc := TDoc(Docs.Get(JStr(TD, 'uri')));
  Result := (Doc <> nil) and IsFpc(Doc);
end;

function TServer.IsIncludeDoc(P: TJSONObject): Boolean;
var
  TD: TJSONObject;
  Doc: TDoc;
begin
  TD := JObj(P, 'textDocument');
  if (TD = nil) or not JHas(TD, 'uri') then
    Exit(False);
  Doc := TDoc(Docs.Get(JStr(TD, 'uri')));
  Result := (Doc <> nil) and IsIncludeFile(Doc.Path);
end;

function TServer.Handle(const Method: string; P: TJSONObject; IsRequest: Boolean): TJSONData;
var
  E: THandlerEntry;
begin
  Result := nil;
  E := THandlerEntry(Handlers.Get(Method));
  if IsRequest and (E <> nil) and (hfNotOnInclude in E.Flags) and IsIncludeDoc(P) then
    Exit;
  if IsRequest and (Copy(Method, 1, 13) = 'textDocument/') and IsObjFpcDoc(P)
      and not ((FpcDir <> '') and (E <> nil) and (hfFpc in E.Flags)) then
    Exit;
  if E <> nil then
    Result := E.Fn(P)
  else if IsRequest then
    raise ERequestError.Create(MethodNotFound, 'method not supported: ' + Method);
end;

procedure TServer.AddHandler(const Method: string; Fn: THandler; Flags: THandlerFlags);
var
  E: THandlerEntry;
begin
  E := THandlerEntry.Create;
  E.Fn := Fn;
  E.Flags := Flags;
  Handlers.Put(Method, E);
end;

function TServer.OnShutdown(P: TJSONObject): TJSONData;
begin
  Shutdown := True;
  Result := nil;
end;

function TServer.OnDefinition(P: TJSONObject): TJSONData;
begin
  Result := Locate(P, True);
end;

function TServer.OnDeclaration(P: TJSONObject): TJSONData;
begin
  Result := Locate(P, False);
end;

function TServer.OnSemanticFull(P: TJSONObject): TJSONData;
begin
  Result := Semantic(P, False);
end;

function TServer.OnSemanticRange(P: TJSONObject): TJSONData;
begin
  Result := Semantic(P, True);
end;

function StrArray(const A: array of string): TJSONArray;
var
  S: string;
begin
  Result := TJSONArray.Create;
  for S in A do
    Result.Add(S);
end;

function TServer.OnInitialize(P: TJSONObject): TJSONData;
var
  Folders, Opts, Caps, Enc, Wf, Hints: TJSONData;
  I: Integer;
  Path, StubDir, PosEnc: string;
  Ds: TJSONObject;
begin
  Folders := P.Find('workspaceFolders');
  if Folders is TJSONArray then
    for I := 0 to Folders.Count - 1 do
      if UriToPath(JStr(Folders.Items[I], 'uri'), Path) then
        PushStr(Roots, Path);
  if Roots = nil then
  begin
    if not UriToPath(JStr(P, 'rootUri'), Path) then
    begin
      Path := JStr(P, 'rootPath');
      if Path <> '' then
        Path := AbsPath(Path);
    end;
    if Path <> '' then
      PushStr(Roots, Path);
  end;
  Caps := JObj(P, 'capabilities');
  Ds := JObj(JObj(Caps, 'textDocument'), 'documentSymbol');
  Hierarchical := Truthy(TJSONData(Ds)) and Truthy(Ds.Find('hierarchicalDocumentSymbolSupport'));
  PosEnc := 'utf-16';
  Enc := nil;
  if JObj(Caps, 'general') <> nil then
    Enc := JObj(Caps, 'general').Find('positionEncodings');
  if Enc is TJSONArray then
    for I := 0 to Enc.Count - 1 do
      if (Enc.Items[I].JSONType = jtString) and (Enc.Items[I].AsString = 'utf-8') then
        PosEnc := 'utf-8';
  PositionsInBytes := PosEnc = 'utf-8';
  Opts := P.Find('initializationOptions');
  ToolchainNote := '';
  Toolchain := DetectToolchain(JStr(Opts, 'toolchain'));
  if Toolchain.Kind = tcNone then
  begin
    if JStr(Opts, 'toolchain') <> '' then
      ToolchainNote := Format('fpls: toolchain ''%s'' is neither Turbo Pascal (TURBO.TPL, TPC.EXE) nor Free '
          + 'Pascal (source/rtl, units) - Free Pascal assumed. ', [JStr(Opts, 'toolchain')]);
    Toolchain := DefaultToolchain;
  end;
  StubDir := JStr(Opts, 'stubDir');
  if StubDir = '' then
    StubDir := GetEnvironmentVariable('FPLS_STUB_DIR');
  if StubDir = '' then
    StubDir := DefaultStubDir;
  Stubs.Free;
  Stubs := TStubStore.Create(StubDir);
  Index.Free;
  Index := TProjectIndex.Create(Roots);
  Hints := nil;
  if Opts is TJSONObject then
    Hints := TJSONObject(Opts).Find('inlayHints');
  if Hints is TJSONObject then
    for I := 0 to Hints.Count - 1 do
    begin
      if Inlay.IndexOfName(TJSONObject(Hints).Names[I]) >= 0 then
        Inlay.Delete(TJSONObject(Hints).Names[I]);
      Inlay.Add(TJSONObject(Hints).Names[I], Hints.Items[I].Clone);
    end;
  TypeChecks := True;
  if Opts is TJSONObject then
    if (TJSONObject(Opts).Find('typeDiagnostics') <> nil)
        and (TJSONObject(Opts).Find('typeDiagnostics').JSONType = jtBoolean)
        and not TJSONObject(Opts).Find('typeDiagnostics').AsBoolean then
      TypeChecks := False;
  Wf := JObj(JObj(Caps, 'workspace'), 'didChangeWatchedFiles');
  CanWatch := (Wf <> nil) and Truthy(TJSONObject(Wf).Find('dynamicRegistration'));
  Initialized := True;
  Result := TJSONObject.Create(['capabilities',
      TJSONObject.Create(['positionEncoding', PosEnc, 'textDocumentSync',
      TJSONObject.Create(['openClose', True, 'change', 1, 'save', TJSONObject.Create(['includeText', False])]),
      'documentFormattingProvider', True, 'definitionProvider', True, 'declarationProvider', True,
      'documentSymbolProvider', True, 'documentHighlightProvider', True, 'hoverProvider', True, 'inlayHintProvider',
      True, 'selectionRangeProvider', True, 'documentRangeFormattingProvider', True, 'workspaceSymbolProvider', True,
      'codeActionProvider', TJSONObject.Create(['codeActionKinds', StrArray(['quickfix', 'source.organizeImports'])]),
      'completionProvider', TJSONObject.Create(['triggerCharacters', StrArray(['.']), 'resolveProvider', False]),
      'signatureHelpProvider',
      TJSONObject.Create(['triggerCharacters', StrArray(['(', ',']), 'retriggerCharacters', StrArray([','])]),
      'typeDefinitionProvider', True, 'implementationProvider', True, 'typeHierarchyProvider', True,
      'referencesProvider', True, 'renameProvider', TJSONObject.Create(['prepareProvider', True]),
      'semanticTokensProvider',
      TJSONObject.Create(['legend',
      TJSONObject.Create(['tokenTypes', StrArray(SemTypes), 'tokenModifiers', StrArray(SemMods)]), 'full', True,
      'range', True])]), 'serverInfo', TJSONObject.Create(['name', ServerName, 'version', ServerVersion])]);
end;

function TServer.OnInitialized(P: TJSONObject): TJSONData;
var
  M: TJSONObject;
  Note: string;
begin
  Result := nil;
  if CanWatch and (Roots <> nil) then
  begin
    M := TJSONObject.Create(['jsonrpc', '2.0', 'id', 'fpls-watch', 'method', 'client/registerCapability', 'params',
        TJSONObject.Create(['registrations',
        TJSONArray.Create([TJSONObject.Create(['id', 'fpls-files', 'method', 'workspace/didChangeWatchedFiles',
        'registerOptions', TJSONObject.Create(['watchers',
        TJSONArray.Create([TJSONObject.Create(['globPattern', '**/*.{pas,PAS,tpu,TPU,inc,INC}'])])])])])])]);
    try
      Channel.Send(M);
    finally
      M.Free;
    end;
  end;
  if Index <> nil then
  begin
    Index.Refresh(True);
    if Index.Truncated then
      Note := Format(' (cut off at %d files)', [Index.MaxFiles])
    else
      Note := '';
    Log(Format('project index: %d units, %d sources%s', [Length(Index.UnitNames), Length(Index.Sources), Note]));
  end;
  if (Toolchain.Kind = tcTP7) and (Tpl = '') then
    ToolchainNote := ToolchainNote + 'fpls: TURBO.TPL not found - identifiers of System/Crt/Dos... keep their '
        + 'spelling. Set initializationOptions.toolchain to the folder of Turbo Pascal.'
  else if FpcProject and (FpcDir = '') then
    ToolchainNote := ToolchainNote + 'fpls: Free Pascal 3.2.2 with sources not found - only syntax is checked. '
        + 'Set initializationOptions.toolchain to the folder of Free Pascal or Turbo Pascal.';
  if Tpl <> '' then
    Log('TURBO.TPL: ' + Tpl);
  if FpcDir <> '' then
    Log('Free Pascal: ' + FpcDir);
  if ToolchainNote <> '' then
    Notify('window/showMessage', TJSONObject.Create(['type', 2, 'message', TrimRight(ToolchainNote)]));
end;

function TServer.OnDidOpen(P: TJSONObject): TJSONData;
var
  TD: TJSONObject;
  Doc, Old: TDoc;
begin
  Result := nil;
  TD := JObj(P, 'textDocument');
  if TD = nil then
    raise Exception.Create('KeyError: ''textDocument''');
  if not JHas(TD, 'uri') then
    raise Exception.Create('KeyError: ''uri''');
  Doc := TDoc.Create(JStr(TD, 'uri'), TD.Find('version'), JStr(TD, 'text'));
  Old := TDoc(Docs.Get(Doc.Uri));
  if Old <> nil then
    FGraveMisc.Add(Old);
  Docs.Put(Doc.Uri, Doc);
  DropPending(Doc.Uri);
  Publish(Doc);
  RefreshDependents(Doc, True);
end;

function TServer.OnDidChange(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Changes, Ch, V: TJSONData;
  I: Integer;
begin
  Result := nil;
  Doc := DocOf(P, False);
  if Doc = nil then
    Exit;
  Changes := P.Find('contentChanges');
  if Changes is TJSONArray then
    for I := 0 to Changes.Count - 1 do
    begin
      Ch := Changes.Items[I];
      if (Ch is TJSONObject) and (TJSONObject(Ch).Find('range') <> nil)
          and (TJSONObject(Ch).Find('range').JSONType <> jtNull) then
        raise ERequestError.Create(InvalidParams, 'incremental changes are not supported (full sync was announced)');
      Doc.Text := JStr(Ch, 'text');
    end;
  V := JObj(P, 'textDocument').Find('version');
  if V <> nil then
  begin
    Doc.Version.Free;
    Doc.Version := V.Clone;
  end;
  ScheduleDiagnostics(Doc);
  if UnitHead(Doc.Text) then
    RefreshDependents(Doc)
  else
    RefreshDependents(Doc, True);
end;

function TServer.OnDidSave(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
begin
  Result := nil;
  Doc := TDoc(Docs.Get(JStr(JObj(P, 'textDocument'), 'uri')));
  if Doc <> nil then
    RefreshDependents(Doc);
end;

function TServer.OnDidChangeWatchedFiles(P: TJSONObject): TJSONData;
begin
  Result := nil;
  if Index <> nil then
    Index.Invalidate;
  RefreshDependents(nil);
end;

function TServer.OnDidClose(P: TJSONObject): TJSONData;
var
  Uri: string;
  Closed: TDoc;
  B: TObject;
begin
  Result := nil;
  Uri := JStr(JObj(P, 'textDocument'), 'uri');
  DropPending(Uri);
  B := BoundCache.Get(Uri);
  if B <> nil then
  begin
    BoundCache.Remove(Uri);
    FGraveBounds.Add(B);
  end;
  Closed := TDoc(Docs.Get(Uri));
  if Closed <> nil then
  begin
    Docs.Remove(Uri);
    FGraveMisc.Add(Closed);
    Notify('textDocument/publishDiagnostics', TJSONObject.Create(['uri', Uri, 'diagnostics', TJSONArray.Create]));
    RefreshDependents(Closed, True);
  end;
end;

function TServer.OnFormatting(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  New: string;
begin
  Doc := DocOf(P);
  if IsStub(Doc.Path) then
    Exit(TJSONArray.Create);
  try
    New := FormatText(Doc);
  except
    on E: EFormatError do
      raise ERequestError.Create(RequestFailed, E.Message);
  end;
  Result := ComputeEdits(Doc.Text, New);
end;

{ stubs, locations, hover }
function TServer.StubTarget(Prov: TProvider; Sym: TSym; out Path: string; out Stub: TStub;
    out E: TStubEntry): Boolean;
var
  Info: TUnitInfo;
  Kind, Owner: string;
begin
  Result := False;
  Path := '';
  Stub := nil;
  E := nil;
  if (Stubs = nil) or (Sym = nil) then
    Exit;
  if Sym.Kind = skUnit then
  begin
    Info := Sym.UnitInfo;
    Kind := 'unit';
    Owner := '';
  end
  else if Sym.Lib and (Sym.Home <> '') then
  begin
    Info := Prov.Get(Sym.Home);
    Kind := SymKindNames[Sym.Kind];
    Owner := Sym.StubOwner;
  end
  else
    Exit;
  if (Info = nil) or not Stubs.Get(Info, Path, Stub) then
    Exit;
  E := Stub.Find(Kind, Sym.Name, Owner);
  Result := E <> nil;
end;

function StripDeclSemicolon(const S: string): string;
var
  K, J: Integer;
begin
  Result := S;
  if (Result <> '') and (Result[Length(Result)] = ';') then
    Exit(Copy(Result, 1, Length(Result) - 1));
  if (Result = '') or (Result[Length(Result)] <> '}') then
    Exit;
  J := Length(Result) - 1;
  while (J > 0) and not (Result[J] in ['{', '}']) do
    Dec(J);
  if (J = 0) or (Result[J] <> '{') then
    Exit;
  K := J - 1;
  while (K > 0) and (Result[K] in [#9..#13, ' ']) do
    Dec(K);
  if (K > 0) and (Result[K] = ';') then
    Result := Copy(Result, 1, K - 1) + Copy(Result, K + 1, MaxInt);
end;

function HasWordP1(const S: string): Boolean;
var
  I, Len: SizeInt;
begin
  I := Pos('P1', S);
  while I > 0 do
  begin
    if not IsWordBefore(S, I) and not IsWordAt(S, I + 2, Len) then
      Exit(True);
    I := Pos('P1', S, I + 1);
  end;
  Result := False;
end;

function TServer.StubHover(Prov: TProvider; Sym: TSym): string;
var
  Path, First, Text, Extra, Unit_, OwnerName, X: string;
  Stub: TStub;
  E: TStubEntry;
  Block: TStringArray;
  Indent, I, J: Integer;
  Len: SizeInt;
  Member: Boolean;
begin
  Result := '';
  if not StubTarget(Prov, Sym, Path, Stub, E) or (Sym.Kind = skUnit) then
    Exit;
  Block := Stub.Block(SymKindNames[Sym.Kind], Sym.Name, Sym.StubOwner);
  if Block = nil then
    Exit;
  First := Block[0];
  Indent := Length(First) - Length(LStripSpace(First));
  Member := (Sym.Kind = skConst)
      and ((E.Col <> Indent) or (Copy(LowerText(LStripSpace(First)), 1,
      Length(LowerText(Sym.Name))) <> LowerText(Sym.Name)));
  if Member then
  begin
    I := 1;
    while (I <= Length(First)) and (SpaceLen(First, I) > 0) do
      Inc(I, SpaceLen(First, I));
    J := I;
    while IsWordAt(First, J, Len) do
      Inc(J, Len);
    if J > I then
      OwnerName := Copy(First, I, J - I)
    else
      OwnerName := 'an enumeration';
    Text := 'const ' + Sym.Name;
    Extra := '*constant of ' + OwnerName + '*';
  end
  else
  begin
    Text := '';
    for I := 0 to High(Block) do
    begin
      X := StripDeclSemicolon(RStripSpace(Copy(Block[I], Indent + 1, MaxInt)));
      if I > 0 then
        Text := Text + #10;
      Text := Text + X;
    end;
    case Sym.Kind of
      skConst: Text := 'const ' + Text;
      skType: Text := 'type ' + Text;
      skVar: Text := 'var ' + Text;
    end;
    Extra := '';
    if (Sym.Kind = skField) and (Sym.StubOwner <> '') then
      Extra := '*field of ' + Sym.StubOwner + '*'
    else if (Sym.Kind = skRoutine) and HasWordP1(Text) then
      Extra := '*parameter names are not stored in TPU files: P1, P2... are placeholders*'
    else if Sym.Kind = skBuiltin then
      Extra := '*built-in: the signature is informal*';
  end;
  if Sym.Home <> '' then
    Unit_ := '*unit ' + Sym.Home + '*'
  else
    Unit_ := '';
  if (Unit_ <> '') and (Extra <> '') then
    Extra := Unit_ + ' '#$C2#$B7' ' + Extra
  else
    Extra := Unit_ + Extra;
  Result := '```pascal'#10 + Text + #10'```'#10 + Extra;
end;

function TServer.StubLocation(Prov: TProvider; Sym: TSym): TJSONData;
var
  Path: string;
  Stub: TStub;
  E: TStubEntry;
  Line: string;
begin
  if not StubTarget(Prov, Sym, Path, Stub, E) then
    Exit(nil);
  Line := Stub.Lines[E.Line];
  Result := TJSONObject.Create(['uri', PathToUri(Path), 'range',
      RangeJSON(MkRange(MkPos(E.Line, UnitsOf(Line, E.Col)), MkPos(E.Line, UnitsOf(Line, E.Col + E.Len))))]);
end;

procedure LogProv(Prov: TProvider);
begin
  if Prov.Errors.Count > 0 then
    Log('units that could not be loaded: ' + JoinLines(Prov.Errors.ToStringArray, '; '));
  if Prov.Warnings.Count > 0 then
    Log('unit loading notes: ' + JoinLines(Prov.Warnings.ToStringArray, '; '));
end;

function TokFile(Sym: TSym; T: TToken): string;
begin
  if T = Sym.Tok then
    Result := Sym.FileName
  else if T.FileName <> '' then
    Result := T.FileName
  else if Sym.Binder <> nil then
    Result := Sym.Binder.Path
  else
    Result := Sym.FileName;
end;

function TServer.Location(Doc: TDoc; Prov: TProvider; const Lines: TStringArray; const Path: string;
    DTok: TToken): TJSONData;
var
  DLines: TStringArray;
  Uri: string;
  R: TLspRange;
begin
  if Path = '' then
  begin
    Uri := Doc.Uri;
    DLines := Lines;
  end
  else
  begin
    try
      DLines := SplitLines(Prov.ReadText(Path));
    except
      on EStreamError do
        Exit(nil);
      on EInOutError do
        Exit(nil);
    end;
    Uri := PathToUri(Path);
  end;
  if DTok = nil then
    R := MkRange(MkPos(0, 0), MkPos(0, 0))
  else
    R := TokenRange(DTok, DLines, Path <> '');
  Result := TJSONObject.Create(['uri', Uri, 'range', RangeJSON(R)]);
end;

function TServer.Locate(P: TJSONObject; Definition: Boolean): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  Tok, Target: TToken;
  Pos_: TLspPos;
  Sym, Alt: TSym;
  Path: string;
  Alts: TOverloads;
  Arr: TJSONArray;
  Loc: TJSONData;
begin
  Doc := DocOf(P);
  Pos_ := PosOf(P);
  Prov := ProviderFor(Doc);
  Bound := BindDoc(Doc, Prov);
  Tok := IdentAt(Bound.Res.DocSig, Bound.Lines, Pos_.Line, Pos_.Ch);
  if Tok = nil then
    Exit(nil);
  LogProv(Prov);
  Sym := RefOrDecl(Bound.Binder, Tok);
  if Sym = nil then
    Exit(nil);
  Alts := TOverloads(Bound.Binder.Overloads.Get(Tok));
  if Alts <> nil then
  begin
    Arr := TJSONArray.Create;
    for Alt in Alts.Syms do
    begin
      if Alt.Tok = nil then
        Continue;
      if Definition and (Alt.ImplTok <> nil) then
        Loc := Location(Doc, Prov, Bound.Lines, TokFile(Alt, Alt.ImplTok), Alt.ImplTok)
      else
        Loc := Location(Doc, Prov, Bound.Lines, Alt.FileName, Alt.Tok);
      if Loc <> nil then
        Arr.Add(Loc);
    end;
    Exit(Arr);
  end;
  if Sym.Implicit then
  begin
    if (Sym.Owner = nil) or (Sym.Owner.Tok = nil) then
      Exit(nil);
    Path := Sym.Owner.FileName;
    Target := Sym.Owner.Tok;
  end
  else if Sym.Kind = skUnit then
  begin
    if Sym.FileName = '' then
      Exit(StubLocation(Prov, Sym));
    Path := Sym.FileName;
    Target := nil;
  end
  else if Sym.Tok = nil then
    Exit(StubLocation(Prov, Sym))
  else if Definition and (Sym.Kind in [skRoutine, skLabel]) and (Sym.ImplTok <> nil) then
  begin
    Path := TokFile(Sym, Sym.ImplTok);
    Target := Sym.ImplTok;
  end
  else
  begin
    Path := Sym.FileName;
    Target := Sym.Tok;
  end;
  Result := Location(Doc, Prov, Bound.Lines, Path, Target);
end;

function TServer.SymbolAt(P: TJSONObject): TSymAt;
var
  Pos_: TLspPos;
begin
  Result.Doc := DocOf(P);
  Result.Prov := ProviderFor(Result.Doc);
  Result.Bound := BindDoc(Result.Doc, Result.Prov);
  Pos_ := PosOf(P);
  Result.Tok := IdentAt(Result.Bound.Res.DocSig, Result.Bound.Lines, Pos_.Line, Pos_.Ch);
  Result.Sym := nil;
  Result.Key := '';
  if Result.Tok = nil then
    Exit;
  Result.Sym := RefOrDecl(Result.Bound.Binder, Result.Tok);
  if (Result.Sym = nil) and (Result.Tok.Kind = tkInt) then
  begin
    Result.Tok := nil;
    Exit;
  end;
  if Result.Sym <> nil then
    Result.Key := SymKey(Result.Sym, Result.Bound.Key);
end;

function TServer.OnHover(P: TJSONObject): TJSONData;
var
  At: TSymAt;
  Md: string;
begin
  Result := ExprHover(P);
  if Result <> nil then
    Exit;
  At := SymbolAt(P);
  if At.Sym = nil then
    Exit(nil);
  Md := '';
  if At.Sym.Lib and not At.Sym.Implicit then
    Md := StubHover(At.Prov, At.Sym);
  if Md = '' then
    Md := HoverMarkdown(At.Sym);
  if (At.Sym.Tok <> nil) and (At.Sym.FileName <> '') and (PathKey(At.Sym.FileName) <> At.Bound.Key) then
    Md := Md + Format(#10'*declared in %s, line %d*', [BaseName(At.Sym.FileName), At.Sym.Tok.Line]);
  Result := TJSONObject.Create(['contents', TJSONObject.Create(['kind', 'markdown', 'value', Md]), 'range',
      RangeJSON(TokenRange(At.Tok, At.Bound.Lines))]);
end;

function SplitJoinSpace(const S: string): string;
var
  I, Len, Start: SizeInt;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    Len := SpaceLen(S, I);
    if Len > 0 then
    begin
      Inc(I, Len);
      Continue;
    end;
    Start := I;
    while (I <= Length(S)) and (SpaceLen(S, I) = 0) do
      Inc(I);
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + Copy(S, Start, I - Start);
  end;
end;

function TServer.ExprHover(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  Pos_: TLspPos;
  Tok, A, B: TToken;
  Refs: TBinderRefs;
  Got: TExprAt;
  Toks: TTokens;
  Inside: Boolean;
  Text, Code, Md: string;
  R: TLspRange;
begin
  if IsFpc(DocOf(P)) then
    Exit(nil);
  Doc := DocOf(P, False);
  if Doc = nil then
    Exit(nil);
  Prov := ProviderFor(Doc);
  Bound := BindDoc(Doc, Prov);
  Pos_ := PosOf(P);
  Tok := TokenUnder(Bound.Res.DocSig, Bound.Lines, Pos_.Line, Pos_.Ch);
  if (Tok = nil) or not (Tok.Kind in [tkSym, tkKW]) then
    Exit(nil);
  Refs := TBinderRefs.Create(Bound.Binder);
  try
    Got := ExprAt(Bound.Res.Tree, Refs, Prov, Tok);
  finally
    Refs.Free;
  end;
  if Got = nil then
    Exit(nil);
  try
    Toks := Got.Tokens;
    Inside := True;
    for A in Toks do
      if (A.Via <> nil) or (A.FileName <> '') then
        Inside := False;
    if Inside then
    begin
      A := Toks[0];
      B := Toks[High(Toks)];
      Text := SplitJoinSpace(Copy(Bound.Text, A.Pos, B.Pos + Length(B.Text) - A.Pos));
      if Utf8Length(Text, 1, Length(Text)) > 80 then
        Text := CharCopy(Text, 79) + Ellipsis;
      R := MkRange(TokenRange(A, Bound.Lines).S, TokenRange(B, Bound.Lines).E);
    end
    else
    begin
      Text := Compact(Toks);
      R := TokenRange(Tok, Bound.Lines);
    end;
    Code := Text + ': ' + TypeText(Got.Ty);
    if (Got.Ty.Kind = tyInt) and Got.Ty.HasValue then
      Code := Format('%s: %s = %d', [Text, ConstTypeName(Got.Ty), Got.Ty.Value]);
    Md := '```pascal'#10 + Code + #10'```';
    if Got.Ty = FloatTy then
      Md := Md + #10'*Extended in {$N+} code*';
  finally
    Got.Free;
  end;
  Result := TJSONObject.Create(['contents', TJSONObject.Create(['kind', 'markdown', 'value', Md]), 'range',
      RangeJSON(R)]);
end;

{ completion, inlay hints, signature help }
function CompletionItem(Sym: TSym; const Group: string): TJSONObject;
var
  Detail: string;
begin
  Result := TJSONObject.Create(['label', Sym.Name, 'kind', CompletionKind(Sym), 'sortText', Group
      + LowerText(Sym.Name)]);
  Detail := CompletionDetail(Sym);
  if Detail <> '' then
    Result.Add('detail', Detail);
end;

function ScopeAt(Bound: TBound; const Here: TLspPos): TScope;
var
  Pair: TSymNodePair;
  A: TToken;
  Lo, Hi: TLspPos;
  BestL, BestC, L, C: Integer;
begin
  Result := nil;
  BestL := 0;
  BestC := 0;
  for Pair in Bound.Binder.NodeScopes do
  begin
    A := FirstToken(Pair.Node);
    if A = nil then
      Continue;
    Lo := TokenRange(A, Bound.Lines).S;
    Hi := TokenRange(LastToken(Pair.Node), Bound.Lines).E;
    if PosLE(Lo, Here) and PosLE(Here, Hi) then
    begin
      L := Hi.Line - Lo.Line;
      C := Hi.Ch - Lo.Ch;
      if (Result = nil) or (L < BestL) or ((L = BestL) and (C < BestC)) then
      begin
        Result := Pair.Scope;
        BestL := L;
        BestC := C;
      end;
    end;
  end;
end;

function InUsesClause(const Before: TTokens): Boolean;
var
  I: Integer;
  T: TToken;
begin
  for I := High(Before) downto 0 do
  begin
    T := Before[I];
    if (T.Text = ',') or (T.Kind = tkIdent) then
      Continue;
    Exit((T.Kind = tkKW) and (LowerText(T.Text) = 'uses'));
  end;
  Result := False;
end;

function WithFields(Bound: TBound; Prev: TToken; const Ancestors: TNodes; Scope: TScope): TFPList;
var
  Node: TNode;
  Do_: TObject;
  I: Integer;
  Chain: TChain;
  U: TUnitInfo;
  Ti: TTInfo;
begin
  Result := TFPList.Create;
  for Node in Ancestors do
  begin
    if (Node.Kind <> nkWith) or (Length(Node.Kids) < 3) then
      Continue;
    Do_ := Node.Kids[High(Node.Kids) - 1];
    if not (Do_ is TToken) or (Prev.Idx < TToken(Do_).Idx) then
      Continue;
    for I := High(Node.Kids) - 2 downto 1 do
      if Node.Kids[I] is TNode then
        if MemberChain(TNode(Node.Kids[I]).Tokens, Chain) then
        begin
          Bound.Binder.ChainType(Chain, Scope, U, Ti);
          if (U = nil) and (Ti <> nil) and (Ti.Kind = tiRecord) then
            Result.Add(Ti.GetFields);
        end;
  end;
end;

function Items_(Items: TJSONArray): TJSONObject;
begin
  Result := TJSONObject.Create(['isIncomplete', False, 'items', Items]);
end;

function IsIdent(const S: string): Boolean;
var
  I, N: Integer;
begin
  N := Length(S);
  if (N > 0) and (S[N] = #10) then
    Dec(N);
  if (N = 0) or not (S[1] in ['A'..'Z', 'a'..'z', '_']) then
    Exit(False);
  for I := 2 to N do
    if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Exit(False);
  Result := True;
end;

function TServer.OnCompletion(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  Here, Pos_: TLspPos;
  Tok, Prev: TToken;
  R: TLspRange;
  Before: TTokens;
  Scope, Sc: TScope;
  Items: TJSONArray;
  Chain: TChain;
  U: TUnitInfo;
  Ti: TTInfo;
  Members: TStrMap;
  I, J, Depth, Rank: Integer;
  Seen: TStrMap;
  Sym: TSym;
  Ancestors: TNodes;
  Tables: array of TStrMap;
  Own, Name, Kw: string;
  Withs: TFPList;
begin
  Doc := DocOf(P);
  Prov := ProviderFor(Doc);
  Bound := BindDoc(Doc, Prov);
  Pos_ := PosOf(P);
  Here := Pos_;
  for Tok in Bound.Res.Tokens do
    if Tok.Kind in [tkComment, tkDirective, tkString] then
    begin
      R := TokenRange(Tok, Bound.Lines);
      if PosLess(R.S, Here) and PosLess(Here, R.E) then
        Exit(nil);
    end;
  Before := TokensBefore(Bound.Res.DocSig, Bound.Lines, Here);
  if (Before <> nil) and (Before[High(Before)].Kind = tkIdent) then
    if PosLE(Here, TokenRange(Before[High(Before)], Bound.Lines).E) then
      SetLength(Before, Length(Before) - 1);
  if Before <> nil then
    Prev := Before[High(Before)]
  else
    Prev := nil;
  Scope := ScopeAt(Bound, Here);
  Items := TJSONArray.Create;
  if (Prev <> nil) and (Prev.Text = '.') then
  begin
    if (Scope = nil) or not MemberChain(Copy(Before, 0, Length(Before) - 1), Chain) then
    begin
      Items.Free;
      Exit(nil);
    end;
    Bound.Binder.ChainType(Chain, Scope, U, Ti);
    if U <> nil then
      Members := U.Exports_
    else if (Ti <> nil) and (Ti.Kind = tiRecord) and Bound.Binder.Fpc then
      Members := Bound.Binder.MembersOf(Ti)
    else if (Ti <> nil) and (Ti.Kind = tiRecord) then
      Members := Ti.GetFields
    else
    begin
      Items.Free;
      Exit(nil);
    end;
    for I := 0 to Members.Count - 1 do
      if not Bound.Binder.Fpc or (IsIdent(TSym(Members.At(I)).Name)
          and not (TSym(Members.At(I)).Hidden and (TSym(Members.At(I)).Binder <> Bound.Binder))) then
        Items.Add(CompletionItem(TSym(Members.At(I)), '0'));
    Exit(Items_(Items));
  end;
  if (Prev <> nil) and (Prev.Kind = tkKW) and InList(LowerText(Prev.Text), NoNameAfter) then
  begin
    Items.Free;
    Exit(nil);
  end;
  if (Prev <> nil) and (Prev.Kind = tkKW) and (LowerText(Prev.Text) = 'goto') then
  begin
    Sc := Scope;
    Seen := TStrMap.Create;
    try
      while Sc <> nil do
      begin
        for I := 0 to Sc.Table.Count - 1 do
        begin
          Sym := TSym(Sc.Table.At(I));
          if (Sym.Kind = skLabel) and not Seen.Has(Sc.Table.KeyAt(I)) then
          begin
            Seen.Put(Sc.Table.KeyAt(I), Sym);
            Rank := Seen.Count;
            if Rank > 9 then
              Rank := 9;
            Items.Add(TJSONObject.Create(['label', Sym.Name, 'kind', CkReference, 'detail', 'label', 'sortText',
                IntToStr(Rank) + LowerText(Sym.Name)]));
          end;
        end;
        Sc := Sc.Parent;
      end;
    finally
      Seen.Free;
    end;
    Exit(Items_(Items));
  end;
  if Prev <> nil then
    Ancestors := TokenAncestors(Bound.Res.Tree, Prev)
  else
    Ancestors := nil;
  if (Scope <> nil) and InTypePosition(Prev, Ancestors) then
  begin
    Seen := TStrMap.Create;
    try
      Depth := 0;
      Sc := Scope;
      while Sc <> nil do
      begin
        Tables := nil;
        for I := High(Sc.Units) downto 0 do
        begin
          SetLength(Tables, Length(Tables) + 1);
          Tables[High(Tables)] := Sc.Units[I].Exports_;
        end;
        SetLength(Tables, Length(Tables) + 1);
        Tables[High(Tables)] := Sc.Table;
        for J := 0 to High(Tables) do
          for I := 0 to Tables[J].Count - 1 do
          begin
            Sym := TSym(Tables[J].At(I));
            if not Seen.Has(Tables[J].KeyAt(I)) and (Sym.Kind in [skType, skUnit]) then
            begin
              Seen.Put(Tables[J].KeyAt(I), Sym);
              if Depth < 8 then
                Items.Add(CompletionItem(Sym, IntToStr(Depth)))
              else
                Items.Add(CompletionItem(Sym, '8'));
            end;
          end;
        Inc(Depth);
        Sc := Sc.Parent;
      end;
    finally
      Seen.Free;
    end;
    for Kw in TypeStarters do
      Items.Add(TJSONObject.Create(['label', Kw, 'kind', CkKeyword, 'sortText', '9' + Kw]));
    if Ancestors[0].Kind = nkTypeDecl then
      Items.Add(TJSONObject.Create(['label', 'object', 'kind', CkKeyword, 'sortText', '9object']));
    Exit(Items_(Items));
  end;
  if InUsesClause(Before) then
  begin
    Own := LowerText(BaseNoExt(Doc.Path));
    for Name in Prov.UnitNames do
    begin
      if LowerText(Name) = Own then
        Continue;
      Items.Add(TJSONObject.Create(['label', Name, 'kind', CkModule, 'sortText', '0' + LowerText(Name)]));
    end;
    Exit(Items_(Items));
  end;
  if Scope <> nil then
  begin
    Withs := WithFields(Bound, Prev, Ancestors, Scope);
    try
      for J := 0 to Withs.Count - 1 do
      begin
        Members := TStrMap(Withs[J]);
        Rank := J;
        if Rank > 9 then
          Rank := 9;
        for I := 0 to Members.Count - 1 do
          Items.Add(CompletionItem(TSym(Members.At(I)), '0' + IntToStr(Rank)));
      end;
    finally
      Withs.Free;
    end;
    Seen := TStrMap.Create;
    try
      Depth := 0;
      Sc := Scope;
      while Sc <> nil do
      begin
        Tables := nil;
        for I := High(Sc.Units) downto 0 do
        begin
          SetLength(Tables, Length(Tables) + 1);
          Tables[High(Tables)] := Sc.Units[I].Exports_;
        end;
        SetLength(Tables, Length(Tables) + 1);
        Tables[High(Tables)] := Sc.Table;
        for J := 0 to High(Tables) do
          for I := 0 to Tables[J].Count - 1 do
          begin
            Sym := TSym(Tables[J].At(I));
            if Seen.Has(Tables[J].KeyAt(I)) or (Sym.Kind = skLabel) then
              Continue;
            Seen.Put(Tables[J].KeyAt(I), Sym);
            if Depth < 8 then
              Items.Add(CompletionItem(Sym, IntToStr(Depth)))
            else
              Items.Add(CompletionItem(Sym, '8'));
          end;
        Inc(Depth);
        Sc := Sc.Parent;
      end;
    finally
      Seen.Free;
    end;
  end;
  if Bound.Binder.Fpc then
  begin
    for Kw in ReservedWords(Bound.Res.Dialect) do
      Items.Add(TJSONObject.Create(['label', Kw, 'kind', CkKeyword, 'sortText', '9' + Kw]));
  end
  else
    for Kw in PasKeywords do
      Items.Add(TJSONObject.Create(['label', Kw, 'kind', CkKeyword, 'sortText', '9' + Kw]));
  Result := Items_(Items);
end;

type
  THint = record
    Pos: TLspPos;
    Obj: TJSONObject;
  end;

function IntOf(D: TJSONData): Int64;
begin
  case D.JSONType of
    jtNumber: Result := Trunc(D.AsFloat);
    jtBoolean: Result := Ord(D.AsBoolean);
    jtString: Result := StrToInt64(Trim(D.AsString));
    else
      raise Exception.Create('TypeError: int() argument must be a string or a number');
  end;
end;

function FpcInlayData(Res: TParseResult; Binder: TBinder): TInlayData;
var
  N, Args: TNode;
  I, J, K: Integer;
  Head, Tok: TToken;
  Sym: TSym;
  Names: TStringArray;
  G, X, E: TObject;
  Arg: TNodes;
  Block, Comp: TNode;
  Toks: TTokens;
  Owner, Decl: TNode;
begin
  Result.Params := nil;
  Result.Consts := nil;
  Result.Ends := nil;
  for N in Res.Tree.Walk do
    if N.Kind = nkDesignator then
      for I := 1 to High(N.Kids) do
      begin
        if not IsKind(N.Kids[I], nkArgs) then
          Continue;
        Args := TNode(N.Kids[I]);
        Head := nil;
        if (I = 1) and IsKind(N.Kids[0], nkName) and (TNode(N.Kids[0]).Kids <> nil)
            and (TNode(N.Kids[0]).Kids[0] is TToken) then
          Head := TToken(TNode(N.Kids[0]).Kids[0])
        else if IsKind(N.Kids[I - 1], nkField) and (Length(TNode(N.Kids[I - 1]).Kids) > 1)
            and (TNode(N.Kids[I - 1]).Kids[1] is TToken) then
          Head := TToken(TNode(N.Kids[I - 1]).Kids[1]);
        if Head = nil then
          Continue;
        Sym := TSym(Binder.Refs.Get(Head));
        if (Sym = nil) or (Sym.Kind <> skRoutine) or (Sym.HeaderParams = nil) then
          Continue;
        Names := nil;
        for G in Sym.HeaderParams.Kids do
          if IsKind(G, nkParamGroup) then
            for X in TNode(G).Kids do
              if IsKind(X, nkDeclName) and (TNode(X).Kids <> nil) and (TNode(X).Kids[0] is TToken) then
                PushStr(Names, TToken(TNode(X).Kids[0]).Text);
        Arg := nil;
        for X in Args.Kids do
          if IsKind(X, nkArg) then
          begin
            SetLength(Arg, Length(Arg) + 1);
            Arg[High(Arg)] := TNode(X);
          end;
        K := High(Names);
        if High(Arg) < K then
          K := High(Arg);
        for J := 0 to K do
        begin
          if Arg[J].Kids = nil then
            Continue;
          E := Arg[J].Kids[0];
          if E is TToken then
            Tok := TToken(E)
          else if (E is TNode) and (TNode(E).Tokens <> nil) then
            Tok := TNode(E).Tokens[0]
          else
            Continue;
          if (Tok.Via <> nil) or (Tok.FileName <> '') then
            Continue;
          if IsKind(E, nkDesignator) and (Length(TNode(E).Kids) = 1) and (Tok.Lower = LowerText(Names[J])) then
            Continue;
          SetLength(Result.Params, Length(Result.Params) + 1);
          Result.Params[High(Result.Params)].Tok := Tok;
          Result.Params[High(Result.Params)].Text := Names[J] + ':';
        end;
      end
    else if N.Kind = nkRoutine then
    begin
      Block := FirstKid(N, nkBlock);
      Comp := nil;
      if Block <> nil then
        Comp := FirstKid(Block, nkCompound);
      if Comp = nil then
        Continue;
      Toks := Comp.Tokens;
      if (Length(Toks) < 2) or (Toks[High(Toks)].Lower <> 'end') or (Toks[High(Toks)].Via <> nil)
          or (Toks[High(Toks)].FileName <> '') then
        Continue;
      RoutineNames(N, Owner, Decl);
      if (Decl = nil) or (Decl.Kids = nil) or not (Decl.Kids[0] is TToken) then
        Continue;
      K := Length(Result.Ends);
      SetLength(Result.Ends, K + 1);
      Result.Ends[K].Tok := Toks[High(Toks)];
      Result.Ends[K].Name := TToken(Decl.Kids[0]).Text;
      if Owner <> nil then
        Result.Ends[K].Name := Compact(Owner.Tokens) + '.' + Result.Ends[K].Name;
      Result.Ends[K].Lines := Toks[High(Toks)].Line - Toks[0].Line + 1;
    end;
end;

function TServer.OnInlayHint(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  Rng: TJSONObject;
  First, Last, I, J: Integer;
  Data: TInlayData;
  Hints: array of THint;
  H: THint;
  Pos_: TLspPos;
  Mn: TJSONData;
  MinLines: Int64;
  Arr: TJSONArray;

procedure AddHint(const At: TLspPos; O: TJSONObject);
begin
  SetLength(Hints, Length(Hints) + 1);
  Hints[High(Hints)].Pos := At;
  Hints[High(Hints)].Obj := O;
end;

function Keep(const At: TLspPos): Boolean;
begin
  Result := (First <= At.Line) and (At.Line <= Last);
end;
begin
  Doc := TDoc(Docs.Get(JStr(JObj(P, 'textDocument'), 'uri')));
  if (Doc = nil) or IsStub(Doc.Path) then
    Exit(TJSONArray.Create);
  Prov := ProviderFor(Doc);
  Bound := BindDoc(Doc, Prov);
  if Bound.Res.Diags <> nil then
    Exit(TJSONArray.Create);
  Rng := JObj(P, 'range');
  First := JInt(JObj(Rng, 'start'), 'line', 0);
  Last := JInt(JObj(Rng, 'end'), 'line', 1 shl 30);
  if Bound.Binder.Fpc then
    Data := FpcInlayData(Bound.Res, Bound.Binder)
  else
    Data := InlayData(Bound.Res, Bound.Binder, Prov);
  Hints := nil;
  if Truthy(Inlay.Find('parameters')) then
    for I := 0 to High(Data.Params) do
    begin
      Pos_ := TokenRange(Data.Params[I].Tok, Bound.Lines).S;
      if Keep(Pos_) then
        AddHint(Pos_, TJSONObject.Create(['position', PosJSON(Pos_), 'label', Data.Params[I].Text, 'kind', 2,
            'paddingRight', True]));
    end;
  if Truthy(Inlay.Find('constants')) then
    for I := 0 to High(Data.Consts) do
    begin
      Pos_ := TokenRange(Data.Consts[I].Tok, Bound.Lines).E;
      if Keep(Pos_) then
        AddHint(Pos_, TJSONObject.Create(['position', PosJSON(Pos_), 'label', Data.Consts[I].Text, 'kind', 1]));
    end;
  Mn := Inlay.Find('endLabels');
  if Truthy(Mn) then
  begin
    MinLines := IntOf(Mn);
    for I := 0 to High(Data.Ends) do
    begin
      Pos_ := TokenRange(Data.Ends[I].Tok, Bound.Lines).E;
      if (Data.Ends[I].Lines >= MinLines) and Keep(Pos_) then
        AddHint(Pos_, TJSONObject.Create(['position', PosJSON(Pos_), 'label', ' { ' + Data.Ends[I].Name + ' }',
            'paddingLeft', True]));
    end;
  end;
  for I := 1 to High(Hints) do
  begin
    H := Hints[I];
    J := I - 1;
    while (J >= 0) and PosLess(H.Pos, Hints[J].Pos) do
    begin
      Hints[J + 1] := Hints[J];
      Dec(J);
    end;
    Hints[J + 1] := H;
  end;
  Arr := TJSONArray.Create;
  for H in Hints do
    Arr.Add(H.Obj);
  Result := Arr;
end;

function TServer.SignatureOf(Prov: TProvider; Sym: TSym; out NParams: Integer): TJSONObject;
var
  Md, Lab, Rest, Note, X: string;
  K, I: Integer;
  Params: TSpans;
  Ps: TJSONArray;
  Parts: TStringArray;
const
  Fence = '```pascal'#10;
begin
  Result := nil;
  NParams := 0;
  Md := HoverMarkdown(Sym);
  if Copy(Md, 1, Length(Fence)) <> Fence then
    Exit;
  K := Pos(#10'```', Copy(Md, Length(Fence) + 1, MaxInt));
  if K = 0 then
    Exit;
  Lab := Copy(Md, Length(Fence) + 1, K - 1);
  Rest := Copy(Md, Length(Fence) + K + 4, MaxInt);
  I := Pos(#10, Lab);
  if I > 0 then
    Lab := Copy(Lab, 1, I - 1);
  while (Lab <> '') and (Lab[Length(Lab)] = ';') do
    SetLength(Lab, Length(Lab) - 1);
  Params := SignatureParams(Lab);
  Note := '';
  Parts := SplitLines(Rest);
  for X in Parts do
    if StripSpace(X) <> '' then
    begin
      if Note <> '' then
        Note := Note + ' '#$C2#$B7' ';
      Note := Note + StripSpace(X);
    end;
  Ps := TJSONArray.Create;
  for I := 0 to High(Params) do
    Ps.Add(TJSONObject.Create(['label', TJSONArray.Create([UnitsOf(Lab, Params[I].A), UnitsOf(Lab, Params[I].B)])]));
  NParams := Length(Params);
  Result := TJSONObject.Create(['label', Lab, 'parameters', Ps]);
  if Note <> '' then
    Result.Add('documentation', TJSONObject.Create(['kind', 'markdown', 'value', Note]));
end;

function TServer.Overloads(Prov: TProvider; Sym: TSym; ParamIndex: Integer): TJSONData;
var
  Head, C: TSym;
  Sigs: TJSONArray;
  Sig: TJSONObject;
  Active, N, ActiveN: Integer;
begin
  Head := Sym;
  if Sym.OverloadHead <> nil then
    Head := Sym.OverloadHead;
  Sigs := TJSONArray.Create;
  Active := 0;
  ActiveN := 0;
  C := Head;
  while C <> nil do
  begin
    Sig := SignatureOf(Prov, C, N);
    if Sig <> nil then
    begin
      if C = Sym then
      begin
        Active := Sigs.Count;
        ActiveN := N;
      end;
      Sigs.Add(Sig);
    end;
    C := C.NextOverload;
  end;
  if Sigs.Count = 0 then
  begin
    Sigs.Free;
    Exit(nil);
  end;
  Result := TJSONObject.Create(['signatures', Sigs, 'activeSignature', Active]);
  if ParamIndex < ActiveN then
    TJSONObject(Result).Add('activeParameter', ParamIndex)
  else
    TJSONObject(Result).Add('activeParameter', TJSONNull.Create);
end;

function TServer.OnSignatureHelp(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  Pos_: TLspPos;
  Tok: TToken;
  ParamIndex, I, K: Integer;
  Sym: TSym;
  Md, Lab, Rest, Note, X: string;
  Params: TSpans;
  Sig: TJSONObject;
  Ps: TJSONArray;
  Parts: TStringArray;
const
  Fence = '```pascal'#10;
begin
  Doc := DocOf(P);
  Prov := ProviderFor(Doc);
  Bound := BindDoc(Doc, Prov);
  Pos_ := PosOf(P);
  if not CallContext(Bound.Res.DocSig, Bound.Lines, Pos_.Line, Pos_.Ch, Tok, ParamIndex) then
    Exit(nil);
  Sym := TSym(Bound.Binder.Refs.Get(Tok));
  if (Sym = nil) or not (Sym.Kind in [skRoutine, skBuiltin]) then
    Exit(nil);
  if Bound.Binder.Fpc and ((Sym.NextOverload <> nil) or (Sym.OverloadHead <> nil)) then
    Exit(Overloads(Prov, Sym, ParamIndex));
  Md := '';
  if Sym.Lib and not Sym.Implicit then
    Md := StubHover(Prov, Sym);
  if Md = '' then
    Md := HoverMarkdown(Sym);
  if Copy(Md, 1, Length(Fence)) <> Fence then
    Exit(nil);
  K := Pos(#10'```', Copy(Md, Length(Fence) + 1, MaxInt));
  if K = 0 then
    Exit(nil);
  Lab := Copy(Md, Length(Fence) + 1, K - 1);
  Rest := Copy(Md, Length(Fence) + K + 4, MaxInt);
  if Copy(Rest, 1, 1) = #10 then
    Delete(Rest, 1, 1);
  I := Pos(#10, Lab);
  if I > 0 then
    Lab := Copy(Lab, 1, I - 1);
  while (Lab <> '') and (Lab[Length(Lab)] = ';') do
    SetLength(Lab, Length(Lab) - 1);
  Params := SignatureParams(Lab);
  if Params = nil then
    Exit(nil);
  Note := '';
  Parts := SplitLines(Rest);
  for X in Parts do
    if StripSpace(X) <> '' then
    begin
      if Note <> '' then
        Note := Note + ' '#$C2#$B7' ';
      Note := Note + StripSpace(X);
    end;
  Ps := TJSONArray.Create;
  for I := 0 to High(Params) do
    Ps.Add(TJSONObject.Create(['label', TJSONArray.Create([UnitsOf(Lab, Params[I].A), UnitsOf(Lab, Params[I].B)])]));
  Sig := TJSONObject.Create(['label', Lab, 'parameters', Ps]);
  if Note <> '' then
    Sig.Add('documentation', TJSONObject.Create(['kind', 'markdown', 'value', Note]));
  if (ParamIndex >= Length(Params)) and (Pos('...', Lab) > 0) then
    ParamIndex := High(Params);
  if ParamIndex < Length(Params) then
    Sig.Add('activeParameter', ParamIndex);
  Result := TJSONObject.Create(['signatures', TJSONArray.Create([Sig]), 'activeSignature', 0]);
  if ParamIndex < Length(Params) then
    TJSONObject(Result).Add('activeParameter', ParamIndex)
  else
    TJSONObject(Result).Add('activeParameter', TJSONNull.Create);
end;

function TServer.OnTypeDefinition(P: TJSONObject): TJSONData;
var
  At: TSymAt;
  Sym, Ts: TSym;
  U: TUnitInfo;
  Name: TNode;
begin
  At := SymbolAt(P);
  Sym := At.Sym;
  if Sym = nil then
    Exit(nil);
  if Sym.Lib and not Sym.Implicit then
  begin
    if Sym.Kind = skType then
      Exit(StubLocation(At.Prov, Sym));
    if Sym.HasTypeRef then
    begin
      U := At.Prov.Get(Sym.TypeRefUnit);
      Ts := nil;
      if U <> nil then
        Ts := TSym(U.Exports_.Get(LowerText(Sym.TypeRefName)));
      if (Ts <> nil) and Ts.Lib then
        Exit(StubLocation(At.Prov, Ts));
      Exit(nil);
    end;
    Exit(nil);
  end;
  if Sym.Implicit and (Sym.Owner <> nil) and (Sym.Owner.Tok <> nil) then
    Exit(Location(At.Doc, At.Prov, At.Bound.Lines, Sym.Owner.FileName, Sym.Owner.Tok));
  if (Sym.Kind = skType) and (Sym.Tok <> nil) then
    Exit(Location(At.Doc, At.Prov, At.Bound.Lines, Sym.FileName, Sym.Tok));
  if (Sym.Kind = skEnum) and (Sym.TypeTok <> nil) then
    Exit(Location(At.Doc, At.Prov, At.Bound.Lines, Sym.FileName, Sym.TypeTok));
  if (Sym.TNode = nil) or (Sym.Scope = nil) or not (Sym.Kind in [skVar, skParam, skField, skConst, skRoutine]) then
    Exit(nil);
  Name := TypeNameNode(Sym.TNode);
  if Name = nil then
    Exit(nil);
  Ts := At.Bound.Binder.TypeSym(Name, Sym.Scope);
  if Ts = nil then
    Exit(nil);
  if Ts.Tok = nil then
  begin
    if Ts.Lib then
      Exit(StubLocation(At.Prov, Ts));
    Exit(nil);
  end;
  Result := Location(At.Doc, At.Prov, At.Bound.Lines, Ts.FileName, Ts.Tok);
end;

{ implementation, type hierarchy }
type
  TObjType = class
  public
    Bound: TBound;
    Sym, Anc: TSym;
  end;

function TServer.ObjectTypes(Doc: TDoc; Bound: TBound): TObjectList;
var
  Prov: TProvider;
  Seen: TStrMap;
  Cands: TKeyTexts;
  C: TKeyText;
  B: TBound;

procedure Collect(X: TBound);
var
  I: Integer;
  S: TSym;
  K, F: string;
  O: TObjType;
begin
  for I := 0 to X.Binder.Decls.Count - 1 do
  begin
    S := TSym(X.Binder.Decls.At(I));
    if (S.Kind <> skType) or (S.Tok = nil) or (ObjectNode(S) = nil) then
      Continue;
    F := S.FileName;
    if F = '' then
      F := X.Key;
    if PathKey(F) <> X.Key then
      Continue;
    K := SymKey(S, X.Key);
    if Seen.Has(K) then
      Continue;
    Seen.Put(K, S);
    O := TObjType.Create;
    O.Bound := X;
    O.Sym := S;
    O.Anc := AncestorSym(X.Binder, S);
    Result.Add(O);
  end;
end;
begin
  Prov := ProviderFor(Doc, True);
  Result := TObjectList.Create(True);
  Seen := TStrMap.Create;
  try
    try
      Collect(Bound);
      Cands := Candidates(Doc);
      for C in Cands do
        if Pos('object', LowerText(C.Text)) > 0 then
        begin
          CheckCancelled;
          B := NewBound(C.Key, C.Uri, C.Text, Prov);
          Collect(B);
        end;
    finally
      Seen.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function Descendants(Types: TObjectList; const RootKey: string): TFPList;
var
  Todo: TStringArray;
  Seen: TStrMap;
  K, Top: string;
  I: Integer;
  O: TObjType;
begin
  Result := TFPList.Create;
  Todo := [RootKey];
  Seen := TStrMap.Create;
  try
    Seen.Put(RootKey, Seen);
    while Todo <> nil do
    begin
      Top := Todo[High(Todo)];
      SetLength(Todo, Length(Todo) - 1);
      for I := 0 to Types.Count - 1 do
      begin
        O := TObjType(Types[I]);
        if (O.Anc = nil) or (SymKey(O.Anc, O.Bound.Key) <> Top) then
          Continue;
        K := SymKey(O.Sym, O.Bound.Key);
        if Seen.Has(K) then
          Continue;
        Seen.Put(K, O);
        Result.Add(O);
        PushStr(Todo, K);
      end;
    end;
  finally
    Seen.Free;
  end;
end;

function TServer.OnImplementation(P: TJSONObject): TJSONData;
var
  At: TSymAt;
  Sym, M: TSym;
  Types: TObjectList;
  Subs: TFPList;
  I: Integer;
  O: TObjType;
  Arr: TJSONArray;
  Own: TToken;
  Loc: TJSONData;
  Ti: TTInfo;
  Name: string;
begin
  At := SymbolAt(P);
  Sym := At.Sym;
  if Sym = nil then
    Exit(nil);
  if Sym.Implicit and (Sym.Owner <> nil) then
    Sym := Sym.Owner;
  if (Sym.Kind = skType) and (ObjectNode(Sym) <> nil) then
  begin
    Types := ObjectTypes(At.Doc, At.Bound);
    Subs := Descendants(Types, SymKey(Sym, At.Bound.Key));
    Arr := TJSONArray.Create;
    for I := 0 to Subs.Count - 1 do
    begin
      O := TObjType(Subs[I]);
      Arr.Add(TJSONObject.Create(['uri', O.Bound.Uri, 'range', RangeJSON(TokenRange(O.Sym.Tok, O.Bound.Lines))]));
    end;
    Subs.Free;
    Types.Free;
    Exit(Arr);
  end;
  if (Sym.Kind = skRoutine) and (Sym.Owner <> nil) then
  begin
    Arr := TJSONArray.Create;
    Own := Sym.ImplTok;
    if Own = nil then
      Own := Sym.Tok;
    if Own <> nil then
    begin
      Loc := Location(At.Doc, At.Prov, At.Bound.Lines, TokFile(Sym, Own), Own);
      if Loc <> nil then
        Arr.Add(Loc);
    end;
    if IsVirtual(Sym) then
    begin
      Name := LowerText(Sym.Name);
      Types := ObjectTypes(At.Doc, At.Bound);
      Subs := Descendants(Types, SymKey(Sym.Owner, At.Bound.Key));
      for I := 0 to Subs.Count - 1 do
      begin
        O := TObjType(Subs[I]);
        Ti := O.Bound.Binder.TypeTi(O.Sym);
        M := nil;
        if Ti <> nil then
          M := TSym(Ti.GetOwn.Get(Name));
        if (M <> nil) and (M.Kind = skRoutine) then
        begin
          Own := M.ImplTok;
          if Own = nil then
            Own := M.Tok;
          if Own <> nil then
            Arr.Add(TJSONObject.Create(['uri', O.Bound.Uri, 'range', RangeJSON(TokenRange(Own, O.Bound.Lines))]));
        end;
      end;
      Subs.Free;
      Types.Free;
    end;
    Exit(Arr);
  end;
  Result := Locate(P, True);
end;

function TServer.HierarchyType(Bound: TBound; Sym: TSym): TSym;
var
  Name: TNode;
begin
  if Sym = nil then
    Exit(nil);
  if Sym.Implicit then
    Sym := Sym.Owner
  else if (Sym.Kind = skRoutine) and (Sym.Owner <> nil) then
    Sym := Sym.Owner
  else if (Sym.Kind in [skVar, skParam, skField, skConst]) and (Sym.TNode <> nil) and (Sym.Scope <> nil) then
  begin
    Name := TypeNameNode(Sym.TNode);
    if Name <> nil then
      Sym := Bound.Binder.TypeSym(Name, Sym.Scope)
    else
      Sym := nil;
  end;
  if (ObjectNode(Sym) <> nil) and (Sym.Tok <> nil) then
    Result := Sym
  else
    Result := nil;
end;

function TServer.HierItem(const Uri: string; const Lines: TStringArray; Sym: TSym): TJSONObject;
var
  R: TLspRange;
  Her: TNode;
  Detail: string;
begin
  R := TokenRange(Sym.Tok, Lines);
  Her := HeritageOf(ObjectNode(Sym));
  if IsKind(Sym.TNode, nkClassType) then
    Detail := LowerText(KT(Kid(Sym.TNode, 0)).Text)
  else
    Detail := 'object';
  if Her <> nil then
    Detail := Detail + Compact(Her.Tokens);
  Result := TJSONObject.Create(['name', Sym.Name, 'kind', OkClass, 'detail', Detail, 'uri', Uri, 'range', RangeJSON(R),
      'selectionRange', RangeJSON(R)]);
end;

function ReadLinesOf(Prov: TProvider; const Path: string; out Lines: TStringArray): Boolean;
begin
  try
    Lines := SplitLines(Prov.ReadText(Path));
    Result := True;
  except
    on EStreamError do
      Result := False;
    on EInOutError do
      Result := False;
  end;
end;

function TServer.OnPrepareTypeHierarchy(P: TJSONObject): TJSONData;
var
  At: TSymAt;
  Ts: TSym;
  Loc: TJSONData;
  Lines: TStringArray;
  Uri: string;
begin
  At := SymbolAt(P);
  Ts := HierarchyType(At.Bound, At.Sym);
  if Ts = nil then
    Exit(nil);
  if (Ts.FileName <> '') and (PathKey(Ts.FileName) <> At.Bound.Key) then
  begin
    Loc := Location(At.Doc, At.Prov, At.Bound.Lines, Ts.FileName, Ts.Tok);
    if Loc = nil then
      Exit(nil);
    Uri := TJSONObject(Loc).Strings['uri'];
    Loc.Free;
    if not ReadLinesOf(At.Prov, Ts.FileName, Lines) then
      Exit(nil);
    Exit(TJSONArray.Create([HierItem(Uri, Lines, Ts)]));
  end;
  Result := TJSONArray.Create([HierItem(At.Doc.Uri, At.Bound.Lines, Ts)]);
end;

function TServer.ItemType(Item: TJSONObject; out Doc: TDoc; out Prov: TProvider; out Bound: TBound): TSym;
var
  Uri, Path, Text: string;
  Pos_: TJSONObject;
  Tok: TToken;
begin
  Uri := JStr(Item, 'uri');
  Doc := TDoc(Docs.Get(Uri));
  if Doc = nil then
  begin
    if not UriToPath(Uri, Path) or (JStr(Item, 'uri', #0) = #0) then
      raise ERequestError.Create(InvalidParams, 'cannot read ' + Uri);
    try
      Text := ReadToolchainSource(Toolchain, Path);
    except
      on EStreamError do
        raise ERequestError.Create(InvalidParams, 'cannot read ' + Uri);
      on EInOutError do
        raise ERequestError.Create(InvalidParams, 'cannot read ' + Uri);
    end;
    Doc := TDoc.Create(Uri, nil, Text);
    FGraveMisc.Add(Doc);
  end;
  Prov := ProviderFor(Doc, True);
  Bound := BindDoc(Doc, Prov);
  Pos_ := JObj(JObj(Item, 'selectionRange'), 'start');
  Tok := IdentAt(Bound.Res.DocSig, Bound.Lines, JInt(Pos_, 'line'), JInt(Pos_, 'character'));
  Result := nil;
  if Tok <> nil then
    Result := TSym(Bound.Binder.Decls.Get(Tok));
  if ObjectNode(Result) = nil then
    Result := nil;
end;

function TServer.OnSupertypes(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  Sym, Anc: TSym;
  Loc: TJSONData;
  Lines: TStringArray;
  Uri: string;
begin
  Sym := ItemType(JObj(P, 'item'), Doc, Prov, Bound);
  if Sym = nil then
    Exit(TJSONArray.Create);
  Anc := AncestorSym(Bound.Binder, Sym);
  if (Anc = nil) or (Anc.Tok = nil) or (ObjectNode(Anc) = nil) then
    Exit(TJSONArray.Create);
  Loc := Location(Doc, Prov, Bound.Lines, Anc.FileName, Anc.Tok);
  if Loc = nil then
    Exit(TJSONArray.Create);
  Uri := TJSONObject(Loc).Strings['uri'];
  Loc.Free;
  if (Anc.FileName = '') or (PathKey(Anc.FileName) = Bound.Key) then
    Lines := Bound.Lines
  else if not ReadLinesOf(Prov, Anc.FileName, Lines) then
    Exit(TJSONArray.Create);
  Result := TJSONArray.Create([HierItem(Uri, Lines, Anc)]);
end;

function TServer.OnSubtypes(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  Sym: TSym;
  Me: string;
  Types: TObjectList;
  I: Integer;
  O: TObjType;
  Arr: TJSONArray;
begin
  Sym := ItemType(JObj(P, 'item'), Doc, Prov, Bound);
  if Sym = nil then
    Exit(TJSONArray.Create);
  Me := SymKey(Sym, Bound.Key);
  Arr := TJSONArray.Create;
  Types := ObjectTypes(Doc, Bound);
  try
    for I := 0 to Types.Count - 1 do
    begin
      O := TObjType(Types[I]);
      if (O.Anc <> nil) and (SymKey(O.Anc, O.Bound.Key) = Me) then
        Arr.Add(HierItem(O.Bound.Uri, O.Bound.Lines, O.Sym));
    end;
  finally
    Types.Free;
  end;
  Result := Arr;
end;

{ references, highlight, rename }
function TServer.Candidates(Doc: TDoc): TKeyTexts;
var
  Seen: TStrMap;
  I: Integer;
  D: TDoc;
  K, Path, R: string;
  Paths: TStringArray;
  Inside: Boolean;
  Extra: TProjectIndex;
  St: TStamp;
  Fpc: Boolean;

procedure Add(const AKey, AUri, AText: string);
begin
  if (FpcProject or (DetectDialect(AText) <> dlTP7)) <> Fpc then
    Exit;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)].Key := AKey;
  Result[High(Result)].Uri := AUri;
  Result[High(Result)].Text := AText;
end;
begin
  Result := nil;
  Fpc := IsFpc(Doc);
  Seen := TStrMap.Create;
  try
    Seen.Put(DocKey(Doc), Seen);
    for I := 0 to Docs.Count - 1 do
    begin
      D := TDoc(Docs.At(I));
      K := DocKey(D);
      if not Seen.Has(K) and not IsStub(D.Path) then
      begin
        Seen.Put(K, D);
        Add(K, D.Uri, D.Text);
      end;
    end;
    Paths := nil;
    if Index <> nil then
      Paths := Index.Sources;
    if Doc.Path <> '' then
    begin
      Inside := False;
      for R in Roots do
        if Copy(PathKey(Doc.Path), 1, Length(PathKey(R))) = PathKey(R) then
          Inside := True;
      if not Inside then
      begin
        Extra := TProjectIndex.Create([DirName(Doc.Path)]);
        try
          Paths := Concat(Paths, Extra.Sources);
        finally
          Extra.Free;
        end;
      end;
    end;
    for Path in Paths do
    begin
      CheckCancelled;
      K := PathKey(Path);
      if Seen.Has(K) or IsStub(Path) then
        Continue;
      Seen.Put(K, Seen);
      St := Stamp(Path);
      if not St.Exists then
        Continue;
      if St.Size > MaxScanBytes then
        Continue;
      try
        if Fpc then
          Add(K, PathToUri(Path), ReadFpcSource(Path))
        else
          Add(K, PathToUri(Path), ReadSource(Path));
      except
        on EStreamError do;
        on EInOutError do;
      end;
    end;
  finally
    Seen.Free;
  end;
end;

type
  THit = record
    Tok: TToken;
    Decl: Boolean;
  end;
  THits = array of THit;
  TOccur = class
  public
    Key: string;
    Bound: TBound;
    Hits: THits;
  end;

function HitsOf(B: TBound; Keys: TStringList): THits;
var
  K: TKeyed;
begin
  Result := nil;
  for K in Keyed(B) do
    if (K.Key <> '') and (Keys.IndexOf(K.Key) >= 0) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)].Tok := K.Tok;
      Result[High(Result)].Decl := K.Decl;
    end;
end;

function NewKeySet: TStringList;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  Result.CaseSensitive := True;
end;

function TServer.Occurrences(Doc: TDoc; Bound: TBound; Sym: TSym; const Key: string;
    Family: Boolean): TObjectList;
var
  Prov: TProvider;
  Root: TSym;
  Virtual_: Boolean;
  Chain: TSyms;
  Scan: TKeyTexts;
  C: TKeyText;
  Name, RootKey: string;
  Keys: TStringList;
  O: TOccur;
  Other: TBound;
  H: THits;

procedure CollectFamily(B: TBound);
var
  I: Integer;
  M, X: TSym;
  Ch: TSyms;
begin
  for I := 0 to B.Binder.Decls.Count - 1 do
  begin
    M := TSym(B.Binder.Decls.At(I));
    if (M.Kind = skRoutine) and (M.Owner <> nil) and (LowerText(M.Name) = Name) and IsVirtual(M) then
    begin
      Ch := VirtualChain(B.Binder, M);
      if SymKey(Ch[High(Ch)], B.Key) = RootKey then
        for X in Ch do
          Keys.Add(SymKey(X, B.Key));
    end;
  end;
end;
begin
  Prov := ProviderFor(Doc, True);
  Root := Sym;
  Virtual_ := Family and (Sym.Kind = skRoutine) and (Sym.Owner <> nil) and IsVirtual(Sym);
  if Virtual_ then
  begin
    Chain := VirtualChain(Bound.Binder, Sym);
    Root := Chain[High(Chain)];
  end;
  Scan := nil;
  if VisibleOutside(Sym, Bound) or VisibleOutside(Root, Bound) then
    Scan := Candidates(Doc);
  Name := LowerText(Sym.Name);
  Keys := NewKeySet;
  Result := TObjectList.Create(True);
  try
    try
      if Virtual_ then
      begin
        RootKey := SymKey(Root, Bound.Key);
        Keys.Add(RootKey);
        Keys.Add(SymKey(Sym, Bound.Key));
        CollectFamily(Bound);
        for C in Scan do
          if Pos(Name, LowerText(C.Text)) > 0 then
          begin
            CheckCancelled;
            CollectFamily(NewBound(C.Key, C.Uri, C.Text, Prov));
          end;
      end
      else
        Keys.Add(Key);
      O := TOccur.Create;
      O.Key := Bound.Key;
      O.Bound := Bound;
      O.Hits := HitsOf(Bound, Keys);
      Result.Add(O);
      for C in Scan do
      begin
        if Pos(Name, LowerText(C.Text)) = 0 then
          Continue;
        CheckCancelled;
        Other := NewBound(C.Key, C.Uri, C.Text, Prov);
        H := HitsOf(Other, Keys);
        if H <> nil then
        begin
          O := TOccur.Create;
          O.Key := C.Key;
          O.Bound := Other;
          O.Hits := H;
          Result.Add(O);
        end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Keys.Free;
  end;
end;

function TServer.OnDocumentHighlight(P: TJSONObject): TJSONData;
var
  At: TSymAt;
  Writes: TPtrMap;
  K: TKeyed;
  Arr: TJSONArray;
  Kind: Integer;
begin
  At := SymbolAt(P);
  if At.Key = '' then
    Exit(nil);
  Writes := WriteTargets(At.Bound.Res);
  Arr := TJSONArray.Create;
  try
    for K in Keyed(At.Bound) do
      if K.Key = At.Key then
      begin
        if Writes.Has(K.Tok) then
          Kind := 3
        else if K.Decl then
          Kind := 1
        else
          Kind := 2;
        Arr.Add(TJSONObject.Create(['range', RangeJSON(TokenRange(K.Tok, At.Bound.Lines)), 'kind', Kind]));
      end;
  finally
    Writes.Free;
  end;
  Result := Arr;
end;

function TServer.OnReferences(P: TJSONObject): TJSONData;
var
  At: TSymAt;
  Include, AnyInc, Decl: Boolean;
  Ctx: TJSONObject;
  Occ: TObjectList;
  Order: array of TOccur;
  O, X: TOccur;
  I, J: Integer;
  H: THit;
  Arr: TJSONArray;
  Inc_: TInclude;
  T: TToken;
  Loc: TJSONData;
begin
  At := SymbolAt(P);
  if At.Key = '' then
    Exit(nil);
  Ctx := JObj(P, 'context');
  Include := True;
  if (Ctx <> nil) and (Ctx.Find('includeDeclaration') <> nil) then
    Include := Truthy(Ctx.Find('includeDeclaration'));
  Arr := TJSONArray.Create;
  Occ := Occurrences(At.Doc, At.Bound, At.Sym, At.Key, False);
  try
    SetLength(Order, Occ.Count);
    for I := 0 to Occ.Count - 1 do
      Order[I] := TOccur(Occ[I]);
    for I := 1 to High(Order) do
    begin
      X := Order[I];
      J := I - 1;
      while (J >= 0) and (Order[J].Bound.Uri > X.Bound.Uri) do
      begin
        Order[J + 1] := Order[J];
        Dec(J);
      end;
      Order[J + 1] := X;
    end;
    for O in Order do
      for H in O.Hits do
        if Include or not H.Decl then
          Arr.Add(TJSONObject.Create(['uri', O.Bound.Uri, 'range', RangeJSON(TokenRange(H.Tok, O.Bound.Lines))]));
  finally
    Occ.Free;
  end;
  AnyInc := False;
  for Inc_ in At.Bound.Res.Includes do
    if Inc_.Resolved then
      AnyInc := True;
  if AnyInc then
    for T in At.Bound.Res.Sig do
    begin
      if (T.Via = nil) or (T.Kind <> tkIdent) then
        Continue;
      Decl := At.Bound.Binder.Decls.Get(T) = At.Sym;
      if ((At.Bound.Binder.Refs.Get(T) = At.Sym) or Decl) and (Include or not Decl) then
      begin
        Loc := Location(At.Doc, At.Prov, At.Bound.Lines, T.FileName, T);
        if Loc <> nil then
          Arr.Add(Loc);
      end;
    end;
  Result := Arr;
end;

function LibDirOf(Prov: TProvider): string;
begin
  if (Prov <> nil) and (Prov.Fpc <> nil) then
    Result := Prov.Fpc.SourceDir
  else
    Result := '';
end;

procedure Renameable(Tok: TToken; Sym: TSym; const LibDir: string = '');
var
  C: Char;
  Digits: Boolean;
begin
  if (Sym <> nil) and (LibDir <> '') and (Copy(AbsPath(Sym.FileName), 1, Length(LibDir) + 1) = LibDir + '/') then
    raise ERequestError.Create(RequestFailed, 'cannot rename ' + Sym.Name + ': it comes from the Free Pascal library');
  if (Sym <> nil) and Sym.Implicit and (LowerText(Sym.Name) = 'result') then
    raise ERequestError.Create(RequestFailed, 'cannot rename Result: it is the value a function returns');
  if Sym = nil then
    raise ERequestError.Create(RequestFailed, 'cannot rename ' + Tok.Text + ': it is not a declared name');
  if Sym.Kind = skLabel then
  begin
    Digits := Sym.Name <> '';
    for C in Sym.Name do
      if not (C in ['0'..'9']) then
        Digits := False;
    if Digits then
      raise ERequestError.Create(RequestFailed, 'cannot rename the numeric label ' + Sym.Name);
  end;
  if Sym.Kind = skUnit then
    raise ERequestError.Create(RequestFailed, 'cannot rename the unit ' + Sym.Name
        + ': that would mean renaming its file');
  if Sym.Implicit then
    raise ERequestError.Create(RequestFailed, 'cannot rename Self: it is the object a method works on');
  if Sym.Tok = nil then
    raise ERequestError.Create(RequestFailed, 'cannot rename ' + Sym.Name
        + ': it comes from a TPU / the standard library');
end;

function LineNote(Tok: TToken): string;
begin
  if Tok = nil then
    Exit('');
  if Tok.FileName <> '' then
    Result := Format(' (%s, line %d)', [BaseName(Tok.FileName), Tok.Line])
  else
    Result := Format(' (line %d)', [Tok.Line]);
end;

function HasIdentWord(const Text, Word: string): Boolean;
var
  LT, LW: string;
  I: SizeInt;
begin
  LT := LowerCase(Text);
  LW := LowerCase(Word);
  if LW = '' then
    Exit(False);
  I := Pos(LW, LT);
  while I > 0 do
  begin
    if ((I = 1) or not (LT[I - 1] in ['a'..'z', '0'..'9', '_']))
        and ((I + Length(LW) > Length(LT)) or not (LT[I + Length(LW)] in ['a'..'z', '0'..'9', '_'])) then
      Exit(True);
    I := Pos(LW, LT, I + 1);
  end;
  Result := False;
end;

procedure CheckIncludesForRename(Bound: TBound; Prov: TProvider; Sym: TSym; const New: string);
var
  Inc_: TInclude;
  Text, Word: string;
  Words: array [0..1] of string;
begin
  if (Sym.Tok <> nil) and (Sym.Tok.Via <> nil) then
    raise ERequestError.Create(RequestFailed,
        Format('%s is declared in the include file %s: rename it there', [Sym.Name, BaseName(Sym.FileName)]));
  Words[0] := Sym.Name;
  Words[1] := New;
  for Inc_ in Bound.Res.Includes do
  begin
    if not Inc_.Resolved then
      Continue;
    try
      Text := Prov.ReadText(Inc_.Path);
    except
      on EStreamError do
        Continue;
      on EInOutError do
        Continue;
    end;
    for Word in Words do
      if HasIdentWord(Text, Word) then
        raise ERequestError.Create(RequestFailed,
            Format('cannot rename: %s also appears in the include file %s, '
            + 'and edits inside include files are not made', [Word, BaseName(Inc_.Path)]));
  end;
end;

function TServer.OnPrepareRename(P: TJSONObject): TJSONData;
var
  At: TSymAt;
begin
  At := SymbolAt(P);
  if At.Tok = nil then
    Exit(nil);
  Renameable(At.Tok, At.Sym, LibDirOf(At.Prov));
  Result := TJSONObject.Create(['range', RangeJSON(TokenRange(At.Tok, At.Bound.Lines)), 'placeholder', At.Sym.Name]);
end;

type
  TWatch = class
  public
    Key: string;
    Bound: TBound;
  end;
  TIdentKeys = record
    Present: array of Boolean;
    Keys: TStringArray;
  end;

function IdentKeys(B: TBound): TIdentKeys;
var
  All: TStringArray;
  Has: array of Boolean;
  K: TKeyed;
  T: TToken;
  N: Integer;
begin
  Result.Present := nil;
  Result.Keys := nil;
  N := Length(B.Res.Tokens);
  SetLength(All, N);
  SetLength(Has, N);
  SetLength(Result.Present, N);
  SetLength(Result.Keys, N);
  for K in Keyed(B) do
  begin
    All[K.Tok.Idx] := K.Key;
    Has[K.Tok.Idx] := True;
  end;
  for T in B.Res.DocSig do
    if T.Kind = tkIdent then
    begin
      Result.Present[T.Idx] := True;
      if Has[T.Idx] then
        Result.Keys[T.Idx] := All[T.Idx];
    end;
end;

function TServer.OnRename(P: TJSONObject): TJSONData;
var
  At: TSymAt;
  New, Shown: string;
  Prov, Prov2: TProvider;
  Ti: TTInfo;
  Clash: TSym;
  Occ, Watch: TObjectList;
  O: TOccur;
  W: TWatch;
  C: TKeyText;
  Seen, Texts, AbsTexts: TStrMap;
  I, Idx, Skipped: Integer;
  Toks: TTokens;
  After: TBound;
  KB, KA: TIdentKeys;
  VB, VA: string;
  T: TToken;
  H: THit;
  Changes: TJSONObject;
  Holder: TTextHolder;
begin
  At := SymbolAt(P);
  New := JStr(P, 'newName');
  Prov := ProviderFor(At.Doc, True);
  if At.Tok = nil then
    raise ERequestError.Create(RequestFailed, 'there is no identifier at this position');
  Renameable(At.Tok, At.Sym, LibDirOf(At.Prov));
  if not IsIdent(New) or IsReserved(LowerText(New)) then
    raise ERequestError.Create(RequestFailed, PyRepr(New) + ' is not a valid identifier (or it is a reserved word)');
  if (At.Sym.Owner <> nil) and (At.Sym.Kind in [skField, skRoutine]) then
  begin
    Ti := At.Bound.Binder.TypeTi(At.Sym.Owner);
    Clash := nil;
    if Ti <> nil then
      Clash := TSym(Ti.GetFields.Get(LowerText(New)));
    if (Clash <> nil) and (Clash <> At.Sym) and ((Clash.Tok = nil) or (Clash.Tok <> At.Sym.Tok)) then
      raise ERequestError.Create(RequestFailed,
          Format('%s is already a member of %s%s', [New, At.Sym.Owner.Name, LineNote(Clash.Tok)]));
  end
  else if (At.Sym.Kind in [skVar, skConst, skType, skRoutine, skEnum]) and (At.Sym.Scope <> nil) then
  begin
    Clash := TSym(At.Sym.Scope.Table.Get(LowerText(New)));
    if (Clash <> nil) and (Clash <> At.Sym) and ((Clash.Tok = nil) or (Clash.Tok <> At.Sym.Tok)) then
      raise ERequestError.Create(RequestFailed,
          Format('%s is already declared in this scope%s', [New, LineNote(Clash.Tok)]));
  end;
  CheckIncludesForRename(At.Bound, Prov, At.Sym, New);
  Occ := Occurrences(At.Doc, At.Bound, At.Sym, At.Key, True);
  Watch := TObjectList.Create(True);
  Texts := TStrMap.Create;
  Seen := TStrMap.Create;
  AbsTexts := TStrMap.Create;
  try
    for I := 0 to Occ.Count - 1 do
    begin
      O := TOccur(Occ[I]);
      Toks := nil;
      for H in O.Hits do
      begin
        SetLength(Toks, Length(Toks) + 1);
        Toks[High(Toks)] := H.Tok;
      end;
      W := TWatch.Create;
      W.Key := O.Key;
      W.Bound := O.Bound;
      Watch.Add(W);
      Seen.Put(O.Key, W);
      Holder := TTextHolder.Create;
      Holder.Text := ApplyTokenEdits(O.Bound.Text, Toks, New);
      FGraveMisc.Add(Holder);
      Texts.Put(O.Key, Holder);
    end;
    for C in Candidates(At.Doc) do
      if not Seen.Has(C.Key) and (Pos(LowerText(New), LowerText(C.Text)) > 0) then
      begin
        CheckCancelled;
        W := TWatch.Create;
        W.Key := C.Key;
        W.Bound := NewBound(C.Key, C.Uri, C.Text, Prov, True);
        Watch.Add(W);
        Seen.Put(C.Key, W);
        Holder := TTextHolder.Create;
        Holder.Text := C.Text;
        FGraveMisc.Add(Holder);
        Texts.Put(C.Key, Holder);
      end;
    for I := 0 to Texts.Count - 1 do
      if IsAbsPath(Texts.KeyAt(I)) then
        AbsTexts.Put(Texts.KeyAt(I), Texts.At(I));
    Prov2 := ProviderFor(At.Doc, True, AbsTexts);
    for I := 0 to Watch.Count - 1 do
    begin
      W := TWatch(Watch[I]);
      CheckCancelled;
      After := NewBound(W.Key, W.Bound.Uri, TTextHolder(Texts.Get(W.Key)).Text, Prov2, True);
      KB := IdentKeys(W.Bound);
      KA := IdentKeys(After);
      Idx := 0;
      while (Idx < Length(KB.Present)) or (Idx < Length(KA.Present)) do
      begin
        if ((Idx < Length(KB.Present)) and KB.Present[Idx]) or ((Idx < Length(KA.Present)) and KA.Present[Idx]) then
        begin
          VB := '';
          VA := '';
          if (Idx < Length(KB.Present)) and KB.Present[Idx] then
            VB := KB.Keys[Idx];
          if (Idx < Length(KA.Present)) and KA.Present[Idx] then
            VA := KA.Keys[Idx];
          if VB <> VA then
          begin
            if Idx > High(After.Res.Tokens) then
              raise Exception.Create('IndexError: list index out of range');
            T := After.Res.Tokens[Idx];
            if IsAbsPath(W.Key) then
              Shown := BaseName(W.Key)
            else
              Shown := W.Key;
            raise ERequestError.Create(RequestFailed,
                Format('renaming to %s would change the meaning of %s at %s:%d', [New, T.Text, Shown, T.Line]));
          end;
        end;
        Inc(Idx);
      end;
    end;
    Skipped := 0;
    for I := 0 to Occ.Count - 1 do
      for T in TOccur(Occ[I]).Bound.Res.Tokens do
        if not T.Active and (T.Kind = tkIdent) and (LowerText(T.Text) = LowerText(At.Sym.Name)) then
          Inc(Skipped);
    if Skipped > 0 then
      Notify('window/showMessage',
          TJSONObject.Create(['type', 2, 'message',
          Format('fpls: %d occurrence(s) of %s ' + 'in inactive {$IFDEF} branches were not renamed',
          [Skipped, At.Sym.Name])]));
    Changes := TJSONObject.Create;
    for I := 0 to Occ.Count - 1 do
    begin
      O := TOccur(Occ[I]);
      if Changes.IndexOfName(O.Bound.Uri) < 0 then
        Changes.Add(O.Bound.Uri, TJSONArray.Create);
      for H in O.Hits do
        Changes.Arrays[O.Bound.Uri].Add(TJSONObject.Create(['range', RangeJSON(TokenRange(H.Tok, O.Bound.Lines)),
            'newText', New]));
    end;
    Result := TJSONObject.Create(['changes', Changes]);
  finally
    AbsTexts.Free;
    Seen.Free;
    Texts.Free;
    Watch.Free;
    Occ.Free;
  end;
end;

{ outline, selection, partial formatting, workspace symbols }
function TServer.SyntaxBound(Doc: TDoc; Default: TDialect): TBound;
var
  T: TToken;
  Mode: TDialect;
begin
  Result := TBound(BoundCache.Get(Doc.Uri));
  if (Result = nil) or (Result.Text <> Doc.Text) or (Result.Res.Includes <> nil) then
    Exit(nil);
  if Result.Prov.DefaultDialect = Default then
    Exit;
  { Different defaults are equivalent only after an unconditional mode switch in a common header. }
  for T in Result.Res.Tokens do
    case T.Kind of
      tkWS, tkNL: ;
      tkKW:
        if not InList(T.Lower, ['unit', 'program']) then
          Exit(nil);
      tkIdent:
        if (T.Text[1] = '&') or IsReserved(T.Text, Default) then
          Exit(nil);
      tkSym:
        if T.Text <> ';' then
          Exit(nil);
      tkDirective:
        if ModeDirective(T.Text, Mode) and (Mode = Result.Res.Dialect) then
          Exit
        else
          Exit(nil);
      else Exit(nil);
    end;
  Result := nil;
end;

function TServer.OnDocumentSymbol(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Symbols: TJSONArray;
  Bound: TBound;
  Default: TDialect;
begin
  Doc := DocOf(P);
  Default := DialectOf(Doc);
  Bound := SyntaxBound(Doc, Default);
  if Bound <> nil then
    Symbols := ParsedSymbols(Bound.Res, Bound.Lines)
  else
    Symbols := DocumentSymbols(Doc.Text, Default);
  if Hierarchical then
    Exit(Symbols);
  Result := FlattenSymbols(Symbols, Doc.Uri);
  Symbols.Free;
end;

function TServer.OnSelectionRange(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Res: TParseResult;
  Lines: TStringArray;
  Ps: TJSONData;
  Bound: TBound;
  Arr: TJSONArray;
  I: Integer;
begin
  Doc := DocOf(P);
  Bound := SyntaxBound(Doc, dlTP7);
  if Bound <> nil then
  begin
    Res := Bound.Res;
    Lines := Bound.Lines;
  end
  else
  begin
    Res := Parse(Doc.Text);
    FGraveMisc.Add(Res);
    Lines := SplitLines(Doc.Text);
  end;
  Arr := TJSONArray.Create;
  try
    Ps := P.Find('positions');
    if Ps is TJSONArray then
      for I := 0 to Ps.Count - 1 do
        Arr.Add(SelectionRange(Res, Lines, JInt(Ps.Items[I], 'line'), JInt(Ps.Items[I], 'character')));
  except
    Arr.Free;
    raise;
  end;
  Result := Arr;
end;

function TServer.OnRangeFormatting(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  New: string;
  R, E: TJSONObject;
  First, Last: Integer;
begin
  Doc := DocOf(P);
  if IsStub(Doc.Path) then
    Exit(TJSONArray.Create);
  try
    New := FormatText(Doc);
  except
    on Ex: EFormatError do
      raise ERequestError.Create(RequestFailed, Ex.Message);
  end;
  R := JObj(P, 'range');
  First := JInt(JObj(R, 'start'), 'line', 0);
  E := JObj(R, 'end');
  Last := JInt(E, 'line', First);
  if (JInt(E, 'character', 1) = 0) and (Last > First) then
    Dec(Last);
  Result := RangeEdits(Doc.Text, New, First, Last);
end;

function TServer.OnWorkspaceSymbol(P: TJSONObject): TJSONData;
type
  TFound = record
    Rank: Integer;
    Base: string;
    Sym: TJSONObject;
  end;
var
  Query, Key, Uri, StampKey, Name, Base: string;
  Entry: TSymbolsEntry;
  Found: array of TFound;
  X: TFound;
  I, J, Rank: Integer;
  D: TDoc;
  Seen: TStrMap;
  Path: string;
  St: TStamp;
  Syms, Tmp: TJSONArray;
  Ok: Boolean;
  Text: string;

procedure Consider(const AKey, AUri, AStamp: string; IsOpen: Boolean; const APath: string; ADoc: TDoc);
var
  L, K: Integer;
begin
  Entry := TSymbolsEntry(SymbolCache.Get(AKey));
  if (Entry = nil) or (Entry.Stamp <> AStamp) then
  begin
    Ok := True;
    try
      if IsOpen then
        Text := ADoc.Text
      else
        Text := ReadToolchainSource(Toolchain, APath);
    except
      on EStreamError do
        Ok := False;
      on EInOutError do
        Ok := False;
    end;
    if Ok and ((FpcDir <> '') or not FpcProject and (DetectDialect(Text) = dlTP7)) then
    begin
      if FpcProject then
        Tmp := DocumentSymbols(Text, dlFpc)
      else
        Tmp := DocumentSymbols(Text);
      Syms := FlattenSymbols(Tmp, AUri);
      Tmp.Free;
    end
    else
      Syms := TJSONArray.Create;
    if Entry = nil then
    begin
      Entry := TSymbolsEntry.Create;
      SymbolCache.Put(AKey, Entry);
    end
    else
      Entry.Symbols.Free;
    Entry.Stamp := AStamp;
    Entry.Symbols := Syms;
  end;
  for L := 0 to Entry.Symbols.Count - 1 do
  begin
    Name := LowerText(TJSONObject(Entry.Symbols[L]).Strings['name']);
    Base := Name;
    for K := 1 to Length(Name) do
      if (Name[K] in ['(', ':']) or (SpaceLen(Name, K) > 0) then
      begin
        Base := Copy(Name, 1, K - 1);
        Break;
      end;
    if Base = Query then
      Rank := 0
    else if Copy(Base, 1, Length(Query)) = Query then
      Rank := 1
    else if Pos(Query, Name) > 0 then
      Rank := 2
    else if IsSubsequence(Query, Base) then
      Rank := 3
    else
      Continue;
    SetLength(Found, Length(Found) + 1);
    Found[High(Found)].Rank := Rank;
    Found[High(Found)].Base := Base;
    Found[High(Found)].Sym := TJSONObject(Entry.Symbols[L]);
  end;
end;
begin
  Query := LowerText(JStr(P, 'query'));
  Found := nil;
  Seen := TStrMap.Create;
  try
    for I := 0 to Docs.Count - 1 do
    begin
      D := TDoc(Docs.At(I));
      if IsStub(D.Path) then
        Continue;
      Key := DocKey(D);
      Seen.Put(Key, D);
      Consider(Key, D.Uri, 'open' + TextHash(D.Text), True, '', D);
    end;
    if Index <> nil then
      for Path in Index.Sources do
      begin
        CheckCancelled;
        Key := PathKey(Path);
        if Seen.Has(Key) or IsStub(Path) then
          Continue;
        Seen.Put(Key, Seen);
        St := Stamp(Path);
        if not St.Exists or (St.Size > MaxScanBytes) then
          Continue;
        StampKey := IntToStr(St.Size) + ':' + IntToStr(St.MTimeNs);
        Uri := PathToUri(Path);
        Consider(Key, Uri, StampKey, False, Path, nil);
      end;
  finally
    Seen.Free;
  end;
  for I := 1 to High(Found) do
  begin
    X := Found[I];
    J := I - 1;
    while (J >= 0) and ((Found[J].Rank > X.Rank) or ((Found[J].Rank = X.Rank) and (Found[J].Base > X.Base))) do
    begin
      Found[J + 1] := Found[J];
      Dec(J);
    end;
    Found[J + 1] := X;
  end;
  Result := TJSONArray.Create;
  for I := 0 to High(Found) do
    if I < 200 then
      TJSONArray(Result).Add(Found[I].Sym.Clone);
end;

{ code actions }
function UsesEdit(Res: TParseResult; const Lines: TStringArray; Drop: TPtrMap): TJSONArray;
var
  N: TNode;
  K: TObject;
  Names, Keep: TTokens;
  Gone: Boolean;
  T: TToken;
begin
  Result := TJSONArray.Create;
  for N in Res.Tree.Walk do
  begin
    if N.Kind <> nkUsesClause then
      Continue;
    Names := nil;
    for K in N.Kids do
      if IsKind(K, nkName) and (TNode(K).Kids <> nil) then
      begin
        SetLength(Names, Length(Names) + 1);
        Names[High(Names)] := KT(TNode(K).Kids[0]);
      end;
    Gone := False;
    Keep := nil;
    for T in Names do
      if Drop.Has(T) then
        Gone := True
      else
      begin
        SetLength(Keep, Length(Keep) + 1);
        Keep[High(Keep)] := T;
      end;
    if not Gone then
      Continue;
    if Keep <> nil then
      Result.Add(NamesEdit(Lines, Names, Keep))
    else
      Result.Add(TJSONObject.Create(['range',
          RangeJSON(WholeLines(Lines, TokenRange(FirstToken(N), Lines).S, TokenRange(LastToken(N), Lines).E)),
          'newText', '']));
  end;
end;

function DeclEdit(Res: TParseResult; const Lines: TStringArray; Tok: TToken): TJSONObject;
var
  Sec, D, Target: TNode;
  K: TObject;
  Decls: TNodes;
  Names, Keep: TTokens;
  Found: Boolean;
  T: TToken;
begin
  for Sec in Res.Tree.Walk do
  begin
    if not (Sec.Kind in [nkVarSection, nkConstSection, nkTypeSection]) then
      Continue;
    Decls := nil;
    for K in Sec.Kids do
      if K is TNode then
      begin
        SetLength(Decls, Length(Decls) + 1);
        Decls[High(Decls)] := TNode(K);
      end;
    for D in Decls do
    begin
      Names := nil;
      for K in D.Kids do
        if IsKind(K, nkDeclName) and (TNode(K).Kids <> nil) then
        begin
          SetLength(Names, Length(Names) + 1);
          Names[High(Names)] := KT(TNode(K).Kids[0]);
        end;
      Found := False;
      for T in Names do
        if T = Tok then
          Found := True;
      if not Found then
        Continue;
      if (Length(Names) > 1) and (Sec.Kind = nkVarSection) then
      begin
        Keep := nil;
        for T in Names do
          if T <> Tok then
          begin
            SetLength(Keep, Length(Keep) + 1);
            Keep[High(Keep)] := T;
          end;
        Exit(NamesEdit(Lines, Names, Keep));
      end;
      if Length(Decls) = 1 then
        Target := Sec
      else
        Target := D;
      Exit(TJSONObject.Create(['range',
          RangeJSON(WholeLines(Lines, TokenRange(FirstToken(Target), Lines).S, TokenRange(LastToken(Target), Lines).E)),
          'newText', '']));
    end;
  end;
  Result := nil;
end;

function ImplementationStub(Res: TParseResult; const Lines: TStringArray; Sym: TSym; const Eol: string): TJSONObject;
var
  Node, Root, Init, Block, Comp: TNode;
  K: TObject;
  Anchor: TToken;
  HasImpl: Boolean;
  Sig, Owner, Head: string;
  At: TLspPos;
begin
  Result := nil;
  Node := Sym.Node;
  if (Node = nil) or (Node.Kids = nil) then
    Exit;
  Root := nil;
  if (Res.Tree.Kids <> nil) and (Res.Tree.Kids[0] is TNode) then
    Root := TNode(Res.Tree.Kids[0]);
  Anchor := nil;
  if (Root <> nil) and (Root.Kind = nkUnit) then
  begin
    HasImpl := False;
    Init := nil;
    for K in Root.Kids do
      if IsKind(K, nkImplementation) then
        HasImpl := True
      else if IsKind(K, nkInitSection) and (Init = nil) then
        Init := TNode(K);
    if not HasImpl then
      Exit;
    if Init <> nil then
      Anchor := FirstToken(Init);
  end
  else if (Root <> nil) and (Root.Kind = nkProgram) then
  begin
    Block := nil;
    for K in Root.Kids do
      if IsKind(K, nkBlock) then
      begin
        Block := TNode(K);
        Break;
      end;
    Comp := nil;
    if Block <> nil then
      for K in Block.Kids do
        if IsKind(K, nkCompound) then
        begin
          Comp := TNode(K);
          Break;
        end;
    if Comp <> nil then
      Anchor := FirstToken(Comp);
  end;
  if Anchor = nil then
    Exit;
  Sig := StringReplace(Compact(SignatureToks(Node), 300), ' :', ':', [rfReplaceAll]);
  if Sym.Owner <> nil then
    Owner := Sym.Owner.Name + '.'
  else
    Owner := '';
  Head := LowerText(KT(Node.Kids[0]).Text) + ' ' + Owner + Sym.Name + SigText(Sig) + ';';
  At := TokenRange(Anchor, Lines).S;
  Result := TJSONObject.Create(['range', RangeJSON(MkRange(At, At)), 'newText', Head + Eol + 'begin' + Eol + 'end;'
      + Eol + Eol]);
end;

function TServer.OnCodeAction(P: TJSONObject): TJSONData;
var
  Doc: TDoc;
  Pre: TParseResult;
  Prov: TProvider;
  Bound: TBound;
  Res: TParseResult;
  B: TBinder;
  Lines: TStringArray;
  Want: TJSONData;
  Rng, Ctx: TJSONObject;
  Lo, Hi: TLspPos;
  Eol, What, Kind: string;
  Out_: TJSONArray;
  Included, Blind: Boolean;
  Inc_: TInclude;
  Items: TObjectList;
  It: TUnusedItem;
  Units_: TFPList;
  I, J: Integer;
  Drop: TPtrMap;
  E: TJSONObject;
  Tok: TToken;
  Sc: TScope;
  Names: TStrMap;
  Tables: array of TStrMap;
  Keys, Close: TStringArray;
  Sym: TSym;

function Near(T: TToken): Boolean;
var
  R: TLspRange;
begin
  R := TokenRange(T, Lines);
  Result := PosLE(Lo, R.E) and PosLE(R.S, Hi);
end;

function Allowed(const AKind: string): Boolean;
var
  K: Integer;
  W: string;
begin
  if not Truthy(Want) then
    Exit(True);
  if not (Want is TJSONArray) then
    Exit(False);
  for K := 0 to Want.Count - 1 do
  begin
    W := Want.Items[K].AsString;
    if (AKind = W) or (Copy(AKind, 1, Length(W) + 1) = W + '.') then
      Exit(True);
  end;
  Result := False;
end;

function Action(const Title, AKind: string; Edits: TJSONArray; T: TToken = nil): TJSONObject;
var
  All: TJSONData;
  Tr: TJSONObject;
  Matched: TJSONArray;
  K: Integer;
begin
  Matched := TJSONArray.Create;
  if T <> nil then
  begin
    Tr := RangeJSON(TokenRange(T, Lines));
    try
      All := nil;
      if Ctx <> nil then
        All := Ctx.Find('diagnostics');
      if All is TJSONArray then
        for K := 0 to All.Count - 1 do
          if (All.Items[K] is TJSONObject) and SameJSON(TJSONObject(All.Items[K]).Find('range'), Tr) then
            Matched.Add(All.Items[K].Clone);
    finally
      Tr.Free;
    end;
  end;
  Result := TJSONObject.Create(['title', Title, 'kind', AKind, 'edit',
      TJSONObject.Create(['changes', TJSONObject.Create([Doc.Uri, Edits])])]);
  if Matched.Count > 0 then
    Result.Add('diagnostics', Matched)
  else
    Matched.Free;
end;
begin
  Doc := DocOf(P);
  if IsStub(Doc.Path) then
    Exit(TJSONArray.Create);
  Pre := Parse(Doc.Text);
  try
    if Pre.Diags <> nil then
      Exit(TJSONArray.Create);
  finally
    Pre.Free;
  end;
  Prov := ProviderFor(Doc);
  Bound := BindDoc(Doc, Prov);
  Res := Bound.Res;
  B := Bound.Binder;
  Lines := Bound.Lines;
  Ctx := JObj(P, 'context');
  Want := nil;
  if Ctx <> nil then
    Want := Ctx.Find('only');
  Rng := JObj(P, 'range');
  Lo := MkPos(JInt(JObj(Rng, 'start'), 'line'), JInt(JObj(Rng, 'start'), 'character'));
  Hi := MkPos(JInt(JObj(Rng, 'end'), 'line'), JInt(JObj(Rng, 'end'), 'character'));
  if Pos(#13#10, Doc.Text) > 0 then
    Eol := #13#10
  else
    Eol := #10;
  Out_ := TJSONArray.Create;
  Included := False;
  for Inc_ in Res.Includes do
    if not Inc_.Resolved then
      Included := True;
  if not Included then
  begin
    Items := UnusedItems(Doc, Bound, Prov);
    Units_ := TFPList.Create;
    try
      for I := 0 to Items.Count - 1 do
        if TUnusedItem(Items[I]).Kind = 'unit' then
          Units_.Add(Items[I]);
      if Allowed('quickfix') then
        for I := 0 to Items.Count - 1 do
        begin
          It := TUnusedItem(Items[I]);
          if not Near(It.Tok) then
            Continue;
          if It.Kind = 'unit' then
          begin
            Drop := TPtrMap.Create;
            Drop.Put(It.Tok, It.Tok);
            Out_.Add(Action(Format('Remove unused unit ''%s''', [It.Tok.Text]), 'quickfix', UsesEdit(Res, Lines, Drop),
                It.Tok));
            Drop.Free;
          end
          else
          begin
            E := DeclEdit(Res, Lines, It.Tok);
            if E <> nil then
            begin
              if It.Kind = 'var' then
                What := 'variable'
              else if It.Kind = 'const' then
                What := 'constant'
              else
                What := It.Kind;
              Out_.Add(Action(Format('Remove unused %s ''%s''', [What, It.Sym.Name]), 'quickfix',
                  TJSONArray.Create([E]), It.Tok));
            end;
          end;
        end;
      if (Units_.Count > 0) and Allowed('source.organizeImports') then
      begin
        Drop := TPtrMap.Create;
        for I := 0 to Units_.Count - 1 do
          Drop.Put(TUnusedItem(Units_[I]).Tok, TObject(Units_[I]));
        Out_.Add(Action('Remove unused units', 'source.organizeImports', UsesEdit(Res, Lines, Drop)));
        Drop.Free;
      end;
    finally
      Units_.Free;
      Items.Free;
    end;
  end;
  if Allowed('quickfix') then
  begin
    Blind := (B.MissingUnits <> nil) or (Prov.Errors.Count > 0) or Included;
    if not Blind then
      for Tok in B.Unresolved do
      begin
        if not Near(Tok) then
          Continue;
        Sc := ScopeAt(Bound, TokenRange(Tok, Lines).S);
        Names := TStrMap.Create;
        try
          while Sc <> nil do
          begin
            Tables := nil;
            for I := 0 to High(Sc.Units) do
            begin
              SetLength(Tables, Length(Tables) + 1);
              Tables[High(Tables)] := Sc.Units[I].Exports_;
            end;
            SetLength(Tables, Length(Tables) + 1);
            Tables[High(Tables)] := Sc.Table;
            for J := 0 to High(Tables) do
              for I := 0 to Tables[J].Count - 1 do
                if not Names.Has(Tables[J].KeyAt(I)) then
                  Names.Put(Tables[J].KeyAt(I), Tables[J].At(I));
            Sc := Sc.Parent;
          end;
          SetLength(Keys, Names.Count);
          for I := 0 to Names.Count - 1 do
            Keys[I] := Names.KeyAt(I);
          Close := GetCloseMatches(LowerText(Tok.Text), Keys, 3, 0.7);
          for Kind in Close do
            Out_.Add(Action(Format('Change to ''%s''', [TSym(Names.Get(Kind)).Name]), 'quickfix',
                TJSONArray.Create([TJSONObject.Create(['range', RangeJSON(TokenRange(Tok, Lines)), 'newText',
                TSym(Names.Get(Kind)).Name])]), Tok));
        finally
          Names.Free;
        end;
      end;
    for I := 0 to B.Decls.Count - 1 do
    begin
      Sym := TSym(B.Decls.At(I));
      if (Sym.Kind = skRoutine) and (Sym.Tok <> nil) and (Pointer(Sym.Tok) = B.Decls.KeyAt(I)) and not Sym.Lib
          and not Sym.HasBody and (Sym.Node <> nil) and (Sym.Tok.Via = nil) and not RoutineHasNoBodyByDesign(Sym.Node)
          and Near(Sym.Tok) then
      begin
        E := ImplementationStub(Res, Lines, Sym, Eol);
        if E <> nil then
        begin
          if Sym.Owner <> nil then
            What := Sym.Owner.Name + '.' + Sym.Name
          else
            What := Sym.Name;
          Out_.Add(Action(Format('Add implementation of ''%s''', [What]), 'quickfix', TJSONArray.Create([E]), Sym.Tok));
        end;
      end;
    end;
  end;
  Result := Out_;
end;

function TServer.Semantic(P: TJSONObject; Ranged: Boolean): TJSONData;
var
  Doc: TDoc;
  Prov: TProvider;
  Bound: TBound;
  First, Last: Integer;
  HasLast: Boolean;
  R, E: TJSONObject;
begin
  Doc := DocOf(P);
  Prov := ProviderFor(Doc);
  Bound := BindDoc(Doc, Prov);
  LogProv(Prov);
  First := 0;
  Last := 0;
  HasLast := False;
  if Ranged then
  begin
    R := JObj(P, 'range');
    First := JInt(JObj(R, 'start'), 'line', 0);
    E := JObj(R, 'end');
    if JHas(E, 'line') then
    begin
      HasLast := True;
      Last := JInt(E, 'line');
    end;
  end;
  Result := TJSONObject.Create(['data',
      SemanticData(Bound.Res, Bound.Binder, Bound.Lines, First, HasLast, Last)]);
end;

initialization
  DefaultSystemCodePage := CP_UTF8;
  DefaultFileSystemCodePage := CP_UTF8;
  DefaultRTLFileSystemCodePage := CP_UTF8;
end.
