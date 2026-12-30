unit Ghbdtn.LineBuffer;

interface

const
  MaxLineChars = 512;

type
  { Tracks the text typed since the last caret movement or line break so
    line-tail typography fixes, short-word lookback and double-Ctrl line
    conversion can inspect and update it. }
  TTypedLine = record
  private
    FText: string;
  public
    procedure Clear;
    procedure Append(AChar: Char);
    procedure RemoveLastChar;
    procedure ReplaceTail(AOldLength: Integer; const ANewText: string);
    procedure NoteDelimiter(AClearsLine, AIsSpace: Boolean; APunctuation: Char);
    function IsEmpty: Boolean; inline;
    function CharLength: Integer; inline;
    function LastChar: Char; inline;
    function TailCopy(ALength: Integer): string;
    function HasLetter: Boolean;
    function TryLastWordBeforeSpaces(out AWord, AOriginal,
      AConverted: string): Boolean;
    function TryTrailingSymbolRun(out AOriginal, AConverted: string): Boolean;
    property Text: string read FText write FText;
  end;

implementation

uses
  System.SysUtils,
  System.Character,
  Ghbdtn.Analyzer,
  Ghbdtn.Layout;

procedure TTypedLine.Clear;
begin
  FText := '';
end;

procedure TTypedLine.Append(AChar: Char);
begin
  FText := FText + AChar;
  if System.Length(FText) > MaxLineChars then
    Delete(FText, 1, System.Length(FText) - MaxLineChars);
end;

procedure TTypedLine.RemoveLastChar;
begin
  if FText <> '' then
    Delete(FText, System.Length(FText), 1);
end;

procedure TTypedLine.ReplaceTail(AOldLength: Integer; const ANewText: string);
begin
  if (AOldLength < 0) or (AOldLength > System.Length(FText)) then
  begin
    FText := '';
    Exit;
  end;
  Delete(FText, System.Length(FText) - AOldLength + 1, AOldLength);
  FText := FText + ANewText;
  if System.Length(FText) > MaxLineChars then
    Delete(FText, 1, System.Length(FText) - MaxLineChars);
end;

procedure TTypedLine.NoteDelimiter(AClearsLine, AIsSpace: Boolean;
  APunctuation: Char);
begin
  if AClearsLine then
    FText := ''
  else if APunctuation <> #0 then
    Append(APunctuation)
  else if AIsSpace then
    Append(' ');
end;

function TTypedLine.IsEmpty: Boolean;
begin
  Result := FText = '';
end;

function TTypedLine.CharLength: Integer;
begin
  Result := System.Length(FText);
end;

function TTypedLine.LastChar: Char;
begin
  if FText = '' then
    Result := #0
  else
    Result := FText[System.Length(FText)];
end;

function TTypedLine.TailCopy(ALength: Integer): string;
begin
  if (ALength <= 0) or (ALength > System.Length(FText)) then
    Exit('');
  Result := Copy(FText, System.Length(FText) - ALength + 1, ALength);
end;

function TTypedLine.HasLetter: Boolean;
var
  I: Integer;
begin
  for I := 1 to System.Length(FText) do
    if FText[I].IsLetter then
      Exit(True);
  Result := False;
end;

function TTypedLine.TryLastWordBeforeSpaces(out AWord, AOriginal,
  AConverted: string): Boolean;
var
  Tail, WordEnd, WordStart, I: Integer;
  HasAlpha: Boolean;
begin
  Result := False;
  AWord := '';
  AOriginal := '';
  AConverted := '';
  Tail := System.Length(FText);
  WordEnd := Tail;
  while (WordEnd > 0) and CharInSet(FText[WordEnd], [' ', #9]) do
    Dec(WordEnd);
  if (WordEnd = 0) or (WordEnd = Tail) then
    Exit;
  WordStart := WordEnd;
  while (WordStart > 1) and
        not CharInSet(FText[WordStart - 1], [' ', #9, #10, #13]) do
    Dec(WordStart);
  HasAlpha := False;
  for I := WordStart to WordEnd do
    if FText[I].IsLetter then
    begin
      HasAlpha := True;
      Break;
    end;
  if not HasAlpha then
    Exit;
  AWord := Copy(FText, WordStart, WordEnd - WordStart + 1);
  AOriginal := Copy(FText, WordStart, Tail - WordStart + 1);
  AConverted := ConvertStringSwap(AWord) + Copy(FText, WordEnd + 1, Tail - WordEnd);
  if AConverted = AOriginal then
  begin
    AWord := '';
    AOriginal := '';
    AConverted := '';
    Exit;
  end;
  Result := True;
end;

function TTypedLine.TryTrailingSymbolRun(out AOriginal,
  AConverted: string): Boolean;
var
  RunStart: Integer;
begin
  Result := False;
  AOriginal := '';
  AConverted := '';
  RunStart := System.Length(FText) + 1;
  while (RunStart > 1) and IsCaretSymbolChar(FText[RunStart - 1]) do
    Dec(RunStart);
  if RunStart > System.Length(FText) then
    Exit;
  AOriginal := Copy(FText, RunStart, MaxInt);
  AConverted := ConvertStringSwap(AOriginal);
  if AConverted = AOriginal then
  begin
    AOriginal := '';
    AConverted := '';
    Exit;
  end;
  Result := True;
end;

end.
