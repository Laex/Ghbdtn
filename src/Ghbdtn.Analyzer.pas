unit Ghbdtn.Analyzer;

interface

uses
  System.SysUtils,
  System.Character,
  Ghbdtn.Layout,
  Ghbdtn.Phrase,
  Ghbdtn.Typography;

type
  THeuristicMode = (hmCautious, hmBalanced, hmAggressive);
  TCaseMode = Ghbdtn.Typography.TCaseMode;
  TLineFix = Ghbdtn.Typography.TLineFix;
  TLineFixes = Ghbdtn.Typography.TLineFixes;
  TDecisionMark = (dmNone, dmLearning, dmDictionary, dmLeave);
  TNeverSwitchCallback = reference to function(const AWord: string): Boolean;
  TPreferSwitchCallback = reference to function(const AWord: string): Boolean;

const
  // Re-export enum values so callers importing only Ghbdtn.Analyzer keep compiling.
  cmInvert = Ghbdtn.Typography.cmInvert;
  cmUpper = Ghbdtn.Typography.cmUpper;
  cmLower = Ghbdtn.Typography.cmLower;
  cmCapitalize = Ghbdtn.Typography.cmCapitalize;
  lfSpacing = Ghbdtn.Typography.lfSpacing;
  lfLetterTypos = Ghbdtn.Typography.lfLetterTypos;
  lfSentenceCapital = Ghbdtn.Typography.lfSentenceCapital;
  lfDash = Ghbdtn.Typography.lfDash;
  lfQuotes = Ghbdtn.Typography.lfQuotes;
  lfRepeatedWord = Ghbdtn.Typography.lfRepeatedWord;

type

  TAnalysisResult = record
    NeedsSwitch: Boolean;
    TargetLang: TLangKind;
    ConvertedText: string;
    Mark: TDecisionMark;
  end;

const
  // How many typed letters of a word the early switch waits for.
  EarlyLettersMin = 3;
  EarlyLettersMax = 8;
  EarlyLettersDefault = 4;

function AnalyzeWord(const AWord: string; ACurrentLang: TLangKind): TAnalysisResult; overload;
function AnalyzeWord(const AWord: string; ACurrentLang: TLangKind;
  AMode: THeuristicMode; const ANeverSwitch: TNeverSwitchCallback): TAnalysisResult; overload;
function AnalyzeWord(const AWord: string; ACurrentLang: TLangKind;
  AMode: THeuristicMode; const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback): TAnalysisResult; overload;
function AnalyzeWord(const AWord: string; ACurrentLang: TLangKind;
  AMode: THeuristicMode; const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback;
  const APhrase: TPhraseContext): TAnalysisResult; overload;
{ Whether the beginning of a word that is still being typed is already clearly
  text of the other layout. Only a prefix that starts no word of the typed
  language and does start a word of the other one is switched. }
function AnalyzeWordPrefix(const APrefix: string; ACurrentLang: TLangKind;
  AMinLetters: Integer; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback): TAnalysisResult;
{ ALine ends with a word of AWordLength characters that is being switched to
  Russian. When one space before it stands a one- or two-letter word typed on
  the English layout whose Russian text is a function word ("D yfxfkt": "D"
  is "В"), the word is returned: a short word at the start of a phrase is
  left alone by itself, but it belongs to the words after it. }
function TryPrecedingShortWord(const ALine: string; AWordLength: Integer;
  out AWord: string): Boolean;
{ Like TryPrecedingShortWord, for a short word closed by "?" and a space before
  the word being switched ("Ye? gjrf": "Ye?" is "Ну,"). The "?" key is the
  Russian comma. }
function TryShortWordBeforeQuestion(const ALine: string; AWordLength: Integer;
  out AWord: string): Boolean;
{ The word of AWordLength letters at the end of ALine is preceded by "? " ("skill? xnj"). }
function LineEndsWithQuestionBefore(const ALine: string;
  AWordLength: Integer): Boolean;
{ APhrase holds the words before the one just typed on the Russian layout and
  ends with a short word left on the English layout. That word is Russian
  when it starts the phrase or follows Russian words ("b" is "и"); after an
  English word it is English ("plan b"). }
function ShortWordStartsRussianPhrase(const APhrase: TPhraseContext): Boolean;
{ Three or more of the key that types "ё" on the Russian layout: a code fence
  typed on the wrong layout. No Russian word looks like that. }
function IsCodeFenceKeys(const AText: string): Boolean;

type
  { What stands in the text after a switched word: the key that ended it
    (space, Enter or Tab), or a mark with the form it was typed in. }
  TSwitchDelimiter = record
    Key: Word;
    Shown: Char;
    Typed: Char;
  end;

  { How to take a switch back: EraseCount characters before the caret are
    replaced with NewText followed by TrailingKey. LineOld and LineNew are the
    same change in the tracked line, empty after Enter or Tab. }
  TSwitchUndo = record
    EraseCount: Integer;
    NewText: string;
    TrailingKey: Word;
    LineOld: string;
    LineNew: string;
  end;

{ APunctuation is the mark of the delimiter key, #0 for space, Enter and Tab.
  AShownAs is the mark left in the text when it differs from the one typed. }
function DelimiterAfterSwitch(AVKCode: Word;
  APunctuation, AShownAs: Char): TSwitchDelimiter;
function PlanSwitchUndo(const AConverted: string;
  const ADelimiter: TSwitchDelimiter): TSwitchUndo; overload;
{ Plans an exact undo using the saved original text instead of reconstructing
  it via non-invertible ConvertStringSwap. }
function PlanSwitchUndo(const AOriginal, AConverted: string;
  const ADelimiter: TSwitchDelimiter): TSwitchUndo; overload;
function IsCaretSymbolChar(C: Char): Boolean;
function IsEnglishQuestionMarker(const AText: string): Boolean;
function AnalyzeSelection(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback): TAnalysisResult;
function ConvertSelectionSmart(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback): string; overload;
function ConvertSelectionSmart(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback): string; overload;
function ConvertManualSelection(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback): string;
function TryWordAtCaret(const AText: string; ACaret: Integer;
  out AStart, AEnd: Integer): Boolean;
function InvertLetterCase(const AText: string): string;
{ cmCapitalize puts the first letter of each sentence in capitals and the
  rest in lower case. }
function ApplyCaseMode(const AText: string; AMode: TCaseMode): string;
{ Line breaks as a single LF, for comparing text read back from an editor. }
function NormalizeLineBreaks(const AText: string): string;
{ How many times Left moves the caret across AText: a line break (CRLF, CR
  or LF) and a surrogate pair each count once. }
function CaretStepCount(const AText: string): Integer;
function TryFixInitialCapitals(const AWord: string; out AFixed: string): Boolean;
function TryFixCapsLockWord(const AWord: string; out AFixed: string): Boolean;
function TryFixSpaceBeforeMark(const ALine: string; out AMark: Char): Boolean;
function IsRedundantSpace(const ALine: string): Boolean;
function TryFixLetterTypo(const AWord: string; out AFixed: string): Boolean;
function TryFixLineTail(const ALine: string; ADelimiter: Char;
  AFixes: TLineFixes; const AKept: TNeverSwitchCallback;
  out AOldLength: Integer; out ANewText, ALearnWord: string): Boolean;
function NormalizeAnalyzedWord(const AWord: string): string;

implementation

uses
  Winapi.Windows,
  System.Math,
  Ghbdtn.Diagnostics,
  Ghbdtn.Heuristics,
  Ghbdtn.LetterModel,
  Ghbdtn.Reading,
  Ghbdtn.WordFreq;

const
  // Quarter-bits (4 points = 1 bit) the other layout's reading must be ahead
  // by before the word is switched.
  SwitchEvidenceMargin = 28;
  CautiousExtraMargin = 12;
  AggressiveLessMargin = 8;
  UnknownLayoutMargin = 36;
  // How much less evidence is needed when the other layout's reading is a
  // word of the frequency list and the typed text is not one: short frequent
  // words ("ult" is "где") have too few letters to clear the full margin.
  ListedWordLessMargin = 8;
  // The costliest letter of a text that still reads as a word of its
  // language, with the word end counted as a letter.
  PlausibleRussianLetterCost = 24;
  PlausibleEnglishLetterCost = 26;
  // What a capital Russian letter inside a word costs: the English layout
  // types it with Shift on the same keys as ":", "<" or "{", so code such as
  // a:b or a<b would otherwise read as a Russian word.
  InnerCapitalKeyCost = 48;
  // The beginning of a word is judged only while it has at most this many
  // letters.
  EarlySwitchMaxLetters = 12;
  // The manual gesture switches a word unless what was typed is clearly the
  // better reading: the other reading may trail by this much (a negative
  // margin), so words the automatic rule refuses are still converted.
  ManualSwitchMargin = -16;

function LayoutToken(ALang: TLangKind): string;
begin
  case ALang of
    lkRU: Result := 'RU';
    lkEN: Result := 'EN';
  else
    Result := 'unknown';
  end;
end;

function ModeToken(AMode: THeuristicMode): string;
begin
  case AMode of
    hmCautious: Result := 'cautious';
    hmBalanced: Result := 'balanced';
    hmAggressive: Result := 'aggressive';
  else
    Result := 'balanced';
  end;
end;

function QuoteTrace(const AValue: string): string;
begin
  Result := '"' + AValue.Replace('"', '''').Replace(#13, ' ').Replace(#10, ' ') + '"';
end;

function ReadingTrace(const APrefix: string; const AReading: TReading): string;
begin
  Result :=
    ' ' + APrefix + '_cost=' + IntToStr(AReading.Cost) +
    ' ' + APrefix + '_listed=' + IntToStr(Ord(AReading.Listed));
end;

procedure TraceHeuristic(const ADetail: string);
begin
  if EffectiveDiagnosticsLevel >= dlVerbose then
    LogDiagnostic(dlVerbose, deHeuristicDecision, 0, ADetail);
end;

function SwitchMargin(AMode: THeuristicMode; ALayoutKnown: Boolean): Integer;
begin
  // An unknown layout has no mode adjustment: the bar stays fixed.
  if not ALayoutKnown then
    Exit(UnknownLayoutMargin);
  Result := SwitchEvidenceMargin;
  case AMode of
    hmCautious:
      Inc(Result, CautiousExtraMargin);
    hmAggressive:
      Dec(Result, AggressiveLessMargin);
  end;
end;

function IsDottedExtension(const ALower: string): Boolean;
begin
  Result := (Length(ALower) >= 3) and (ALower[1] = '.') and
    IsFileExtension(Copy(ALower, 2, MaxInt));
end;

function TypedLayout(const AText: string; ACurrentLang: TLangKind): TLangKind;
var
  I: Integer;
begin
  if ACurrentLang <> lkUnknown then
    Exit(ACurrentLang);
  // The first letter says which alphabet the word is written in; keys such as
  // "," that type Russian letters on the English layout say nothing, and
  // non-Cyrillic Unicode characters (umlauts, emoji) do not count as Russian.
  for I := 1 to Length(AText) do
    if IsLatinLetter(AText[I]) then
      Exit(lkEN)
    else if IsCyrillicLetter(AText[I]) then
      Exit(lkRU);
  Result := lkEN;
end;

function InnerCapitalKeyCount(const AText: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 2 to Length(AText) do
    if IsShiftedRussianLetterKey(AText[I]) then
      Inc(Result);
end;

{ The text of a word the layout reading is measured on: punctuation around it
  is dropped, except the keys of the English layout that type Russian letters,
  which may be part of the word. }
function TrimToReading(const AWord: string; ALayout: TLangKind): string;
var
  StartIdx, EndIdx: Integer;

  function Belongs(C: Char): Boolean;
  begin
    Result := IsLatinLetter(C) or IsCyrillicLetter(C) or
      CharInSet(C, ['0'..'9']) or
      ((ALayout <> lkRU) and IsRussianLetterKey(C));
  end;

begin
  StartIdx := 1;
  EndIdx := Length(AWord);
  while (StartIdx <= EndIdx) and not Belongs(AWord[StartIdx]) do
    Inc(StartIdx);
  while (EndIdx >= StartIdx) and not Belongs(AWord[EndIdx]) do
    Dec(EndIdx);
  Result := Copy(AWord, StartIdx, EndIdx - StartIdx + 1);
end;

function CleanWordString(const S: string): string;
var
  StartIdx, EndIdx: Integer;

  function IsWordChar(C: Char): Boolean;
  begin
    Result := IsLatinLetter(C) or IsCyrillicLetter(C) or CharInSet(C, ['0'..'9']);
  end;

begin
  StartIdx := 1;
  EndIdx := Length(S);
  while (StartIdx <= EndIdx) and not IsWordChar(S[StartIdx]) do
    Inc(StartIdx);
  while (EndIdx >= StartIdx) and not IsWordChar(S[EndIdx]) do
    Dec(EndIdx);

  if StartIdx <= EndIdx then
    Result := Copy(S, StartIdx, EndIdx - StartIdx + 1)
  else
    Result := S;
end;

function NormalizeAnalyzedWordWithClean(const AWord, ALowerClean: string): string;
var
  HasCyrillic, HasLatin: Boolean;
  I, KeptStart, KeptStop: Integer;
  Core, Kept: string;
begin
  HasCyrillic := False;
  HasLatin := False;
  for I := 1 to Length(AWord) do
    if IsCyrillicLetter(AWord[I]) then
      HasCyrillic := True
    else if IsLatinLetter(AWord[I]) then
      HasLatin := True;
  if (not HasCyrillic) and HasLatin and
     ((ALowerClean = '') or (WordCost(ALowerClean, lkEN) < 0)) then
  begin
    Core := TrimToReading(AWord, lkEN).ToLower;
    if (Core <> '') and (Core <> ALowerClean) then
    begin
      ReadAsRussianKeepingEdges(Core, KeptStart, KeptStop);
      Kept := Copy(Core, KeptStart, KeptStop - KeptStart + 1);
      if (Kept <> '') and (Kept <> ALowerClean) then
        Exit(Kept);
    end;
  end;
  if ALowerClean <> '' then
    Result := ALowerClean
  else
    Result := AWord.ToLower;
end;

{ Normalizes a word for the learning table. Plain English words have outer
  punctuation stripped ("\"Example,\"" -> "example"), while Russian words typed
  on the English layout keep edge keys that are Russian letters (";bznm",
  "'nj", ",sk") so they do not collide with truncated keys. }
function NormalizeAnalyzedWord(const AWord: string): string;
begin
  Result := NormalizeAnalyzedWordWithClean(AWord, CleanWordString(AWord).ToLower);
end;

function IsCodeFenceKeys(const AText: string): Boolean;
var
  I: Integer;
begin
  Result := Length(AText) >= 3;
  for I := 1 to Length(AText) do
    if (AText[I] <> 'ё') and (AText[I] <> 'Ё') then
      Exit(False);
end;

function HasShiftedLetterKey(const AText: string): Boolean;
var
  I: Integer;
begin
  // Shift of ; ' [ ] , . ` : the capitals Ж Э Х Ъ Б Ю Ё. A trailing "."
  // after "OK" is not one of these.
  for I := 1 to Length(AText) do
    if IsShiftedRussianLetterKey(AText[I]) then
      Exit(True);
  Result := False;
end;

{ Two to four capitals and nothing else, such as "API" or "SK". }
function IsShortAbbreviation(const S: string): Boolean;
var
  I, LetterCount: Integer;
  C: Char;
begin
  Result := False;
  LetterCount := 0;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if not C.IsLetter then
      Exit;
    if not C.IsUpper then
      Exit;
    Inc(LetterCount);
  end;
  Result := (LetterCount >= 2) and (LetterCount <= 4);
end;

{ A quoted literal of one or two Latin letters ('z', "rb"), or the end of one
  with the statement (d';). The quote keys type "э" and "Э", so without this
  the literal reads as a Russian word of three or four letters. }
function IsQuotedLetters(const AWord: string): Boolean;
var
  Body: string;
  I: Integer;
begin
  Body := AWord.TrimRight([';', ',']);
  if (Length(Body) = 2) and (Body[2] = '''') then
    Exit(IsLatinLetter(Body[1]) and AWord.EndsWith(';'));
  if (Length(Body) < 3) or (Length(Body) > 4) or
     not CharInSet(Body[1], ['''', '"']) or (Body[Length(Body)] <> Body[1]) then
    Exit(False);
  for I := 2 to Length(Body) - 1 do
    if not IsLatinLetter(Body[I]) then
      Exit(False);
  Result := True;
end;

{ Code tokens whose non-letter suffix makes them unambiguous programming
  names ("C++", "C#", "F#", "g++"). }
function IsCodeSymbolToken(const AWord: string): Boolean;
var
  Trimmed: string;
begin
  Trimmed := AWord.TrimRight([',', '.', ';', ':', ')', ']', '}']);
  Result := ((Length(Trimmed) = 3) and IsLatinLetter(Trimmed[1]) and
      (Trimmed[2] = '+') and (Trimmed[3] = '+')) or
    ((Length(Trimmed) = 2) and IsLatinLetter(Trimmed[1]) and
      (Trimmed[2] = '#'));
end;

function HasProtectedPathChar(const S: string): Boolean;
begin
  Result := (Pos('://', S) > 0) or (Pos('@', S) > 0) or
    (Pos('\', S) > 0) or (Pos('/', S) > 0) or
    (Pos('_', S) > 0) or (Pos('=', S) > 0);
end;

function HasNonAsciiForeignChar(const S: string): Boolean;
var
  I: Integer;
  C: Char;
begin
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if (Ord(C) > 127) and not IsCyrillicLetter(C) and
       not ((C = #$00AB) or (C = #$00BB) or (C = #$2013) or (C = #$2014) or
            (C = #$2116)) then
      Exit(True);
  end;
  Result := False;
end;

function IsProtectedToken(const S: string): Boolean;
var
  I, LetterCount: Integer;
  HasLatin, HasCyrillic, AllUpper: Boolean;
  C: Char;
begin
  if HasProtectedPathChar(S) or (Pos(':', S) > 0) then
    Exit(True);

  // Pointer names of code (ptr, PByte, LPtr, IntPtr).
  if S.EndsWith('Ptr') or SameText(S, 'ptr') or SameText(S, 'pbyte') or
     SameText(S, 'pchar') or SameText(S, 'pword') then
    Exit(True);

  HasLatin := False;
  HasCyrillic := False;
  AllUpper := True;
  LetterCount := 0;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if CharInSet(C, ['0'..'9']) then
      Exit(True);

    if IsLatinLetter(C) then
      HasLatin := True
    else if IsCyrillicLetter(C) then
      HasCyrillic := True;

    if C.IsLetter then
    begin
      Inc(LetterCount);
      if not C.IsUpper then
        AllUpper := False;
    end;
  end;

  Result :=
    (HasLatin and HasCyrillic) or
    (AllUpper and (LetterCount >= 2) and (LetterCount <= 4));
end;

function AnalyzeWord(const AWord: string; ACurrentLang: TLangKind;
  AMode: THeuristicMode; const ANeverSwitch: TNeverSwitchCallback): TAnalysisResult;
begin
  Result := AnalyzeWord(AWord, ACurrentLang, AMode, ANeverSwitch, nil);
end;

function AnalyzeWord(const AWord: string; ACurrentLang: TLangKind;
  AMode: THeuristicMode; const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback): TAnalysisResult;
begin
  Result := AnalyzeWord(AWord, ACurrentLang, AMode, ANeverSwitch, APreferSwitch,
    UntrackedPhrase);
end;

{ "отрtlfrnbhjdfyj": the layout changed inside the word, so its tail came out
  in the other script. The tail is switched to the script the word started
  in when the whole word then reads as a word of that language; otherwise the
  mixed word stays protected. A Russian tail needs a Latin letter: "слово,"
  ends in a mark, not in the key of "б". }
function TryMixedLayoutCore(const AWord: string; out AFixed: string;
  out ALang: TLangKind; out AReading: TReading): Boolean;
var
  Split, I, Plausible: Integer;
  HasLatin: Boolean;
begin
  Result := False;
  AFixed := '';
  ALang := lkUnknown;
  AReading := Default(TReading);
  if Length(AWord) < 4 then
    Exit;
  Split := 1;
  if IsCyrillicLetter(AWord[1]) then
  begin
    while (Split <= Length(AWord)) and IsCyrillicLetter(AWord[Split]) do
      Inc(Split);
    HasLatin := False;
    for I := Split to Length(AWord) do
      if IsLatinLetter(AWord[I]) then
        HasLatin := True
      else if not IsRussianLetterKey(AWord[I]) then
        Exit;
    if not HasLatin then
      Exit;
    ALang := lkRU;
  end
  else if IsLatinLetter(AWord[1]) then
  begin
    while (Split <= Length(AWord)) and IsLatinLetter(AWord[Split]) do
      Inc(Split);
    for I := Split to Length(AWord) do
      if not IsCyrillicLetter(AWord[I]) then
        Exit;
    ALang := lkEN;
  end
  else
    Exit;
  // At least two letters of the first script and one of the other.
  if (Split < 3) or (Split > Length(AWord)) then
    Exit;
  if ALang = lkRU then
    AFixed := Copy(AWord, 1, Split - 1) + ConvertString(Copy(AWord, Split, MaxInt), lkEN)
  else
    AFixed := Copy(AWord, 1, Split - 1) + ConvertString(Copy(AWord, Split, MaxInt), lkRU);
  if ALang = lkRU then
  begin
    AReading := ReadAsRussian(AFixed.ToLower);
    Plausible := PlausibleRussianLetterCost;
  end
  else
  begin
    AReading := ReadAsEnglish(AFixed.ToLower);
    Plausible := PlausibleEnglishLetterCost;
  end;
  Result := AReading.Valid and (AReading.Listed or
    (HasVowel(AFixed.ToLower, ALang) and
     (AReading.PlainCost <= Plausible * (Length(AFixed) + 1))));
end;

function TryMixedLayoutWord(const AWord: string; out AFixed: string;
  out ALang: TLangKind): Boolean;
const
  TrailingMarkPenalty = 40;
var
  StartIdx, EndIdx: Integer;
  Core, FixedCore: string;
  WholeReading, TrimReading: TReading;
  TrimLang: TLangKind;
begin
  if TryMixedLayoutCore(AWord, AFixed, ALang, WholeReading) then
  begin
    // A trailing English punctuation key (",", ".", ";", ":", "'", "\"") on
    // a Russian mixed-layout word is punctuation rather than a Russian letter
    // when the shorter stem is a listed word or clearly cheaper ("Сбjhrf," ->
    // "Сборка,", not "Сборкаб").
    if (ALang = lkRU) and (not WholeReading.Listed) and
       (Length(AWord) >= 5) and
       CharInSet(AWord[Length(AWord)], [',', '.', ';', ':', '''', '"']) and
       TryMixedLayoutCore(Copy(AWord, 1, Length(AWord) - 1), FixedCore,
         TrimLang, TrimReading) and
       (TrimLang = lkRU) and
       (TrimReading.Listed or
        (TrimReading.Cost + TrailingMarkPenalty < WholeReading.Cost)) then
      AFixed := FixedCore + AWord[Length(AWord)];
    Exit(True);
  end;
  Result := False;
  AFixed := '';
  ALang := lkUnknown;
  if Length(AWord) < 5 then
    Exit;
  StartIdx := 1;
  EndIdx := Length(AWord);
  while (StartIdx <= EndIdx) and
        ((AWord[StartIdx] = #$00AB) or
         CharInSet(AWord[StartIdx], ['(', '[', '{', '"', ''''])) do
    Inc(StartIdx);
  while (EndIdx >= StartIdx) and
        ((AWord[EndIdx] = #$00BB) or
         CharInSet(AWord[EndIdx], [')', ']', '}', '!', '?', '"', '''', ';', ':', ',', '.'])) do
    Dec(EndIdx);
  if ((StartIdx = 1) and (EndIdx = Length(AWord))) or
     (EndIdx - StartIdx + 1 < 4) then
    Exit;
  Core := Copy(AWord, StartIdx, EndIdx - StartIdx + 1);
  if not TryMixedLayoutCore(Core, FixedCore, ALang, TrimReading) then
    Exit;
  AFixed := Copy(AWord, 1, StartIdx - 1) + FixedCore +
    Copy(AWord, EndIdx + 1, MaxInt);
  Result := True;
end;

{ A word of the frequency list whose other layout has no vowel is not a word
  of that layout ("использовать" is "bcgjkmpjdfnm"). A learned preference
  does not replace it. A listed Russian abbreviation and an English
  technical term stay eligible: those readings are switched without a vowel. }
function ListedWordHasNoSwitchReading(const ALower: string;
  ASource: TLangKind): Boolean;
var
  Other: string;
  OtherLayout: TLangKind;
begin
  Result := False;
  if not (ASource in [lkRU, lkEN]) or (WordCost(ALower, ASource) < 0) then
    Exit;
  Other := ConvertString(ALower, ASource);
  if ASource = lkRU then
    OtherLayout := lkEN
  else
    OtherLayout := lkRU;
  if (Length(Other) < 3) or HasVowel(Other, OtherLayout) then
    Exit;
  if (OtherLayout = lkRU) and (WordCost(Other, lkRU) >= 0) then
    Exit;
  if (OtherLayout = lkEN) and IsTechnicalTerm(Other) then
    Exit;
  Result := True;
end;

{ "работюьв" or "песняюмз3": a Russian word with a file extension typed on the
  Russian layout ("ю" is the period). The stem has to be a listed word so that
  a Russian word that merely ends in such letters is left alone; the extension
  is converted and the stem stays Russian. }
function TryGluedExtension(const AWord: string; out AFixed: string): Boolean;
var
  I, Len, ExtLen: Integer;
  HasDotKey: Boolean;
  Stem, Tail: string;
begin
  Result := False;
  AFixed := '';
  Len := Length(AWord);
  if Len < 6 then
    Exit;
  // Fast reject when no 'ю' (the period key on RU layout) can begin a 2..4
  // character extension at the end of AWord.
  HasDotKey := False;
  for ExtLen := 2 to 4 do
    if (Len - ExtLen - 1 >= 3) and (AWord[Len - ExtLen] = 'ю') then
    begin
      HasDotKey := True;
      Break;
    end;
  if not HasDotKey then
    Exit;
  for I := 1 to Len do
    if not (IsCyrillicLetter(AWord[I]) or CharInSet(AWord[I], ['0'..'9'])) then
      Exit;
  if WordCost(AWord.ToLower, lkRU) >= 0 then
    Exit;
  for ExtLen := 2 to 4 do
  begin
    if Len - ExtLen - 1 < 3 then
      Break;
    if AWord[Len - ExtLen] <> 'ю' then
      Continue;
    Tail := Copy(AWord, Len - ExtLen, ExtLen + 1);
    if not IsDottedExtension(ConvertString(Tail, lkRU).ToLower) then
      Continue;
    Stem := Copy(AWord, 1, Len - ExtLen - 1);
    // Stem itself must be Cyrillic letters.
    for I := 1 to Length(Stem) do
      if not IsCyrillicLetter(Stem[I]) then
      begin
        Stem := '';
        Break;
      end;
    if (Stem <> '') and (WordCost(Stem.ToLower, lkRU) >= 0) then
    begin
      AFixed := Stem + ConvertString(Tail, lkRU);
      Exit(True);
    end;
  end;
end;

function AnalyzeWordCore(const AWord: string; ACurrentLang: TLangKind;
  AMode: THeuristicMode; const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback;
  const APhrase: TPhraseContext; AManual: Boolean): TAnalysisResult;
var
  CleanW: string;
  LowerWord: string;
  LearnKey: string;
  ReadText: string;
  ReadCased: string;
  OtherText: string;
  Converted: string;
  SourceLayout: TLangKind;
  OtherLayout: TLangKind;
  Typed: TReading;
  Other: TReading;
  Margin: Integer;
  Bias: Integer;
  Delta: Integer;
  Plausible: Integer;
  KeptStart, KeptStop, Offset: Integer;
  ShortWord: string;
  TermText: string;
  MixedText: string;
  MixedLang: TLangKind;
  Verbose: Boolean;
  Head: string;

  procedure EmitTrace(const ADetail: string);
  begin
    if not Verbose then
      Exit;
    if Head = '' then
      Head := 'word=' + QuoteTrace(LowerWord) + ' layout=' + LayoutToken(ACurrentLang) +
        ' mode=' + ModeToken(AMode);
    TraceHeuristic(Head + ADetail);
  end;

begin
  Result.NeedsSwitch := False;
  Result.TargetLang := lkUnknown;
  Result.ConvertedText := '';
  Result.Mark := dmNone;
  KeptStart := 1;
  KeptStop := MaxInt;
  Verbose := EffectiveDiagnosticsLevel >= dlVerbose;
  Head := '';

  CleanW := CleanWordString(AWord);
  if CleanW = '' then
    CleanW := AWord;
  LowerWord := CleanW.ToLower;
  LearnKey := NormalizeAnalyzedWordWithClean(AWord, LowerWord);
  if Assigned(ANeverSwitch) and
     (ANeverSwitch(LearnKey) or ((LearnKey <> LowerWord) and ANeverSwitch(LowerWord))) then
  begin
    Result.Mark := dmLearning;
    EmitTrace(' reason=never_switch switch=0');
    Exit;
  end;
  if TryMixedLayoutWord(AWord, MixedText, MixedLang) then
  begin
    Result.NeedsSwitch := True;
    Result.TargetLang := MixedLang;
    Result.ConvertedText := MixedText;
    if Verbose then
      EmitTrace(' reason=mixed_layout switch=1 target=' +
        LayoutToken(MixedLang) + ' converted=' + QuoteTrace(MixedText.ToLower));
    Exit;
  end;
  if (ACurrentLang <> lkEN) and IsCodeFenceKeys(AWord) then
  begin
    Result.NeedsSwitch := True;
    Result.TargetLang := lkEN;
    Result.ConvertedText := ConvertString(AWord, lkRU);
    EmitTrace(' reason=code_fence switch=1 target=EN');
    Exit;
  end;
  // Check dotted and glued file extensions (including digit extensions such
  // as ".mp3" / "юьз3" and "песняюьз3") before IsProtectedToken rejects digits.
  if (ACurrentLang <> lkEN) and (Length(CleanW) >= 3) and
     ((CleanW[1] = 'ю') or (CleanW[1] = 'Ю')) and
     IsDottedExtension(ConvertString(CleanW, lkRU).ToLower) then
  begin
    Result.Mark := dmDictionary;
    Result.NeedsSwitch := True;
    Result.TargetLang := lkEN;
    Result.ConvertedText := ConvertString(AWord, lkRU);
    if Verbose then
      EmitTrace(' reason=file_extension switch=1 target=EN converted=' +
        QuoteTrace(Result.ConvertedText.ToLower));
    Exit;
  end;
  if (ACurrentLang <> lkEN) and TryGluedExtension(CleanW, MixedText) then
  begin
    Result.Mark := dmDictionary;
    Result.NeedsSwitch := True;
    Result.TargetLang := lkRU;
    Result.ConvertedText := MixedText;
    if Verbose then
      EmitTrace(' reason=glued_extension switch=1 target=RU converted=' +
        QuoteTrace(MixedText.ToLower));
    Exit;
  end;
  // ":BPYM" is "ЖИЗНЬ" and "<SK" is "БЫЛ": the capital was stripped before
  // the abbreviation check, so the key has to be seen on the original word.
  // Leading path/handle markers ("/b", "@user", "_var", "=val"), code tokens
  // ("C++", "C#") and foreign Unicode ("über", "café", emoji) are checked on
  // the original AWord before CleanWordString strips them.
  if IsQuotedLetters(AWord) or IsCodeSymbolToken(AWord) or
     HasProtectedPathChar(AWord) or HasNonAsciiForeignChar(AWord) or
     (IsProtectedToken(CleanW) and
      not (IsShortAbbreviation(CleanW) and HasShiftedLetterKey(AWord))) then
  begin
    Result.Mark := dmLeave;
    EmitTrace(' reason=protected switch=0');
    Exit;
  end;
  SourceLayout := TypedLayout(AWord, ACurrentLang);
  // A learned preference does not turn a Russian preposition or conjunction
  // typed among Russian words into English ("в" -> "d"). A single letter typed
  // by itself in a tracked phrase is not switched by a preference either: it is
  // as likely a Russian word ("в", "с", "к") as a Latin one, and the word that
  // follows decides it. A listed word is not replaced by a vowelless reading.
  if Assigned(APreferSwitch) and
     (APreferSwitch(LearnKey) or ((LearnKey <> LowerWord) and APreferSwitch(LowerWord))) and
     not (not AManual and
          ((not APhrase.Untracked and
            (((SourceLayout = lkRU) and PhraseEndsWith(APhrase, lkRU) and
              (Length(LowerWord) <= 2) and IsRussianFunctionWord(LowerWord)) or
             (Length(LowerWord) = 1))) or
           ListedWordHasNoSwitchReading(LowerWord, SourceLayout))) then
  begin
    Result.Mark := dmLearning;
    Result.NeedsSwitch := True;
    Result.ConvertedText := ConvertString(AWord, SourceLayout);
    if SourceLayout = lkEN then
      Result.TargetLang := lkRU
    else
      Result.TargetLang := lkEN;
    if Verbose then
      EmitTrace(' reason=learned_prefer switch=1 target=' +
        LayoutToken(Result.TargetLang) + ' converted=' +
        QuoteTrace(Result.ConvertedText.ToLower));
    Exit;
  end;
  // A one- or two-letter Russian function word ("и", "не", "на") is too short
  // to score. Typed after Russian words it is taken as Russian; at the start
  // of a phrase it stays put, since "vs" or "c" is just as likely English.
  // Keys of Russian letters on the edge count as letters here: "'nj" is the
  // three-letter "это", not the short "то" in quotes.
  ShortWord := TrimToReading(AWord, lkEN);
  if ShortWord = '' then
    ShortWord := CleanW;
  if (Length(ShortWord) <= 2) and (ACurrentLang <> lkRU) and
     IsRussianFunctionWord(ConvertString(ShortWord, lkEN).ToLower) then
  begin
    if APhrase.Untracked or PhraseEndsWith(APhrase, lkRU) then
    begin
      Result.Mark := dmDictionary;
      Result.NeedsSwitch := True;
      Result.TargetLang := lkRU;
      Result.ConvertedText := ConvertString(AWord, lkEN);
      if Verbose then
        EmitTrace(' reason=short_layout switch=1 target=RU converted=' +
          QuoteTrace(Result.ConvertedText.ToLower));
    end
    else
      EmitTrace(' reason=short_needs_context switch=0');
    Exit;
  end;
  ReadCased := TrimToReading(AWord, SourceLayout);
  ReadText := ReadCased.ToLower;
  if Length(ReadText) < 2 then
  begin
    EmitTrace(' reason=too_short switch=0');
    Exit;
  end;
  // "вум" is "dev" typed on the Russian layout, and "ctrl" typed as it is
  // stays put. A term whose Russian reading is a listed word ("exe" is
  // "учу") is left to the score.
  if SourceLayout = lkRU then
    TermText := ConvertString(ReadText, lkRU).ToLower
  else
    TermText := ReadText;
  if IsTechnicalTerm(TermText) and
     (WordCost(ConvertString(TermText, lkEN), lkRU) < 0) then
  begin
    if SourceLayout = lkRU then
    begin
      Result.Mark := dmDictionary;
      Result.NeedsSwitch := True;
      Result.TargetLang := lkEN;
      Result.ConvertedText := ConvertString(AWord, lkRU);
      if Verbose then
        EmitTrace(' reason=technical_term switch=1 target=EN converted=' +
          QuoteTrace(Result.ConvertedText.ToLower));
    end
    else
    begin
      Result.Mark := dmLeave;
      EmitTrace(' reason=technical_term switch=0');
    end;
    Exit;
  end;

  OtherText := ConvertString(ReadText, SourceLayout).ToLower;
  if SourceLayout = lkEN then
  begin
    OtherLayout := lkRU;
    Typed := ReadAsEnglish(ReadText);
    Other := ReadAsRussianKeepingEdges(ReadText, KeptStart, KeptStop);
    // A shifted key kept as a letter is a capital inside the word. A key
    // given up as punctuation is not part of that word.
    Inc(Other.Cost, InnerCapitalKeyCost * InnerCapitalKeyCount(
      Copy(ReadCased, KeptStart, KeptStop - KeptStart + 1)));
  end
  else
  begin
    OtherLayout := lkEN;
    Typed := ReadAsRussian(ReadText);
    Other := ReadAsEnglish(OtherText);
  end;
  if not (Typed.Valid and Other.Valid) then
  begin
    // Every key of the typed word is a Russian letter, so there is no
    // English reading ("`;" is "ёж", "'[" is "эх"). Switch when that reading
    // is a listed word. "ё" is stored as "е", and that fold also turns "ёё"
    // into "ее" and "жё" into "же", which are different words, so a reading
    // that contains "ё" is accepted only for "ёж". "[]" and "<>" are not
    // listed words.
    if (SourceLayout = lkEN) and Other.Valid and
       ((Other.Core = 'ёж') or ((Pos('ё', Other.Core) = 0) and Other.Listed)) then
    begin
      Result.NeedsSwitch := True;
      Result.TargetLang := lkRU;
      Result.ConvertedText := ConvertString(AWord, SourceLayout);
      Result.Mark := dmDictionary;
      if Verbose then
        EmitTrace(' reason=letter_keys switch=1 target=RU converted=' +
          QuoteTrace(Result.ConvertedText.ToLower));
    end
    else
      EmitTrace(' reason=no_reading switch=0');
    Exit;
  end;
  // A word of the other layout needs a vowel; without one the converted text
  // is an abbreviation typed as it is (pdf, ltd), not a word typed wrongly.
  // A Russian abbreviation of the word list (млн, снг) is the exception.
  if (Length(Other.Core) >= 3) and not HasVowel(Other.Core, OtherLayout) and
     not ((OtherLayout = lkRU) and Other.Listed) then
  begin
    EmitTrace(' reason=no_vowel switch=0');
    Exit;
  end;
  // The text switched to must read as a word of its language by itself, not
  // only be less improbable than what was typed: single letters joined by
  // commas or periods ("a,b,c") read as nothing in either language.
  if not Other.Listed then
  begin
    if OtherLayout = lkRU then
      Plausible := PlausibleRussianLetterCost
    else
      Plausible := PlausibleEnglishLetterCost;
    if Other.PlainCost > Plausible * (Length(Other.Core) + 1) then
    begin
      EmitTrace(' reason=implausible switch=0');
      Exit;
    end;
  end;
  Bias := PhraseScoreBias(APhrase, OtherLayout) -
    PhraseScoreBias(APhrase, SourceLayout);
  Delta := Typed.Cost - Other.Cost + Bias;
  if AManual then
    Margin := ManualSwitchMargin
  else
  begin
    Margin := SwitchMargin(AMode, ACurrentLang <> lkUnknown);
    if Other.Listed and not Typed.Listed then
      Dec(Margin, ListedWordLessMargin);
  end;
  if Delta >= Margin then
  begin
    Converted := ConvertString(AWord, SourceLayout);
    Result.NeedsSwitch := True;
    Result.TargetLang := OtherLayout;
    Result.ConvertedText := Converted;
    if (SourceLayout = lkEN) and
       ((KeptStart > 1) or (KeptStop < Length(ReadCased))) then
    begin
      // The edge keys read as punctuation stay as typed.
      Offset := Pos(ReadCased, AWord) - 1;
      Result.ConvertedText :=
        ConvertString(Copy(AWord, 1, Offset), lkEN) +
        Copy(AWord, Offset + 1, KeptStart - 1) +
        ConvertString(Copy(AWord, Offset + KeptStart,
          KeptStop - KeptStart + 1), lkEN) +
        Copy(AWord, Offset + KeptStop + 1, Length(ReadCased) - KeptStop) +
        ConvertString(Copy(AWord, Offset + Length(ReadCased) + 1,
          MaxInt), lkEN);
    end;
    if Other.Listed then
      Result.Mark := dmDictionary;
  end;
  if Verbose then
    EmitTrace(' reason=score typed=' + LayoutToken(SourceLayout) +
      ' other=' + QuoteTrace(OtherText) +
      ' phrase=' + IntToStr(Bias) +
      ' margin=' + IntToStr(Margin) +
      ' delta=' + IntToStr(Delta) +
      ' switch=' + IntToStr(Ord(Result.NeedsSwitch)) +
      ' target=' + LayoutToken(Result.TargetLang) +
      ReadingTrace(LayoutToken(SourceLayout), Typed) +
      ReadingTrace(LayoutToken(OtherLayout), Other));
end;

function AnalyzeWord(const AWord: string; ACurrentLang: TLangKind;
  AMode: THeuristicMode; const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback;
  const APhrase: TPhraseContext): TAnalysisResult;
begin
  Result := AnalyzeWordCore(AWord, ACurrentLang, AMode, ANeverSwitch,
    APreferSwitch, APhrase, False);
end;

function AnalyzeWord(const AWord: string;
  ACurrentLang: TLangKind): TAnalysisResult;
begin
  Result := AnalyzeWord(AWord, ACurrentLang, hmBalanced, nil);
end;

function IsPlainLayoutLetters(const AText: string; ALayout: TLangKind): Boolean;
var
  I: Integer;
begin
  Result := AText <> '';
  for I := 1 to Length(AText) do
  begin
    if ALayout = lkEN then
    begin
      if not IsLatinLetter(AText[I]) then
        Exit(False);
    end
    else if not IsCyrillicLetter(AText[I]) then
      Exit(False);
  end;
end;

function ShortWordEndingAt(const AHead: string; AWordEnd: Integer;
  out AWord: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  AWord := '';
  if AWordEnd < 1 then
    Exit;
  I := AWordEnd;
  while (I >= 1) and IsLatinLetter(AHead[I]) do
    Dec(I);
  if (AWordEnd - I < 1) or (AWordEnd - I > 2) then
    Exit;
  if (I >= 1) and not CharInSet(AHead[I], [' ', #9, #10, #13, ',', ';', ':',
    '!', '?', '(', '"']) then
    Exit;
  AWord := Copy(AHead, I + 1, AWordEnd - I);
  Result := IsRussianFunctionWord(ConvertString(AWord, lkEN).ToLower);
  if not Result then
    AWord := '';
end;

function TryPrecedingShortWord(const ALine: string; AWordLength: Integer;
  out AWord: string): Boolean;
var
  Head: string;
begin
  AWord := '';
  if (AWordLength <= 0) or (AWordLength >= Length(ALine)) then
    Exit(False);
  Head := Copy(ALine, 1, Length(ALine) - AWordLength);
  if (Length(Head) < 2) or (Head[Length(Head)] <> ' ') then
    Exit(False);
  Result := ShortWordEndingAt(Head, Length(Head) - 1, AWord);
end;

function DelimiterAfterSwitch(AVKCode: Word;
  APunctuation, AShownAs: Char): TSwitchDelimiter;
begin
  Result := Default(TSwitchDelimiter);
  if APunctuation <> #0 then
  begin
    Result.Typed := APunctuation;
    if AShownAs <> #0 then
      Result.Shown := AShownAs
    else
      Result.Shown := APunctuation;
  end
  else if AVKCode in [VK_SPACE, VK_RETURN, VK_TAB] then
    Result.Key := AVKCode;
end;

function PlanSwitchUndo(const AOriginal, AConverted: string;
  const ADelimiter: TSwitchDelimiter): TSwitchUndo;
begin
  Result.EraseCount := Length(AConverted);
  if AOriginal <> '' then
    Result.NewText := AOriginal
  else
    Result.NewText := ConvertStringSwap(AConverted);
  Result.TrailingKey := ADelimiter.Key;
  Result.LineOld := AConverted;
  Result.LineNew := Result.NewText;
  if ADelimiter.Typed <> #0 then
  begin
    Inc(Result.EraseCount);
    Result.NewText := Result.NewText + ADelimiter.Typed;
    Result.LineOld := Result.LineOld + ADelimiter.Shown;
    Result.LineNew := Result.NewText;
  end
  else if ADelimiter.Key = VK_SPACE then
  begin
    Inc(Result.EraseCount);
    Result.LineOld := Result.LineOld + ' ';
    Result.LineNew := Result.LineNew + ' ';
  end
  else if ADelimiter.Key <> 0 then
  begin
    Inc(Result.EraseCount);
    Result.LineOld := '';
    Result.LineNew := '';
  end;
end;

function PlanSwitchUndo(const AConverted: string;
  const ADelimiter: TSwitchDelimiter): TSwitchUndo;
begin
  Result := PlanSwitchUndo('', AConverted, ADelimiter);
end;

function LineEndsWithQuestionBefore(const ALine: string;
  AWordLength: Integer): Boolean;
var
  Head: string;
begin
  if (AWordLength <= 0) or (AWordLength >= Length(ALine)) then
    Exit(False);
  Head := Copy(ALine, 1, Length(ALine) - AWordLength);
  Result := (Length(Head) >= 3) and (Head[Length(Head)] = ' ') and
    (Head[Length(Head) - 1] = '?');
end;

function TryShortWordBeforeQuestion(const ALine: string; AWordLength: Integer;
  out AWord: string): Boolean;
var
  Head: string;
begin
  AWord := '';
  if (AWordLength <= 0) or (AWordLength >= Length(ALine)) then
    Exit(False);
  Head := Copy(ALine, 1, Length(ALine) - AWordLength);
  if (Length(Head) < 3) or (Head[Length(Head)] <> ' ') or
     (Head[Length(Head) - 1] <> '?') then
    Exit(False);
  Result := ShortWordEndingAt(Head, Length(Head) - 2, AWord);
end;

function ShortWordStartsRussianPhrase(const APhrase: TPhraseContext): Boolean;
begin
  Result := PhraseEndsWith(APhrase, lkEN) and
    ((APhrase.Count = 1) or (APhrase.Languages[APhrase.Count - 2] = lkRU));
end;

function AnalyzeWordPrefix(const APrefix: string; ACurrentLang: TLangKind;
  AMinLetters: Integer; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback): TAnalysisResult;
var
  Lower, OtherText, Head: string;
  OtherLayout: TLangKind;
  Margin, Delta: Integer;
begin
  Result.NeedsSwitch := False;
  Result.TargetLang := lkUnknown;
  Result.ConvertedText := '';
  Result.Mark := dmNone;
  if not (ACurrentLang in [lkEN, lkRU]) or
     (Length(APrefix) < Max(AMinLetters, EarlyLettersMin)) or
     (Length(APrefix) > EarlySwitchMaxLetters) or
     not IsPlainLayoutLetters(APrefix, ACurrentLang) or
     IsProtectedToken(APrefix) then
    Exit;
  if ACurrentLang = lkEN then
    OtherLayout := lkRU
  else
    OtherLayout := lkEN;
  Lower := APrefix.ToLower;
  if Assigned(ANeverSwitch) and ANeverSwitch(Lower) then
    Exit;
  // "ctr" may still become "ctrl"; the whole word decides.
  if (ACurrentLang = lkEN) and HasTechnicalTermWithPrefix(Lower) then
    Exit;
  OtherText := ConvertString(Lower, ACurrentLang);
  if not IsPlainLayoutLetters(OtherText, OtherLayout) or
     not HasVowel(OtherText, OtherLayout) or
     HasWordWithPrefix(Lower, ACurrentLang) or
     not HasWordWithPrefix(OtherText, OtherLayout) then
    Exit;
  Margin := SwitchMargin(AMode, True);
  Delta := LetterModelPrefixCost(Lower, ACurrentLang) -
    LetterModelPrefixCost(OtherText, OtherLayout);
  if Delta >= Margin then
  begin
    Result.NeedsSwitch := True;
    Result.TargetLang := OtherLayout;
    Result.ConvertedText := ConvertString(APrefix, ACurrentLang);
  end;
  if EffectiveDiagnosticsLevel >= dlVerbose then
  begin
    Head := 'prefix=' + QuoteTrace(Lower) + ' layout=' + LayoutToken(ACurrentLang) +
      ' mode=' + ModeToken(AMode);
    TraceHeuristic(Head + ' reason=early margin=' + IntToStr(Margin) +
      ' delta=' + IntToStr(Delta) + ' switch=' + IntToStr(Ord(Result.NeedsSwitch)));
  end;
end;

function IsEnglishQuestionMarker(const AText: string): Boolean;
var
  I: Integer;
  Letters: Integer;
begin
  // "hello?" or "a?" or "ok?": Latin letters, then '?' with no space.
  Result := False;
  if Length(AText) < 2 then
    Exit;
  if AText[Length(AText)] <> '?' then
    Exit;
  Letters := 0;
  for I := 1 to Length(AText) - 1 do
  begin
    if not IsLatinLetter(AText[I]) then
      Exit;
    Inc(Letters);
  end;
  Result := Letters >= 1;
end;

function AnalyzeSelection(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback): TAnalysisResult;
var
  Converted: string;
  I, Latin, Cyrillic: Integer;
begin
  Result.NeedsSwitch := False;
  Result.TargetLang := lkUnknown;
  Result.ConvertedText := '';
  Result.Mark := dmNone;
  if Trim(AText) = '' then
    Exit;
  Converted := ConvertSelectionSmart(AText, AMode, ANeverSwitch, nil);
  if (Converted = '') or (Converted = AText) then
    Exit;
  Latin := 0;
  Cyrillic := 0;
  for I := 1 to Length(Converted) do
    if IsLatinLetter(Converted[I]) then
      Inc(Latin)
    else if IsCyrillicLetter(Converted[I]) then
      Inc(Cyrillic);
  Result.NeedsSwitch := True;
  Result.ConvertedText := Converted;
  if Cyrillic >= Latin then
    Result.TargetLang := lkRU
  else
    Result.TargetLang := lkEN;
end;

function ConvertSelectionSmart(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback): string;
begin
  Result := ConvertSelectionSmart(AText, AMode, ANeverSwitch, nil);
end;

{ Keys that are punctuation on one layout and another sign on the other, but
  not a letter on either: "///" typed on the English layout is "..." on the
  Russian one. }
function IsCaretSymbolChar(C: Char): Boolean;
begin
  Result := CharInSet(C, ['/', '?', '@', '#', '$', '^', '&']) or (C = '№');
end;

function IsSymbolRun(const AText: string): Boolean;
var
  I: Integer;
begin
  Result := AText <> '';
  for I := 1 to Length(AText) do
    if not IsCaretSymbolChar(AText[I]) then
      Exit(False);
end;

type
  TTokenSlice = record
    IsSpace: Boolean;
    Text: string;
    Output: string;
    FinalLang: TLangKind;
    PendingShort: Boolean;
  end;

function EffectiveTokenLang(const AText: string; ADefault: TLangKind): TLangKind;
var
  I, Latin, Cyrillic: Integer;
begin
  Latin := 0;
  Cyrillic := 0;
  for I := 1 to Length(AText) do
    if IsLatinLetter(AText[I]) then
      Inc(Latin)
    else if IsCyrillicLetter(AText[I]) then
      Inc(Cyrillic);
  if (Latin = 0) and (Cyrillic = 0) then
    Exit(ADefault);
  if Cyrillic >= Latin then
    Result := lkRU
  else
    Result := lkEN;
end;

{ Two-pass token converter: first resolves full words and tracks their language,
  then resolves short 1-2 letter English-layout tokens using neighboring words
  so "d ljvt" -> "в доме" while "plan b", "Python vs Delphi" and "100 kb" stay
  English. }
function ConvertTokens(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback; AManual: Boolean): string;
var
  Tokens: TArray<TTokenSlice>;
  Count, I, StartIdx, J: Integer;
  Token, ShortCheck: string;
  Lang, NeighborLang: TLangKind;
  Analysis: TAnalysisResult;
  Phrase: TPhraseContext;
  Builder: TStringBuilder;

  procedure PushToken(AIsSpace: Boolean; const ASlice: string);
  begin
    if Count = Length(Tokens) then
      SetLength(Tokens, Max(16, Length(Tokens) * 2));
    Tokens[Count].IsSpace := AIsSpace;
    Tokens[Count].Text := ASlice;
    Tokens[Count].Output := ASlice;
    Tokens[Count].FinalLang := lkUnknown;
    Tokens[Count].PendingShort := False;
    Inc(Count);
  end;

begin
  if AText = '' then
    Exit('');
  Count := 0;
  SetLength(Tokens, 0);
  I := 1;
  while I <= Length(AText) do
  begin
    if CharInSet(AText[I], [' ', #9, #10, #13]) then
    begin
      StartIdx := I;
      while (I <= Length(AText)) and CharInSet(AText[I], [' ', #9, #10, #13]) do
        Inc(I);
      PushToken(True, Copy(AText, StartIdx, I - StartIdx));
    end
    else
    begin
      StartIdx := I;
      while (I <= Length(AText)) and
            not CharInSet(AText[I], [' ', #9, #10, #13]) do
        Inc(I);
      PushToken(False, Copy(AText, StartIdx, I - StartIdx));
    end;
  end;

  // Pass 1: resolve everything except ambiguous 1-2 letter English-layout
  // Russian function words ("b", "vs", "d", "kb"), accumulating phrase
  // context so borderline words follow the surrounding language.
  Phrase := EmptyPhrase;
  for I := 0 to Count - 1 do
  begin
    if Tokens[I].IsSpace then
      Continue;
    Token := Tokens[I].Text;
    if AManual and IsSymbolRun(Token) then
    begin
      Tokens[I].Output := ConvertStringSwap(Token);
      Continue;
    end;
    Lang := TypedLayout(Token, lkUnknown);
    ShortCheck := TrimToReading(Token, lkEN);
    if (Lang = lkEN) and (Length(ShortCheck) >= 1) and (Length(ShortCheck) <= 2) and
       not IsCodeSymbolToken(Token) and not HasProtectedPathChar(Token) and
       IsRussianFunctionWord(ConvertString(ShortCheck, lkEN).ToLower) then
    begin
      Tokens[I].PendingShort := True;
      Continue;
    end;
    Analysis := AnalyzeWordCore(Token, Lang, AMode, ANeverSwitch,
      APreferSwitch, Phrase, AManual);
    if Analysis.NeedsSwitch and (Analysis.ConvertedText <> '') then
    begin
      Tokens[I].Output := Analysis.ConvertedText;
      Tokens[I].FinalLang := Analysis.TargetLang;
    end
    else
      Tokens[I].FinalLang := EffectiveTokenLang(Token, lkUnknown);
    if Tokens[I].FinalLang <> lkUnknown then
      RememberPhraseLanguage(Phrase, Tokens[I].FinalLang);
  end;

  // Pass 2: resolve short words using the nearest resolved neighbor language.
  for I := 0 to Count - 1 do
  begin
    if not Tokens[I].PendingShort then
      Continue;
    NeighborLang := lkUnknown;
    for J := I - 1 downto 0 do
      if (not Tokens[J].IsSpace) and (Tokens[J].FinalLang <> lkUnknown) then
      begin
        NeighborLang := Tokens[J].FinalLang;
        Break;
      end;
    if NeighborLang = lkUnknown then
      for J := I + 1 to Count - 1 do
        if (not Tokens[J].IsSpace) and (Tokens[J].FinalLang <> lkUnknown) then
        begin
          NeighborLang := Tokens[J].FinalLang;
          Break;
        end;
    Phrase := EmptyPhrase;
    if NeighborLang <> lkUnknown then
      RememberPhraseLanguage(Phrase, NeighborLang);
    Analysis := AnalyzeWordCore(Tokens[I].Text, lkEN, AMode, ANeverSwitch,
      APreferSwitch, Phrase, AManual);
    if Analysis.NeedsSwitch and (Analysis.ConvertedText <> '') then
    begin
      Tokens[I].Output := Analysis.ConvertedText;
      Tokens[I].FinalLang := Analysis.TargetLang;
    end
    else
      Tokens[I].FinalLang := lkEN;
  end;

  Builder := TStringBuilder.Create(Length(AText));
  try
    for I := 0 to Count - 1 do
      Builder.Append(Tokens[I].Output);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function ConvertSelectionSmart(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback): string;
begin
  Result := ConvertTokens(AText, AMode, ANeverSwitch, APreferSwitch, False);
end;

function TextHasBothScripts(const AText: string): Boolean;
var
  I: Integer;
  C: Char;
  Latin, Cyrillic: Boolean;
begin
  Latin := False;
  Cyrillic := False;
  for I := 1 to Length(AText) do
  begin
    C := AText[I];
    if IsLatinLetter(C) then
      Latin := True
    else if IsCyrillicLetter(C) then
      Cyrillic := True;
    if Latin and Cyrillic then
      Exit(True);
  end;
  Result := False;
end;

function CountTokens(const AText: string): Integer;
var
  I: Integer;
  InToken: Boolean;
begin
  Result := 0;
  InToken := False;
  for I := 1 to Length(AText) do
    if CharInSet(AText[I], [' ', #9, #10, #13]) then
      InToken := False
    else if not InToken then
    begin
      InToken := True;
      Inc(Result);
    end;
end;

function ConvertManualSelection(const AText: string; AMode: THeuristicMode;
  const ANeverSwitch: TNeverSwitchCallback;
  const APreferSwitch: TPreferSwitchCallback): string;
begin
  // A single word is the one the gesture points at, so it is flipped whatever
  // it reads like. In longer text each word is flipped unless what was typed
  // is clearly the better reading, so words that already belong to their
  // layout stay and the ones the automatic rule left alone are converted.
  if (CountTokens(AText) <= 1) and not TextHasBothScripts(AText) then
    Result := ConvertStringSwap(AText)
  else
    Result := ConvertTokens(AText, AMode, ANeverSwitch, APreferSwitch, True);
end;

function IsPlainLetter(C: Char): Boolean; inline;
begin
  Result := IsLatinLetter(C) or IsCyrillicLetter(C);
end;

function IsCaretWordChar(C: Char): Boolean; inline;
begin
  Result := IsPlainLetter(C) or IsRussianLetterKey(C);
end;

function TryWordAtCaret(const AText: string; ACaret: Integer;
  out AStart, AEnd: Integer): Boolean;
var
  Seed, BlobStart, BlobEnd, PlainStart, PlainEnd: Integer;
  Blob: string;
  Analysis: TAnalysisResult;
  KeptStart, KeptStop, EdgeStart, EdgeStop: Integer;
  Typed: TReading;

  function PlainRun: Boolean;
  begin
    Result := PlainStart <> 0;
    if not Result then
      Exit;
    if (ACaret < PlainStart - 1) or (ACaret > PlainEnd) then
      Exit(False);
    AStart := PlainStart - 1;
    AEnd := PlainEnd;
    Result := AEnd > AStart;
  end;

begin
  // ACaret is a 0-based insertion point, the same kind EM_GETSEL returns.
  // AStart is the first character and AEnd is the one after the last.
  Result := False;
  AStart := 0;
  AEnd := 0;
  if (AText = '') or (ACaret < 0) or (ACaret > Length(AText)) then
    Exit;
  if (ACaret < Length(AText)) and IsCaretWordChar(AText[ACaret + 1]) then
    Seed := ACaret + 1
  else if (ACaret > 0) and IsCaretWordChar(AText[ACaret]) then
    Seed := ACaret
  else
  begin
    // No letters here: a run of such signs is taken whole.
    if (ACaret < Length(AText)) and IsCaretSymbolChar(AText[ACaret + 1]) then
      Seed := ACaret + 1
    else if (ACaret > 0) and IsCaretSymbolChar(AText[ACaret]) then
      Seed := ACaret
    else
      Exit;
    AStart := Seed;
    AEnd := Seed;
    while (AStart > 0) and IsCaretSymbolChar(AText[AStart]) do
      Dec(AStart);
    while (AEnd < Length(AText)) and IsCaretSymbolChar(AText[AEnd + 1]) do
      Inc(AEnd);
    Exit(True);
  end;

  BlobStart := Seed;
  BlobEnd := Seed;
  while (BlobStart > 1) and IsCaretWordChar(AText[BlobStart - 1]) do
    Dec(BlobStart);
  while (BlobEnd < Length(AText)) and IsCaretWordChar(AText[BlobEnd + 1]) do
    Inc(BlobEnd);

  PlainStart := 0;
  PlainEnd := 0;
  if (ACaret < Length(AText)) and IsPlainLetter(AText[ACaret + 1]) then
    PlainStart := ACaret + 1
  else if (ACaret > 0) and IsPlainLetter(AText[ACaret]) then
    PlainStart := ACaret;
  if PlainStart <> 0 then
  begin
    PlainEnd := PlainStart;
    while (PlainStart > 1) and IsPlainLetter(AText[PlainStart - 1]) do
      Dec(PlainStart);
    while (PlainEnd < Length(AText)) and IsPlainLetter(AText[PlainEnd + 1]) do
      Inc(PlainEnd);
  end;

  Blob := Copy(AText, BlobStart, BlobEnd - BlobStart + 1);
  Analysis := AnalyzeWord(Blob, TypedLayout(Blob, lkUnknown));
  if Analysis.NeedsSwitch and (Analysis.TargetLang = lkRU) then
  begin
    // Determine the converted span directly from Analysis.ConvertedText vs Blob
    // instead of running ReadAsRussianKeepingEdges a second time.
    if Length(Analysis.ConvertedText) = Length(Blob) then
    begin
      EdgeStart := 1;
      EdgeStop := Length(Blob);
      while (EdgeStart <= EdgeStop) and
            IsRussianLetterKey(Blob[EdgeStart]) and
            (Analysis.ConvertedText[EdgeStart] = Blob[EdgeStart]) do
        Inc(EdgeStart);
      while (EdgeStop >= EdgeStart) and
            IsRussianLetterKey(Blob[EdgeStop]) and
            (Analysis.ConvertedText[EdgeStop] = Blob[EdgeStop]) do
        Dec(EdgeStop);
      if EdgeStop >= EdgeStart then
      begin
        AStart := BlobStart + EdgeStart - 2;
        AEnd := BlobStart + EdgeStop - 1;
        if (AEnd > AStart) and (ACaret >= AStart) and (ACaret <= AEnd) then
          Exit(True);
      end;
    end
    else
    begin
      Typed := ReadAsRussianKeepingEdges(Blob.ToLower, KeptStart, KeptStop);
      if Typed.Valid and (KeptStop >= KeptStart) then
      begin
        AStart := BlobStart + KeptStart - 2;
        AEnd := BlobStart + KeptStop - 1;
        if (AEnd > AStart) and (ACaret >= AStart) and (ACaret <= AEnd) then
          Exit(True);
      end;
    end;
  end;
  Result := PlainRun;
end;

function NormalizeLineBreaks(const AText: string): string;
begin
  Result := AText.Replace(#13#10, #10).Replace(#13, #10);
end;

function CaretStepCount(const AText: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  I := 1;
  while I <= Length(AText) do
  begin
    if (AText[I] = #13) and (I < Length(AText)) and (AText[I + 1] = #10) then
      Inc(I)
    else if AText[I].IsHighSurrogate and (I < Length(AText)) and
            AText[I + 1].IsLowSurrogate then
      Inc(I);
    Inc(Result);
    Inc(I);
  end;
end;

function TryFixInitialCapitals(const AWord: string; out AFixed: string): Boolean;
begin
  Result := Ghbdtn.Typography.TryFixInitialCapitals(AWord, AFixed);
end;

function TryFixCapsLockWord(const AWord: string; out AFixed: string): Boolean;
begin
  Result := Ghbdtn.Typography.TryFixCapsLockWord(AWord, AFixed);
end;

function TryFixSpaceBeforeMark(const ALine: string; out AMark: Char): Boolean;
begin
  Result := Ghbdtn.Typography.TryFixSpaceBeforeMark(ALine, AMark);
end;

function IsRedundantSpace(const ALine: string): Boolean;
begin
  Result := Ghbdtn.Typography.IsRedundantSpace(ALine);
end;

function TryFixLetterTypo(const AWord: string; out AFixed: string): Boolean;
begin
  Result := Ghbdtn.Typography.TryFixLetterTypo(AWord, AFixed);
end;

function TryFixLineTail(const ALine: string; ADelimiter: Char;
  AFixes: TLineFixes; const AKept: TNeverSwitchCallback;
  out AOldLength: Integer; out ANewText, ALearnWord: string): Boolean;
var
  Kept: TWordKeptCallback;
begin
  if Assigned(AKept) then
    Kept :=
      function(const AWord: string): Boolean
      begin
        Result := AKept(AWord);
      end
  else
    Kept := nil;
  Result := Ghbdtn.Typography.TryFixLineTail(ALine, ADelimiter, AFixes, Kept,
    AOldLength, ANewText, ALearnWord);
end;

function ApplyCaseMode(const AText: string; AMode: TCaseMode): string;
begin
  Result := Ghbdtn.Typography.ApplyCaseMode(AText, AMode);
end;

function InvertLetterCase(const AText: string): string;
begin
  Result := Ghbdtn.Typography.InvertLetterCase(AText);
end;

end.
