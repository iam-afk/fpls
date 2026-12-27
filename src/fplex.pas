unit fplex;
{$mode objfpc}
{$H+}

interface

uses
  SysUtils;

type
  TDialect = (dlTP7, dlFpc, dlObjFpc, dlDelphi);
  TTokenKind = (tkWS, tkNL, tkComment, tkDirective, tkCtrlZ, tkIdent, tkKW, tkInt, tkHex, tkBin, tkOct, tkReal,
      tkString, tkCharCode, tkSym, tkAsmLabel, tkError, tkEOF);
  TParseArena = class
  private
    ItemClass: TClass;
    Blocks: array of PByte;
    Used: SizeInt;
    IdentCache: array of record
      Text: string;
      Kind: TTokenKind;
      Dialect: TDialect;
    end;
  public
    procedure ClearIdentCache;
    constructor Create(AClass: TClass);
    destructor Destroy; override;
    function Allocate: TObject;
  end;
  TToken = class;
  TTokens = array of TToken;
  TToken = class
  private
    procedure Init(AKind: TTokenKind; const AText: string; APos: SizeInt; ALine: Integer; ACol: SizeInt);
  public
    Kind: TTokenKind;
    Text: string;
    Pos: SizeInt;
    Line: Integer;
    Col: SizeInt;
    Active: Boolean;
    Leading: TTokens;
    Idx: SizeInt;
    FileName: string;
    Via: TToken;
    constructor Create(AKind: TTokenKind; const AText: string; APos: SizeInt; ALine: Integer; ACol: SizeInt);
    function Lower: string;
  end;
  TLexer = class
  private
    Src: string;
    Arena: TParseArena;
    N, I, LineStart: SizeInt;
    Line: Integer;
    Tok: TToken;
    SingleChars: array [Char] of string;
    function IsAt(K: SizeInt; const Chars: TSysCharSet): Boolean;
    function Skip(K: SizeInt; const Chars: TSysCharSet): SizeInt;
    procedure Add(Kind: TTokenKind; Stop: SizeInt);
    procedure AddMultiline(Kind: TTokenKind; Stop: SizeInt; LoneCR: Boolean);
    procedure AddNewline(Emit: Boolean);
    function NestedClose(const Open, Close: string; From: SizeInt): SizeInt;
    procedure AddComment(const Open, Close: string);
    procedure AddString;
    function SkipExponent(J: SizeInt): SizeInt;
    procedure AddNumber;
    procedure AddCharCode;
    procedure AddIdent;
    procedure AddSym(const Pairs: string);
    procedure AddCtrlZ;
    procedure AddLineComment;
    procedure AddAmpersand;
    procedure AddObjFpc;
    procedure AddOther;
  public
    Dialect: TDialect;
    constructor Create(const ASrc: string; ADialect: TDialect; AArena: TParseArena = nil);
    procedure SkipLayout(var Count: SizeInt);
    function Next: TToken;
    function Finish: TToken;
  end;

const
  TokenKindNames: array [TTokenKind] of string = ('WS', 'NL', 'COMMENT', 'DIRECTIVE', 'CTRLZ', 'IDENT', 'KW', 'INT',
      'HEX', 'BIN', 'OCT', 'REAL', 'STRING', 'CHARCODE', 'SYM', 'ASMLABEL', 'ERROR', 'EOF');
  Trivia = [tkWS, tkNL, tkComment, tkDirective, tkCtrlZ];

function IsReserved(const Name: string; Dialect: TDialect = dlTP7): Boolean;

function ReservedWords(Dialect: TDialect): TStringArray;

procedure FreeTokens(var Tokens: TTokens);

function Lex(const Src: string; Dialect: TDialect = dlTP7; HeaderOnly: Boolean = False): TTokens;

function ModeDirective(const Directive: string; out Mode: TDialect): Boolean;

function ContinuesHeader(T: TToken): Boolean;

function DetectDialect(const Tokens: TTokens; Default: TDialect = dlTP7): TDialect;

function DetectDialect(const Src: string; Default: TDialect = dlTP7): TDialect;

function Significant(const Tokens: TTokens): TTokens;

function JoinText(const Tokens: TTokens): string;

function RoundtripOk(const Src: string; Dialect: TDialect = dlTP7): Boolean;

implementation

uses
  StrUtils;

const
  Reserved: array [0..48] of string = ('and', 'array', 'asm', 'begin', 'case', 'const', 'constructor', 'destructor',
      'div', 'do', 'downto', 'else', 'end', 'file', 'for', 'function', 'goto', 'if', 'implementation', 'in',
      'inherited', 'inline', 'interface', 'label', 'mod', 'nil', 'not', 'object', 'of', 'or', 'packed', 'procedure',
      'program', 'record', 'repeat', 'set', 'shl', 'shr', 'string', 'then', 'to', 'type', 'unit', 'until', 'uses',
      'var', 'while', 'with', 'xor');
  { compiler/tokens.pas of FPC 3.2.2: keywords whose mode set meets objfpcmodeswitches (globals.pas) }
  ObjFpcReserved: array [0..66] of string = ('and', 'array', 'as', 'asm', 'begin', 'bitpacked', 'case', 'class',
      'const', 'constructor', 'cppclass', 'destructor', 'dispinterface', 'div', 'do', 'downto', 'else', 'end', 'except',
      'exports', 'file', 'finalization', 'finally', 'for', 'function', 'goto', 'if', 'implementation', 'in',
      'inherited', 'initialization', 'interface', 'is', 'label', 'library', 'mod', 'nil', 'not', 'object', 'of',
      'operator', 'or', 'otherwise', 'packed', 'procedure', 'program', 'property', 'raise', 'record', 'repeat',
      'resourcestring', 'set', 'shl', 'shr', 'string', 'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until',
      'uses', 'var', 'while', 'with', 'xor');
  { the same for fpcmodeswitches (no m_class, m_except) and delphimodeswitches (no m_fpc) }
  NotInFpcMode: array [0..7] of string = ('as', 'class', 'dispinterface', 'except', 'finally', 'is', 'raise', 'try');
  NotInDelphiMode: array [0..1] of string = ('cppclass', 'operator');
  ItemsPerBlock = 256;
  Blanks = [' ', #9, #11, #12];
  Digits = ['0'..'9'];
  HexDigits = ['0'..'9', 'A'..'F', 'a'..'f'];
  IdentStart = ['A'..'Z', 'a'..'z', '_'];
  IdentChars = IdentStart + Digits;
  CtrlZTail = [#26, #13, #10, ' ', #9];

{ Only for plain tokens and nodes: InitInstance/CleanupInstance bypass constructors and destructors. }
constructor TParseArena.Create(AClass: TClass);
begin
  ItemClass := AClass;
end;

function TParseArena.Allocate: TObject;
var
  N: SizeInt;
begin
  N := Length(Blocks);
  if (N = 0) or (Used = ItemsPerBlock) then
  begin
    SetLength(Blocks, N + 1);
    Used := 0;
    Blocks[N] := GetMem(ItemsPerBlock * ItemClass.InstanceSize);
  end;
  Result := ItemClass.InitInstance(Blocks[High(Blocks)] + Used * ItemClass.InstanceSize);
  Inc(Used);
end;

destructor TParseArena.Destroy;
var
  I, J: SizeInt;
begin
  for I := High(Blocks) downto 0 do
  begin
    for J := 0 to Used - 1 do
      TObject(Blocks[I] + J * ItemClass.InstanceSize).CleanupInstance;
    FreeMem(Blocks[I]);
    Used := ItemsPerBlock;
  end;
  inherited Destroy;
end;

constructor TToken.Create(AKind: TTokenKind; const AText: string; APos: SizeInt; ALine: Integer; ACol: SizeInt);
begin
  Init(AKind, AText, APos, ALine, ACol);
end;

procedure TToken.Init(AKind: TTokenKind; const AText: string; APos: SizeInt; ALine: Integer; ACol: SizeInt);
begin
  Kind := AKind;
  Text := AText;
  Pos := APos;
  Line := ALine;
  Col := ACol;
  Active := True;
  Idx := -1;
end;

function TToken.Lower: string;
begin
  Result := LowerCase(Text);
end;

procedure FreeTokens(var Tokens: TTokens);
var
  T: TToken;
begin
  for T in Tokens do
    T.Free;
  Tokens := nil;
end;

function Find(const Words: array of string; const Key: string): Boolean;
var
  Lo, Hi, Mid, Cmp: Integer;
begin
  Lo := Low(Words);
  Hi := High(Words);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    Cmp := CompareStr(Words[Mid], Key);
    if Cmp = 0 then
      Exit(True);
    if Cmp < 0 then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := False;
end;

function ReservedWords(Dialect: TDialect): TStringArray;
var
  W: string;
begin
  Result := nil;
  if Dialect = dlTP7 then
  begin
    for W in Reserved do
      Result := Concat(Result, [W]);
    Exit;
  end;
  for W in ObjFpcReserved do
    if IsReserved(W, Dialect) then
      Result := Concat(Result, [W]);
end;

function IsReserved(const Name: string; Dialect: TDialect): Boolean;
var
  Key: string;
begin
  Key := LowerCase(Name);
  case Dialect of
    dlTP7: Result := Find(Reserved, Key);
    dlFpc: Result := Find(ObjFpcReserved, Key) and not Find(NotInFpcMode, Key);
    dlDelphi: Result := Find(ObjFpcReserved, Key) and not Find(NotInDelphiMode, Key);
    else Result := Find(ObjFpcReserved, Key);
  end;
end;

constructor TLexer.Create(const ASrc: string; ADialect: TDialect; AArena: TParseArena);
begin
  Assert((AArena = nil) or (AArena.ItemClass = TToken));
  Arena := AArena;
  Src := ASrc;
  Dialect := ADialect;
  N := Length(Src);
  I := 1;
  Line := 1;
  LineStart := 1;
end;

function TLexer.IsAt(K: SizeInt; const Chars: TSysCharSet): Boolean;
begin
  Result := (K <= N) and (Src[K] in Chars);
end;

function TLexer.Skip(K: SizeInt; const Chars: TSysCharSet): SizeInt;
begin
  while IsAt(K, Chars) do
    Inc(K);
  Result := K;
end;

procedure TLexer.Add(Kind: TTokenKind; Stop: SizeInt);
var
  C: Char;
  Text: string;
begin
  if Stop = I + 1 then
  begin
    C := Src[I];
    if SingleChars[C] = '' then
      SingleChars[C] := C;
    Text := SingleChars[C];
  end
  else
    Text := Copy(Src, I, Stop - I);
  if Arena = nil then
    Tok := TToken.Create(Kind, Text, I, Line, I - LineStart + 1)
  else
  begin
    Tok := TToken(Arena.Allocate);
    Tok.Init(Kind, Text, I, Line, I - LineStart + 1);
  end;
  I := Stop;
end;

procedure TLexer.AddMultiline(Kind: TTokenKind; Stop: SizeInt; LoneCR: Boolean);
var
  First, K: SizeInt;
begin
  First := I;
  Add(Kind, Stop);
  for K := First to Stop - 1 do
    if (Src[K] = #10) or (LoneCR and (Src[K] = #13) and not ((K + 1 < Stop) and (Src[K + 1] = #10))) then
    begin
      Inc(Line);
      LineStart := K + 1;
    end;
end;

procedure TLexer.AddNewline(Emit: Boolean);
var
  Stop: SizeInt;
begin
  Stop := I + 1;
  if (Src[I] = #13) and IsAt(Stop, [#10]) then
    Inc(Stop);
  if Emit then
    Add(tkNL, Stop)
  else
    I := Stop;
  Inc(Line);
  LineStart := I;
end;

function TLexer.NestedClose(const Open, Close: string; From: SizeInt): SizeInt;
var
  Level: Integer;
begin
  Level := 1;
  Result := From;
  while Result <= N - Length(Close) + 1 do
    if CompareByte(Src[Result], Close[1], Length(Close)) = 0 then
    begin
      Dec(Level);
      if Level = 0 then
        Exit;
      Inc(Result, Length(Close));
    end
    else if (Result <= N - Length(Open) + 1) and (CompareByte(Src[Result], Open[1], Length(Open)) = 0) then
    begin
      Inc(Level);
      Inc(Result, Length(Open));
    end
    else
      Inc(Result);
  Result := 0;
end;

procedure TLexer.AddComment(const Open, Close: string);
var
  E, OpenLen: SizeInt;
begin
  OpenLen := Length(Open);
  if Dialect in [dlFpc, dlObjFpc] then
    E := NestedClose(Open, Close, I + OpenLen)
  else
    E := PosEx(Close, Src, I + OpenLen);
  if E = 0 then
    AddMultiline(tkError, N + 1, True)
  else if IsAt(I + OpenLen, ['$']) then
    AddMultiline(tkDirective, E + Length(Close), True)
  else
    AddMultiline(tkComment, E + Length(Close), True);
end;

procedure TLexer.AddString;
var
  J, LastPair: SizeInt;
begin
  J := I + 1;
  LastPair := 0;
  while (J <= N) and not (Src[J] in [#13, #10]) do
  begin
    if Src[J] <> '''' then
      Inc(J)
    else if IsAt(J + 1, ['''']) then
    begin
      LastPair := J;
      Inc(J, 2);
    end
    else
    begin
      Add(tkString, J + 1);
      Exit;
    end;
  end;
  if LastPair > 0 then
    Add(tkString, LastPair + 1)
  else
  begin
    J := I;
    while (J <= N) and not (Src[J] in [#13, #10]) do
      Inc(J);
    Add(tkError, J);
  end;
end;

function TLexer.SkipExponent(J: SizeInt): SizeInt;
var
  K: SizeInt;
begin
  Result := J;
  if not IsAt(J, ['e', 'E']) then
    Exit;
  K := J + 1;
  if IsAt(K, ['+', '-']) then
    Inc(K);
  if IsAt(K, Digits) then
    Result := Skip(K, Digits);
end;

procedure TLexer.AddNumber;
var
  J, K: SizeInt;
begin
  J := Skip(I, Digits);
  if IsAt(J, ['.']) and IsAt(J + 1, Digits) then
    Add(tkReal, SkipExponent(Skip(J + 1, Digits)))
  else
  begin
    K := SkipExponent(J);
    if K > J then
      Add(tkReal, K)
    else
      Add(tkInt, J);
  end;
end;

procedure TLexer.AddCharCode;
begin
  if IsAt(I + 1, ['$']) and IsAt(I + 2, HexDigits) then
    Add(tkCharCode, Skip(I + 2, HexDigits))
  else if IsAt(I + 1, Digits) then
    Add(tkCharCode, Skip(I + 1, Digits))
  else if (Dialect <> dlTP7) and IsAt(I + 1, ['&']) and IsAt(I + 2, ['0'..'7']) then
    Add(tkCharCode, Skip(I + 2, ['0'..'7']))
  else if (Dialect <> dlTP7) and IsAt(I + 1, ['%']) and IsAt(I + 2, ['0', '1']) then
    Add(tkCharCode, Skip(I + 2, ['0', '1']))
  else
    Add(tkError, I + 1);
end;

procedure TParseArena.ClearIdentCache;
begin
  IdentCache := nil;
end;

procedure TLexer.AddIdent;
const
  CacheSize = 1024;
var
  Stop, L, H: SizeInt;
begin
  Stop := Skip(I, IdentChars);
  L := Stop - I;
  if (L = 1) or (Arena = nil) then
  begin
    Add(tkIdent, Stop);
    if (L > 1) and IsReserved(Tok.Text, Dialect) then
      Tok.Kind := tkKW;
    Exit;
  end;
  if Arena.IdentCache = nil then
    SetLength(Arena.IdentCache, CacheSize);
  H := (L * 97 + Ord(Src[I]) * 31 + Ord(Src[Stop - 1]) * 7 + Ord(Src[I + 1])) and (CacheSize - 1);
  if (Arena.IdentCache[H].Dialect = Dialect) and (Length(Arena.IdentCache[H].Text) = L)
      and (CompareByte(Arena.IdentCache[H].Text[1], Src[I], L) = 0) then
  begin
    Tok := TToken(Arena.Allocate);
    Tok.Init(Arena.IdentCache[H].Kind, Arena.IdentCache[H].Text, I, Line, I - LineStart + 1);
    I := Stop;
    Exit;
  end;
  Add(tkIdent, Stop);
  if IsReserved(Tok.Text, Dialect) then
    Tok.Kind := tkKW;
  Arena.IdentCache[H].Text := Tok.Text;
  Arena.IdentCache[H].Kind := Tok.Kind;
  Arena.IdentCache[H].Dialect := Dialect;
end;

procedure TLexer.AddSym(const Pairs: string);
begin
  if (I < N) and (System.Pos(Src[I + 1], Pairs) > 0) then
    Add(tkSym, I + 2)
  else
    Add(tkSym, I + 1);
end;

procedure TLexer.AddCtrlZ;
begin
  if Skip(I + 1, CtrlZTail) > N then
    AddMultiline(tkCtrlZ, N + 1, False)
  else
    Add(tkError, I + 1);
end;

procedure TLexer.AddLineComment;
var
  J: SizeInt;
begin
  J := I;
  while (J <= N) and not (Src[J] in [#13, #10]) do
    Inc(J);
  Add(tkComment, J);
end;

procedure TLexer.AddAmpersand;
begin
  if IsAt(I + 1, ['0'..'7']) then
    Add(tkOct, Skip(I + 1, ['0'..'7']))
  else if IsAt(I + 1, IdentStart) then
    Add(tkIdent, Skip(I + 1, IdentChars))
  else
    Add(tkError, I + 1);
end;

procedure TLexer.AddObjFpc;
begin
  case Src[I] of
    '/':
      if IsAt(I + 1, ['/']) then
        AddLineComment
      else
        AddSym('=');
    '%':
      if IsAt(I + 1, ['0', '1']) then
        Add(tkBin, Skip(I + 1, ['0', '1']))
      else
        Add(tkError, I + 1);
    '&': AddAmpersand;
    '*': AddSym('*=');
    '+', '-': AddSym('=');
    '>': AddSym('=<');
  end;
end;

procedure TLexer.AddOther;
var
  J: SizeInt;
begin
  J := I + 1;
  if Ord(Src[I]) >= $80 then
    while (J <= N) and (Ord(Src[J]) and $C0 = $80) do
      Inc(J);
  Add(tkError, J);
end;

procedure TLexer.SkipLayout(var Count: SizeInt);
begin
  while I <= N do
  begin
    case Src[I] of
      ' ', #9, #11, #12: I := Skip(I, Blanks);
      #13, #10: AddNewline(False);
      else Break;
    end;
    Inc(Count);
  end;
end;

function TLexer.Next: TToken;
begin
  if I > N then
    Exit(Finish);
  if (Dialect <> dlTP7) and (Src[I] in ['/', '%', '&', '*', '+', '-', '>']) then
    AddObjFpc
  else
    case Src[I] of
      ' ', #9, #11, #12: Add(tkWS, Skip(I, Blanks));
      #13, #10: AddNewline(True);
      '{': AddComment('{', '}');
      '(':
        if IsAt(I + 1, ['*']) then
          AddComment('(*', '*)')
        else
          AddSym('.');
      '''': AddString;
      '#': AddCharCode;
      '0'..'9': AddNumber;
      '$':
        if IsAt(I + 1, HexDigits) then
          Add(tkHex, Skip(I + 1, HexDigits))
        else
          Add(tkError, I + 1);
      '@':
        if IsAt(I + 1, ['@']) and IsAt(I + 2, IdentChars) then
          Add(tkAsmLabel, Skip(I + 2, IdentChars))
        else
          Add(tkSym, I + 1);
      'A'..'Z', 'a'..'z', '_': AddIdent;
      ':', '>': AddSym('=');
      '<': AddSym('=>');
      '.': AddSym('.)');
      '+', '-', '*', '/', '=', '[', ']', ',', ')', ';', '^': Add(tkSym, I + 1);
      #26: AddCtrlZ;
      else AddOther;
    end;
  Result := Tok;
end;

function TLexer.Finish: TToken;
begin
  Add(tkEOF, I);
  Result := Tok;
end;

function Lex(const Src: string; Dialect: TDialect; HeaderOnly: Boolean): TTokens;
var
  L: TLexer;
  T: TToken;
  Count: SizeInt;
begin
  Result := nil;
  Count := 0;
  L := TLexer.Create(Src, Dialect);
  try
    repeat
      if HeaderOnly and (Count > 0) and not ContinuesHeader(Result[Count - 1]) then
        T := L.Finish
      else
        T := L.Next;
      if Count = Length(Result) then
        SetLength(Result, 2 * Count + 64);
      Result[Count] := T;
      Inc(Count);
    until T.Kind = tkEOF;
  finally
    L.Free;
  end;
  SetLength(Result, Count);
end;

function InHeader(const Kw: string): Boolean;
begin
  Result := (LowerCase(Kw) = 'program') or (LowerCase(Kw) = 'unit') or (LowerCase(Kw) = 'library')
      or (LowerCase(Kw) = 'interface');
end;

function ModeDirective(const Directive: string; out Mode: TDialect): Boolean;
var
  Words: TStringArray;
  Body: string;
begin
  if Copy(Directive, 1, 1) = '{' then
    Body := Copy(Directive, 3, Length(Directive) - 3)
  else
    Body := Copy(Directive, 4, Length(Directive) - 5);
  Words := LowerCase(Body).Split([' ', #9, #13, #10], TStringSplitOptions.ExcludeEmpty);
  Result := (Length(Words) = 2) and (Words[0] = 'mode');
  if not Result then
    Exit;
  case Words[1] of
    'objfpc': Mode := dlObjFpc;
    'delphi', 'delphiunicode': Mode := dlDelphi;
    'fpc', 'tp', 'macpas', 'iso', 'extendedpascal': Mode := dlFpc;
    else Result := False;
  end;
end;

function ContinuesHeader(T: TToken): Boolean;
begin
  case T.Kind of
    tkKW: Result := InHeader(T.Text);
    tkIdent, tkWS, tkNL, tkComment, tkDirective: Result := True;
    tkSym: Result := (T.Text = '.') or (T.Text = ';') or (T.Text = ',') or (T.Text = '(') or (T.Text = ')');
    else Result := False;
  end;
end;

function DetectDialect(const Tokens: TTokens; Default: TDialect): TDialect;
var
  T: TToken;
begin
  for T in Tokens do
    if (T.Kind = tkDirective) and ModeDirective(T.Text, Result) then
      Exit
    else if not ContinuesHeader(T) then
      Break;
  Result := Default;
end;

function MentionsMode(const Src: string): Boolean;
var
  I: SizeInt;
begin
  for I := 1 to Length(Src) - 4 do
    if (Src[I] = '$') and (Src[I + 1] in ['M', 'm']) and (Src[I + 2] in ['O', 'o']) and (Src[I + 3] in ['D', 'd'])
        and (Src[I + 4] in ['E', 'e']) then
      Exit(True);
  Result := False;
end;

function DetectDialect(const Src: string; Default: TDialect): TDialect;
var
  Tokens: TTokens;
begin
  if not MentionsMode(Src) then
    Exit(Default);
  if Copy(Src, 1, 3) = #$EF#$BB#$BF then
    Tokens := Lex(Copy(Src, 4, Length(Src)), dlObjFpc, True)
  else
    Tokens := Lex(Src, dlObjFpc, True);
  Result := DetectDialect(Tokens, Default);
  FreeTokens(Tokens);
end;

function Significant(const Tokens: TTokens): TTokens;
var
  T: TToken;
  Count: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(Tokens));
  Count := 0;
  for T in Tokens do
    if not (T.Kind in Trivia + [tkEOF]) then
    begin
      Result[Count] := T;
      Inc(Count);
    end;
  SetLength(Result, Count);
end;

function JoinText(const Tokens: TTokens): string;
var
  T: TToken;
  Len: SizeInt;
begin
  Len := 0;
  for T in Tokens do
    Inc(Len, Length(T.Text));
  Result := '';
  SetLength(Result, Len);
  Len := 0;
  for T in Tokens do
    if T.Text <> '' then
    begin
      Move(T.Text[1], Result[Len + 1], Length(T.Text));
      Inc(Len, Length(T.Text));
    end;
end;

function RoundtripOk(const Src: string; Dialect: TDialect): Boolean;
var
  Tokens: TTokens;
begin
  Tokens := Lex(Src, Dialect);
  Result := JoinText(Tokens) = Src;
  FreeTokens(Tokens);
end;

end.
