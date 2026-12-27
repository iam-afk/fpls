unit fplspdoc;
{$mode objfpc}
{$H+}

interface

uses
  Classes, SysUtils, fpjson, fplex, fpparse, fpsema, fpmaps, fplspbase;

const
  CallStop: array [0..14] of string = ('begin', 'end', 'then', 'do', 'else', 'of', 'repeat', 'until', 'var', 'const',
      'type', 'procedure', 'function', 'implementation', 'interface');

type
  TSpan = record
    A, B: Integer;
  end;
  TSpans = array of TSpan;

const
  PasKeywords: array [0..48] of string = ('and', 'array', 'asm', 'begin', 'case', 'const', 'constructor', 'destructor',
      'div', 'do', 'downto', 'else', 'end', 'file', 'for', 'function', 'goto', 'if', 'implementation', 'in',
      'inherited', 'inline', 'interface', 'label', 'mod', 'nil', 'not', 'object', 'of', 'or', 'packed', 'procedure',
      'program', 'record', 'repeat', 'set', 'shl', 'shr', 'string', 'then', 'to', 'type', 'unit', 'until', 'uses',
      'var', 'while', 'with', 'xor');
  CkMethod = 2;
  CkFunction = 3;
  CkConstructor = 4;
  CkField = 5;
  CkVariable = 6;
  CkClass = 7;
  CkModule = 9;
  CkKeyword = 14;
  CkConstant = 21;
  CkEnumMember = 20;
  CkStruct = 22;
  CkReference = 18;
  NoNameAfter: array [0..6] of string = ('procedure', 'function', 'constructor', 'destructor', 'program', 'unit',
      'label');

const
  Tight: array [0..11, 0..1] of string = ((' ,', ','), (' ;', ';'), (' :', ':'), ('( ', '('), (' )', ')'), ('[ ', '['),
      (' ]', ']'), (' ..', '..'), ('.. ', '..'), ('^ ', '^'), (' .', '.'), ('. ', '.'));
  Ellipsis = #$E2#$80#$A6;

type
  TSel = record
    A, B: TLspPos;
  end;
  TSels = array of TSel;

const
  TypeStarters: array [0..5] of string = ('array', 'record', 'set', 'file', 'string', 'packed');

const
  SemTypes: array [0..11] of string = ('namespace', 'type', 'enumMember', 'function', 'parameter', 'variable',
      'property', 'label', 'comment', 'macro', 'keyword', 'method');
  SemMods: array [0..2] of string = ('declaration', 'readonly', 'defaultLibrary');
  StComment = 8;
  StMacro = 9;
  StKeyword = 10;
  StMethod = 11;

type
  TSemItem = record
    Line, Start, Len, Typ, Mods: Integer;
  end;
  TSemItems = array of TSemItem;

const
  OkModule = 2;
  OkNamespace = 3;
  OkClass = 5;
  OkMethod = 6;
  OkField = 8;
  OkConstructor = 9;
  OkEnum = 10;
  OkFunction = 12;
  OkVariable = 13;
  OkConstant = 14;
  OkArray = 18;
  OkEnumMember = 22;
  OkStruct = 23;
  OkProperty = 7;
  OkInterface = 11;
  OkTypeParameter = 26;

type
  TOutline = record
    Lines: TStringArray;
    Fpc: Boolean;
  end;

function IdentAt(const Sig: TTokens; const Lines: TStringArray; Line, Character: Integer): TToken;

function TokenUnder(const Sig: TTokens; const Lines: TStringArray; Line, Character: Integer): TToken;

function TokensBefore(const Sig: TTokens; const Lines: TStringArray; const Here: TLspPos): TTokens;

function CallContext(const Sig: TTokens; const Lines: TStringArray; Line, Character: Integer; out Tok: TToken;
    out Commas: Integer): Boolean;

function IsSpaceOrBracket(C: Char): Boolean;

function SignatureParams(const Lab: string): TSpans;

function FirstToken(Node: TNode): TToken;

function LastToken(Node: TNode): TToken;

function ToksOf(X: TObject): TTokens;

function ToksOfKids(const Kids: TKids; From, Upto: Integer): TTokens;

function SignatureToks(R: TNode): TTokens;

function Compact(const Toks: TTokens; Limit: Integer = 80): string;

function KindOfObj(X: TObject): TNodeKind;

function KeywordOf(Node: TNode): string;

function RoutineHead(R: TNode): string;

function CompletionKind(Sym: TSym): Integer;

function SigText(const Sig: string): string;

function CompletionDetail(Sym: TSym): string;

function MemberChain(const Before: TTokens; out Chain: TChain): Boolean;

function NodeSpan(Node: TNode; const Lines: TStringArray; out Sp: TSel): Boolean;

function SelLess(const X, Y: TSel): Boolean;

function SameSel(const X, Y: TSel): Boolean;

function SelectionChain(Res: TParseResult; const Lines: TStringArray; Line, Character: Integer): TSels;

function SelectionRange(Res: TParseResult; const Lines: TStringArray; Line, Character: Integer): TJSONObject;

function IsSubsequence(const Needle, Hay: string): Boolean;

function WholeLines(const Lines: TStringArray; const S, E: TLspPos): TLspRange;

function NamesEdit(const Lines: TStringArray; const NameToks, Keep: TTokens): TJSONObject;

function TokenAncestors(Tree: TNode; Tok: TToken): TNodes;

function InTypePosition(Prev: TToken; const Ancestors: TNodes): Boolean;

function SemClass(Sym: TSym; IsDecl: Boolean; out Typ, Mods: Integer): Boolean;

function SemLess(const A, B: TSemItem): Boolean;

procedure SortSem(var A: TSemItems; Lo, Hi: Integer);

function RStripSpace(const S: string): string;

function LStripSpace(const S: string): string;

function SemanticData(Res: TParseResult; Binder: TBinder; const Lines: TStringArray; First: Integer; HasLast: Boolean;
    Last: Integer): TJSONArray;

function ExtentOf(const Toks: TTokens; const Lines: TStringArray): TLspRange;

function OutlineSym(NameTok: TToken; Kind: Integer; const Detail: string; const Extent: TLspRange;
    const Lines: TStringArray; Children: TJSONArray = nil; const Name: string = ''): TJSONObject;

function DeclNames(const Kids: TKids; From, Upto: Integer): TTokens;

function DeclNamesOf(N: TNode): TTokens;

function MethodSymKind(R: TNode): Integer;

procedure AddAll(Dst, Src: TJSONArray);

function OutlineFields(FL: TNode; const O: TOutline): TJSONArray;

function HeritageOf(N: TNode): TNode;

function FpcTypeSymbol(D: TNode; const O: TOutline): TJSONArray;

function TypeSymbol(D: TNode; const O: TOutline): TJSONArray;

function RoutineSymbol(R: TNode; const O: TOutline): TJSONArray;

function OutlineItems(const Kids: TKids; const O: TOutline): TJSONArray;

function ParsedSymbols(Res: TParseResult; const Lines: TStringArray): TJSONArray;

function DocumentSymbols(const Text: string; Default: TDialect = dlTP7): TJSONArray;

function FlattenSymbols(Symbols: TJSONArray; const Uri: string; const Container: string = ''): TJSONArray;

implementation

uses
  fpenc, fpfmt;

function IdentAt(const Sig: TTokens; const Lines: TStringArray; Line, Character: Integer): TToken;
var
  Tok: TToken;
  R: TLspRange;
begin
  for Tok in Sig do
  begin
    if not (Tok.Kind in [tkIdent, tkInt]) or (Tok.Line - 1 <> Line) then
      Continue;
    R := TokenRange(Tok, Lines);
    if (R.S.Ch <= Character) and (Character <= R.E.Ch) then
      Exit(Tok);
  end;
  Result := nil;
end;

function TokenUnder(const Sig: TTokens; const Lines: TStringArray; Line, Character: Integer): TToken;
var
  Tok: TToken;
  R: TLspRange;
begin
  for Tok in Sig do
  begin
    if Tok.Line - 1 <> Line then
      Continue;
    R := TokenRange(Tok, Lines);
    if (R.S.Ch <= Character) and (Character < R.E.Ch) and (R.E.Line = Line) then
      Exit(Tok);
  end;
  Result := nil;
end;

function TokensBefore(const Sig: TTokens; const Lines: TStringArray; const Here: TLspPos): TTokens;
var
  Tok: TToken;
  N: Integer;
begin
  Result := nil;
  N := 0;
  for Tok in Sig do
    if PosLess(TokenRange(Tok, Lines).S, Here) then
      Inc(N)
    else
      Break;
  Result := Copy(Sig, 0, N);
end;

function CallContext(const Sig: TTokens; const Lines: TStringArray; Line, Character: Integer; out Tok: TToken;
    out Commas: Integer): Boolean;
var
  Before: TTokens;
  Depth, I: Integer;
  T: TToken;
  Text: string;
begin
  Tok := nil;
  Commas := 0;
  Result := False;
  Before := TokensBefore(Sig, Lines, MkPos(Line, Character));
  Depth := 0;
  for I := High(Before) downto 0 do
  begin
    T := Before[I];
    Text := T.Text;
    if T.Kind in [tkString, tkComment] then
      Continue;
    if (Text = ')') or (Text = ']') then
      Inc(Depth)
    else if (Text = '(') or (Text = '[') then
    begin
      if Depth > 0 then
        Dec(Depth)
      else if Text = '(' then
      begin
        if (I > 0) and (Before[I - 1].Kind = tkIdent) then
        begin
          Tok := Before[I - 1];
          Exit(True);
        end;
        Commas := 0;
      end
      else
        Commas := 0;
    end
    else if Depth = 0 then
    begin
      if Text = ',' then
        Inc(Commas)
      else if (Text = ';') or ((T.Kind <> tkIdent) and InList(LowerText(Text), CallStop)) then
        Exit(False);
    end;
  end;
end;

function IsSpaceOrBracket(C: Char): Boolean;
begin
  Result := C in [' ', '[', ']'];
end;

function SignatureParams(const Lab: string): TSpans;
type
  TSeg = record
    A, B: Integer;
  end;
var
  O, Depth, EndAt, I, Start, A, B, Kw, Colon, J, K, First: Integer;
  Len: SizeInt;
  Segs: array of TSeg;
  Seg: TSeg;
  Ch: Char;
  Text, Names, Word: string;
  Found: TSpans;
begin
  Result := nil;
  O := Pos('(', Lab);
  if O = 0 then
    Exit;
  O := O - 1;
  Depth := 0;
  EndAt := Length(Lab);
  for I := O to Length(Lab) - 1 do
    if Lab[I + 1] = '(' then
      Inc(Depth)
    else if Lab[I + 1] = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        EndAt := I;
        Break;
      end;
    end;
  Segs := nil;
  Start := O + 1;
  Depth := 0;
  for I := O + 1 to EndAt do
  begin
    if I < EndAt then
      Ch := Lab[I + 1]
    else
      Ch := ';';
    if Ch = '(' then
      Inc(Depth)
    else if Ch = ')' then
      Dec(Depth)
    else if (Ch = ';') and (Depth <= 0) then
    begin
      SetLength(Segs, Length(Segs) + 1);
      Segs[High(Segs)].A := Start;
      Segs[High(Segs)].B := I;
      Start := I + 1;
    end;
  end;
  for Seg in Segs do
  begin
    A := Seg.A;
    B := Seg.B;
    while (A < B) and IsSpaceOrBracket(Lab[A + 1]) do
      Inc(A);
    while (B > A) and IsSpaceOrBracket(Lab[B]) do
      Dec(B);
    if B <= A then
      Continue;
    Text := Copy(Lab, A + 1, B - A);
    Kw := 0;
    Word := LowerText(Copy(Text, 1, 5));
    if (Copy(Word, 1, 3) = 'var') and (Length(Text) > 3) and (SpaceLen(Text, 4) > 0) then
      Kw := 3
    else if (Word = 'const') and (Length(Text) > 5) and (SpaceLen(Text, 6) > 0) then
      Kw := 5;
    if Kw > 0 then
      while (Kw < Length(Text)) and (SpaceLen(Text, Kw + 1) > 0) do
        Inc(Kw, SpaceLen(Text, Kw + 1));
    Colon := Pos(':', Text) - 1;
    if Colon >= 0 then
      Names := Copy(Text, Kw + 1, Colon - Kw)
    else
      Names := Copy(Text, Kw + 1, MaxInt);
    Found := nil;
    J := 1;
    while J <= Length(Names) do
    begin
      if Names[J] in ['A'..'Z', 'a'..'z', '_'] then
      begin
        First := J;
        K := J + 1;
        while IsWordAt(Names, K, Len) do
          Inc(K, Len);
        SetLength(Found, Length(Found) + 1);
        Found[High(Found)].A := A + Kw + First - 1;
        Found[High(Found)].B := A + Kw + K - 1;
        J := K;
      end
      else
        Inc(J);
    end;
    if Found <> nil then
    begin
      Found[0].A := A;
      if (Colon >= 0) and (Pos('[', Text) = 0) then
        Found[High(Found)].B := B;
      for I := 0 to High(Found) do
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Found[I];
      end;
    end;
  end;
end;

function FirstToken(Node: TNode): TToken;
var
  K: TObject;
begin
  for K in Node.Kids do
  begin
    if K is TToken then
      Exit(TToken(K));
    Result := FirstToken(TNode(K));
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

function LastToken(Node: TNode): TToken;
var
  I: Integer;
begin
  for I := High(Node.Kids) downto 0 do
  begin
    if Node.Kids[I] is TToken then
      Exit(TToken(Node.Kids[I]));
    Result := LastToken(TNode(Node.Kids[I]));
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

function ToksOf(X: TObject): TTokens;
begin
  if X is TToken then
    Result := [TToken(X)]
  else if X is TNode then
    Result := TNode(X).Tokens
  else
    Result := nil;
end;

function ToksOfKids(const Kids: TKids; From, Upto: Integer): TTokens;
var
  I: Integer;
begin
  Result := nil;
  if From < 0 then
    From := 0;
  for I := From to Upto - 1 do
    if I <= High(Kids) then
      Result := Concat(Result, ToksOf(Kids[I]));
end;

function SignatureToks(R: TNode): TTokens;
var
  Owner, Decl: TNode;
  Start, EndAt, I: Integer;
begin
  RoutineNames(R, Owner, Decl);
  if Owner <> nil then
    Start := 4
  else
    Start := 2;
  if Decl <> nil then
    for I := 0 to High(R.Kids) do
      if R.Kids[I] = TObject(Decl) then
        Start := I + 1;
  EndAt := Length(R.Kids);
  for I := Start to High(R.Kids) do
    if IsTok(R.Kids[I], ';') then
    begin
      EndAt := I;
      Break;
    end;
  Result := ToksOfKids(R.Kids, Start, EndAt);
end;

function SourceSpelling(T: TToken; const Lines: TStringArray): string;
begin
  if (Lines <> nil) and (T.Kind = tkIdent) then
  begin
    Result := Copy(LineAt(Lines, T.Line - 1), T.Col, Length(T.Text));
    if SameText(Result, T.Text) then
      Exit;
  end;
  Result := T.Text;
end;

function CompactTokens(const Lines: TStringArray; const Toks: TTokens; Limit: Integer = 80): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Toks) do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + SourceSpelling(Toks[I], Lines);
  end;
  for I := 0 to High(Tight) do
    Result := StringReplace(Result, Tight[I, 0], Tight[I, 1], [rfReplaceAll]);
  if Utf8Length(Result, 1, Length(Result)) > Limit then
    Result := CharCopy(Result, Limit - 1) + Ellipsis;
end;

function Compact(const Toks: TTokens; Limit: Integer): string;
begin
  Result := CompactTokens(nil, Toks, Limit);
end;

function KindOfObj(X: TObject): TNodeKind;
begin
  if X is TNode then
    Result := TNode(X).Kind
  else
    Result := nkError;
end;

function KeywordOf(Node: TNode): string;
var
  I: Integer;
begin
  if (Node <> nil) and (Node.Kids <> nil) and (Node.Kids[0] is TToken) then
    Result := LowerText(TToken(Node.Kids[0]).Text)
  else
    Result := '';
  if (Result = 'class') or (Result = 'generic') then
    for I := 1 to High(Node.Kids) do
      if Node.Kids[I] is TToken then
        Result := LowerText(TToken(Node.Kids[I]).Text)
      else
        Break;
end;

function RoutineHead(R: TNode): string;
var
  K: TObject;
begin
  Result := '';
  for K in R.Kids do
    if K is TToken then
    begin
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + LowerText(TToken(K).Text);
    end
    else
      Break;
end;

function CompletionKind(Sym: TSym): Integer;
var
  Inner: TObject;
  Kw: string;
begin
  case Sym.Kind of
    skRoutine, skBuiltin: begin
      if Sym.MethodKind <> '' then
      begin
        if (Sym.MethodKind = 'constructor') or (Sym.MethodKind = 'destructor') then
          Exit(CkConstructor);
        Exit(CkMethod);
      end;
      if Sym.Owner <> nil then
      begin
        Kw := '';
        if (Sym.Node <> nil) and (Sym.Node.Kids <> nil) then
          Kw := LowerText(KT(Sym.Node.Kids[0]).Text);
        if (Kw = 'constructor') or (Kw = 'destructor') then
          Exit(CkConstructor);
        Exit(CkMethod);
      end;
      Result := CkFunction;
    end;
    skType: begin
      Inner := Sym.TNode;
      while IsKind(Inner, nkPackedType) and (Length(TNode(Inner).Kids) > 1) do
        Inner := TNode(Inner).Kids[1];
      if IsKind(Inner, nkObjectType) then
        Result := CkClass
      else
        Result := CkStruct;
    end;
    skVar, skParam: Result := CkVariable;
    skConst: Result := CkConstant;
    skEnum: Result := CkEnumMember;
    skField: Result := CkField;
    skUnit: Result := CkModule;
    else Result := CkVariable;
  end;
end;

function SigText(const Sig: string): string;
begin
  if Copy(Sig, 1, 1) = '(' then
    Result := Sig
  else if Sig <> '' then
    Result := ' ' + Sig
  else
    Result := '';
end;

function CompletionDetail(Sym: TSym): string;
begin
  if (Sym.Kind = skRoutine) and (Sym.Node <> nil) and (Sym.Node.Kids <> nil) then
    Exit(SigText(StringReplace(Compact(SignatureToks(Sym.Node), 120), ' :', ':', [rfReplaceAll])));
  if Sym.Lib and (Sym.Home <> '') then
    Exit('unit ' + Sym.Home);
  if Sym.Kind = skUnit then
    Result := 'unit'
  else if Sym.Kind = skBuiltin then
    Result := 'System'
  else
    Result := '';
end;

function MemberChain(const Before: TTokens; out Chain: TChain): Boolean;
var
  I, J, Depth, Commas: Integer;
  T: TToken;
  X, Close: string;
  Rev: TChain;

procedure Add(K: TChainKind; const Text: string; N: Integer);
begin
  SetLength(Rev, Length(Rev) + 1);
  Rev[High(Rev)].Kind := K;
  Rev[High(Rev)].Text := Text;
  Rev[High(Rev)].N := N;
end;
begin
  Chain := nil;
  Rev := nil;
  Result := False;
  I := High(Before);
  while I >= 0 do
  begin
    T := Before[I];
    if T.Text = '^' then
    begin
      Add(ckDeref, '', 0);
      Dec(I);
    end
    else if (T.Text = ')') or (T.Text = ']') then
    begin
      Close := T.Text;
      Depth := 0;
      Commas := 0;
      J := I;
      while J >= 0 do
      begin
        X := Before[J].Text;
        if (X = ')') or (X = ']') then
          Inc(Depth)
        else if (X = '(') or (X = '[') then
        begin
          Dec(Depth);
          if Depth = 0 then
            Break;
        end
        else if (X = ',') and (Depth = 1) then
          Inc(Commas);
        Dec(J);
      end;
      if J < 0 then
        Exit(False);
      if Close = ']' then
        Add(ckIndex, '', Commas + 1)
      else
        Add(ckCall, '', 0);
      I := J - 1;
    end
    else if T.Kind = tkIdent then
    begin
      Add(ckName, T.Text, 0);
      if (I > 0) and (Before[I - 1].Text = '.') then
      begin
        Dec(I, 2);
        Continue;
      end;
      SetLength(Chain, Length(Rev));
      for J := 0 to High(Rev) do
        Chain[J] := Rev[High(Rev) - J];
      Exit(True);
    end
    else
      Exit(False);
  end;
end;

function NodeSpan(Node: TNode; const Lines: TStringArray; out Sp: TSel): Boolean;
var
  A, B: TToken;
begin
  A := FirstToken(Node);
  B := LastToken(Node);
  Result := (A <> nil) and (B <> nil);
  if Result then
  begin
    Sp.A := TokenRange(A, Lines).S;
    Sp.B := TokenRange(B, Lines).E;
  end;
end;

function SelLess(const X, Y: TSel): Boolean;
var
  DX, DY, CX, CY: Integer;
begin
  DX := X.B.Line - X.A.Line;
  DY := Y.B.Line - Y.A.Line;
  if DX <> DY then
    Exit(DX < DY);
  if X.A.Line = X.B.Line then
    CX := X.B.Ch - X.A.Ch
  else
    CX := 0;
  if Y.A.Line = Y.B.Line then
    CY := Y.B.Ch - Y.A.Ch
  else
    CY := 0;
  Result := CX < CY;
end;

function SameSel(const X, Y: TSel): Boolean;
begin
  Result := (X.A.Line = Y.A.Line) and (X.A.Ch = Y.A.Ch) and (X.B.Line = Y.B.Line) and (X.B.Ch = Y.B.Ch);
end;

function SelectionChain(Res: TParseResult; const Lines: TStringArray; Line, Character: Integer): TSels;
var
  Here: TLspPos;
  Spans: TSels;
  Node, Nxt: TNode;
  Sp, KS, NS: TSel;
  K: TObject;
  R: TLspRange;
  I, J: Integer;
  X: TSel;
  HasLast: Boolean;
  Last: TSel;

procedure AddSpan(const S: TSel);
begin
  SetLength(Spans, Length(Spans) + 1);
  Spans[High(Spans)] := S;
end;
begin
  Here := MkPos(Line, Character);
  Spans := nil;
  Node := Res.Tree;
  while Node <> nil do
  begin
    if NodeSpan(Node, Lines, Sp) and PosLE(Sp.A, Here) and PosLE(Here, Sp.B) then
      AddSpan(Sp);
    Nxt := nil;
    for K in Node.Kids do
      if K is TToken then
      begin
        R := TokenRange(TToken(K), Lines);
        if PosLE(R.S, Here) and PosLE(Here, R.E) and (TToken(K).Kind <> tkEOF) then
        begin
          X.A := R.S;
          X.B := R.E;
          AddSpan(X);
        end;
      end
      else if NodeSpan(TNode(K), Lines, KS) and PosLE(KS.A, Here) and PosLE(Here, KS.B) then
      begin
        if Nxt = nil then
          Nxt := TNode(K)
        else
        begin
          NodeSpan(Nxt, Lines, NS);
          if PosLE(NS.A, KS.A) then
            Nxt := TNode(K);
        end;
      end;
    Node := Nxt;
  end;
  for I := 1 to High(Spans) do
  begin
    X := Spans[I];
    J := I - 1;
    while (J >= 0) and SelLess(X, Spans[J]) do
    begin
      Spans[J + 1] := Spans[J];
      Dec(J);
    end;
    Spans[J + 1] := X;
  end;
  Result := nil;
  HasLast := False;
  Last.A := MkPos(0, 0);
  Last.B := MkPos(0, 0);
  for X in Spans do
    if (not HasLast or not SameSel(X, Last)) and (not HasLast or (PosLE(X.A, Last.A) and PosLE(Last.B, X.B))) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := X;
      Last := X;
      HasLast := True;
    end;
end;

function SelectionRange(Res: TParseResult; const Lines: TStringArray; Line, Character: Integer): TJSONObject;
var
  Chain: TSels;
  I: Integer;
  R: TJSONObject;
begin
  Chain := SelectionChain(Res, Lines, Line, Character);
  if Chain = nil then
  begin
    SetLength(Chain, 1);
    Chain[0].A := MkPos(Line, Character);
    Chain[0].B := MkPos(Line, Character);
  end;
  Result := nil;
  for I := High(Chain) downto 0 do
  begin
    R := TJSONObject.Create(['range', RangeJSON(MkRange(Chain[I].A, Chain[I].B))]);
    if Result <> nil then
      R.Add('parent', Result);
    Result := R;
  end;
end;

function IsSubsequence(const Needle, Hay: string): Boolean;
var
  I, J, LN, LH: SizeInt;
  C: LongWord;
begin
  J := 1;
  I := 1;
  while I <= Length(Needle) do
  begin
    C := DecodeUtf8(Needle, I, LN);
    while (J <= Length(Hay)) and (DecodeUtf8(Hay, J, LH) <> C) do
      Inc(J, LH);
    if J > Length(Hay) then
      Exit(False);
    DecodeUtf8(Hay, J, LH);
    Inc(J, LH);
    Inc(I, LN);
  end;
  Result := True;
end;

function WholeLines(const Lines: TStringArray; const S, E: TLspPos): TLspRange;
begin
  if (S.Line < Length(Lines)) and (E.Line < Length(Lines)) and (StripSpace(CharsBefore(Lines[S.Line], S.Ch)) = '')
      and (StripSpace(CharsFrom(Lines[E.Line], E.Ch)) = '') then
    Result := MkRange(MkPos(S.Line, 0), MkPos(E.Line + 1, 0))
  else
    Result := MkRange(S, E);
end;

function NamesEdit(const Lines: TStringArray; const NameToks, Keep: TTokens): TJSONObject;
var
  Text: string;
  I: Integer;
begin
  Text := '';
  for I := 0 to High(Keep) do
  begin
    if I > 0 then
      Text := Text + ', ';
    Text := Text + Keep[I].Text;
  end;
  Result := TJSONObject.Create(['range',
      RangeJSON(MkRange(TokenRange(NameToks[0], Lines).S, TokenRange(NameToks[High(NameToks)], Lines).E)), 'newText',
      Text]);
end;

function TokenAncestors(Tree: TNode; Tok: TToken): TNodes;
var
  Path: TNodes;
  Node, Nxt: TNode;
  K: TObject;
  A, B: TToken;
  I: Integer;
begin
  Path := nil;
  Result := nil;
  Node := Tree;
  while Node <> nil do
  begin
    SetLength(Path, Length(Path) + 1);
    Path[High(Path)] := Node;
    Nxt := nil;
    for K in Node.Kids do
    begin
      if K = Tok then
      begin
        SetLength(Result, Length(Path));
        for I := 0 to High(Path) do
          Result[I] := Path[High(Path) - I];
        Exit;
      end;
      if K is TNode then
      begin
        A := FirstToken(TNode(K));
        B := LastToken(TNode(K));
        if (A <> nil) and (B <> nil) and (A.Idx <= Tok.Idx) and (Tok.Idx <= B.Idx) then
        begin
          Nxt := TNode(K);
          Break;
        end;
      end;
    end;
    Node := Nxt;
  end;
end;

function InTypePosition(Prev: TToken; const Ancestors: TNodes): Boolean;
var
  Parent: TNode;
  Text: string;
begin
  if (Prev = nil) or (Ancestors = nil) then
    Exit(False);
  Parent := Ancestors[0];
  Text := LowerText(Prev.Text);
  if Text = ':' then
    Exit(Parent.Kind in [nkVarDecl, nkFieldDecl, nkParamGroup, nkConstDecl, nkRoutine]);
  if Text = '=' then
    Exit(Parent.Kind = nkTypeDecl);
  if Text = 'of' then
    Exit(Parent.Kind in [nkArrayType, nkSetType, nkFileType]);
  if Text = '^' then
    Exit(Parent.Kind = nkPointerType);
  Result := (Text = 'packed') and (Parent.Kind = nkPackedType);
end;

function SemClass(Sym: TSym; IsDecl: Boolean; out Typ, Mods: Integer): Boolean;
begin
  Result := True;
  case Sym.Kind of
    skUnit: Typ := 0;
    skType: Typ := 1;
    skEnum: Typ := 2;
    skRoutine, skBuiltin: Typ := 3;
    skParam: Typ := 4;
    skVar, skConst: Typ := 5;
    skField: Typ := 6;
    skLabel: Typ := 7;
    else Exit(False);
  end;
  if (Sym.Kind = skRoutine) and ((Sym.Owner <> nil) or (Sym.MethodKind <> '')) then
    Typ := StMethod;
  Mods := 0;
  if IsDecl then
    Mods := Mods or 1;
  if Sym.Kind in [skConst, skEnum] then
    Mods := Mods or 2;
  if Sym.Lib then
    Mods := Mods or 4;
end;

function SemLess(const A, B: TSemItem): Boolean;
begin
  if A.Line <> B.Line then
    Exit(A.Line < B.Line);
  if A.Start <> B.Start then
    Exit(A.Start < B.Start);
  if A.Len <> B.Len then
    Exit(A.Len < B.Len);
  if A.Typ <> B.Typ then
    Exit(A.Typ < B.Typ);
  Result := A.Mods < B.Mods;
end;

procedure SortSem(var A: TSemItems; Lo, Hi: Integer);
var
  I, J: Integer;
  P, T: TSemItem;
begin
  while Lo < Hi do
  begin
    P := A[(Lo + Hi) div 2];
    I := Lo;
    J := Hi;
    repeat
      while SemLess(A[I], P) do
        Inc(I);
      while SemLess(P, A[J]) do
        Dec(J);
      if I <= J then
      begin
        T := A[I];
        A[I] := A[J];
        A[J] := T;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    if J - Lo < Hi - I then
    begin
      SortSem(A, Lo, J);
      Lo := I;
    end
    else
    begin
      SortSem(A, I, Hi);
      Hi := J;
    end;
  end;
end;

function RStripSpace(const S: string): string;
var
  I, Len, Stop: SizeInt;
begin
  I := 1;
  Stop := 0;
  while I <= Length(S) do
  begin
    Len := SpaceLen(S, I);
    if Len = 0 then
    begin
      Inc(I);
      while (I <= Length(S)) and (Ord(S[I]) and $C0 = $80) do
        Inc(I);
      Stop := I - 1;
    end
    else
      Inc(I, Len);
  end;
  Result := Copy(S, 1, Stop);
end;

function LStripSpace(const S: string): string;
var
  I, Len: SizeInt;
begin
  I := 1;
  while I <= Length(S) do
  begin
    Len := SpaceLen(S, I);
    if Len = 0 then
      Break;
    Inc(I, Len);
  end;
  Result := Copy(S, I, MaxInt);
end;

function SemanticData(Res: TParseResult; Binder: TBinder; const Lines: TStringArray; First: Integer; HasLast: Boolean;
    Last: Integer): TJSONArray;
var
  Items: TSemItems;
  N: Integer;

procedure Add(Line, Col: Integer; const Text: string; Typ, Mods: Integer);
var
  It: TSemItem;
begin
  if (Line < First) or (HasLast and (Line > Last)) or (Line >= Length(Lines)) then
    Exit;
  It.Line := Line;
  It.Start := UnitsOf(Lines[Line], Col);
  It.Len := Units(RStripSpace(Text));
  It.Typ := Typ;
  It.Mods := Mods;
  if N = Length(Items) then
    SetLength(Items, 2 * N + 64);
  Items[N] := It;
  Inc(N);
end;

procedure Pieces(Tok: TToken; Typ: Integer);
var
  Parts: TStringArray;
  I: Integer;
begin
  Parts := SplitLines(Tok.Text);
  for I := 0 to High(Parts) do
    if StripSpace(Parts[I]) <> '' then
      if I = 0 then
        Add(Tok.Line - 1, Tok.Col - 1, Parts[I], Typ, 0)
      else
        Add(Tok.Line - 1 + I, 0, Parts[I], Typ, 0);
end;
var
  Tok, T: TToken;
  Node: TNode;
  K: TObject;
  Sym: TSym;
  Typ, Mods, PL, PC, EL, EC: Integer;
  It: TSemItem;
  HasPend: Boolean;
begin
  Items := nil;
  N := 0;
  for Tok in Res.Tokens do
    if Tok.Kind = tkDirective then
      Pieces(Tok, StMacro)
    else if not Tok.Active and not (Tok.Kind in [tkWS, tkNL, tkCtrlZ, tkEOF]) then
      Pieces(Tok, StComment);
  for Node in Res.Tree.Walk do
    if (Res.Dialect <> dlTP7) and (Node.Kind in [nkDirectives, nkSection, nkHints, nkPropSpec]) then
    begin
      for K in Node.Kids do
        if (K is TToken) and (TToken(K).Kind = tkIdent)
            and ((Node.Kind <> nkDirectives) or InList(LowerText(TToken(K).Text), FpcRoutineDirectives)
            or InList(LowerText(TToken(K).Text), ['name', 'alias', 'index']))
            and ((Node.Kind <> nkPropSpec) or (K = Node.Kids[0])) then
          Add(TToken(K).Line - 1, TToken(K).Col - 1, TToken(K).Text, StKeyword, 0);
    end
    else if Node.Kind = nkDirectives then
    begin
      for K in Node.Kids do
        if (K is TToken) and (TToken(K).Kind = tkIdent) and InList(LowerText(TToken(K).Text), RoutineDirectives) then
          Add(TToken(K).Line - 1, TToken(K).Col - 1, TToken(K).Text, StKeyword, 0);
    end
    else if (Node.Kind in [nkAbsolute, nkSection]) and (Node.Kids <> nil) and (Node.Kids[0] is TToken) then
    begin
      T := TToken(Node.Kids[0]);
      Add(T.Line - 1, T.Col - 1, T.Text, StKeyword, 0);
    end;
  for Tok in Res.DocSig do
  begin
    if Tok.Kind = tkKW then
    begin
      Add(Tok.Line - 1, Tok.Col - 1, Tok.Text, StKeyword, 0);
      Continue;
    end;
    if Tok.Kind <> tkIdent then
      Continue;
    Sym := TSym(Binder.Refs.Get(Tok));
    if Sym = nil then
      Sym := TSym(Binder.Decls.Get(Tok));
    if Sym = nil then
      Continue;
    if SemClass(Sym, Binder.Decls.Has(Tok), Typ, Mods) then
      Add(Tok.Line - 1, Tok.Col - 1, Tok.Text, Typ, Mods);
  end;
  SetLength(Items, N);
  if N > 1 then
    SortSem(Items, 0, N - 1);
  Result := TJSONArray.Create;
  PL := 0;
  PC := 0;
  EL := -1;
  EC := 0;
  HasPend := False;
  for It in Items do
  begin
    if (It.Len <= 0) or (HasPend and ((It.Line < EL) or ((It.Line = EL) and (It.Start < EC)))) then
      Continue;
    Result.Add(It.Line - PL);
    if It.Line = PL then
      Result.Add(It.Start - PC)
    else
      Result.Add(It.Start);
    Result.Add(It.Len);
    Result.Add(It.Typ);
    Result.Add(It.Mods);
    PL := It.Line;
    PC := It.Start;
    EL := It.Line;
    EC := It.Start + It.Len;
    HasPend := True;
  end;
end;

function ExtentOf(const Toks: TTokens; const Lines: TStringArray): TLspRange;
begin
  if Toks = nil then
    raise EBroken.Create('list index out of range');
  Result := MkRange(TokenRange(Toks[0], Lines).S, TokenRange(Toks[High(Toks)], Lines).E);
end;

function OutlineSym(NameTok: TToken; Kind: Integer; const Detail: string; const Extent: TLspRange;
    const Lines: TStringArray; Children: TJSONArray; const Name: string): TJSONObject;
var
  N: string;
begin
  N := Name;
  if N = '' then
    N := SourceSpelling(NameTok, Lines);
  Result := TJSONObject.Create(['name', N, 'kind', Kind, 'range', RangeJSON(Extent), 'selectionRange',
      RangeJSON(TokenRange(NameTok, Lines))]);
  if Detail <> '' then
    Result.Add('detail', Detail);
  if (Children <> nil) and (Children.Count > 0) then
    Result.Add('children', Children)
  else
    Children.Free;
end;

function DeclNames(const Kids: TKids; From, Upto: Integer): TTokens;
var
  I: Integer;
  X: TNode;
begin
  Result := nil;
  if From < 0 then
    From := 0;
  for I := From to Upto - 1 do
    if (I <= High(Kids)) and IsKind(Kids[I], nkDeclName) then
    begin
      X := TNode(Kids[I]);
      if (X.Kids <> nil) and (X.Kids[0] is TToken) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := TToken(X.Kids[0]);
      end;
    end;
end;

function DeclNamesOf(N: TNode): TTokens;
begin
  if N = nil then
    Result := nil
  else
    Result := DeclNames([N], 0, 1);
end;

function MethodSymKind(R: TNode): Integer;
var
  Kw: string;
begin
  Kw := KeywordOf(R);
  if (Kw = 'constructor') or (Kw = 'destructor') then
    Result := OkConstructor
  else
    Result := OkMethod;
end;

procedure AddAll(Dst, Src: TJSONArray);
begin
  while Src.Count > 0 do
    Dst.Add(Src.Extract(0));
  Src.Free;
end;

function OutlineFields(FL: TNode; const O: TOutline): TJSONArray;
var
  K, V: TObject;
  N: TNode;
  Owner, Decl: TNode;
  Names: TTokens;
  T: TToken;
  Colon, I: Integer;
  Detail: string;
  Kids: TKids;
begin
  Result := TJSONArray.Create;
  for K in FL.Kids do
  begin
    if not (K is TNode) then
      Continue;
    N := TNode(K);
    if N.Kind = nkRoutine then
    begin
      RoutineNames(N, Owner, Decl);
      Names := DeclNamesOf(Decl);
      if Names <> nil then
        Result.Add(OutlineSym(Names[0], MethodSymKind(N), CompactTokens(O.Lines, SignatureToks(N)),
            ExtentOf(N.Tokens, O.Lines), O.Lines));
    end
    else if N.Kind = nkFieldDecl then
    begin
      Colon := -1;
      for I := 0 to High(N.Kids) do
        if IsTok(N.Kids[I], ':') then
          Colon := I;
      if (Colon < 0) or (Colon + 1 >= Length(N.Kids)) then
        Continue;
      Detail := CompactTokens(O.Lines, ToksOf(N.Kids[Colon + 1]));
      for T in DeclNames(N.Kids, 0, Colon) do
        Result.Add(OutlineSym(T, OkField, Detail, ExtentOf(N.Tokens, O.Lines), O.Lines));
    end
    else if O.Fpc and (N.Kind = nkProperty) then
    begin
      for V in N.Kids do
        if IsKind(V, nkDeclName) and (TNode(V).Kids <> nil) and (TNode(V).Kids[0] is TToken) then
        begin
          Result.Add(OutlineSym(TToken(TNode(V).Kids[0]), OkProperty, '', ExtentOf(N.Tokens, O.Lines), O.Lines));
          Break;
        end;
    end
    else if O.Fpc and (N.Kind in [nkConstSection, nkTypeSection]) then
      AddAll(Result, OutlineItems([N], O))
    else if N.Kind = nkVariantPart then
    begin
      Kids := N.Kids;
      if (Length(Kids) > 3) and IsKind(Kids[1], nkDeclName) and IsTok(Kids[2], ':') then
        for T in DeclNames(Kids, 1, 2) do
          Result.Add(OutlineSym(T, OkField, CompactTokens(O.Lines, ToksOf(Kids[3])),
              ExtentOf(ToksOfKids(Kids, 1, 4), O.Lines), O.Lines));
      for V in Kids do
        if IsKind(V, nkVariant) and (Length(TNode(V).Kids) > 3) and (TNode(V).Kids[3] is TNode) then
          AddAll(Result, OutlineFields(TNode(TNode(V).Kids[3]), O));
    end;
  end;
end;

function HeritageOf(N: TNode): TNode;
var
  K: TObject;
begin
  Result := nil;
  if N <> nil then
    for K in N.Kids do
      if IsKind(K, nkHeritage) then
        Exit(TNode(K));
end;

function FpcTypeSymbol(D: TNode; const O: TOutline): TJSONArray;
var
  K: TObject;
  NameTok: TToken;
  Ty, FL: TNode;
  Detail: string;
  Kind: Integer;
  Fields: TJSONArray;
begin
  Result := TJSONArray.Create;
  NameTok := nil;
  Ty := nil;
  for K in D.Kids do
    if IsKind(K, nkDeclName) and (NameTok = nil) and (TNode(K).Kids <> nil) and (TNode(K).Kids[0] is TToken) then
      NameTok := TToken(TNode(K).Kids[0])
    else if (NameTok <> nil) and (K is TNode) and not (TNode(K).Kind in [nkGenericParams, nkHints]) and (Ty = nil) then
      Ty := TNode(K);
  if (NameTok = nil) or (Ty = nil) then
    Exit;
  while (Ty.Kind = nkPackedType) and (Length(Ty.Kids) > 1) and (Ty.Kids[1] is TNode) do
    Ty := TNode(Ty.Kids[1]);
  if not (Ty.Kind in [nkClassType, nkHelperType, nkRecordType, nkObjectType]) then
    Exit(nil);
  FL := FieldListOf(Ty);
  Detail := '';
  for K in Ty.Kids do
    if IsKind(K, nkFieldList) then
      Break
    else if K is TToken then
      Detail := Detail + ' ' + LowerText(TToken(K).Text)
    else if IsKind(K, nkHeritage) then
      Detail := Detail + CompactTokens(O.Lines, TNode(K).Tokens)
    else
      Detail := Detail + ' ' + CompactTokens(O.Lines, TNode(K).Tokens);
  Detail := StripSpace(Detail);
  if (Ty.Kind = nkClassType) and IsTok(Ty.Kids[0], 'interface') then
    Kind := OkInterface
  else if Ty.Kind = nkRecordType then
    Kind := OkStruct
  else
    Kind := OkClass;
  if FL <> nil then
    Fields := OutlineFields(FL, O)
  else
    Fields := nil;
  Result.Add(OutlineSym(NameTok, Kind, Detail, ExtentOf(D.Tokens, O.Lines), O.Lines, Fields));
end;

function TypeSymbol(D: TNode; const O: TOutline): TJSONArray;
var
  Names: TTokens;
  Ty, FL, Her: TNode;
  Detail: string;
  Kind: Integer;
  Members, Fields: TJSONArray;
  T: TToken;
begin
  if O.Fpc then
  begin
    Result := FpcTypeSymbol(D, O);
    if Result <> nil then
      Exit;
    if not IsKind(D.Kids[0], nkDeclName) or ((Length(D.Kids) > 1) and IsKind(D.Kids[1], nkGenericParams)) then
      Exit(TJSONArray.Create);
  end;
  Result := TJSONArray.Create;
  Names := DeclNames(D.Kids, 0, 1);
  if (Names = nil) or (Length(D.Kids) < 3) or not (D.Kids[2] is TNode) then
    Exit;
  Ty := TNode(D.Kids[2]);
  while (Ty.Kind = nkPackedType) and (Length(Ty.Kids) > 1) and (Ty.Kids[1] is TNode) do
    Ty := TNode(Ty.Kids[1]);
  if Ty.Kind in [nkRecordType, nkObjectType] then
  begin
    FL := FieldListOf(Ty);
    Her := HeritageOf(Ty);
    if Her <> nil then
      Detail := 'object' + CompactTokens(O.Lines, Her.Tokens)
    else if Ty.Kind = nkObjectType then
      Detail := 'object'
    else
      Detail := '';
    if Ty.Kind = nkObjectType then
      Kind := OkClass
    else
      Kind := OkStruct;
    if FL <> nil then
      Fields := OutlineFields(FL, O)
    else
      Fields := nil;
    Result.Add(OutlineSym(Names[0], Kind, Detail, ExtentOf(D.Tokens, O.Lines), O.Lines, Fields));
    Exit;
  end;
  if Ty.Kind = nkEnumType then
  begin
    Members := TJSONArray.Create;
    for T in DeclNames(Ty.Kids, 0, Length(Ty.Kids)) do
      Members.Add(OutlineSym(T, OkEnumMember, '', ExtentOf([T], O.Lines), O.Lines));
    Result.Add(OutlineSym(Names[0], OkEnum, '', ExtentOf(D.Tokens, O.Lines), O.Lines, Members));
    Exit;
  end;
  if Ty.Kind = nkArrayType then
    Kind := OkArray
  else
    Kind := OkTypeParameter;
  Result.Add(OutlineSym(Names[0], Kind, CompactTokens(O.Lines, ToksOf(D.Kids[2])), ExtentOf(D.Tokens, O.Lines),
      O.Lines));
end;

function RoutineSymbol(R: TNode; const O: TOutline): TJSONArray;
var
  Owner, Decl, Block: TNode;
  Names: TTokens;
  Sig: TTokens;
  Nested, Kept: TJSONArray;
  K: TObject;
  I: Integer;
begin
  Result := TJSONArray.Create;
  RoutineNames(R, Owner, Decl);
  Names := DeclNamesOf(Decl);
  if Names = nil then
    Exit;
  Sig := SignatureToks(R);
  Block := nil;
  for K in R.Kids do
    if IsKind(K, nkBlock) then
    begin
      Block := TNode(K);
      Break;
    end;
  Kept := TJSONArray.Create;
  if Block <> nil then
  begin
    Nested := OutlineItems(Block.Kids, O);
    for I := 0 to Nested.Count - 1 do
      if TJSONObject(Nested[I]).Integers['kind'] = OkFunction then
        Kept.Add(Nested[I].Clone);
    Nested.Free;
  end;
  if (Owner <> nil) and (Owner.Kids <> nil) and O.Fpc then
    Result.Add(OutlineSym(Names[0], MethodSymKind(R), CompactTokens(O.Lines, Sig), ExtentOf(R.Tokens, O.Lines), O.Lines,
        Kept, CompactTokens(O.Lines, Owner.Tokens) + '.' + SourceSpelling(Names[0], O.Lines)))
  else if (Owner <> nil) and (Owner.Kids <> nil) and (Owner.Kids[0] is TToken) then
    Result.Add(OutlineSym(Names[0], MethodSymKind(R), CompactTokens(O.Lines, Sig), ExtentOf(R.Tokens, O.Lines), O.Lines,
        Kept, SourceSpelling(TToken(Owner.Kids[0]), O.Lines) + '.' + SourceSpelling(Names[0], O.Lines)))
  else
    Result.Add(OutlineSym(Names[0], OkFunction, CompactTokens(O.Lines, Sig), ExtentOf(R.Tokens, O.Lines), O.Lines,
        Kept));
end;

function OutlineItems(const Kids: TKids; const O: TOutline): TJSONArray;
var
  Sec, D: TObject;
  S, DN: TNode;
  I, J, Colon: Integer;
  All, Body: TTokens;
  T: TToken;
  Detail: string;
begin
  Result := TJSONArray.Create;
  for Sec in Kids do
  begin
    if not (Sec is TNode) then
      Continue;
    S := TNode(Sec);
    case S.Kind of
      nkConstSection:
        for I := 1 to High(S.Kids) do
        begin
          D := S.Kids[I];
          if not IsKind(D, nkConstDecl) then
            Continue;
          DN := TNode(D);
          All := DN.Tokens;
          Body := ToksOfKids(DN.Kids, 1, Length(DN.Kids));
          if (Body <> nil) and (All <> nil) and (Body[High(Body)] = All[High(All)])
              and (Body[High(Body)].Text = ';') then
            SetLength(Body, Length(Body) - 1);
          for T in DeclNames(DN.Kids, 0, 1) do
            Result.Add(OutlineSym(T, OkConstant, CompactTokens(O.Lines, Body), ExtentOf(All, O.Lines), O.Lines));
        end;
      nkTypeSection:
        for I := 1 to High(S.Kids) do
          if IsKind(S.Kids[I], nkTypeDecl) then
            AddAll(Result, TypeSymbol(TNode(S.Kids[I]), O));
      nkVarSection:
        for I := 1 to High(S.Kids) do
        begin
          D := S.Kids[I];
          if not IsKind(D, nkVarDecl) then
            Continue;
          DN := TNode(D);
          Colon := -1;
          for J := 0 to High(DN.Kids) do
            if IsTok(DN.Kids[J], ':') then
            begin
              Colon := J;
              Break;
            end;
          if (Colon < 0) or (Colon + 1 >= Length(DN.Kids)) then
            Continue;
          Detail := CompactTokens(O.Lines, ToksOf(DN.Kids[Colon + 1]));
          for T in DeclNames(DN.Kids, 0, Colon) do
            Result.Add(OutlineSym(T, OkVariable, Detail, ExtentOf(DN.Tokens, O.Lines), O.Lines));
        end;
      nkRoutine: AddAll(Result, RoutineSymbol(S, O));
      nkProperty:
        if O.Fpc then
          for D in S.Kids do
            if IsKind(D, nkDeclName) and (TNode(D).Kids <> nil) and (TNode(D).Kids[0] is TToken) then
            begin
              Result.Add(OutlineSym(TToken(TNode(D).Kids[0]), OkProperty, '', ExtentOf(S.Tokens, O.Lines), O.Lines));
              Break;
            end;
    end;
  end;
end;

function DocumentSymbols(const Text: string; Default: TDialect): TJSONArray;
var
  Res: TParseResult;
begin
  Res := Parse(Text, DefaultDefines, nil, '', Default);
  try
    Result := ParsedSymbols(Res, SplitLines(Text));
  finally
    Res.Free;
  end;
end;

function ParsedSymbols(Res: TParseResult; const Lines: TStringArray): TJSONArray;
var
  Root, Header, Block, Part: TNode;
  O: TOutline;
  Whole: TLspRange;
  Names: TTokens;
  Parts, Kids: TJSONArray;
  K: TObject;
  Sig: TTokens;

function Module(NameTok: TToken; Children: TJSONArray; const Fallback: string): TJSONArray;
var
  D: TJSONObject;
  Sel: TLspRange;
  N: string;
begin
  if NameTok <> nil then
  begin
    N := SourceSpelling(NameTok, Lines);
    Sel := TokenRange(NameTok, Lines);
  end
  else
  begin
    N := Fallback;
    Sel := MkRange(Whole.S, TokenRange(Sig[0], Lines).E);
  end;
  D := TJSONObject.Create(['name', N, 'kind', OkModule, 'range', RangeJSON(Whole), 'selectionRange', RangeJSON(Sel)]);
  if (Children <> nil) and (Children.Count > 0) then
    D.Add('children', Children)
  else
    Children.Free;
  Result := TJSONArray.Create([D]);
end;
begin
  O.Lines := Lines;
  O.Fpc := Res.Dialect <> dlTP7;
  Root := nil;
  if (Res.Tree.Kids <> nil) and (Res.Tree.Kids[0] is TNode) then
    Root := TNode(Res.Tree.Kids[0]);
  Sig := Res.DocSig;
  if (Root = nil) or (Length(Sig) < 2) then
    Exit(TJSONArray.Create);
  Whole := MkRange(TokenRange(Sig[0], Lines).S, TokenRange(Sig[High(Sig) - 1], Lines).E);
  if Root.Kind = nkUnit then
  begin
    Names := DeclNames(Root.Kids, 1, 2);
    Parts := TJSONArray.Create;
    for K in Root.Kids do
      if IsKind(K, nkInterface) or IsKind(K, nkImplementation) then
      begin
        Part := TNode(K);
        Kids := OutlineItems(Part.Kids, O);
        if (Part.Kids <> nil) and (Part.Kids[0] is TToken) then
          Parts.Add(OutlineSym(TToken(Part.Kids[0]), OkNamespace, '', ExtentOf(Part.Tokens, Lines), Lines, Kids,
              LowerText(TToken(Part.Kids[0]).Text)))
        else
        begin
          while Kids.Count > 0 do
            Parts.Add(Kids.Extract(0));
          Kids.Free;
        end;
      end;
    if Names <> nil then
      Exit(Module(Names[0], Parts, 'unit'));
    Exit(Module(nil, Parts, 'unit'));
  end;
  if Root.Kind = nkProgram then
  begin
    Header := nil;
    Block := nil;
    for K in Root.Kids do
      if IsKind(K, nkProgramHeader) and (Header = nil) then
        Header := TNode(K)
      else if IsKind(K, nkBlock) and (Block = nil) then
        Block := TNode(K);
    Names := nil;
    if Header <> nil then
      Names := DeclNames(Header.Kids, 0, Length(Header.Kids));
    if Block <> nil then
      Kids := OutlineItems(Block.Kids, O)
    else
      Kids := TJSONArray.Create;
    if Names <> nil then
      Exit(Module(Names[0], Kids, 'program'));
    Exit(Module(nil, Kids, 'program'));
  end;
  Result := TJSONArray.Create;
end;

function FlattenSymbols(Symbols: TJSONArray; const Uri: string; const Container: string): TJSONArray;
var
  I: Integer;
  S, Info: TJSONObject;
  Kids: TJSONData;
begin
  Result := TJSONArray.Create;
  for I := 0 to Symbols.Count - 1 do
  begin
    S := TJSONObject(Symbols[I]);
    Info := TJSONObject.Create(['name', S.Strings['name'], 'kind', S.Integers['kind'], 'location',
        TJSONObject.Create(['uri', Uri, 'range', S.Objects['range'].Clone])]);
    if Container <> '' then
      Info.Add('containerName', Container);
    Result.Add(Info);
    Kids := S.Find('children');
    if Kids is TJSONArray then
      AddAll(Result, FlattenSymbols(TJSONArray(Kids), Uri, S.Strings['name']));
  end;
end;

end.
