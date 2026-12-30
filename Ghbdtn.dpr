program Ghbdtn;

uses
  Winapi.Windows,
  Vcl.Forms,
  System.SysUtils,
  Ghbdtn.App in 'src\Ghbdtn.App.pas',
  Ghbdtn.Layout in 'src\Ghbdtn.Layout.pas',
  Ghbdtn.TrayIcon in 'src\Ghbdtn.TrayIcon.pas',
  Ghbdtn.Sound in 'src\Ghbdtn.Sound.pas',
  Ghbdtn.Hotkeys in 'src\Ghbdtn.Hotkeys.pas',
  Ghbdtn.Settings in 'src\Ghbdtn.Settings.pas',
  Ghbdtn.AutoStart in 'src\Ghbdtn.AutoStart.pas',
  Ghbdtn.LayoutIndicator in 'src\Ghbdtn.LayoutIndicator.pas',
  Ghbdtn.MarkerAnimation in 'src\Ghbdtn.MarkerAnimation.pas',
  Ghbdtn.Buffer in 'src\Ghbdtn.Buffer.pas',
  Ghbdtn.LineBuffer in 'src\Ghbdtn.LineBuffer.pas',
  Ghbdtn.WindowContext in 'src\Ghbdtn.WindowContext.pas',
  Ghbdtn.KeyState in 'src\Ghbdtn.KeyState.pas',
  Ghbdtn.Gestures in 'src\Ghbdtn.Gestures.pas',
  Ghbdtn.Learning in 'src\Ghbdtn.Learning.pas',
  Ghbdtn.LearningStore in 'src\Ghbdtn.LearningStore.pas',
  Ghbdtn.Phrase in 'src\Ghbdtn.Phrase.pas',
  Ghbdtn.LetterModel in 'src\Ghbdtn.LetterModel.pas',
  Ghbdtn.WordFreq in 'src\Ghbdtn.WordFreq.pas',
  Ghbdtn.Reading in 'src\Ghbdtn.Reading.pas',
  Ghbdtn.Heuristics in 'src\Ghbdtn.Heuristics.pas',
  Ghbdtn.Typography in 'src\Ghbdtn.Typography.pas',
  Ghbdtn.Analyzer in 'src\Ghbdtn.Analyzer.pas',
  Ghbdtn.Fixer in 'src\Ghbdtn.Fixer.pas',
  Ghbdtn.Diagnostics in 'src\Ghbdtn.Diagnostics.pas',
  Ghbdtn.SingleInstance in 'src\Ghbdtn.SingleInstance.pas',
  Ghbdtn.Clipboard in 'src\Ghbdtn.Clipboard.pas',
  Ghbdtn.Colors in 'src\Ghbdtn.Colors.pas',
  Ghbdtn.Fullscreen in 'src\Ghbdtn.Fullscreen.pas',
  Ghbdtn.Translit in 'src\Ghbdtn.Translit.pas',
  Ghbdtn.FieldWatch in 'src\Ghbdtn.FieldWatch.pas',
  Ghbdtn.InputQueue in 'src\Ghbdtn.InputQueue.pas',
  Ghbdtn.InputWorker in 'src\Ghbdtn.InputWorker.pas',
  Ghbdtn.Password in 'src\Ghbdtn.Password.pas',
  Ghbdtn.CaretLocator in 'src\Ghbdtn.CaretLocator.pas',
  Ghbdtn.CaretHint in 'src\Ghbdtn.CaretHint.pas',
  Ghbdtn.SettingsControls in 'src\Ghbdtn.SettingsControls.pas',
  Ghbdtn.SettingsDialogs in 'src\Ghbdtn.SettingsDialogs.pas',
  Ghbdtn.SettingsForm in 'src\Ghbdtn.SettingsForm.pas',
  Ghbdtn.Hook in 'src\Ghbdtn.Hook.pas',
  Ghbdtn.Update in 'src\Ghbdtn.Update.pas';

{$R *.res}

var
  InstanceGuard: TSingleInstanceGuard;
begin
{$IFDEF GHBDTN_UPDATE}
  // An update restart waits until the previous process releases the mutex,
  // then removes the renamed exe that process left behind.
  WaitForPreviousInstance;
  CleanupOldFiles(ExtractFilePath(ParamStr(0)));
{$ENDIF}
  InstanceGuard := TSingleInstanceGuard.Create(
    'Local\Ghbdtn.SingleInstance.v2');
  if not InstanceGuard.IsPrimary then
  begin
    InstanceGuard.Free;
    Exit;
  end;
  try
    Application.Initialize;
    Application.MainFormOnTaskbar := False;
    Application.ShowMainForm := False;
    Application.Title := 'Ghbdtn';
    Application.CreateForm(TfrmApp, frmApp);
    Application.Run;
  finally
    InstanceGuard.Free;
  end;
end.
