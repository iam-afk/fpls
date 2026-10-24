unit objfpc;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
{$modeswitch typehelpers}
{$modeswitch nestedprocvars}

interface

uses
  SysUtils, Classes, Math;

type
  EBig = class(Exception);
  TBase = class;
  TBaseClass = class of TBase;
  IShape = interface
    ['{6B8F1E2A-0C3D-4E5F-8A9B-1C2D3E4F5A6B}']
    function Area: Double;
  end;
  TColor = (clRed = 1, clGreen := 5, clBlue);
  TBytes2 = array of Byte;
  TCallback = procedure(X: Integer) of object;
  TPlain = procedure(X: Integer); cdecl;
  TNested = function: Integer is nested;
  TMyInt = type Integer;
  TBase = class(TInterfacedObject, IShape)
  strict private
    FItems: array of Integer;
    function GetItem(Index: Integer): Integer;
    procedure SetItem(Index: Integer; Value: Integer);
  protected
    const Limit = 10;
    type TInner = record A: Integer; end;
    class var Count: Integer;
  public
    constructor Create(AX: Integer = 1; const AName: string = ''); virtual;
    destructor Destroy; override;
    function Area: Double; virtual; abstract;
    class function Make: TBase; static;
    procedure Fill(out N: Integer; constref S: string);
    procedure Log(const Args: array of const); overload;
    procedure Log(const S: string); overload;
    property Items[Index: Integer]: Integer read GetItem write SetItem; default;
    property Size: Integer index 3 read GetItem stored False default 0;
    class property Total: Integer read Count;
  private
    FName: string;
  published
    property Name: string read FName write FName;
  end;
  TPoint2 = record
  private
    FX: Integer;
  public
    class operator +(const A, B: TPoint2): TPoint2;
    function Len: Integer;
    property X: Integer read FX;
  end;
  TIntHelper = type helper for Integer
    function Twice: Integer;
  end;
  TBaseHelper = class helper for TBase
    procedure Hello;
  end;
  generic TBox<T> = class
    Value: T;
  end;
  TIntBox = specialize TBox<Integer>;

const
  Old = 1 deprecated 'use New';
  New = 2;

resourcestring
  SHello = 'hello';

threadvar
  Depth: Integer;

var
  Counter: Integer = 0;

operator * (const A: TPoint2; K: Integer) R: TPoint2;
generic function Max<T>(A, B: T): T;
function Sum(A: Integer; B: Integer = 2): Integer; inline;

implementation

function TBase.GetItem(Index: Integer): Integer;
begin
  Result := FItems[Index];
end;

procedure TBase.SetItem(Index: Integer; Value: Integer);
begin
  if Index >= Length(FItems) then
    SetLength(FItems, Index + 1);
  FItems[Index] := Value;
end;

constructor TBase.Create(AX: Integer; const AName: string);
begin
  inherited Create;
  FName := AName;
  Items[0] := AX;
end;

destructor TBase.Destroy;
begin
  inherited;
end;

class function TBase.Make: TBase;
begin
  Result := nil;
end;

procedure TBase.Fill(out N: Integer; constref S: string);
var
  C: Char;
  I: Integer;
begin
  N := 0;
  for C in S do
    Inc(N);
  for I := 0 to 3 do
    N += I;
  case N of
    0: N := 1;
  otherwise
    N := 2;
  end;
end;

procedure TBase.Log(const Args: array of const);
begin
  WriteLn(Length(Args));
end;

procedure TBase.Log(const S: string);
var
  O: TObject;
begin
  O := Self;
  try
    try
      if O is TBase then
        (O as TBase).Items[1] := 2;
      WriteLn(string.Join(',', ['a', 'b']), S);
    except
      on E: EBig do
        raise;
      on EConvertError do
        WriteLn('conv');
    else
      raise EBig.Create('x') at nil;
    end;
  finally
    Inc(Count);
  end;
end;

class operator TPoint2.+(const A, B: TPoint2): TPoint2;
begin
  Result.FX := A.FX + B.FX;
end;

function TPoint2.Len: Integer;
begin
  Result := Abs(FX) ** 1 * 2;
end;

function TIntHelper.Twice: Integer;
begin
  Result := Self * 2;
end;

procedure TBaseHelper.Hello;
begin
  Log('hello');
end;

operator * (const A: TPoint2; K: Integer) R: TPoint2;
begin
  R.FX := A.FX * K;
end;

generic function Max<T>(A, B: T): T;
begin
  if A > B then
    Result := A
  else
    Result := B;
end;

function Sum(A: Integer; B: Integer): Integer;
begin
  Result := A + B + specialize Max<Integer>(%101, &17);
end;

initialization
  Counter := 1;
finalization
  Counter := 0;
end.
