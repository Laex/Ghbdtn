unit Ghbdtn.Tests.Update;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TUpdateSecurityTests = class
  public
    [Test]
    procedure ValidatesAllowedHttpsUrls;
    [Test]
    procedure ValidatesSha256Format;
    [Test]
    procedure EnforcesPackageEntryAllowlist;
    [Test]
    procedure ExtractsValidPackageAndRejectsUnsafeZip;
    [Test]
    procedure AppliesStagedUpdateAndCleansOldFilesRecursively;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  System.Zip,
  Ghbdtn.Update;

function UniqueTempDir(const APrefix: string): string;
var
  Guid: TGUID;
begin
  CreateGUID(Guid);
  Result := TPath.Combine(TPath.GetTempPath,
    'ghbdtn-' + APrefix + '-' + GUIDToString(Guid).Trim(['{', '}']));
  ForceDirectories(Result);
end;

procedure WriteZipEntry(const AZipPath, AEntryName, AContent: string);
var
  Zip: TZipFile;
  Bytes: TBytes;
begin
  Zip := TZipFile.Create;
  try
    if FileExists(AZipPath) then
      Zip.Open(AZipPath, zmReadWrite)
    else
      Zip.Open(AZipPath, zmWrite);
    Bytes := TEncoding.UTF8.GetBytes(AContent);
    Zip.Add(Bytes, AEntryName);
  finally
    Zip.Free;
  end;
end;

procedure TUpdateSecurityTests.ValidatesAllowedHttpsUrls;
begin
  Assert.IsTrue(IsAllowedUpdateUrl('https://github.com/Laex/Ghbdtn/releases/download/v1.0.0/Ghbdtn-v1.0.0-win64.zip'));
  Assert.IsTrue(IsAllowedUpdateUrl('https://api.github.com/repos/Laex/Ghbdtn/releases/latest'));
  Assert.IsTrue(IsAllowedUpdateUrl('https://objects.githubusercontent.com/some/path'));
  Assert.IsTrue(IsAllowedUpdateUrl('https://release-assets.githubusercontent.com/asset'));

  Assert.IsFalse(IsAllowedUpdateUrl('http://github.com/Laex/Ghbdtn/releases/latest'));
  Assert.IsFalse(IsAllowedUpdateUrl('https://example.com/Ghbdtn.zip'));
  Assert.IsFalse(IsAllowedUpdateUrl('https://github.com.evil.org/Ghbdtn.zip'));
  Assert.IsFalse(IsAllowedUpdateUrl('file:///C:/Windows/win.ini'));
  Assert.IsFalse(IsAllowedUpdateUrl(''));
end;

procedure TUpdateSecurityTests.ValidatesSha256Format;
begin
  Assert.IsTrue(IsValidSha256(StringOfChar('a', 64)));
  Assert.IsTrue(IsValidSha256('0123456789ABCDEF0123456789abcdef0123456789ABCDEF0123456789abcdef'));
  Assert.IsFalse(IsValidSha256('abcdef'));
  Assert.IsFalse(IsValidSha256(StringOfChar('a', 63)));
  Assert.IsFalse(IsValidSha256(StringOfChar('a', 65)));
  Assert.IsFalse(IsValidSha256(StringOfChar('g', 64)));
  Assert.IsFalse(IsValidSha256(''));
end;

procedure TUpdateSecurityTests.EnforcesPackageEntryAllowlist;
begin
  Assert.IsTrue(IsAllowedPackageEntry('Ghbdtn.exe'));
  Assert.IsTrue(IsAllowedPackageEntry('sub/helper.dll'));
  Assert.IsTrue(IsAllowedPackageEntry('LICENSE'));
  Assert.IsTrue(IsAllowedPackageEntry('README.md'));
  Assert.IsFalse(IsAllowedPackageEntry('config.json'));
  Assert.IsFalse(IsAllowedPackageEntry('config.json.bak'));
  Assert.IsFalse(IsAllowedPackageEntry('sub/config.json'));
  Assert.IsFalse(IsAllowedPackageEntry('install.bat'));
  Assert.IsFalse(IsAllowedPackageEntry('run.ps1'));
  Assert.IsFalse(IsAllowedPackageEntry(''));
end;

procedure TUpdateSecurityTests.ExtractsValidPackageAndRejectsUnsafeZip;
var
  WorkDir, ZipPath, StagingDir, Error: string;
begin
  WorkDir := UniqueTempDir('upd-extract');
  try
    // Valid package with Ghbdtn.exe.
    ZipPath := TPath.Combine(WorkDir, 'good.zip');
    StagingDir := TPath.Combine(WorkDir, 'stage-good');
    WriteZipEntry(ZipPath, 'Ghbdtn.exe', 'MZ-dummy');
    Assert.IsTrue(ExtractUpdate(ZipPath, StagingDir, Error), Error);
    Assert.IsTrue(TFile.Exists(TPath.Combine(StagingDir, 'Ghbdtn.exe')));

    // Missing Ghbdtn.exe is rejected.
    ZipPath := TPath.Combine(WorkDir, 'noexe.zip');
    StagingDir := TPath.Combine(WorkDir, 'stage-noexe');
    WriteZipEntry(ZipPath, 'README.md', 'hello');
    Assert.IsFalse(ExtractUpdate(ZipPath, StagingDir, Error));

    // Package trying to overwrite config.json is rejected.
    ZipPath := TPath.Combine(WorkDir, 'cfg.zip');
    StagingDir := TPath.Combine(WorkDir, 'stage-cfg');
    WriteZipEntry(ZipPath, 'Ghbdtn.exe', 'MZ');
    WriteZipEntry(ZipPath, 'config.json', '{}');
    Assert.IsFalse(ExtractUpdate(ZipPath, StagingDir, Error));

    // Zip Slip traversal is rejected.
    ZipPath := TPath.Combine(WorkDir, 'slip.zip');
    StagingDir := TPath.Combine(WorkDir, 'stage-slip');
    WriteZipEntry(ZipPath, '..\outside.txt', 'bad');
    Assert.IsFalse(ExtractUpdate(ZipPath, StagingDir, Error));
  finally
    if TDirectory.Exists(WorkDir) then
      TDirectory.Delete(WorkDir, True);
  end;
end;

procedure TUpdateSecurityTests.AppliesStagedUpdateAndCleansOldFilesRecursively;
var
  WorkDir, AppDir, StagingDir, SubApp, SubStage, Error: string;
begin
  WorkDir := UniqueTempDir('upd-apply');
  try
    AppDir := TPath.Combine(WorkDir, 'app');
    StagingDir := TPath.Combine(WorkDir, 'staging');
    SubApp := TPath.Combine(AppDir, 'sub');
    SubStage := TPath.Combine(StagingDir, 'sub');
    ForceDirectories(SubApp);
    ForceDirectories(SubStage);

    TFile.WriteAllText(TPath.Combine(AppDir, 'Ghbdtn.exe'), 'old-exe');
    TFile.WriteAllText(TPath.Combine(SubApp, 'extra.dll'), 'old-dll');
    TFile.WriteAllText(TPath.Combine(StagingDir, 'Ghbdtn.exe'), 'new-exe');
    TFile.WriteAllText(TPath.Combine(SubStage, 'extra.dll'), 'new-dll');

    Assert.IsTrue(ApplyStagedUpdate(StagingDir, AppDir, Error), Error);
    Assert.AreEqual('new-exe', TFile.ReadAllText(TPath.Combine(AppDir, 'Ghbdtn.exe')));
    Assert.AreEqual('new-dll', TFile.ReadAllText(TPath.Combine(SubApp, 'extra.dll')));
    Assert.IsTrue(TFile.Exists(TPath.Combine(AppDir, 'Ghbdtn.exe.old')));
    Assert.IsTrue(TFile.Exists(TPath.Combine(SubApp, 'extra.dll.old')));

    // CleanupOldFiles must clean backups in subdirectories as well.
    CleanupOldFiles(AppDir);
    Assert.IsFalse(TFile.Exists(TPath.Combine(AppDir, 'Ghbdtn.exe.old')));
    Assert.IsFalse(TFile.Exists(TPath.Combine(SubApp, 'extra.dll.old')));
  finally
    if TDirectory.Exists(WorkDir) then
      TDirectory.Delete(WorkDir, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TUpdateSecurityTests);

end.
