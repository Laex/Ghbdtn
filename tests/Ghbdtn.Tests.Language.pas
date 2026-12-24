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
  end;

implementation

uses
  Winapi.Windows,
  System.SysUtils,
  Ghbdtn.Analyzer,
  Ghbdtn.Heuristics,
  Ghbdtn.Layout,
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

initialization
  TDUnitX.RegisterTestFixture(TLanguageImprovementTests);

end.
