unit fplspio;
{$mode objfpc}
{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, fpjson, fplspbase;

type
  TTransport = class
  public
    function Read: TJSONData; virtual; abstract;
    procedure Send(Msg: TJSONObject); virtual; abstract;
  end;
  TStreamTransport = class(TTransport)
  private
    FIn, FOut: TStream;
    FBuf: array [0..65535] of Byte;
    FLen, FPos: Integer;
    function Fill: Boolean;
    function ReadLine(out Line: RawByteString): Boolean;
    function ReadBytes(N: Integer; out Data: RawByteString): Boolean;
  public
    constructor Create(AIn, AOut: TStream);
    function Read: TJSONData; override;
    procedure Send(Msg: TJSONObject); override;
  end;
  TInbox = class
  private
    FLock: TCriticalSection;
    FEvent: TEvent;
    FItems: TFPList;
    FClosed: Boolean;
    FCancelled: TStringList;
    FCurrent: string;
    procedure StartLocked(Id: TJSONData);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Put(Msg: TJSONData);
    procedure Close;
    function Get(Timeout: Integer; out Msg: TJSONData; out Ended: Boolean): Boolean;
    function ChangeWaiting(const Uri: string): Boolean;
    procedure Cancel(Id: TJSONData);
    function TakeCancelled(Id: TJSONData): Boolean;
    procedure Start(Id: TJSONData);
    procedure Finish;
    function CurrentCancelled: Boolean;
  end;

type
  TOutBuf = record
    Data: RawByteString;
    Len: Integer;
  end;

function Utf8Of(C: LongWord): RawByteString;

function Hex4(const S: RawByteString; I: Integer; out V: LongWord): Boolean;

function DecodeEscapes(const S: RawByteString): RawByteString;

procedure Put(var B: TOutBuf; const S: RawByteString);

procedure WriteStr(const S: string; var B: TOutBuf);

procedure WriteJSON(D: TJSONData; var B: TOutBuf);

implementation

constructor TStreamTransport.Create(AIn, AOut: TStream);
begin
  FIn := AIn;
  FOut := AOut;
end;

function TStreamTransport.Fill: Boolean;
begin
  FPos := 0;
  FLen := FIn.Read(FBuf, SizeOf(FBuf));
  if FLen < 0 then
    FLen := 0;
  Result := FLen > 0;
end;

function TStreamTransport.ReadLine(out Line: RawByteString): Boolean;
var
  Start: Integer;
begin
  Line := '';
  repeat
    if (FPos >= FLen) and not Fill then
      Exit(Line <> '');
    Start := FPos;
    while (FPos < FLen) and (FBuf[FPos] <> 10) do
      Inc(FPos);
    if FPos > Start then
    begin
      SetLength(Line, Length(Line) + FPos - Start);
      Move(FBuf[Start], Line[Length(Line) - (FPos - Start) + 1], FPos - Start);
    end;
    if FPos < FLen then
    begin
      Inc(FPos);
      Exit(True);
    end;
  until False;
end;

function TStreamTransport.ReadBytes(N: Integer; out Data: RawByteString): Boolean;
var
  Got, Take: Integer;
begin
  SetLength(Data, N);
  Got := 0;
  while Got < N do
  begin
    if (FPos >= FLen) and not Fill then
    begin
      SetLength(Data, Got);
      Exit(False);
    end;
    Take := FLen - FPos;
    if Take > N - Got then
      Take := N - Got;
    Move(FBuf[FPos], Data[Got + 1], Take);
    Inc(FPos, Take);
    Inc(Got, Take);
  end;
  Result := True;
end;

function Utf8Of(C: LongWord): RawByteString;
begin
  if C < $80 then
    Result := Chr(C)
  else if C < $800 then
    Result := Chr($C0 or (C shr 6)) + Chr($80 or (C and $3F))
  else if C < $10000 then
    Result := Chr($E0 or (C shr 12)) + Chr($80 or ((C shr 6) and $3F)) + Chr($80 or (C and $3F))
  else
    Result := Chr($F0 or (C shr 18)) + Chr($80 or ((C shr 12) and $3F)) + Chr($80 or ((C shr 6) and $3F))
        + Chr($80 or (C and $3F));
end;

function Hex4(const S: RawByteString; I: Integer; out V: LongWord): Boolean;
var
  K, H: Integer;
begin
  V := 0;
  if I + 3 > Length(S) then
    Exit(False);
  for K := I to I + 3 do
  begin
    case S[K] of
      '0'..'9': H := Ord(S[K]) - Ord('0');
      'a'..'f': H := Ord(S[K]) - Ord('a') + 10;
      'A'..'F': H := Ord(S[K]) - Ord('A') + 10;
      else Exit(False);
    end;
    V := V * 16 + LongWord(H);
  end;
  Result := True;
end;

function DecodeEscapes(const S: RawByteString): RawByteString;
var
  I, Start: Integer;
  C, Lo: LongWord;
begin
  Result := '';
  I := 1;
  Start := 1;
  while I <= Length(S) do
  begin
    if S[I] <> '\' then
    begin
      Inc(I);
      Continue;
    end;
    if (I < Length(S)) and (S[I + 1] = 'u') and Hex4(S, I + 2, C) and (C >= $20) and (C <> $22) and (C <> $5C) then
    begin
      Result := Result + Copy(S, Start, I - Start);
      Inc(I, 6);
      if (C >= $D800) and (C <= $DBFF) and (I + 5 <= Length(S)) and (S[I] = '\') and (S[I + 1] = 'u')
          and Hex4(S, I + 2, Lo) and (Lo >= $DC00) and (Lo <= $DFFF) then
      begin
        C := $10000 + ((C - $D800) shl 10) + (Lo - $DC00);
        Inc(I, 6);
      end
      else if (C >= $D800) and (C <= $DFFF) then
        C := $FFFD;
      Result := Result + Utf8Of(C);
      Start := I;
    end
    else
      Inc(I, 2);
  end;
  Result := Result + Copy(S, Start, MaxInt);
end;

procedure Put(var B: TOutBuf; const S: RawByteString);
var
  N: Integer;
begin
  N := Length(S);
  if N = 0 then
    Exit;
  if B.Len + N > Length(B.Data) then
    SetLength(B.Data, 2 * (B.Len + N) + 256);
  Move(S[1], B.Data[B.Len + 1], N);
  Inc(B.Len, N);
end;

procedure WriteStr(const S: string; var B: TOutBuf);
const
  Hex = '0123456789abcdef';
var
  I, Start: Integer;
  C: Char;
  Esc: RawByteString;
begin
  Put(B, '"');
  Start := 1;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    case C of
      '"': Esc := '\"';
      '\': Esc := '\\';
      #10: Esc := '\n';
      #13: Esc := '\r';
      #9: Esc := '\t';
      #8: Esc := '\b';
      #12: Esc := '\f';
      #0..#7, #11, #14..#31: Esc := '\u00' + Hex[Ord(C) shr 4 + 1] + Hex[Ord(C) and 15 + 1];
      else Continue;
    end;
    Put(B, Copy(S, Start, I - Start));
    Put(B, Esc);
    Start := I + 1;
  end;
  Put(B, Copy(S, Start, MaxInt));
  Put(B, '"');
end;

procedure WriteJSON(D: TJSONData; var B: TOutBuf);
var
  I: Integer;
begin
  case D.JSONType of
    jtNull: Put(B, 'null');
    jtBoolean:
      if D.AsBoolean then
        Put(B, 'true')
      else
        Put(B, 'false');
    jtNumber:
      if D is TJSONFloatNumber then
        Put(B, FloatToStr(D.AsFloat, DefaultFormatSettings))
      else
        Put(B, IntToStr(D.AsInt64));
    jtString: WriteStr(D.AsString, B);
    jtArray: begin
      Put(B, '[');
      for I := 0 to D.Count - 1 do
      begin
        if I > 0 then
          Put(B, ',');
        WriteJSON(D.Items[I], B);
      end;
      Put(B, ']');
    end;
    jtObject: begin
      Put(B, '{');
      for I := 0 to D.Count - 1 do
      begin
        if I > 0 then
          Put(B, ',');
        WriteStr(TJSONObject(D).Names[I], B);
        Put(B, ':');
        WriteJSON(D.Items[I], B);
      end;
      Put(B, '}');
    end;
  end;
end;

function TStreamTransport.Read: TJSONData;
var
  Line, Body: RawByteString;
  Length_, I, Code: Integer;
  Name, Value: string;
begin
  repeat
    Length_ := -1;
    repeat
      if not ReadLine(Line) then
        Exit(nil);
      while (Line <> '') and (Line[Length(Line)] in [#13, #10]) do
        SetLength(Line, Length(Line) - 1);
      if Line = '' then
        Break;
      I := Pos(':', Line);
      if I > 0 then
      begin
        Name := LowerCase(Trim(Copy(Line, 1, I - 1)));
        Value := Trim(Copy(Line, I + 1, MaxInt));
      end
      else
      begin
        Name := LowerCase(Trim(Line));
        Value := '';
      end;
      if Name = 'content-length' then
      begin
        Val(Value, Length_, Code);
        if (Code <> 0) or (Length_ < 0) then
          Length_ := -1;
      end;
    until False;
    if Length_ < 0 then
      Continue;
    if not ReadBytes(Length_, Body) then
      Exit(nil);
    try
      Exit(GetJSON(DecodeEscapes(Body)));
    except
      on E: Exception do
        Log('invalid JSON ignored: ' + E.Message);
    end;
  until False;
end;

procedure TStreamTransport.Send(Msg: TJSONObject);
var
  Body, Head: RawByteString;
  Buf: TOutBuf;
begin
  Buf.Data := '';
  Buf.Len := 0;
  WriteJSON(Msg, Buf);
  Body := Copy(Buf.Data, 1, Buf.Len);
  Head := 'Content-Length: ' + IntToStr(Length(Body)) + #13#10#13#10;
  FOut.WriteBuffer(Head[1], Length(Head));
  if Body <> '' then
    FOut.WriteBuffer(Body[1], Length(Body));
end;

constructor TInbox.Create;
begin
  FLock := TCriticalSection.Create;
  FEvent := TEvent.Create(nil, True, False, '');
  FItems := TFPList.Create;
  FCancelled := TStringList.Create;
  FCancelled.Sorted := True;
  FCancelled.Duplicates := dupIgnore;
end;

destructor TInbox.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    TObject(FItems[I]).Free;
  FItems.Free;
  FCancelled.Free;
  FEvent.Free;
  FLock.Free;
  inherited;
end;

procedure TInbox.Put(Msg: TJSONData);
begin
  FLock.Enter;
  try
    FItems.Add(Msg);
    FEvent.SetEvent;
  finally
    FLock.Leave;
  end;
end;

procedure TInbox.Close;
begin
  FLock.Enter;
  try
    FClosed := True;
    FEvent.SetEvent;
  finally
    FLock.Leave;
  end;
end;

function TInbox.Get(Timeout: Integer; out Msg: TJSONData; out Ended: Boolean): Boolean;
var
  W: Cardinal;
begin
  Msg := nil;
  Ended := False;
  repeat
    FLock.Enter;
    try
      if FItems.Count > 0 then
      begin
        Msg := TJSONData(FItems[0]);
        FItems.Delete(0);
        if (Msg is TJSONObject) and (TJSONObject(Msg).Find('method') <> nil) then
          StartLocked(TJSONObject(Msg).Find('id'))
        else
          FCurrent := '';
        if (FItems.Count = 0) and not FClosed then
          FEvent.ResetEvent;
        Exit(True);
      end;
      if FClosed then
      begin
        Ended := True;
        Exit(True);
      end;
      FEvent.ResetEvent;
    finally
      FLock.Leave;
    end;
    if Timeout < 0 then
      W := INFINITE
    else
      W := Timeout;
    if FEvent.WaitFor(W) <> wrSignaled then
      Exit(False);
  until False;
end;

function TInbox.ChangeWaiting(const Uri: string): Boolean;
var
  I: Integer;
  M: TJSONData;
  P, TD: TJSONData;
begin
  Result := False;
  FLock.Enter;
  try
    for I := 0 to FItems.Count - 1 do
    begin
      M := TJSONData(FItems[I]);
      if not (M is TJSONObject) or (TJSONObject(M).Get('method', '') <> 'textDocument/didChange') then
        Continue;
      P := TJSONObject(M).Find('params');
      if not (P is TJSONObject) then
        Continue;
      TD := TJSONObject(P).Find('textDocument');
      if (TD is TJSONObject) and (TJSONObject(TD).Get('uri', '') = Uri) then
        Exit(True);
    end;
  finally
    FLock.Leave;
  end;
end;

{ a cancel is kept only for a request still waiting or being handled: an answered request is not cancelled anyway }
procedure TInbox.Cancel(Id: TJSONData);
var
  I: Integer;
  M: TJSONData;
  Key: string;
begin
  Key := IdKey(Id);
  FLock.Enter;
  try
    if Key = FCurrent then
    begin
      FCancelled.Add(Key);
      Exit;
    end;
    for I := 0 to FItems.Count - 1 do
    begin
      M := TJSONData(FItems[I]);
      if (M is TJSONObject) and (TJSONObject(M).Find('method') <> nil) and (TJSONObject(M).Find('id') <> nil) and
          (IdKey(TJSONObject(M).Find('id')) = Key) then
      begin
        FCancelled.Add(Key);
        Exit;
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

function TInbox.TakeCancelled(Id: TJSONData): Boolean;
var
  I: Integer;
begin
  FLock.Enter;
  try
    I := FCancelled.IndexOf(IdKey(Id));
    Result := I >= 0;
    if Result then
      FCancelled.Delete(I);
  finally
    FLock.Leave;
  end;
end;

procedure TInbox.StartLocked(Id: TJSONData);
begin
  if (Id = nil) or (Id.JSONType = jtNull) then
    FCurrent := ''
  else
    FCurrent := IdKey(Id);
end;

procedure TInbox.Start(Id: TJSONData);
begin
  FLock.Enter;
  try
    StartLocked(Id);
  finally
    FLock.Leave;
  end;
end;

procedure TInbox.Finish;
var
  I: Integer;
begin
  FLock.Enter;
  try
    if FCurrent <> '' then
    begin
      I := FCancelled.IndexOf(FCurrent);
      if I >= 0 then
        FCancelled.Delete(I);
    end;
    FCurrent := '';
  finally
    FLock.Leave;
  end;
end;

function TInbox.CurrentCancelled: Boolean;
begin
  FLock.Enter;
  try
    Result := (FCurrent <> '') and (FCancelled.IndexOf(FCurrent) >= 0);
  finally
    FLock.Leave;
  end;
end;

end.
