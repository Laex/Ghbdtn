unit Ghbdtn.Tests.Reliability;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TReliabilityTests = class
  public
    [Test]
    procedure SettingsToleratesWrongJsonFieldTypes;
    [Test]
    procedure SettingsSavesUtf8WithoutBom;
    [Test]
    procedure SettingsRemovesApplicationRuleWithPathWildcard;
    [Test]
    procedure SettingsIndexedLearningMatchesInflectedAndSkipsEnglishCollision;
    [Test]
    procedure DiagnosticsRotatesAndSurvivesLockedReset;
    [Test]
    procedure DarkerShadeResolvesSystemColor;
    [Test]
    procedure TypedLineTracksEditsTailCopyAndTrailingRuns;
    [Test]
    procedure LearningStoreLookupDecisionAndCapStampPreserveIndex;
    [Test]
    procedure SettingsConfigStampIncrementsAndLineFixFlagsAggregate;
  end;

implementation

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.UITypes,
  Ghbdtn.Analyzer,
  Ghbdtn.Colors,
  Ghbdtn.Diagnostics,
  Ghbdtn.Learning,
  Ghbdtn.LearningStore,
  Ghbdtn.LineBuffer,
  Ghbdtn.Settings;

function UniqueTempFile(const APrefix, AExt: string): string;
var
  Guid: TGUID;
begin
  CreateGUID(Guid);
  Result := TPath.Combine(TPath.GetTempPath,
    'ghbdtn-' + APrefix + '-' + GUIDToString(Guid).Trim(['{', '}']) + AExt);
end;

procedure TReliabilityTests.SettingsToleratesWrongJsonFieldTypes;
var
  Path: string;
  Settings: TSettings;
begin
  Path := UniqueTempFile('bad-types', '.json');
  Settings := TSettings.Create(Path);
  try
    // Wrong types on array/object sections must not discard valid settings.
    TFile.WriteAllText(Path,
      '{"SoundVolume": 65, "Exclusions": null, "ApplicationRules": 42, ' +
      '"CaseFixKept": "not-an-array", "NeverSwitchLearning": []}',
      TEncoding.UTF8);
    Settings.LoadFromFile;
    Assert.AreEqual(65, Settings.SoundVolume);
  finally
    Settings.Free;
    if TFile.Exists(Path) then TFile.Delete(Path);
    if TFile.Exists(Path + '.bak') then TFile.Delete(Path + '.bak');
  end;
end;

procedure TReliabilityTests.SettingsSavesUtf8WithoutBom;
var
  Path: string;
  Settings: TSettings;
  Raw: TBytes;
begin
  Path := UniqueTempFile('no-bom', '.json');
  Settings := TSettings.Create(Path);
  try
    Settings.SaveToFile;
    Raw := TFile.ReadAllBytes(Path);
    Assert.IsTrue(Length(Raw) >= 2);
    // RFC 8259 JSON must start with '{', not UTF-8 BOM (EF BB BF).
    Assert.IsFalse((Length(Raw) >= 3) and (Raw[0] = $EF) and (Raw[1] = $BB) and (Raw[2] = $BF));
    Assert.AreEqual(Byte(Ord('{')), Raw[0]);
  finally
    Settings.Free;
    if TFile.Exists(Path) then TFile.Delete(Path);
    if TFile.Exists(Path + '.bak') then TFile.Delete(Path + '.bak');
  end;
end;

procedure TReliabilityTests.SettingsRemovesApplicationRuleWithPathWildcard;
var
  Path: string;
  Settings: TSettings;
begin
  Path := UniqueTempFile('rule-path', '.json');
  Settings := TSettings.Create(Path);
  try
    Settings.SetApplicationRuleOverrides('*\tools\*.exe',
      True, False, False, False, False, False, False, hmBalanced);
    Assert.AreEqual(1, Integer(Length(Settings.ListApplicationRules)));
    Settings.RemoveApplicationRule('*\tools\*.exe');
    Assert.AreEqual(0, Integer(Length(Settings.ListApplicationRules)));
  finally
    Settings.Free;
  end;
end;

procedure TReliabilityTests.SettingsIndexedLearningMatchesInflectedAndSkipsEnglishCollision;
var
  Settings: TSettings;
begin
  Settings := TSettings.Create(UniqueTempFile('idx-learn', '.json'));
  try
    Settings.ObserveLearning('самолёт', laRejectStrong, 'notepad.exe');
    Assert.IsTrue(Settings.IsNeverSwitchWord('самолета', 'notepad.exe'));
    Assert.IsTrue(Settings.IsNeverSwitchWord('самолёты', 'notepad.exe'));

    Settings.ObserveLearning('идти', laRejectStrong, 'notepad.exe');
    Assert.IsTrue(Settings.IsNeverSwitchWord('шёл', 'notepad.exe'));

    // Common English words must not collide via Russian QWERTY suffix stripping.
    Settings.ObserveLearning('state', laRejectStrong, 'code.exe');
    Assert.IsTrue(Settings.IsNeverSwitchWord('state', 'code.exe'));
    Assert.IsFalse(Settings.IsNeverSwitchWord('stats', 'code.exe'));
    Assert.IsFalse(Settings.IsNeverSwitchWord('stat', 'code.exe'));
  finally
    Settings.Free;
  end;
end;

procedure TReliabilityTests.DiagnosticsRotatesAndSurvivesLockedReset;
var
  Path: string;
  LockStream: TFileStream;
  BigPayload: string;
begin
  Path := UniqueTempFile('diag-rot', '.log');
  ConfigureDiagnostics(Path, dlError);
  try
    // Pre-fill past 512 KB to trigger rotation on the next entry.
    BigPayload := StringOfChar('x', 520 * 1024);
    TFile.WriteAllText(Path, BigPayload, TEncoding.UTF8);
    LogDiagnostic(dlError, deWorkerFailure, 1, 'after-rotate');
    Assert.IsTrue(TFile.Exists(Path + '.1'));
    Assert.IsTrue(TFile.Exists(Path));

    // Locking the active log must not raise from ResetDiagnostics.
    LockStream := TFileStream.Create(Path, fmOpenRead or fmShareExclusive);
    try
      ResetDiagnostics;
      Assert.IsFalse(TFile.Exists(Path + '.1'));
    finally
      LockStream.Free;
    end;
    ResetDiagnostics;
    Assert.IsFalse(TFile.Exists(Path));
  finally
    ConfigureDiagnostics('', dlOff);
    if TFile.Exists(Path) then TFile.Delete(Path);
    if TFile.Exists(Path + '.1') then TFile.Delete(Path + '.1');
    if TFile.Exists(Path + '.2') then TFile.Delete(Path + '.2');
  end;
end;

procedure TReliabilityTests.DarkerShadeResolvesSystemColor;
var
  SysFace: TColor;
  Dark, Expected: TColor;
  SysRgb: Cardinal;
begin
  SysFace := TColor($80000000 or COLOR_BTNFACE);
  SysRgb := GetSysColor(COLOR_BTNFACE);
  Expected := TColor(Winapi.Windows.RGB(
    Round(GetRValue(SysRgb) * 0.6),
    Round(GetGValue(SysRgb) * 0.6),
    Round(GetBValue(SysRgb) * 0.6)));
  Dark := DarkerShade(SysFace);
  Assert.AreEqual(Integer(Expected), Integer(Dark));
end;

procedure TReliabilityTests.TypedLineTracksEditsTailCopyAndTrailingRuns;
var
  Line: TTypedLine;
  Word, Original, Converted: string;
  I: Integer;
begin
  Line := Default(TTypedLine);
  Assert.IsTrue(Line.IsEmpty);
  Line.Append('g');
  Line.Append('h');
  Line.Append('b');
  Line.Append('d');
  Line.Append('t');
  Line.Append('n');
  Line.NoteDelimiter(False, True, #0);
  Assert.AreEqual('ghbdtn ', Line.Text);
  Assert.IsTrue(Line.HasLetter);
  Assert.AreEqual(' ', Line.LastChar);
  Assert.IsTrue(Line.TryLastWordBeforeSpaces(Word, Original, Converted));
  Assert.AreEqual('ghbdtn', Word);
  Assert.AreEqual('ghbdtn ', Original);
  Assert.AreEqual('привет ', Converted);

  Line.ReplaceTail(Length(Original), Converted);
  Assert.AreEqual('привет ', Line.Text);
  Assert.AreEqual('вет ', Line.TailCopy(4));

  Line.Clear;
  Line.Append('/');
  Line.Append('/');
  Line.Append('/');
  Assert.IsFalse(Line.HasLetter);
  Assert.IsTrue(Line.TryTrailingSymbolRun(Original, Converted));
  Assert.AreEqual('///', Original);
  Assert.AreEqual('...', Converted);

  Line.NoteDelimiter(True, False, #0);
  Assert.IsTrue(Line.IsEmpty);

  for I := 1 to MaxLineChars + 30 do
    Line.Append('a');
  Assert.AreEqual(MaxLineChars, Line.CharLength);
end;

procedure TReliabilityTests.LearningStoreLookupDecisionAndCapStampPreserveIndex;
var
  Store: TLearningStore;
  I: Integer;
  Snap: TArray<TLearningSnapshotItem>;
begin
  Store := TLearningStore.Create;
  try
    Store.StoreLoaded('деплоить', LearningPromotionCount, 0, 'code.exe');
    Store.StoreLoaded('ghbdtn', 0, LearningPromotionCount, AllApplicationsLearning);
    Store.FinalizeLoad;

    Assert.AreEqual(Integer(ldNeverSwitch),
      Integer(Store.LookupDecision('деплоите', 'code.exe')));
    Assert.AreEqual(Integer(ldPreferSwitch),
      Integer(Store.LookupDecision('ghbdtn', 'notepad.exe')));
    Assert.AreEqual(Integer(ldNone),
      Integer(Store.LookupDecision('unknownword', 'notepad.exe')));

    // Repeating rejections past the cap keeps the entry intact without dropping
    // the stem index match.
    for I := 1 to LearningScoreCap + 3 do
      Store.Observe('деплоить', laRejectStrong, 'code.exe');
    Assert.AreEqual(Integer(ldNeverSwitch),
      Integer(Store.LookupDecision('деплоила', 'code.exe')));

    Snap := Store.ExportSnapshot;
    Assert.AreEqual(2, Integer(Length(Snap)));
  finally
    Store.Free;
  end;
end;

procedure TReliabilityTests.SettingsConfigStampIncrementsAndLineFixFlagsAggregate;
var
  Settings: TSettings;
  Stamp0, Stamp1, Stamp2: Integer;
  Flags: TLineFixes;
begin
  Settings := TSettings.Create(UniqueTempFile('stamp', '.json'));
  try
    Stamp0 := Settings.ConfigStamp;
    Settings.AddExclusion('custom-app.exe');
    Stamp1 := Settings.ConfigStamp;
    Assert.IsTrue(Stamp1 > Stamp0);

    Settings.SetApplicationRule('custom-app.exe', False);
    Stamp2 := Settings.ConfigStamp;
    Assert.IsTrue(Stamp2 > Stamp1);

    Settings.FixPunctuationSpacing := True;
    Settings.FixLetterTypos := False;
    Settings.CapitalizeSentences := True;
    Settings.TypographicDash := True;
    Settings.TypographicQuotes := False;
    Settings.RemoveRepeatedWords := True;
    Flags := Settings.LineFixFlags;
    Assert.IsTrue(lfSpacing in Flags);
    Assert.IsFalse(lfLetterTypos in Flags);
    Assert.IsTrue(lfSentenceCapital in Flags);
    Assert.IsTrue(lfDash in Flags);
    Assert.IsFalse(lfQuotes in Flags);
    Assert.IsTrue(lfRepeatedWord in Flags);
  finally
    Settings.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TReliabilityTests);

end.
