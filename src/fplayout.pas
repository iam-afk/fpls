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
    First, Next, Depth, Penalty: SizeInt;
    Fallback: Boolean;
    Op: string;
  end;
  TLayoutDoc = class
  private
    Text: string;
    Choices: array of TChoice;
    Count: SizeInt;
  public
    constructor Create(const AText: string);
    procedure BreakAt(First, Next, Depth, Penalty: SizeInt; Fallback: Boolean = False; const Op: string = '');
    function Render(Width, Indent: SizeInt): TStringArray;
  end;

implementation

uses
  fpenc;

type
  TMeasure = record
    Column, Overflow, Breaks, Penalty: SizeInt;
    Balance: Int64;
    { Shallowest operator left inline since LastBreak, and whether a
      continuation of the same operator chain is still possible. }
    LastBreak, MinOpDepth: SizeInt;
    SameChain: Boolean;
  end;
  TFrontier = array of TMeasure;

constructor TLayoutDoc.Create(const AText: string);
begin
  Text := AText;
end;

procedure TLayoutDoc.BreakAt(First, Next, Depth, Penalty: SizeInt; Fallback: Boolean; const Op: string);
begin
  Assert((First <= Next) and (Next <= Length(Text)));
  Assert((Count = 0) or (Choices[Count - 1].Next < First));
  if Count = Length(Choices) then
    SetLength(Choices, Count * 2 + 16);
  Choices[Count].First := First;
  Choices[Count].Next := Next;
  Choices[Count].Depth := Depth;
  Choices[Count].Op := Op;
  Choices[Count].Penalty := Penalty;
  Choices[Count].Fallback := Fallback;
  Inc(Count);
end;

function Cheaper(const A, B: TMeasure): Boolean;
begin
  if A.Overflow <> B.Overflow then
    Exit(A.Overflow < B.Overflow);
  if A.Penalty <> B.Penalty then
    Exit(A.Penalty < B.Penalty);
  if A.Breaks <> B.Breaks then
    Exit(A.Breaks < B.Breaks);
  if A.Balance <> B.Balance then
    Exit(A.Balance < B.Balance);
  Result := A.Column < B.Column;
end;

{ Beyond Width each character adds one to overflow. Cap the column when
  accumulating the sum of squared line lengths. }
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

{ At depth zero two matching "and" breaks cost 8 + 8 - 3, just below
  the 14 for a comma inside a call. A line that starts and ends inside
  different operands also pays for crossing their outer operator. }
function BreakCost(const M: TMeasure; const Choices: array of TChoice; I: SizeInt): SizeInt;
const
  LineCost = 6;
  DepthCost = 8;
  RepeatDiscount = 3;
  SplitOperands = 10;
var
  Prev: SizeInt;
begin
  Result := LineCost + DepthCost * Choices[I].Depth + Choices[I].Penalty;
  Prev := M.LastBreak;
  if Prev < 0 then
    Exit;
  if (M.MinOpDepth < Choices[Prev].Depth) and (M.MinOpDepth < Choices[I].Depth) then
    Inc(Result, SplitOperands)
  else if M.SameChain and (Choices[I].Op <> '') and (Choices[I].Depth = Choices[Prev].Depth)
      and (Choices[I].Op = Choices[Prev].Op) then
    Dec(Result, RepeatDiscount);
end;

{ A Pretty Expressive Printer, section 6, specialized to a sequence of
  flat-or-break choices. Prune by cost and column only when the histories
  give identical costs for every suffix. A break resets that history. }
function TLayoutDoc.Render(Width, Indent: SizeInt): TStringArray;
var
  Live: TFrontier;
  Previous: array of SizeInt;
  I, J, N, Used, Stop, Span, Gap, Last: SizeInt;
  M, Best: TMeasure;
  Padding: string;
  CanBreak: Boolean;

function SameContext(const A, B: TMeasure): Boolean;
begin
  Result := (A.LastBreak >= 0) and (B.LastBreak >= 0) and (A.MinOpDepth = B.MinOpDepth)
      and (A.SameChain = B.SameChain) and (Choices[A.LastBreak].Depth = Choices[B.LastBreak].Depth)
      and (Choices[A.LastBreak].Op = Choices[B.LastBreak].Op);
end;

procedure Keep(const Candidate: TMeasure);
begin
  { Longest line first. A new, shorter candidate can dominate its neighbors. }
  while (Used > 0) and SameContext(Live[Used - 1], Candidate) and not Cheaper(Live[Used - 1], Candidate) do
    Dec(Used);
  if Used = Length(Live) then
    SetLength(Live, 2 * Used);
  Live[Used] := Candidate;
  Inc(Used);
end;
begin
  Result := nil;
  if (Count = 0) or (Width <= Indent) then
    Exit([Text]);
  SetLength(Previous, Count);
  SetLength(Live, 8);
  Live[0].LastBreak := -1;
  Extend(Live[0], Utf8Length(Text, 1, Choices[0].First - 1), Width);
  N := 1;
  Best := Default(TMeasure);
  for I := 0 to Count - 1 do
  begin
    if I + 1 < Count then
      Stop := Choices[I + 1].First
    else
      Stop := Length(Text) + 1;
    Gap := Choices[I].Next - Choices[I].First;
    Span := Utf8Length(Text, Choices[I].Next, Stop - 1);
    Used := 0;
    CanBreak := (Live[N - 1].Column + Gap > Indent) and (not Choices[I].Fallback or (Indent + Span <= Width));
    for J := 0 to N - 1 do
    begin
      M := Live[J];
      if CanBreak then
      begin
        Inc(M.Penalty, BreakCost(M, Choices, I));
        if (J = 0) or Cheaper(M, Best) then
          Best := M;
        { If the flat span overflows, breaking here strictly reduces
          overflow from this same prefix and leaves a shorter line. }
        if M.Column + Gap + Span > Width then
          Continue;
        M := Live[J];
      end;
      if M.LastBreak >= 0 then
      begin
        if (Choices[I].Depth < Choices[M.LastBreak].Depth) or ((Choices[I].Depth = Choices[M.LastBreak].Depth)
            and (Choices[I].Op <> Choices[M.LastBreak].Op)) then
          M.SameChain := False;
        if (Choices[I].Op <> '') and (Choices[I].Depth < M.MinOpDepth) then
          M.MinOpDepth := Choices[I].Depth;
      end;
      Extend(M, Gap + Span, Width);
      Keep(M);
    end;
    if CanBreak then
    begin
      Previous[I] := Best.LastBreak;
      Best.LastBreak := I;
      Best.MinOpDepth := High(SizeInt);
      Best.SameChain := True;
      Inc(Best.Breaks);
      Best.Column := 0;
      Extend(Best, Indent + Span, Width);
      Keep(Best);
    end;
    N := Used;
  end;

  { Materialize just the winning path, walking its breaks backwards. }
  M := Live[0];
  for J := 1 to N - 1 do
    if Cheaper(Live[J], M) then
      M := Live[J];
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
