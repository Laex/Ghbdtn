unit Ghbdtn.Typography;

interface

uses
  System.SysUtils,
  Ghbdtn.Layout;

type
  TCaseMode = (cmInvert, cmUpper, cmLower, cmCapitalize);

  TLineFix = (lfSpacing, lfLetterTypos, lfSentenceCapital, lfDash, lfQuotes,
    lfRepeatedWord);
  TLineFixes = set of TLineFix;

  TWordKeptCallback = reference to function(const AWord: string): Boolean;

{ "ТОлько" -> "Только": two capitals at the start of a word followed only by
  lowercase letters. Latin words are corrected only when they are common
  English words so identifiers like TForm or IUnknown stay untouched. }
function TryFixInitialCapitals(const AWord: string; out AFixed: string): Boolean;

{ "пРИВЕТ" -> "Привет": a lowercase first letter followed only by capitals.
  Latin words require a common English word so identifiers such as cURL,
  gRPC, sRGB, mDNS and mRNA stay untouched. }
function TryFixCapsLockWord(const AWord: string; out AFixed: string): Boolean;

{ "слово ," -> "слово,": a single space before a sentence mark after a letter,
  a closing bracket or a closing guillemet. }
function TryFixSpaceBeforeMark(const ALine: string; out AMark: Char): Boolean;

{ True when ALine ends in a space right after a visible character. }
function IsRedundantSpace(const ALine: string): Boolean;

{ One adjacent letter swap ("рпекрасно") or one doubled letter ("приивет")
  away from a single word of the frequency list. }
function TryFixLetterTypo(const AWord: string; out AFixed: string): Boolean;

{ Examines the end of ALine when a word delimiter arrives and reports one
  replacement (AOldLength characters at the end of ALine become ANewText). }
function TryFixLineTail(const ALine: string; ADelimiter: Char;
  AFixes: TLineFixes; const AKept: TWordKeptCallback;
  out AOldLength: Integer; out ANewText, ALearnWord: string): Boolean;

function ApplyCaseMode(const AText: string; AMode: TCaseMode): string;
function InvertLetterCase(const AText: string): string;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.Generics.Defaults,
  Ghbdtn.Heuristics,
  Ghbdtn.WordFreq;

const
  // Longest quoted text turned into guillemets; a longer span is more likely
  // two unrelated quotes than one pair.
  MaxQuoteSpan = 80;
  // Words that end in a period without ending a sentence.
  AbbreviationList: array[0..38] of string = (
    'т', 'д', 'е', 'г', 'ул', 'им', 'см', 'рис', 'напр', 'руб', 'коп', 'стр',
    'тыс', 'млн', 'млрд', 'пр', 'обл', 'кв', 'корп', 'гг', 'вв', 'ст', 'гл',
    'табл', 'ср', 'прим', 'ред', 'изд', 'пер', 'проф', 'доц', 'акад',
    'mr', 'mrs', 'ms', 'dr', 'etc', 'vs', 'fig'
  );
  // Words that are written twice in a row on purpose.
  DoubledWordList: array[0..21] of string = (
    'что', 'как', 'ну', 'да', 'нет', 'очень', 'так', 'вот', 'пока', 'тише',
    'бей', 'ха', 'ага', 'that', 'had', 'very', 'bye', 'no', 'yes', 'ha',
    'ой', 'эй'
  );

var
  GAbbreviations: TArray<string>;
  GDoubledWords: TArray<string>;

function CompareOrdinal(const Left, Right: string): Integer;
begin
  Result := CompareStr(Left, Right);
end;

function BuildSortedWords(const ASource: array of string): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(ASource));
  for I := 0 to High(ASource) do
    Result[I] := ASource[I];
  TArray.Sort<string>(Result, TComparer<string>.Construct(CompareOrdinal));
end;

function ContainsSortedWord(const AWords: TArray<string>;
  const AValue: string): Boolean;
var
  LowIdx, HighIdx, Mid, Cmp: Integer;
begin
  LowIdx := 0;
  HighIdx := High(AWords);
  while LowIdx <= HighIdx do
  begin
    Mid := (LowIdx + HighIdx) div 2;
    Cmp := CompareStr(AWords[Mid], AValue);
    if Cmp < 0 then
      LowIdx := Mid + 1
    else if Cmp > 0 then
      HighIdx := Mid - 1
    else
      Exit(True);
  end;
  Result := False;
end;

function ContainsCyrillicRange(const AText: string; AStart, AEnd: Integer): Boolean;
var
  I: Integer;
begin
  if AStart < 1 then
    AStart := 1;
  if AEnd > Length(AText) then
    AEnd := Length(AText);
  for I := AStart to AEnd do
    if IsCyrillicLetter(AText[I]) then
      Exit(True);
  Result := False;
end;

function TryFixInitialCapitals(const AWord: string; out AFixed: string): Boolean;
var
  I: Integer;
  C: Char;
  Latin, Cyrillic: Boolean;
begin
  AFixed := AWord;
  Result := False;
  // "ТОлько": two capitals followed only by lowercase letters. A longer run
  // of capitals or a later capital is an acronym or a CamelCase name.
  if Length(AWord) < 4 then
    Exit;
  Latin := False;
  Cyrillic := False;
  for I := 1 to Length(AWord) do
  begin
    C := AWord[I];
    if IsLatinLetter(C) then
      Latin := True
    else if IsCyrillicLetter(C) then
      Cyrillic := True
    else
      Exit;
    if (I <= 2) and not C.IsUpper then
      Exit;
    if (I > 2) and not C.IsLower then
      Exit;
  end;
  if Latin = Cyrillic then
    Exit;
  AFixed := AWord[1] + AWord.Substring(1).ToLower;
  // Latin identifiers such as TForm or IUnknown have the same shape, so
  // Latin words are corrected only when they are common English words.
  if Latin and not IsCommonEnglishWord(AFixed.ToLower) then
  begin
    AFixed := AWord;
    Exit;
  end;
  Result := True;
end;

function TryFixCapsLockWord(const AWord: string; out AFixed: string): Boolean;
var
  I: Integer;
  C: Char;
  Latin, Cyrillic: Boolean;
begin
  AFixed := AWord;
  Result := False;
  // "пРИВЕТ": a lowercase first letter followed only by capitals is what a
  // word typed with Caps Lock on looks like when the first letter was shifted.
  if Length(AWord) < 4 then
    Exit;
  Latin := False;
  Cyrillic := False;
  for I := 1 to Length(AWord) do
  begin
    C := AWord[I];
    if IsLatinLetter(C) then
      Latin := True
    else if IsCyrillicLetter(C) then
      Cyrillic := True
    else
      Exit;
    if (I = 1) and not C.IsLower then
      Exit;
    if (I > 1) and not C.IsUpper then
      Exit;
  end;
  if Latin = Cyrillic then
    Exit;
  AFixed := AWord[1].ToUpper + AWord.Substring(1).ToLower;
  // Protect Latin technical names like cURL, gRPC, sRGB, mDNS, mRNA, xHTML.
  if Latin and not IsCommonEnglishWord(AFixed.ToLower) then
  begin
    AFixed := AWord;
    Exit;
  end;
  Result := True;
end;

function TryFixSpaceBeforeMark(const ALine: string; out AMark: Char): Boolean;
var
  N: Integer;
  Host: Char;
begin
  AMark := #0;
  Result := False;
  N := Length(ALine);
  if N < 3 then
    Exit;
  if not CharInSet(ALine[N], [',', '.', '!', '?']) or (ALine[N - 1] <> ' ') then
    Exit;
  Host := ALine[N - 2];
  // A letter, a closing bracket or a closing guillemet; digits are left alone
  // because "1 , 2" and "3 . 5" are not prose.
  if not (Host.IsLetter or (Host = ')') or (Host = #$00BB)) then
    Exit;
  AMark := ALine[N];
  Result := True;
end;

function IsRedundantSpace(const ALine: string): Boolean;
var
  N: Integer;
begin
  N := Length(ALine);
  Result := (N >= 2) and (ALine[N] = ' ') and (ALine[N - 1] > ' ');
end;

function TryFixLetterTypo(const AWord: string; out AFixed: string): Boolean;
var
  Lang: TLangKind;
  Lower, Candidate, Found: string;
  I, Hits: Integer;
  C: Char;

  procedure Consider(const ACandidate: string);
  begin
    if WordCost(ACandidate, Lang) < 0 then
      Exit;
    if Found = '' then
    begin
      Found := ACandidate;
      Hits := 1;
    end
    else if ACandidate <> Found then
      Inc(Hits);
  end;

begin
  AFixed := AWord;
  Result := False;
  if Length(AWord) < 5 then
    Exit;
  if IsCyrillicLetter(AWord[1]) then
    Lang := lkRU
  else if IsLatinLetter(AWord[1]) then
    Lang := lkEN
  else
    Exit;
  for I := 1 to Length(AWord) do
  begin
    C := AWord[I];
    if (Lang = lkRU) and not IsCyrillicLetter(C) then
      Exit;
    if (Lang = lkEN) and not IsLatinLetter(C) then
      Exit;
    if (I > 1) and not C.IsLower then
      Exit;
  end;
  Lower := AWord.ToLower;
  if WordCost(Lower, Lang) >= 0 then
    Exit;
  Found := '';
  Hits := 0;
  Candidate := Lower;
  UniqueString(Candidate);
  for I := 1 to Length(Lower) - 1 do
  begin
    if Lower[I] <> Lower[I + 1] then
    begin
      Candidate[I] := Lower[I + 1];
      Candidate[I + 1] := Lower[I];
      Consider(Candidate);
      Candidate[I] := Lower[I];
      Candidate[I + 1] := Lower[I + 1];
    end
    else
    begin
      Consider(Copy(Lower, 1, I) + Copy(Lower, I + 2, MaxInt));
    end;
    if Hits > 1 then
      Exit;
  end;
  if Hits <> 1 then
    Exit;
  AFixed := Found;
  if AWord[1].IsUpper then
    AFixed[1] := AFixed[1].ToUpper;
  Result := True;
end;

function IsLineSpace(C: Char): Boolean;
begin
  Result := CharInSet(C, [' ', #9, #10, #13]);
end;

function LastTokenStart(const ALine: string): Integer;
begin
  Result := Length(ALine);
  while (Result > 0) and not IsLineSpace(ALine[Result]) do
    Dec(Result);
  Inc(Result);
end;

function IsAllLetters(const AText: string): Boolean;
var
  I: Integer;
begin
  Result := AText <> '';
  for I := 1 to Length(AText) do
    if not AText[I].IsLetter then
      Exit(False);
end;

{ The token starting at ATokStart opens a sentence: a period, "!" or "?"
  and a space come before it. Closing quotes or parentheses right before the
  period ("Он сказал «да». привет") are stepped over; abbreviations, initials,
  numbers and ellipses do not end a sentence. }
function IsSentenceStart(const ALine: string; ATokStart: Integer): Boolean;
var
  I, J, WordEnd: Integer;
  Prev: string;
begin
  Result := False;
  I := ATokStart - 1;
  if (I < 1) or (ALine[I] <> ' ') then
    Exit;
  while (I > 0) and (ALine[I] = ' ') do
    Dec(I);
  if (I < 1) or not CharInSet(ALine[I], ['.', '!', '?']) then
    Exit;
  if ALine[I] <> '.' then
    Exit(True);
  if (I < 2) or (ALine[I - 1] = '.') or ALine[I - 1].IsDigit then
    Exit;
  WordEnd := I - 1;
  while (WordEnd > 0) and
        ((ALine[WordEnd] = #$00BB) or CharInSet(ALine[WordEnd], ['"', '''', ')', ']'])) do
    Dec(WordEnd);
  if WordEnd < 1 then
    Exit;
  J := WordEnd;
  while (J > 0) and ALine[J].IsLetter do
    Dec(J);
  if (J > 0) and (ALine[J] = '.') then
    Exit;
  Prev := Copy(ALine, J + 1, WordEnd - J).ToLower;
  Result := (Length(Prev) >= 2) and not ContainsSortedWord(GAbbreviations, Prev);
end;

function TryFixLineTail(const ALine: string; ADelimiter: Char;
  AFixes: TLineFixes; const AKept: TWordKeptCallback;
  out AOldLength: Integer; out ANewText, ALearnWord: string): Boolean;
var
  N, TokStart, CoreStart, CoreEnd, E, O, I, P: Integer;
  Mark: Char;
  Token, Core, Fixed, Trail, Prev, Quoted: string;

  function Done(AOld: Integer; const ANew: string): Boolean;
  begin
    AOldLength := AOld;
    ANewText := ANew;
    Result := True;
  end;

  function IsKept(const AWord: string): Boolean;
  begin
    Result := Assigned(AKept) and AKept(AWord.ToLower);
  end;

begin
  AOldLength := 0;
  ANewText := '';
  ALearnWord := '';
  Result := False;
  N := Length(ALine);
  if N = 0 then
    Exit;
  TokStart := LastTokenStart(ALine);
  Token := Copy(ALine, TokStart, MaxInt);

  if lfSpacing in AFixes then
  begin
    if TryFixSpaceBeforeMark(ALine, Mark) then
      Exit(Done(2, Mark));
    if (N >= 3) and (ALine[N] = ')') and (ALine[N - 1] = ' ') and
       ALine[N - 2].IsLetterOrDigit then
      Exit(Done(2, ')'));
    if (N >= 3) and (ALine[N] = ',') and (ALine[N - 1] = ',') and
       (ALine[N - 2].IsLetterOrDigit or (ALine[N - 2] = ')')) then
      Exit(Done(2, ','));
    // "( word" -> "(word"; a bracket glued to a name is a call, not prose.
    if (TokStart > 2) and (TokStart <= N) and (ALine[TokStart - 1] = ' ') and
       (ALine[TokStart - 2] = '(') and
       ((TokStart = 3) or IsLineSpace(ALine[TokStart - 3])) then
      Exit(Done(N - TokStart + 3, '(' + Token));
    // "слово,слово" typed in Russian: a space follows the comma.
    P := Pos(',', Token);
    if (P > 1) and (P < Length(Token)) and (Pos(',', Token, P + 1) = 0) and
       IsCyrillicLetter(Token[P - 1]) and IsCyrillicLetter(Token[P + 1]) then
    begin
      Fixed := Token;
      Insert(' ', Fixed, P + 1);
      Exit(Done(Length(Token), Fixed));
    end;
  end;

  if (lfDash in AFixes) and (ADelimiter = ' ') and (N >= 3) and
     (ALine[N] = '-') and (ALine[N - 1] = ' ') and
     (ALine[N - 2].IsLetterOrDigit or (ALine[N - 2] = ')') or
      (ALine[N - 2] = #$00BB)) then
    Exit(Done(1, #$2013));

  if lfQuotes in AFixes then
  begin
    E := N;
    Trail := '';
    if CharInSet(ALine[E], [',', '.', '!', '?', ';', ':']) then
    begin
      Trail := ALine[E];
      Dec(E);
    end;
    if (E > 2) and (ALine[E] = '"') then
    begin
      O := E - 1;
      while (O > 0) and (ALine[O] <> '"') do
        Dec(O);
      if (O > 0) and (E - O > 1) and (E - O <= MaxQuoteSpan) and
         ((O = 1) or CharInSet(ALine[O - 1], [' ', #9, '(', '['])) and
         (ALine[O + 1] > ' ') and (ALine[E - 1] > ' ') then
      begin
        // Guillemets belong to Russian prose, not English text or shell commands
        // such as `git commit -m "fix"`.
        if ContainsCyrillicRange(ALine, O + 1, E - 1) or
           ContainsCyrillicRange(ALine, 1, O - 1) then
        begin
          Quoted := Copy(ALine, O + 1, E - O - 1);
          Exit(Done(N - O + 1, #$00AB + Quoted + #$00BB + Trail));
        end;
      end;
    end;
  end;

  if (lfRepeatedWord in AFixes) and (TokStart > 1) and (TokStart <= N) and
     (ALine[TokStart - 1] = ' ') and (Length(Token) >= 2) and
     IsAllLetters(Token) then
  begin
    I := TokStart - 2;
    while (I > 0) and not IsLineSpace(ALine[I]) do
      Dec(I);
    Prev := Copy(ALine, I + 1, TokStart - 2 - I);
    if (Prev.ToLower = Token.ToLower) and
       not ContainsSortedWord(GDoubledWords, Token.ToLower) then
      Exit(Done(Length(Token) + 1, ''));
  end;

  if AFixes * [lfLetterTypos, lfSentenceCapital] <> [] then
  begin
    CoreStart := TokStart;
    while (CoreStart <= N) and
          ((ALine[CoreStart] = #$00AB) or
           CharInSet(ALine[CoreStart], ['(', '[', '"'])) do
      Inc(CoreStart);
    CoreEnd := N;
    while (CoreEnd >= CoreStart) and
          ((ALine[CoreEnd] = #$00BB) or
           CharInSet(ALine[CoreEnd],
             [',', '.', '!', '?', ';', ':', ')', ']', '"'])) do
      Dec(CoreEnd);
    if CoreEnd < CoreStart then
      Exit;
    Core := Copy(ALine, CoreStart, CoreEnd - CoreStart + 1);
    Trail := Copy(ALine, CoreEnd + 1, MaxInt);
    Fixed := Core;
    if (lfLetterTypos in AFixes) and not IsKept(Core) and
       TryFixLetterTypo(Core, Prev) then
      Fixed := Prev;
    if (lfSentenceCapital in AFixes) and IsAllLetters(Fixed) and
       Fixed[1].IsLower and not IsKept(Fixed) and
       IsSentenceStart(ALine, TokStart) then
      Fixed[1] := Fixed[1].ToUpper;
    if Fixed <> Core then
    begin
      ALearnWord := Core.ToLower;
      Exit(Done(Length(Core) + Length(Trail), Fixed + Trail));
    end;
  end;
end;

function ApplyCaseMode(const AText: string; AMode: TCaseMode): string;
var
  I, WordStart: Integer;
  C: Char;
  SentenceStart: Boolean;
  PrevWord: string;
begin
  case AMode of
    cmUpper:
      Exit(AText.ToUpper);
    cmLower:
      Exit(AText.ToLower);
    cmInvert:
      Exit(InvertLetterCase(AText));
  end;
  Result := AText;
  SentenceStart := True;
  I := 1;
  while I <= Length(Result) do
  begin
    C := Result[I];
    if C.IsHighSurrogate and (I < Length(Result)) and
       Result[I + 1].IsLowSurrogate then
    begin
      Inc(I, 2);
      Continue;
    end;
    if C.IsLetter then
    begin
      if SentenceStart then
        Result[I] := C.ToUpper
      else
        Result[I] := C.ToLower;
      SentenceStart := False;
    end
    else if CharInSet(C, ['!', '?', #10, #13]) then
      SentenceStart := True
    else if (C = '.') and
            ((I = Length(Result)) or IsLineSpace(Result[I + 1])) then
    begin
      // Only start a new sentence when a period is followed by whitespace and
      // does not end an abbreviation ("т. е.", "dr. smith") or domain name
      // ("example.com").
      WordStart := I - 1;
      while (WordStart > 0) and Result[WordStart].IsLetter do
        Dec(WordStart);
      PrevWord := Copy(Result, WordStart + 1, I - 1 - WordStart).ToLower;
      if (Length(PrevWord) >= 2) and
         not ContainsSortedWord(GAbbreviations, PrevWord) then
        SentenceStart := True;
    end;
    Inc(I);
  end;
end;

function InvertLetterCase(const AText: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := AText;
  I := 1;
  while I <= Length(Result) do
  begin
    C := Result[I];
    if C.IsHighSurrogate and (I < Length(Result)) and
       Result[I + 1].IsLowSurrogate then
    begin
      Inc(I, 2);
      Continue;
    end;
    if C.IsLetter then
    begin
      if C.IsUpper then
        Result[I] := C.ToLower
      else
        Result[I] := C.ToUpper;
    end;
    Inc(I);
  end;
end;

initialization
  GAbbreviations := BuildSortedWords(AbbreviationList);
  GDoubledWords := BuildSortedWords(DoubledWordList);

end.
