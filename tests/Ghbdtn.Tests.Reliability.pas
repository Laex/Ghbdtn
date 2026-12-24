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

initialization
  TDUnitX.RegisterTestFixture(TReliabilityTests);

end.
