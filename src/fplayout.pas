unit fplayout;
{$mode objfpc}
{$H+}

interface

uses
  SysUtils;

{ A document is a sequence of verbatim text spans separated by choices.
  A choice prints the original gap [First, Next) or a newline and indentation.
  Positions are 1-based byte offsets. Width and indentation count characters. }
type
  TChoice = record
    First, Next, Penalty: SizeInt;
    Fallback: Boolean;
  end;
  TLayoutDoc = class
  private
    Text: string;
    Choices: array of TChoice;
    Count: SizeInt;
  public
    constructor Create(const AText: string);
    procedure BreakAt(First, Next, Penalty: SizeInt; Fallback: Boolean = False);
    function Render(Width, Indent: SizeInt): TStringArray;
  end;

implementation

uses
  fpenc;

type
  TMeasure = record
    Column, Overflow, Breaks, Penalty: SizeInt;
    Balance: Int64;
    LastBreak: SizeInt;
  end;
  TFrontier = array of TMeasure;

constructor TLayoutDoc.Create(const AText: string);
begin
  Text := AText;
end;

procedure TLayoutDoc.BreakAt(First, Next, Penalty: SizeInt; Fallback: Boolean);
begin
  Assert((First <= Next) and (Next <= Length(Text)));
  Assert((Count = 0) or (Choices[Count - 1].Next < First));
  if Count = Length(Choices) then
    SetLength(Choices, Count * 2 + 16);
  Choices[Count].First := First;
  Choices[Count].Next := Next;
  Choices[Count].Penalty := Penalty;
  Choices[Count].Fallback := Fallback;
  Inc(Count);
end;

function Cheaper(const A, B: TMeasure): Boolean;
begin
  if A.Overflow <> B.Overflow then
    Exit(A.Overflow < B.Overflow);
  if A.Breaks <> B.Breaks then
    Exit(A.Breaks < B.Breaks);
  if A.Penalty <> B.Penalty then
    Exit(A.Penalty < B.Penalty);
  Result := A.Balance < B.Balance;
end;

{ Charge each character once. Beyond Width all further characters have the
  same cost, so all overfull columns can share one state. The final tie
  breaker is the sum of squared (capped) line lengths. }
procedure Extend(var M: TMeasure; Chars, Width: SizeInt);
var
  Col: SizeInt;
begin
  Col := M.Column + Chars;
  if Col > Width then
  begin
    Inc(M.Overflow, Col - Width);
    Col := Width;
  end;
  Inc(M.Balance, Int64(Col) * Col - Int64(M.Column) * M.Column);
  M.Column := Col;
end;

{ A Pretty Expressive Printer, section 6, specialized to a sequence of
  flat-or-break choices. A shorter last line can never pay more for the
  same suffix. Keep only strictly improving costs in increasing column
  order. There are at most Width + 1 live measures, even for a large array. }
function TLayoutDoc.Render(Width, Indent: SizeInt): TStringArray;
var
  Live, Dest, Temp: TFrontier;
  Previous: array of SizeInt;
  I, J, N, Used, Stop, Span, Gap, Last: SizeInt;
  M: TMeasure;
  Padding: string;

procedure Keep(const Candidate: TMeasure);
begin
  if Used > 0 then
  begin
    Assert(Dest[Used - 1].Column <= Candidate.Column);
    if not Cheaper(Candidate, Dest[Used - 1]) then
      Exit;
    if Dest[Used - 1].Column = Candidate.Column then
      Dec(Used);
  end;
  if Used = Length(Dest) then
    SetLength(Dest, 2 * Used + 8);
  Dest[Used] := Candidate;
  Inc(Used);
end;
begin
  Result := nil;
  if (Count = 0) or (Width <= Indent) then
    Exit([Text]);
  SetLength(Previous, Count);
  SetLength(Live, 1);
  Live[0].LastBreak := -1;
  Extend(Live[0], Utf8Length(Text, 1, Choices[0].First - 1), Width);
  N := 1;
  for I := 0 to Count - 1 do
  begin
    if I + 1 < Count then
      Stop := Choices[I + 1].First
    else
      Stop := Length(Text) + 1;
    Gap := Choices[I].Next - Choices[I].First;
    Span := Utf8Length(Text, Choices[I].Next, Stop - 1);
    Used := 0;
    { All broken alternatives restart at the same column. Only the cheapest
      prefix can win. Avoid stranding a prefix before an oversized atom. }
    if (Live[0].Column + Gap > Indent) and (not Choices[I].Fallback or (Indent + Span <= Width)) then
    begin
      M := Live[N - 1];
      Previous[I] := M.LastBreak;
      M.LastBreak := I;
      Inc(M.Breaks);
      Inc(M.Penalty, Choices[I].Penalty);
      M.Column := 0;
      Extend(M, Indent + Span, Width);
      Keep(M);
    end;
    for J := 0 to N - 1 do
    begin
      M := Live[J];
      Extend(M, Gap + Span, Width);
      Keep(M);
    end;
    Temp := Live;
    Live := Dest;
    Dest := Temp;
    N := Used;
  end;

  { Materialize just the winning path, walking its breaks backwards. }
  M := Live[N - 1];
  if M.Breaks = 0 then
    Exit([Text]);
  SetLength(Result, M.Breaks + 1);
  Padding := StringOfChar(' ', Indent);
  Last := M.LastBreak;
  Stop := Length(Text) + 1;
  for I := High(Result) downto 1 do
  begin
    Result[I] := Padding + Copy(Text, Choices[Last].Next, Stop - Choices[Last].Next);
    Stop := Choices[Last].First;
    Last := Previous[Last];
  end;
  Result[0] := Copy(Text, 1, Stop - 1);
end;

end.
