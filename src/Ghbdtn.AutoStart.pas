unit Ghbdtn.AutoStart;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Win.Registry;

procedure ApplyAutoStart(AEnabled: Boolean);

implementation

uses
  Ghbdtn.Diagnostics;

const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunValueName = 'Ghbdtn';

procedure ApplyAutoStart(AEnabled: Boolean);
var
  Reg: TRegistry;
  Desired, Current: string;
  Exists, NeedsWrite: Boolean;
begin
  Desired := '"' + ParamStr(0) + '"';
  Exists := False;
  Current := '';

  // Read first so startup with AutoStart disabled does not request KEY_WRITE.
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    try
      if Reg.OpenKeyReadOnly(RunKey) then
      try
        Exists := Reg.ValueExists(RunValueName);
        if Exists then
          Current := Reg.ReadString(RunValueName);
      finally
        Reg.CloseKey;
      end;
    except
      on ERegistryException do
        Exists := False;
    end;
  finally
    Reg.Free;
  end;

  if AEnabled then
    NeedsWrite := (not Exists) or not SameText(Current, Desired)
  else
    NeedsWrite := Exists;
  if not NeedsWrite then
    Exit;

  Reg := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    try
      if not Reg.OpenKey(RunKey, AEnabled) then
        Exit;
      try
        if AEnabled then
          Reg.WriteString(RunValueName, Desired)
        else if Reg.ValueExists(RunValueName) then
          Reg.DeleteValue(RunValueName);
      finally
        Reg.CloseKey;
      end;
    except
      on E: Exception do
        LogDiagnostic(dlError, deAutoStartFailed, Integer(GetLastError),
          E.Message);
    end;
  finally
    Reg.Free;
  end;
end;

end.
