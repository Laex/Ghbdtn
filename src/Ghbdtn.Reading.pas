unit Ghbdtn.Reading;

{ How plausible a typed word is as text of one language. A reading has a cost
  in quarter-bits (4 points = 1 bit), the negated log of how likely the text
  is: the letter model gives every string a cost, and a word of the frequency
  list is never costlier than its share of running text makes it.

  Several keys of the English layout type Russian letters: , . ; ' [ ] and
  the shifted forms of those. Read as English they are punctuation at the edge
  of a word, read as Russian they are letters. The English reading may give
  up any of them at a price; the Russian reading keeps them. }

interface

uses
  Ghbdtn.Layout;

type
  TReading = record
    // False when nothing but punctuation keys is left to read.
    Valid: Boolean;
    // The cost of the text with the edge keys given up included.
    Cost: Integer;
    // The cost of the text alone.
    PlainCost: Integer;
    // The text is a word of the frequency list.
    Listed: Boolean;
    // The text the cost was measured on, without the edge keys given up.
    Core: string;
  end;

{ ALower is a lowercase text as typed on the English layout, or converted to
  it from the Russian layout. }
function ReadAsEnglish(const ALower: string): TReading;

{ ALower is a lowercase text as typed on the Russian layout, or converted to
  it from the English layout. }
function ReadAsRussian(const ALower: string): TReading;

{ ATypedLower is a lowercase text typed on the English layout. Its Russian
  reading may leave any of the edge keys that type Russian letters as the
  punctuation they are on the English layout ("[ghbdtn]" is "[привет]", not
  "хприветъ"), at a price. AStart and AStop are the first and the last
  character of ATypedLower that are read as Russian; Core is that part
  converted. }
function ReadAsRussianKeepingEdges(const ATypedLower: string;
  out AStart, AStop: Integer): TReading;

{ AWord is a Russian word as typed, whose last letter is on the key of a
  punctuation mark of the English layout. When the word reads better as a
  shorter word followed by that mark, APunct is the mark: a word switched to
  Russian before its end leaves the mark's key on the Russian layout, where
  it is a letter. A final "х" is left alone: many Russian words end with it. }
function TryRussianTrailingPunctuation(const AWord: string;
  out APunct: Char): Boolean;

implementation

uses
  System.SysUtils,
  System.Character,
  Ghbdtn.LetterModel,
  Ghbdtn.WordFreq;

const
  // What it costs the English reading to treat an edge key as punctuation.
  // A comma or a period after a word is common. The other keys are rare: the
  // price has to clear the switch margin even when the letters left behind
  // are a very frequent English word ("to`" is "ещё", and "to" costs 24).
  CommaPunctuationCost = 16;
  KeyPunctuationCost = 48;
  // What it costs the Russian reading to treat a final "," or "." key as the
  // mark of the English layout. Typed after a Russian word that key is far
  // more often the letter "б" or "ю", and a common ending such as "-ию" or
  // "-ую" must not lose to a shorter stem followed by a mark.
  RussianCommaPunctuationCost = 40;
  // Extra cost when a Russian word ends in an unexpected capital letter after
  // lowercase letters ("словоЖ" typed from "слово:").
  TrailingCapitalPenalty = 24;
  // Maximum punctuation keys trimmed per edge so pathological inputs like
  // ".....a....." cannot trigger cubic work.
  MaxEdgeTrim = 4;
  // Quarter-bit penalty for joining two known words with a hyphen.
  CompoundHyphenCost = 8;

function ReadWord(const AWord: string; ALang: TLangKind): TReading;
var
  Listed, DashPos, LeftCost, RightCost, CompoundCost: Integer;
  Left, Right: string;
begin
  Result.Valid := AWord <> '';
  Result.Core := AWord;
  Result.Listed := False;
  Result.Cost := LetterModelCost(AWord, ALang);
  Listed := WordCost(AWord, ALang);
  if Listed >= 0 then
  begin
    Result.Listed := True;
    if Listed < Result.Cost then
      Result.Cost := Listed;
  end
  else
  begin
    // Compound hyphenated words ("по-новому", "pull-request", "что-либо") are
    // often absent as whole entries even when both parts are listed words.
    DashPos := Pos('-', AWord);
    if (DashPos > 1) and (DashPos < Length(AWord)) and
       (Pos('-', AWord, DashPos + 1) = 0) then
    begin
      Left := Copy(AWord, 1, DashPos - 1);
      Right := Copy(AWord, DashPos + 1, MaxInt);
      if (Length(Left) >= 2) and (Length(Right) >= 2) then
      begin
        LeftCost := WordCost(Left, ALang);
        RightCost := WordCost(Right, ALang);
        if (LeftCost >= 0) and (RightCost >= 0) then
        begin
          CompoundCost := LeftCost + RightCost + CompoundHyphenCost;
          Result.Listed := True;
          if CompoundCost < Result.Cost then
            Result.Cost := CompoundCost;
        end
        else if ALang = lkEN then
        begin
          // The English trigram table has no hyphen column, so splitting avoids
          // penalizing valid hyphenated English compounds.
          CompoundCost := LetterModelCost(Left, lkEN) +
            LetterModelCost(Right, lkEN) + CompoundHyphenCost;
          if CompoundCost < Result.Cost then
            Result.Cost := CompoundCost;
        end;
      end;
    end;
  end;
  Result.PlainCost := Result.Cost;
end;

function PunctuationCost(AChar: Char; ALeading: Boolean): Integer;
begin
  // A comma or period at the start of a word is far more likely Russian
  // "б"/"ю" than punctuation.
  if (not ALeading) and ((AChar = ',') or (AChar = '.')) then
    Result := CommaPunctuationCost
  else
    Result := KeyPunctuationCost;
end;

function RussianPunctuationCost(AChar: Char): Integer;
begin
  if (AChar = ',') or (AChar = '.') then
    Result := RussianCommaPunctuationCost
  else
    Result := KeyPunctuationCost;
end;

{ A key the Russian reading may give up before a word: an opening bracket or
  a quote. A comma or a period there is the letter "б" or "ю". }
function OpensWord(AChar: Char): Boolean;
begin
  Result := CharInSet(AChar, ['[', '{', '<', '''', '"', '`', '~']);
end;

{ A key the Russian reading may give up after a word: a sentence mark, a
  closing bracket or a quote. An opening bracket there is the letter "х". }
function ClosesWord(AChar: Char): Boolean;
begin
  Result := CharInSet(AChar, [',', '.', ';', ':', ']', '}', '>', '''', '"',
    '`', '~']);
end;

function ReadAsRussian(const ALower: string): TReading;
begin
  Result := ReadWord(ALower, lkRU);
end;

function ReadAsRussianKeepingEdges(const ATypedLower: string;
  out AStart, AStop: Integer): TReading;
var
  Len, First, Last, Start, Stop, LeadCost, TrailCost: Integer;
  FullRu: string;
  Candidate: TReading;
begin
  Len := Length(ATypedLower);
  AStart := 1;
  AStop := Len;
  FullRu := ConvertString(ATypedLower, lkEN).ToLower;
  Result := ReadAsRussian(FullRu);
  First := 1;
  while (First <= Len) and (First <= MaxEdgeTrim) and
        IsRussianLetterKey(ATypedLower[First]) and
        OpensWord(ATypedLower[First]) do
    Inc(First);
  Last := Len;
  while (Last >= First) and (Len - Last < MaxEdgeTrim) and
        IsRussianLetterKey(ATypedLower[Last]) and
        ClosesWord(ATypedLower[Last]) do
    Dec(Last);
  if (First > Last) or ((First = 1) and (Last = Len)) then
    Exit;
  LeadCost := 0;
  for Start := 1 to First do
  begin
    if Start > 1 then
      Inc(LeadCost, RussianPunctuationCost(ATypedLower[Start - 1]));
    if LeadCost >= Result.Cost then
      Break;
    TrailCost := 0;
    for Stop := Len downto Last do
    begin
      if Stop < Len then
        Inc(TrailCost, RussianPunctuationCost(ATypedLower[Stop + 1]));
      if LeadCost + TrailCost >= Result.Cost then
        Break;
      if (Start = 1) and (Stop = Len) then
        Continue;
      Candidate := ReadAsRussian(Copy(FullRu, Start, Stop - Start + 1));
      Inc(Candidate.Cost, LeadCost + TrailCost);
      if Candidate.Cost < Result.Cost then
      begin
        Result := Candidate;
        AStart := Start;
        AStop := Stop;
      end;
    end;
  end;
end;

function TryRussianTrailingPunctuation(const AWord: string;
  out APunct: Char): Boolean;
var
  Stem: string;
  Whole: TReading;
  I, WholeCost: Integer;
  LastChar, PrevChar: Char;
begin
  Result := False;
  APunct := #0;
  // A one- or two-letter stem is too short to tell "нож" from "но;".
  if Length(AWord) < 4 then
    Exit;
  LastChar := AWord[Length(AWord)];
  case LastChar of
    'б': APunct := ',';
    'Б': APunct := '<';
    'ю': APunct := '.';
    'Ю': APunct := '>';
    'ж': APunct := ';';
    'Ж': APunct := ':';
    'ъ': APunct := ']';
    'Ъ': APunct := '}';
    'э': APunct := '''';
    'Э': APunct := '"';
    'ё': APunct := '`';
    'Ё': APunct := '~';
    'Х': APunct := '{';
  else
    Exit;
  end;
  for I := 1 to Length(AWord) do
    if not IsCyrillicLetter(AWord[I]) then
      Exit;
  Whole := ReadAsRussian(AWord.ToLower);
  if Whole.Listed then
    Exit;
  WholeCost := Whole.Cost;
  PrevChar := AWord[Length(AWord) - 1];
  if LastChar.IsUpper and PrevChar.IsLower then
    Inc(WholeCost, TrailingCapitalPenalty);
  Stem := Copy(AWord, 1, Length(AWord) - 1);
  Result := ReadAsRussian(Stem.ToLower).Cost + RussianPunctuationCost(APunct) <
    WholeCost;
end;

function ReadAsEnglish(const ALower: string): TReading;
var
  Len, First, Last, Start, Stop, LeadCost, TrailCost: Integer;
  Candidate: TReading;
begin
  Result := Default(TReading);
  Len := Length(ALower);
  First := 1;
  Last := Len;
  while (First <= Last) and IsRussianLetterKey(ALower[First]) do
    Inc(First);
  while (Last >= First) and IsRussianLetterKey(ALower[Last]) do
    Dec(Last);
  if First > Last then
    Exit;
  // No edge keys: the whole text is the only candidate.
  if (First = 1) and (Last = Len) then
    Exit(ReadWord(ALower, lkEN));
  // Bound the edge search to avoid cubic blowup on long punctuation runs.
  if First > MaxEdgeTrim + 1 then
    First := MaxEdgeTrim + 1;
  if Len - Last > MaxEdgeTrim then
    Last := Len - MaxEdgeTrim;
  LeadCost := 0;
  for Start := 1 to First do
  begin
    if Start > 1 then
      Inc(LeadCost, PunctuationCost(ALower[Start - 1], True));
    if Result.Valid and (LeadCost >= Result.Cost) then
      Break;
    TrailCost := 0;
    for Stop := Len downto Last do
    begin
      if Stop < Len then
        Inc(TrailCost, PunctuationCost(ALower[Stop + 1], False));
      if Stop < Start then
        Break;
      if Result.Valid and (LeadCost + TrailCost >= Result.Cost) then
        Break;
      Candidate := ReadWord(Copy(ALower, Start, Stop - Start + 1), lkEN);
      Inc(Candidate.Cost, LeadCost + TrailCost);
      if (not Result.Valid) or (Candidate.Cost < Result.Cost) then
        Result := Candidate;
    end;
  end;
end;

end.
