unit Ghbdtn.Learning;

interface

type
  TLearningAction = (
    laRejectWeak,
    laRejectStrong,
    laAccept,
    laManualSwitch
  );

  TLearningEntry = record
    Reject: Integer;
    Prefer: Integer;
    Stamp: Integer;
  end;

const
  LearningPromotionCount = 3;
  LearningScoreCap = 12;
  MaxLearningEntries = 256;
  MinLearningStemLength = 4;

function ApplyLearningAction(const AEntry: TLearningEntry;
  AAction: TLearningAction): TLearningEntry;
function LearningBlocksSwitch(const AEntry: TLearningEntry): Boolean;
function LearningForcesSwitch(const AEntry: TLearningEntry): Boolean;
function LearningEntryWeight(const AEntry: TLearningEntry): Integer;
function BackspaceLearningAction(AErased, AConvertedLength: Integer;
  out AAction: TLearningAction): Boolean;
{ Returns the morphological stem used to group inflected forms of a word.
  Folds 'ё' to 'е' for Cyrillic and avoids stripping Russian QWERTY endings
  from genuine English dictionary words. }
function LearningWordStem(const ALower: string): string;
{ Returns a positive group id for irregular Russian word families (e.g.
  "идти"/"шёл", "человек"/"люди"), or 0 when the word is not in a family. }
function LearningFamilyId(const ALower: string): Integer;
function LearnedFormsMatch(const ALeft, ARight: string): Boolean;

implementation

uses
  System.SysUtils,
  System.Generics.Collections,
  Ghbdtn.Layout,
  Ghbdtn.WordFreq;

function ClampLearningScore(AValue: Integer): Integer;
begin
  if AValue < 0 then
    Exit(0);
  if AValue > LearningScoreCap then
    Exit(LearningScoreCap);
  Result := AValue;
end;

function ApplyLearningAction(const AEntry: TLearningEntry;
  AAction: TLearningAction): TLearningEntry;
begin
  Result := AEntry;
  case AAction of
    laRejectWeak:
      begin
        Result.Reject := ClampLearningScore(Result.Reject + 1);
        if Result.Prefer > 0 then
          Dec(Result.Prefer);
      end;
    laRejectStrong:
      begin
        // The first explicit undo reaches the promotion line. Later undos
        // keep raising it, up to the cap, so a repeated correction outlives
        // a one-off entry when the table is full.
        if Result.Reject < LearningPromotionCount then
          Result.Reject := LearningPromotionCount
        else
          Result.Reject := ClampLearningScore(Result.Reject + 1);
        Result.Prefer := 0;
      end;
    laAccept:
      if Result.Reject > 0 then
        Dec(Result.Reject);
    laManualSwitch:
      begin
        if Result.Prefer < LearningPromotionCount then
          Result.Prefer := LearningPromotionCount
        else
          Result.Prefer := ClampLearningScore(Result.Prefer + 1);
        Result.Reject := 0;
      end;
  end;
end;

function LearningBlocksSwitch(const AEntry: TLearningEntry): Boolean;
begin
  Result := (AEntry.Reject >= LearningPromotionCount) and
    (AEntry.Reject > AEntry.Prefer);
end;

function LearningForcesSwitch(const AEntry: TLearningEntry): Boolean;
begin
  Result := (AEntry.Prefer >= LearningPromotionCount) and
    (AEntry.Prefer > AEntry.Reject);
end;

function LearningEntryWeight(const AEntry: TLearningEntry): Integer;
begin
  Result := AEntry.Reject + AEntry.Prefer;
end;

function BackspaceLearningAction(AErased, AConvertedLength: Integer;
  out AAction: TLearningAction): Boolean;
begin
  // Deleting one or two letters is an edit. Deleting the whole fix is an
  // explicit rejection. Deleting at least half of a longer fix, and at least
  // three letters, is a weaker rejection.
  AAction := laRejectWeak;
  Result := False;
  if (AConvertedLength <= 0) or (AErased <= 0) then
    Exit;
  if AErased >= AConvertedLength then
  begin
    AAction := laRejectStrong;
    Exit(True);
  end;
  if (AErased >= 3) and (AErased * 2 >= AConvertedLength) then
    Result := True;
end;

const
  RuSuffixSource: array of string = [
    'ться', 'тся', 'ами', 'ями', 'ого', 'ему', 'ому', 'ыми', 'ими',
    'ешь', 'ишь', 'ете', 'ите', 'ает', 'яет', 'ует', 'аем', 'яем', 'уем',
    'ают', 'яют', 'уют', 'ить', 'ать', 'ять', 'еть', 'уть', 'ала', 'али',
    'ила', 'или',
    'ах', 'ях', 'ов', 'ев', 'ий', 'ый', 'ой', 'ая', 'яя', 'ое', 'ее',
    'ую', 'юю', 'ые', 'ие', 'ам', 'ям', 'ом', 'ем',
    'а', 'я', 'ы', 'и', 'у', 'ю', 'е', 'о', 'ь'
  ];

var
  GRuSuffixes: TArray<string>;
  GEnSuffixes: TArray<string>;
  GFamily: TDictionary<string, Integer>;
  GFamilySeq: Integer;

function EndsWithWord(const AWord, ASuffix: string): Boolean;
var
  WordLen, SufLen, I, Offset: Integer;
begin
  SufLen := Length(ASuffix);
  WordLen := Length(AWord);
  if (SufLen = 0) or (SufLen >= WordLen) then
    Exit(False);
  Offset := WordLen - SufLen;
  for I := 1 to SufLen do
    if AWord[Offset + I] <> ASuffix[I] then
      Exit(False);
  Result := True;
end;

function IsCyrillicLearningWord(const AWord: string): Boolean;
var
  I: Integer;
  C: Char;
begin
  Result := False;
  for I := 1 to Length(AWord) do
  begin
    C := AWord[I];
    if CharInSet(C, ['a'..'z']) then
      Exit(False);
    if ((C >= 'а') and (C <= 'я')) or (C = 'ё') then
      Result := True;
  end;
end;

function IsLatinLearningWord(const AWord: string): Boolean;
var
  I: Integer;
  C: Char;
begin
  Result := False;
  for I := 1 to Length(AWord) do
  begin
    C := AWord[I];
    if ((C >= 'а') and (C <= 'я')) or (C = 'ё') then
      Exit(False);
    if CharInSet(C, ['a'..'z']) then
      Result := True;
  end;
end;

function LearningWordStem(const ALower: string): string;
var
  Folded, Suffix: string;
  I: Integer;
begin
  if IsCyrillicLearningWord(ALower) then
  begin
    Folded := FoldYo(ALower);
    for I := 0 to High(GRuSuffixes) do
    begin
      Suffix := GRuSuffixes[I];
      if (Length(Folded) - Length(Suffix) >= MinLearningStemLength) and
         EndsWithWord(Folded, Suffix) then
        Exit(Copy(Folded, 1, Length(Folded) - Length(Suffix)));
    end;
    Exit(Folded);
  end;
  if IsLatinLearningWord(ALower) then
  begin
    // Russian QWERTY endings only apply to Russian words typed on the English
    // layout, never to common English words like "state"/"stats" or "form"/"forms".
    if WordCost(ALower, lkEN) >= 0 then
      Exit(ALower);
    for I := 0 to High(GEnSuffixes) do
    begin
      Suffix := GEnSuffixes[I];
      if (Length(ALower) - Length(Suffix) >= MinLearningStemLength) and
         EndsWithWord(ALower, Suffix) then
        Exit(Copy(ALower, 1, Length(ALower) - Length(Suffix)));
    end;
  end;
  Result := ALower;
end;

function LearningFamilyId(const ALower: string): Integer;
begin
  if (GFamily = nil) or not GFamily.TryGetValue(ALower, Result) then
    Result := 0;
end;

function LearnedFormsMatch(const ALeft, ARight: string): Boolean;
var
  Left, Right, LeftStem, RightStem: string;
  LeftFam, RightFam: Integer;
begin
  Left := ALeft.ToLower;
  Right := ARight.ToLower;
  if Left = Right then
    Exit(True);
  LeftStem := LearningWordStem(Left);
  RightStem := LearningWordStem(Right);
  Result := (Length(LeftStem) >= MinLearningStemLength) and (LeftStem = RightStem);
  if not Result then
  begin
    LeftFam := LearningFamilyId(Left);
    RightFam := LearningFamilyId(Right);
    Result := (LeftFam > 0) and (LeftFam = RightFam);
  end;
end;

procedure PrepareSuffixes;
var
  I, J: Integer;
  Swap: string;
begin
  SetLength(GRuSuffixes, Length(RuSuffixSource));
  SetLength(GEnSuffixes, Length(RuSuffixSource));
  for I := 0 to High(RuSuffixSource) do
  begin
    GRuSuffixes[I] := RuSuffixSource[I];
    GEnSuffixes[I] := ConvertStringSwap(RuSuffixSource[I]);
  end;
  for I := 1 to High(GRuSuffixes) do
  begin
    J := I;
    while (J > 0) and (Length(GRuSuffixes[J]) > Length(GRuSuffixes[J - 1])) do
    begin
      Swap := GRuSuffixes[J];
      GRuSuffixes[J] := GRuSuffixes[J - 1];
      GRuSuffixes[J - 1] := Swap;
      Swap := GEnSuffixes[J];
      GEnSuffixes[J] := GEnSuffixes[J - 1];
      GEnSuffixes[J - 1] := Swap;
      Dec(J);
    end;
  end;
end;

procedure AddFamily(const AWords: array of string);
var
  Id, I: Integer;
  Word, Latin: string;
begin
  Id := GFamilySeq;
  Inc(GFamilySeq);
  for I := 0 to High(AWords) do
  begin
    Word := AWords[I].ToLower;
    GFamily.AddOrSetValue(Word, Id);
    Latin := ConvertStringSwap(Word).ToLower;
    if (Latin <> '') and (Latin <> Word) then
      GFamily.AddOrSetValue(Latin, Id);
  end;
end;

procedure PrepareFamilies;
begin
  GFamily := TDictionary<string, Integer>.Create;
  GFamilySeq := 1;
  AddFamily(['идти', 'иду', 'идёт', 'идет', 'идём', 'идем', 'идут',
    'шёл', 'шел', 'шла', 'шло', 'шли']);
  AddFamily(['человек', 'человека', 'люди', 'людей', 'людям', 'людьми']);
  AddFamily(['ребёнок', 'ребенок', 'ребёнка', 'ребенка', 'дети', 'детей',
    'детям']);
  AddFamily(['хороший', 'хорошая', 'хорошее', 'хорошие', 'хорошо',
    'лучше', 'лучший', 'лучшая', 'лучшее', 'лучшие']);
  AddFamily(['плохой', 'плохая', 'плохое', 'плохие', 'плохо',
    'хуже', 'худший', 'худшая', 'худшее', 'худшие']);
  AddFamily(['брать', 'беру', 'берёт', 'берет', 'взять', 'возьму',
    'возьмёт', 'возьмет', 'взял', 'взяла', 'взяли']);
  AddFamily(['говорить', 'говорю', 'говорит', 'сказать', 'скажу',
    'скажет', 'сказал', 'сказала', 'сказали']);
end;

initialization
  PrepareSuffixes;
  PrepareFamilies;

finalization
  GFamily.Free;

end.
