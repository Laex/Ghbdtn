program Ghbdtn.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.Loggers.Console,
  DUnitX.TestFramework,
  Ghbdtn.Tests.Core in 'Ghbdtn.Tests.Core.pas',
  Ghbdtn.Tests.Update in 'Ghbdtn.Tests.Update.pas',
  Ghbdtn.Tests.Gestures in 'Ghbdtn.Tests.Gestures.pas',
  Ghbdtn.Tests.Reliability in 'Ghbdtn.Tests.Reliability.pas',
  Ghbdtn.Tests.Language in 'Ghbdtn.Tests.Language.pas';

var
  Runner: ITestRunner;
  Results: IRunResults;
begin
  try
    TDUnitX.CheckCommandLine;
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
    Results := Runner.Execute;
    if not Results.AllPassed then
      ExitCode := EXIT_ERRORS;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := EXIT_ERRORS;
    end;
  end;
end.
