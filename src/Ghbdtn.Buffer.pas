unit Ghbdtn.Buffer;

interface

uses
  System.SysUtils,
  Ghbdtn.Layout;

const
  MaxWordBufferLength = 128;

type
  TInputBuffer = class
  private
    FChars: array[0..MaxWordBufferLength - 1] of Char;
    FLength: Integer;
    FOverflowed: Boolean;
    FInputLang: TLangKind;
    function GetBufferText: string;
    function GetBufferLength: Integer;
  public
    constructor Create;
    procedure Clear;
    procedure AddChar(AChar: Char; ALang: TLangKind);
    procedure RemoveLastChar;

    property BufferText: string read GetBufferText;
    property InputLang: TLangKind read FInputLang write FInputLang;
    property Overflowed: Boolean read FOverflowed;
    function IsEmpty: Boolean;
    property BufferLength: Integer read GetBufferLength;
  end;

implementation

constructor TInputBuffer.Create;
begin
  inherited Create;
  Clear;
end;

procedure TInputBuffer.Clear;
begin
  FLength := 0;
  FOverflowed := False;
  FInputLang := lkUnknown;
end;

procedure TInputBuffer.AddChar(AChar: Char; ALang: TLangKind);
begin
  if FLength = 0 then
    FInputLang := ALang;
  if FOverflowed or (FLength >= MaxWordBufferLength) then
  begin
    FOverflowed := True;
    Exit;
  end;
  FChars[FLength] := AChar;
  Inc(FLength);
end;

procedure TInputBuffer.RemoveLastChar;
begin
  if FOverflowed then
  begin
    Clear;
    Exit;
  end;
  if FLength > 0 then
    Dec(FLength);
  if FLength = 0 then
    FInputLang := lkUnknown;
end;

function TInputBuffer.IsEmpty: Boolean;
begin
  Result := FLength = 0;
end;

function TInputBuffer.GetBufferLength: Integer;
begin
  Result := FLength;
end;

function TInputBuffer.GetBufferText: string;
begin
  if FLength = 0 then
    Exit('');
  SetString(Result, PChar(@FChars[0]), FLength);
end;

end.
