unit fplspbase;
{$mode objfpc}
{$H+}

interface

uses
  Classes, SysUtils, fpjson, fplex, fpparse;

const
  ServerName = 'fpls';
  ServerVersion = '0.1';
  ParseErrorCode = -32700;
  InvalidRequest = -32600;
  MethodNotFound = -32601;
  InvalidParams = -32602;
  InternalError = -32603;
  ServerNotInitialized = -32002;
  RequestFailed = -32803;
  RequestCancelled = -32800;
  ContentModified = -32801;

type
  ERequestError = class(Exception)
  public
    Code: Integer;
    constructor Create(ACode: Integer; const AMessage: string);
  end;
  TLspPos = record
    Line, Ch: Integer;
  end;
  TLspRange = record
    S, E: TLspPos;
  end;

var
  PositionsInBytes: Boolean = False;

procedure Log(const Msg: string);

function Units(const S: string): Integer;

function UnitsToBytes(const S: string; N: Integer): Integer;

function CharsBefore(const S: string; N: Integer): string;

function CharsFrom(const S: string; N: Integer): string;

function UnitsOf(const S: string; N: Integer): Integer;

function IsAbsPath(const S: string): Boolean;

function IsNL(C: Char): Boolean; inline;

function SplitLinesKeepEnds(const Text: string): TStringArray;

function HasEol(const Line: string): Boolean;

function LineAt(const Lines: TStringArray; N: Integer): string;

function MkPos(Line, Ch: Integer): TLspPos;

function MkRange(const S, E: TLspPos): TLspRange;

function PosLess(const A, B: TLspPos): Boolean;

function PosLE(const A, B: TLspPos): Boolean;

function PosJSON(const P: TLspPos): TJSONObject;

function RangeJSON(const R: TLspRange): TJSONObject;

function TokenRange(Tok: TToken; const Lines: TStringArray; Raw: Boolean = False): TLspRange;

function ComputeEdits(const Old, New: string): TJSONArray;

function RangeEdits(const Old, New: string; First, Last: Integer): TJSONArray;

function IsKind(X: TObject; K: TNodeKind): Boolean; inline;

function TokText(X: TObject): string;

function InList(const S: string; const A: array of string): Boolean;

function PathKey(const Path: string): string;

function HexVal(C: Char): Integer;

function Unquote(const S: string): string;

function UriToPath(const Uri: string; out Path: string): Boolean;

function PathToUri(const Path: string): string;

function IdKey(D: TJSONData): string;

function JObj(D: TJSONData; const Key: string): TJSONObject;

function JStr(D: TJSONData; const Key: string; const Default: string = ''): string;

function JInt(D: TJSONData; const Key: string; Default: Integer = 0): Integer;

function JHas(D: TJSONData; const Key: string): Boolean;

function Truthy(D: TJSONData): Boolean;

function SameJSON(A, B: TJSONData): Boolean;

function PosOf(P: TJSONData): TLspPos;

implementation

uses
  fpenc, fpos, fpdiff;

procedure Log(const Msg: string);
begin
  WriteLn(StdErr, '[', ServerName, '] ', Msg);
  Flush(StdErr);
end;

constructor ERequestError.Create(ACode: Integer; const AMessage: string);
begin
  inherited Create(AMessage);
  Code := ACode;
end;

{ text helpers }
function Units(const S: string): Integer;
begin
  if PositionsInBytes then
    Result := Length(S)
  else
    Result := Utf16Length(S);
end;

function UnitsToBytes(const S: string; N: Integer): Integer;
var
  I, U: Integer;
  B: Byte;
begin
  if PositionsInBytes then
  begin
    if N > Length(S) then
      N := Length(S);
    if N < 0 then
      N := 0;
    Exit(N);
  end;
  I := 1;
  U := 0;
  while (I <= Length(S)) and (U < N) do
  begin
    B := Ord(S[I]);
    if B >= $F0 then
      Inc(U, 2)
    else
      Inc(U);
    Inc(I);
    while (I <= Length(S)) and (Ord(S[I]) and $C0 = $80) do
      Inc(I);
  end;
  Result := I - 1;
end;

function CharsBefore(const S: string; N: Integer): string;
begin
  Result := Copy(S, 1, UnitsToBytes(S, N));
end;

function CharsFrom(const S: string; N: Integer): string;
begin
  Result := Copy(S, UnitsToBytes(S, N) + 1, MaxInt);
end;

function UnitsOf(const S: string; N: Integer): Integer;
var
  I: Integer;
  B: Byte;
begin
  if N > Length(S) then
    N := Length(S);
  if PositionsInBytes then
    Exit(N);
  Result := 0;
  for I := 1 to N do
  begin
    B := Ord(S[I]);
    if B and $C0 <> $80 then
      Inc(Result);
    if B >= $F0 then
      Inc(Result);
  end;
end;

function IsAbsPath(const S: string): Boolean;
begin
{$IFDEF WINDOWS}
  Result := ((Length(S) >= 3) and (S[2] = ':') and (S[3] in ['\', '/'])) or ((S <> '') and (S[1] in ['\', '/']));
{$ELSE}
  Result := (S <> '') and (S[1] = '/');
{$ENDIF}
end;

function IsNL(C: Char): Boolean; inline;
begin
  Result := (C = #13) or (C = #10);
end;

function SplitLinesKeepEnds(const Text: string): TStringArray;
var
  I, Start: SizeInt;
begin
  Result := nil;
  I := 1;
  Start := 1;
  while I <= Length(Text) do
  begin
    if Text[I] = #13 then
    begin
      if (I < Length(Text)) and (Text[I + 1] = #10) then
        Inc(I);
      PushStr(Result, Copy(Text, Start, I - Start + 1));
      Start := I + 1;
    end
    else if Text[I] = #10 then
    begin
      PushStr(Result, Copy(Text, Start, I - Start + 1));
      Start := I + 1;
    end;
    Inc(I);
  end;
  if Start <= Length(Text) then
    PushStr(Result, Copy(Text, Start, MaxInt));
end;

function HasEol(const Line: string): Boolean;
begin
  Result := (Line <> '') and IsNL(Line[Length(Line)]);
end;

function LineAt(const Lines: TStringArray; N: Integer): string;
begin
  if (N >= 0) and (N <= High(Lines)) then
    Result := Lines[N]
  else
    Result := '';
end;

function MkPos(Line, Ch: Integer): TLspPos;
begin
  Result.Line := Line;
  Result.Ch := Ch;
end;

function MkRange(const S, E: TLspPos): TLspRange;
begin
  Result.S := S;
  Result.E := E;
end;

function PosLess(const A, B: TLspPos): Boolean;
begin
  Result := (A.Line < B.Line) or ((A.Line = B.Line) and (A.Ch < B.Ch));
end;

function PosLE(const A, B: TLspPos): Boolean;
begin
  Result := not PosLess(B, A);
end;

function PosJSON(const P: TLspPos): TJSONObject;
begin
  Result := TJSONObject.Create(['line', P.Line, 'character', P.Ch]);
end;

function RangeJSON(const R: TLspRange): TJSONObject;
begin
  Result := TJSONObject.Create(['start', PosJSON(R.S), 'end', PosJSON(R.E)]);
end;

function TokenRange(Tok: TToken; const Lines: TStringArray; Raw: Boolean): TLspRange;
var
  Ln, I, Start, NLines: Integer;
  TextLine, Last: string;
begin
  if not Raw and (Tok.Via <> nil) then
    Tok := Tok.Via;
  Ln := Tok.Line - 1;
  TextLine := LineAt(Lines, Ln);
  Result.S := MkPos(Ln, UnitsOf(TextLine, Tok.Col - 1));
  NLines := 0;
  Start := 1;
  I := 1;
  while I <= Length(Tok.Text) do
  begin
    if Tok.Text[I] = #13 then
    begin
      if (I < Length(Tok.Text)) and (Tok.Text[I + 1] = #10) then
        Inc(I);
      Inc(NLines);
      Start := I + 1;
    end
    else if Tok.Text[I] = #10 then
    begin
      Inc(NLines);
      Start := I + 1;
    end;
    Inc(I);
  end;
  if NLines = 0 then
    Result.E := MkPos(Ln, Result.S.Ch + Units(Tok.Text))
  else
  begin
    Last := Copy(Tok.Text, Start, MaxInt);
    Result.E := MkPos(Ln + NLines, Units(Last));
  end;
end;

function ComputeEdits(const Old, New: string): TJSONArray;
var
  A, B: TStringArray;
  P, S, EndLine, I: Integer;
  E: TLspPos;
  Text: string;
  Same: Boolean;
begin
  Result := TJSONArray.Create;
  A := SplitLinesKeepEnds(Old);
  B := SplitLinesKeepEnds(New);
  Same := Length(A) = Length(B);
  if Same then
    for I := 0 to High(A) do
      if A[I] <> B[I] then
      begin
        Same := False;
        Break;
      end;
  if Same then
    Exit;
  P := 0;
  while (P < Length(A)) and (P < Length(B)) and (A[P] = B[P]) do
    Inc(P);
  S := 0;
  while (S < Length(A) - P) and (S < Length(B) - P) and (A[High(A) - S] = B[High(B) - S]) do
    Inc(S);
  EndLine := Length(A) - S;
  if (EndLine = Length(A)) and (A <> nil) and not HasEol(A[High(A)]) then
    E := MkPos(High(A), Units(A[High(A)]))
  else
    E := MkPos(EndLine, 0);
  Text := '';
  for I := P to Length(B) - S - 1 do
    Text := Text + B[I];
  Result.Add(TJSONObject.Create(['range', RangeJSON(MkRange(MkPos(P, 0), E)), 'newText', Text]));
end;

function RangeEdits(const Old, New: string; First, Last: Integer): TJSONArray;
var
  A, B: TStringArray;
  Ops: TOpcodes;
  O: TOpcode;
  K, I: Integer;
  Touches, Same: Boolean;
  E: TLspPos;
  Text: string;
begin
  Result := TJSONArray.Create;
  A := SplitLinesKeepEnds(Old);
  B := SplitLinesKeepEnds(New);
  Same := Length(A) = Length(B);
  if Same then
    for I := 0 to High(A) do
      if A[I] <> B[I] then
      begin
        Same := False;
        Break;
      end;
  if Same then
    Exit;
  Ops := LineOpcodes(A, B, False);
  for O in Ops do
  begin
    if O.Tag = opEqual then
      Continue;
    if (O.Tag = opReplace) and (O.I2 - O.I1 = O.J2 - O.J1) and (O.I2 < Length(A)) then
    begin
      for K := 0 to O.I2 - O.I1 - 1 do
        if (First <= O.I1 + K) and (O.I1 + K <= Last) and (A[O.I1 + K] <> B[O.J1 + K]) then
          Result.Add(TJSONObject.Create(['range', RangeJSON(MkRange(MkPos(O.I1 + K, 0), MkPos(O.I1 + K + 1, 0))),
              'newText', B[O.J1 + K]]));
      Continue;
    end;
    if O.I1 = O.I2 then
      Touches := (First <= O.I1) and (O.I1 <= Last + 1)
    else
      Touches := (O.I1 <= Last) and (O.I2 > First);
    if not Touches then
      Continue;
    Text := '';
    for I := O.J1 to O.J2 - 1 do
      Text := Text + B[I];
    if (O.I2 = Length(A)) and (A <> nil) and not HasEol(A[High(A)]) then
    begin
      E := MkPos(High(A), Units(A[High(A)]));
      if O.I1 = O.I2 then
        Continue;
    end
    else
      E := MkPos(O.I2, 0);
    Result.Add(TJSONObject.Create(['range', RangeJSON(MkRange(MkPos(O.I1, 0), E)), 'newText', Text]));
  end;
end;

function IsKind(X: TObject; K: TNodeKind): Boolean; inline;
begin
  Result := (X is TNode) and (TNode(X).Kind = K);
end;

function TokText(X: TObject): string;
begin
  if X is TToken then
    Result := TToken(X).Text
  else
    Result := '';
end;

function InList(const S: string; const A: array of string): Boolean;
var
  X: string;
begin
  for X in A do
    if X = S then
      Exit(True);
  Result := False;
end;

function PathKey(const Path: string): string;
begin
  Result := NormCase(AbsPath(Path));
end;

function HexVal(C: Char): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
    else Result := -1;
  end;
end;

function Unquote(const S: string): string;
var
  I: Integer;
  Raw: RawByteString;
begin
  Raw := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '%') and (I + 2 <= Length(S)) and (HexVal(S[I + 1]) >= 0) and (HexVal(S[I + 2]) >= 0) then
    begin
      Raw := Raw + Chr(HexVal(S[I + 1]) * 16 + HexVal(S[I + 2]));
      Inc(I, 3);
    end
    else
    begin
      Raw := Raw + S[I];
      Inc(I);
    end;
  end;
  Result := Raw;
end;

function UriToPath(const Uri: string; out Path: string): Boolean;
var
  I, J: Integer;
  Scheme, Rest: string;
begin
  Path := '';
  I := Pos(':', Uri);
  if (I < 2) or not (Uri[1] in ['A'..'Z', 'a'..'z']) then
    Exit(False);
  for J := 2 to I - 1 do
    if not (Uri[J] in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.']) then
      Exit(False);
  Scheme := LowerCase(Copy(Uri, 1, I - 1));
  if Scheme <> 'file' then
    Exit(False);
  Rest := Copy(Uri, I + 1, MaxInt);
  if Copy(Rest, 1, 2) = '//' then
  begin
    J := 3;
    while (J <= Length(Rest)) and not (Rest[J] in ['/', '?', '#']) do
      Inc(J);
    Rest := Copy(Rest, J, MaxInt);
  end;
  for J := 1 to Length(Rest) do
    if Rest[J] in ['?', '#'] then
    begin
      Rest := Copy(Rest, 1, J - 1);
      Break;
    end;
  Path := AbsPath(Unquote(Rest));
  Result := True;
end;

function PathToUri(const Path: string): string;
const
  Hex = '0123456789ABCDEF';
var
  P: string;
  C: Char;
begin
  P := AbsPath(Path);
  Result := 'file://';
  for C in P do
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.', '-', '~', '/'] then
      Result := Result + C
    else
      Result := Result + '%' + Hex[Ord(C) shr 4 + 1] + Hex[Ord(C) and 15 + 1];
end;

function IdKey(D: TJSONData): string;
begin
  if D = nil then
    Exit('null');
  case D.JSONType of
    jtNumber:
      if Frac(D.AsFloat) = 0 then
        Result := 'n' + IntToStr(D.AsInt64)
      else
        Result := 'f' + D.AsString;
    jtString: Result := 's' + D.AsString;
    jtBoolean:
      if D.AsBoolean then
        Result := 'n1'
      else
        Result := 'n0';
    jtNull: Result := 'null';
    else Result := 'x' + D.AsJSON;
  end;
end;

{ JSON access }
function JObj(D: TJSONData; const Key: string): TJSONObject;
var
  X: TJSONData;
begin
  Result := nil;
  if D is TJSONObject then
  begin
    X := TJSONObject(D).Find(Key);
    if X is TJSONObject then
      Result := TJSONObject(X);
  end;
end;

function JStr(D: TJSONData; const Key: string; const Default: string): string;
var
  X: TJSONData;
begin
  Result := Default;
  if D is TJSONObject then
  begin
    X := TJSONObject(D).Find(Key);
    if X is TJSONString then
      Result := X.AsString;
  end;
end;

function JInt(D: TJSONData; const Key: string; Default: Integer): Integer;
var
  X: TJSONData;
begin
  Result := Default;
  if D is TJSONObject then
  begin
    X := TJSONObject(D).Find(Key);
    if X is TJSONNumber then
      Result := X.AsInteger;
  end;
end;

function JHas(D: TJSONData; const Key: string): Boolean;
begin
  Result := (D is TJSONObject) and (TJSONObject(D).Find(Key) <> nil);
end;

function Truthy(D: TJSONData): Boolean;
begin
  if D = nil then
    Exit(False);
  case D.JSONType of
    jtNull: Result := False;
    jtBoolean: Result := D.AsBoolean;
    jtNumber: Result := D.AsFloat <> 0;
    jtString: Result := D.AsString <> '';
    jtArray, jtObject: Result := D.Count > 0;
    else Result := True;
  end;
end;

function SameJSON(A, B: TJSONData): Boolean;
var
  I, J: Integer;
  O: TJSONObject;
begin
  if (A = nil) or (B = nil) then
    Exit(A = B);
  if (A.JSONType = jtNumber) and (B.JSONType = jtNumber) then
    Exit(A.AsFloat = B.AsFloat);
  if A.JSONType <> B.JSONType then
    Exit(False);
  case A.JSONType of
    jtString: Result := A.AsString = B.AsString;
    jtBoolean: Result := A.AsBoolean = B.AsBoolean;
    jtNull: Result := True;
    jtArray: begin
      if A.Count <> B.Count then
        Exit(False);
      for I := 0 to A.Count - 1 do
        if not SameJSON(A.Items[I], B.Items[I]) then
          Exit(False);
      Result := True;
    end;
    jtObject: begin
      if A.Count <> B.Count then
        Exit(False);
      O := TJSONObject(B);
      for I := 0 to A.Count - 1 do
      begin
        J := O.IndexOfName(TJSONObject(A).Names[I]);
        if (J < 0) or not SameJSON(A.Items[I], O.Items[J]) then
          Exit(False);
      end;
      Result := True;
    end;
    else Result := False;
  end;
end;

function PosOf(P: TJSONData): TLspPos;
var
  Q: TJSONObject;
begin
  Q := JObj(P, 'position');
  Result := MkPos(JInt(Q, 'line'), JInt(Q, 'character'));
end;

end.
