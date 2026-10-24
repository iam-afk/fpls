program tp7lexcli;

{$mode objfpc}{$H+}

uses
  SysUtils, tp7enc, tp7lex, tp7chain;

function Escape(const Bytes: RawByteString): string;
var
  C: Char;
begin
  Result := '';
  for C in Bytes do
    if (C >= ' ') and (C <= '~') and (C <> '\') then
      Result := Result + C
    else
      Result := Result + '\x' + IntToHex(Ord(C), 2);
end;

procedure Dump(const Src: string; const Tokens: TTokens);
var
  T: TToken;
  Col: SizeInt;
begin
  for T in Tokens do
  begin
    Col := Utf8Length(Src, T.Pos - T.Col + 1, T.Pos - 1) + 1;
    WriteLn(TokenKindNames[T.Kind], ' ', T.Line, ':', Col, ' ', Escape(Utf8ToCp866(T.Text)));
  end;
end;

procedure Check(const Src: string; const Tokens: TTokens);
var
  T: TToken;
  Errors: Integer;
begin
  Errors := 0;
  for T in Tokens do
    if T.Kind = tkError then
      Inc(Errors);
  Write(Length(Tokens), ' tokens, ', Length(Significant(Tokens)), ' significant, ', Errors, ' errors, roundtrip ');
  if JoinText(Tokens) = Src then
    WriteLn('OK')
  else
    WriteLn('BROKEN');
  for T in Tokens do
    if T.Kind = tkError then
      WriteLn('   ERROR ', T.Line, ':', T.Col, ' ', Escape(Utf8ToCp866(T.Text)));
end;

var
  Src, Mode, Path, Chain: string;
  T: TToolchain;
  Tokens: TTokens;
  I: Integer;
begin
  Mode := '--check';
  Path := '';
  Chain := '';
  I := 1;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--toolchain') and (I < ParamCount) then
    begin
      Inc(I);
      Chain := ParamStr(I);
    end
    else if Copy(ParamStr(I), 1, 2) = '--' then
      Mode := ParamStr(I)
    else
      Path := ParamStr(I);
    Inc(I);
  end;
  if Path = '' then
  begin
    WriteLn('usage: tp7lex [--dump|--check] [--toolchain DIR] FILE.PAS');
    Halt(1);
  end;
  T := CommandLineToolchain(Chain);
  try
    Src := ReadToolchainSource(T, Path);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'error: ', E.Message);
      Halt(1);
    end;
  end;
  Tokens := Lex(Src, DetectDialect(Src, ToolchainDialect(T)));
  if Mode = '--dump' then
    Dump(Src, Tokens)
  else if Mode = '--check' then
    Check(Src, Tokens)
  else
  begin
    WriteLn(StdErr, 'error: unknown option ', Mode);
    Halt(1);
  end;
end.
