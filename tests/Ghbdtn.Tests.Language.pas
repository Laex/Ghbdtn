unit Ghbdtn.Tests.Language;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TLanguageImprovementTests = class
  public
    [Test]
    procedure DirectionalConversionRoundTripsSharedPunctuation;
    [Test]
    procedure ExactPlanSwitchUndoRestoresOriginalText;
    [Test]
    procedure SelectionConversionKeepsShortEnglishAndCodeTokens;
    [Test]
    procedure AnalyzeSelectionDoesNotCorruptValidWords;
    [Test]
    procedure ProtectsPathMarkersForeignUnicodeAndAllowsMp3Extensions;
    [Test]
    procedure NormalizationKeepsRussianLetterKeysWithoutCollisions;
    [Test]
    procedure EarlySwitchHandlesYoAndLetterModelPenalizesForeignChars;
    [Test]
    procedure TypographyProtectsCamelTermsEnglishQuotesAndDomains;
    [Test]
    procedure PhraseBiasFollowsRecentLanguageSwitch;
    [Test]
    procedure TranslitHandlesAllCapsDigraphsAndQuotedEnglish;
    [Test]
    procedure WordFreqHasNoBrokenAccentFragmentsAndHandlesUnknown;
    [Test]
    procedure ReadingBoundsPathologicalEdgePunctuation;
    [Test]
    procedure HyphenatedCompoundWordsSwitchAndStayAccurate;
    [Test]
    procedure MixedLayoutWordKeepsOuterPunctuation;
    [Test]
    procedure SelectionConversionUsesSentenceContext;
    [Test]
    procedure ExpandedCliChatAndContractionsSwitchAccurately;
    [Test]
    procedure VerbStemmingAndExtendedWordFamiliesMatch;
    [Test]
    procedure TypographyRespectsExtendedRussianAbbreviations;
    [Test]
    procedure AnalyzeWordHotPathStaysFast;
  end;

implementation

uses
  Winapi.Windows,
  System.Diagnostics,
  System.SysUtils,
  Ghbdtn.Analyzer,
  Ghbdtn.Heuristics,
  Ghbdtn.Layout,
  Ghbdtn.Learning,
  Ghbdtn.LetterModel,
  Ghbdtn.Phrase,
  Ghbdtn.Reading,
  Ghbdtn.Translit,
  Ghbdtn.Typography,
  Ghbdtn.WordFreq;

procedure TLanguageImprovementTests.DirectionalConversionRoundTripsSharedPunctuation;
begin
  Assert.AreEqual('...', ConvertString('///', lkEN));
  Assert.AreEqual('///', ConvertString('...', lkRU));
  Assert.AreEqual('"', ConvertString('@', lkEN));
  Assert.AreEqual('@', ConvertString('"', lkRU));
  Assert.AreEqual(';', ConvertString('$', lkEN));
  Assert.AreEqual('$', ConvertString(';', lkRU));
  Assert.AreEqual('?', ConvertString('&', lkEN));
  Assert.AreEqual('&', ConvertString('?', lkRU));
  Assert.AreEqual('\', MapVirtualKeyToChar(VK_OEM_5, False, lkEN));
  Assert.AreEqual('|', MapVirtualKeyToChar(VK_OEM_5, True, lkEN));
  Assert.AreEqual('/', MapVirtualKeyToChar(VK_OEM_5, True, lkRU));
end;

procedure TLanguageImprovementTests.ExactPlanSwitchUndoRestoresOriginalText;
var
  Delim: TSwitchDelimiter;
  Undo: TSwitchUndo;
begin
  Delim := DelimiterAfterSwitch(VK_SPACE, #0, #0);
  Undo := PlanSwitchUndo('Ye? gjrf', 'Ну, пока', Delim);
  Assert.AreEqual('Ye? gjrf', Undo.NewText);
  Assert.AreEqual(Length('Ну, пока') + 1, Undo.EraseCount);

  Undo := PlanSwitchUndo('отрtlfrnbhjdfyj', 'отредактировано', Delim);
  Assert.AreEqual('отрtlfrnbhjdfyj', Undo.NewText);

  Undo := PlanSwitchUndo('работюьв', 'работ.md', Delim);
  Assert.AreEqual('работюьв', Undo.NewText);
end;

procedure TLanguageImprovementTests.SelectionConversionKeepsShortEnglishAndCodeTokens;
begin
  Assert.AreEqual('plan b', ConvertSelectionSmart('plan b', hmBalanced, nil));
  Assert.AreEqual('Python vs Delphi', ConvertSelectionSmart('Python vs Delphi', hmBalanced, nil));
  Assert.AreEqual('100 kb', ConvertSelectionSmart('100 kb', hmBalanced, nil));
  Assert.AreEqual('Use C++ or C#', ConvertSelectionSmart('Use C++ or C#', hmBalanced, nil));
  Assert.AreEqual('в доме', ConvertManualSelection('d ljvt', hmBalanced, nil, nil));
end;

procedure TLanguageImprovementTests.AnalyzeSelectionDoesNotCorruptValidWords;
var
  Res: TAnalysisResult;
begin
  Res := AnalyzeSelection('Hello ghbdtn', hmBalanced, nil);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('Hello привет', Res.ConvertedText);
end;

procedure TLanguageImprovementTests.ProtectsPathMarkersForeignUnicodeAndAllowsMp3Extensions;
var
  Res: TAnalysisResult;
begin
  // Leading path/handle markers stay protected.
  Assert.IsFalse(AnalyzeWord('/b', lkEN).NeedsSwitch);
  Assert.IsFalse(AnalyzeWord('@b', lkEN).NeedsSwitch);
  Assert.IsFalse(AnalyzeWord('_var', lkEN).NeedsSwitch);

  // Foreign non-Cyrillic Unicode is not misclassified as Russian.
  Assert.IsFalse(AnalyzeWord('über', lkUnknown).NeedsSwitch);
  Assert.IsFalse(AnalyzeWord('café', lkUnknown).NeedsSwitch);

  // File extensions containing digits (.mp3 / .mp4) still switch ("юьз3" = ".mp3").
  Res := AnalyzeWord('юьз3', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('.mp3', Res.ConvertedText);

  Res := AnalyzeWord('песняюьз3', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('песня.mp3', Res.ConvertedText);
end;

procedure TLanguageImprovementTests.NormalizationKeepsRussianLetterKeysWithoutCollisions;
begin
  Assert.AreEqual('example', NormalizeAnalyzedWord('"Example,"'));
  Assert.AreEqual(';bznm', NormalizeAnalyzedWord(';bznm'));
  Assert.AreEqual('''nj', NormalizeAnalyzedWord('''nj'));
  Assert.AreEqual(',sk', NormalizeAnalyzedWord(',sk'));
  Assert.AreNotEqual(NormalizeAnalyzedWord('''nj'), NormalizeAnalyzedWord('nj'));
  Assert.AreNotEqual(NormalizeAnalyzedWord(',sk'), NormalizeAnalyzedWord('sk'));
end;

procedure TLanguageImprovementTests.EarlySwitchHandlesYoAndLetterModelPenalizesForeignChars;
begin
  Assert.IsTrue(IsCyrillicLetter('ё'));
  Assert.IsTrue(IsCyrillicLetter('Ё'));
  Assert.IsTrue(LetterModelCost('жщъф', lkEN) > LetterModelCost('qzxj', lkEN));
  Assert.AreEqual(0, LetterModelCost('test', lkUnknown));
end;

procedure TLanguageImprovementTests.TypographyProtectsCamelTermsEnglishQuotesAndDomains;
var
  Fixed, NewText, Learn: string;
  OldLen: Integer;
begin
  // Technical names with lowercase first letter stay intact.
  Assert.IsFalse(TryFixCapsLockWord('cURL', Fixed));
  Assert.IsFalse(TryFixCapsLockWord('gRPC', Fixed));
  Assert.IsFalse(TryFixCapsLockWord('sRGB', Fixed));
  Assert.IsFalse(TryFixCapsLockWord('mDNS', Fixed));
  Assert.IsTrue(TryFixCapsLockWord('hELLO', Fixed));
  Assert.AreEqual('Hello', Fixed);

  // Quotes stay ASCII in English/code lines and turn into guillemets in Russian.
  Assert.IsFalse(TryFixLineTail('git commit -m "fix"', ' ', [lfQuotes], nil,
    OldLen, NewText, Learn));
  Assert.IsTrue(TryFixLineTail('он сказал "да"', ' ', [lfQuotes], nil,
    OldLen, NewText, Learn));
  Assert.AreEqual('«да»', NewText);

  // Closing guillemet before period still starts a new sentence.
  Assert.IsTrue(TryFixLineTail('Он сказал «да». привет', ' ',
    [lfSentenceCapital], nil, OldLen, NewText, Learn));
  Assert.AreEqual('Привет', NewText);

  // Domain names and abbreviations do not trigger sentence capitalization.
  Assert.AreEqual('Visit example.com now',
    ApplyCaseMode('visit example.com now', cmCapitalize));
end;

procedure TLanguageImprovementTests.PhraseBiasFollowsRecentLanguageSwitch;
var
  Phrase: TPhraseContext;
begin
  Phrase := EmptyPhrase;
  RememberPhraseLanguage(Phrase, lkEN);
  RememberPhraseLanguage(Phrase, lkEN);
  RememberPhraseLanguage(Phrase, lkEN);
  RememberPhraseLanguage(Phrase, lkRU);
  RememberPhraseLanguage(Phrase, lkRU);
  // Last two words are Russian, so English stops pulling against Russian.
  Assert.AreEqual(2 * PhraseBiasUnit, PhraseScoreBias(Phrase, lkRU));
  Assert.AreEqual(0, PhraseScoreBias(Phrase, lkEN));
end;

procedure TLanguageImprovementTests.TranslitHandlesAllCapsDigraphsAndQuotedEnglish;
begin
  Assert.AreEqual('МАКС', FromTranslit('MAX'));
  Assert.AreEqual('ТЕКСТ', FromTranslit('TEXT'));
  Assert.AreEqual('ОБЪЕКТ', FromTranslit('OB''''EKT'));
  Assert.AreEqual('СОЛЬ', FromTranslit('SOL'''));
  Assert.AreEqual('''хелло''', FromTranslit('''hello'''));
end;

procedure TLanguageImprovementTests.WordFreqHasNoBrokenAccentFragmentsAndHandlesUnknown;
begin
  Assert.AreEqual(-1, WordCost('ркви', lkRU));
  Assert.AreEqual(-1, WordCost('шкин', lkRU));
  Assert.AreEqual(-1, WordCost('нцлер', lkRU));
  Assert.AreEqual(-1, WordCost('привет', lkUnknown));
  Assert.IsFalse(HasWordWithPrefix('', lkRU));
  Assert.IsFalse(HasWordWithPrefix('пр', lkUnknown));
  Assert.IsFalse(HasTechnicalTermWithPrefix(''));
  Assert.IsTrue(HasTechnicalTermWithPrefix('ctr'));
  Assert.IsFalse(HasVowel('hello', lkUnknown));
  Assert.IsTrue(HasVowel('HELLO', lkEN));
end;

procedure TLanguageImprovementTests.ReadingBoundsPathologicalEdgePunctuation;
var
  LongRun: string;
  R: TReading;
  StartIdx, StopIdx: Integer;
begin
  LongRun := StringOfChar('.', 60) + 'a' + StringOfChar('.', 60);
  R := ReadAsEnglish(LongRun);
  Assert.IsTrue(R.Valid);
  R := ReadAsRussianKeepingEdges(LongRun, StartIdx, StopIdx);
  Assert.IsTrue(R.Valid);
end;

procedure TLanguageImprovementTests.HyphenatedCompoundWordsSwitchAndStayAccurate;
var
  Res: TAnalysisResult;
begin
  Res := AnalyzeWord('xnj-kb,j', lkEN);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('что-либо', Res.ConvertedText);

  Res := AnalyzeWord('gj-yjdjve', lkEN);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('по-новому', Res.ConvertedText);

  Res := AnalyzeWord('згдд-куйгуые', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('pull-request', Res.ConvertedText);

  Res := AnalyzeWord('куфв-щтдн', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('read-only', Res.ConvertedText);

  Assert.IsFalse(AnalyzeWord('по-новому', lkRU).NeedsSwitch);
  Assert.IsFalse(AnalyzeWord('pull-request', lkEN).NeedsSwitch);
  Assert.IsFalse(AnalyzeWord('read-only', lkEN).NeedsSwitch);
end;

procedure TLanguageImprovementTests.MixedLayoutWordKeepsOuterPunctuation;
var
  Res: TAnalysisResult;
begin
  Res := AnalyzeWord('(отрtlfrnbhjdfyj)', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('(отредактировано)', Res.ConvertedText);

  Res := AnalyzeWord('Сбjhrf,', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('Сборка,', Res.ConvertedText);

  Res := AnalyzeWord('академb.', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('академию', Res.ConvertedText);

  Res := AnalyzeWord('helдщ!', lkEN);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('hello!', Res.ConvertedText);

  Assert.IsFalse(AnalyzeWord('слово,', lkRU).NeedsSwitch);
  Assert.IsFalse(AnalyzeWord('напр.', lkRU).NeedsSwitch);
end;

procedure TLanguageImprovementTests.SelectionConversionUsesSentenceContext;
begin
  Assert.AreEqual('привет как веру',
    ConvertSelectionSmart('привет как dthe', hmBalanced, nil));
  Assert.AreEqual('take this celf',
    ConvertSelectionSmart('take this celf', hmBalanced, nil));
end;

procedure TLanguageImprovementTests.ExpandedCliChatAndContractionsSwitchAccurately;
var
  Res: TAnalysisResult;
begin
  Res := AnalyzeWord('фкутэе', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('aren''t', Res.ConvertedText);

  Res := AnalyzeWord('цукутэе', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('weren''t', Res.ConvertedText);

  Res := AnalyzeWord('лгиусед', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('kubectl', Res.ConvertedText);

  Res := AnalyzeWord('пкуз', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('grep', Res.ConvertedText);

  Res := AnalyzeWord('ыгвщ', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('sudo', Res.ConvertedText);

  Res := AnalyzeWord('ьлвшк', lkRU);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('mkdir', Res.ConvertedText);

  Res := AnalyzeWord('lfdfq', lkEN);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('давай', Res.ConvertedText);

  Res := AnalyzeWord('crbym', lkEN);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('скинь', Res.ConvertedText);

  Res := AnalyzeWord('cjpdjybvcz', lkEN);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('созвонимся', Res.ConvertedText);

  Res := AnalyzeWord('gkfythrf', lkEN);
  Assert.IsTrue(Res.NeedsSwitch);
  Assert.AreEqual('планерка', Res.ConvertedText);
end;

procedure TLanguageImprovementTests.VerbStemmingAndExtendedWordFamiliesMatch;
begin
  Assert.IsTrue(LearnedFormsMatch('коммитить', 'коммиты'));
  Assert.IsTrue(LearnedFormsMatch('коммитить', 'коммитила'));
  Assert.IsTrue(LearnedFormsMatch('деплоить', 'деплоите'));
  Assert.IsTrue(LearnedFormsMatch('хорошо', 'лучше'));
  Assert.IsTrue(LearnedFormsMatch('плохо', 'хуже'));
  Assert.IsTrue(LearnedFormsMatch('брать', 'взял'));
  Assert.IsTrue(LearnedFormsMatch('говорить', 'сказал'));
  Assert.IsFalse(LearnedFormsMatch('привет', 'привычка'));
  Assert.IsFalse(LearnedFormsMatch('state', 'stats'));
end;

procedure TLanguageImprovementTests.TypographyRespectsExtendedRussianAbbreviations;
var
  OldLen: Integer;
  NewText, Learn: string;
begin
  Assert.IsFalse(TryFixLineTail('см. табл. первая', ' ',
    [lfSentenceCapital], nil, OldLen, NewText, Learn));
  Assert.IsFalse(TryFixLineTail('проф. иванов', ' ',
    [lfSentenceCapital], nil, OldLen, NewText, Learn));
end;

procedure TLanguageImprovementTests.AnalyzeWordHotPathStaysFast;
const
  Samples: array[0..9] of string = (
    'привет', 'hello', 'ghbdtn', 'руддщ', '[jhjij',
    'xnj-kb,j', 'згдд-куйгуые', 'работюьв', 'отрtlfrnbhjdfyj', 'example.com'
  );
  SampleLangs: array[0..9] of TLangKind = (
    lkRU, lkEN, lkEN, lkRU, lkEN, lkEN, lkRU, lkRU, lkRU, lkEN
  );
var
  Watch: TStopwatch;
  I, Idx: Integer;
  SwitchedCount: Integer;
begin
  // Warm up lazily initialized structures before timing.
  for Idx := Low(Samples) to High(Samples) do
    AnalyzeWord(Samples[Idx], SampleLangs[Idx]);

  SwitchedCount := 0;
  Watch := TStopwatch.StartNew;
  for I := 1 to 500 do
    for Idx := Low(Samples) to High(Samples) do
    begin
      if AnalyzeWord(Samples[Idx], SampleLangs[Idx]).NeedsSwitch then
        Inc(SwitchedCount);
      if AnalyzeWordPrefix('ghbd', lkEN, 4, hmBalanced, nil).NeedsSwitch then
        Inc(SwitchedCount);
    end;
  Watch.Stop;
  Assert.IsTrue(SwitchedCount > 0);
  // 5000 full word analyses + 5000 prefix checks must finish well under 1 s
  // even in an unoptimized Debug build.
  Assert.IsTrue(Watch.ElapsedMilliseconds < 1000,
    Format('Hot path took %d ms for 10000 evaluations', [Watch.ElapsedMilliseconds]));
end;

initialization
  TDUnitX.RegisterTestFixture(TLanguageImprovementTests);

end.
