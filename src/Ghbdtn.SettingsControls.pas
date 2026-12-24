unit Ghbdtn.SettingsControls;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.Classes,
  Vcl.Controls,
  Vcl.StdCtrls,
  Ghbdtn.Hotkeys;

type
  { A flat on/off switch drawn with GDI+: a filled accent track with a white
    thumb when on, an outlined track with a dark thumb when off. }
  TSwitch = class(TCustomControl)
  private
    FOn: Boolean;
    FHot: Boolean;
    procedure SetOn(AValue: Boolean);
    procedure CMMouseEnter(var Message: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
    procedure CMEnabledChanged(var Message: TMessage); message CM_ENABLEDCHANGED;
    procedure WMSetFocus(var Message: TWMSetFocus); message WM_SETFOCUS;
    procedure WMKillFocus(var Message: TWMKillFocus); message WM_KILLFOCUS;
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure Paint; override;
    procedure Click; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    property Checked: Boolean read FOn write SetOn;
  end;

  { Shows the combination assigned to a command and takes a new one from the
    keyboard. Backspace or Delete removes the assignment. }
  THotkeyBox = class(TCustomEdit)
  private
    FAction: TAppAction;
    FHotkey: THotkey;
    FOnAssign: TNotifyEvent;
    procedure SetHotkey(const AValue: THotkey);
    procedure SetCapturing(AValue: Boolean);
  protected
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Action: TAppAction read FAction write FAction;
    property Hotkey: THotkey read FHotkey write SetHotkey;
    property OnAssign: TNotifyEvent read FOnAssign write FOnAssign;
  end;

function CurrentSystemDpi: Integer;
function ScaleDpi(AValue, ADpi: Integer): Integer;
function SaveSettingsWithFeedback: Boolean;

implementation

uses
  System.SysUtils,
  System.UITypes,
  Vcl.Dialogs,
  Winapi.GDIPAPI,
  Winapi.GDIPOBJ,
  Ghbdtn.Diagnostics,
  Ghbdtn.Hook,
  Ghbdtn.Settings;

function CurrentSystemDpi: Integer;
begin
  Result := GetDpiForSystem;
  if Result < 96 then
    Result := 96;
end;

function ScaleDpi(AValue, ADpi: Integer): Integer;
begin
  Result := MulDiv(AValue, ADpi, 96);
end;

function SaveSettingsWithFeedback: Boolean;
begin
  Result := True;
  try
    AppSettings.SaveToFile;
  except
    on E: Exception do
    begin
      Result := False;
      LogDiagnostic(dlError, deSettingsSaveFailed, ExceptionErrorCode(E),
        E.Message);
      MessageDlg('Не удалось сохранить настройки:' + sLineBreak + E.Message,
        mtError, [mbOK], 0);
    end;
  end;
end;

constructor TSwitch.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csOpaque] + [csSetCaption];
  TabStop := True;
  Cursor := crHandPoint;
  DoubleBuffered := True;
  Width := 46;
  Height := 24;
end;

procedure TSwitch.SetOn(AValue: Boolean);
begin
  if FOn = AValue then
    Exit;
  FOn := AValue;
  Invalidate;
end;

procedure TSwitch.Click;
begin
  if Enabled then
    SetOn(not FOn);
  inherited Click;
end;

procedure TSwitch.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if CanFocus then
    SetFocus;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TSwitch.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Key = VK_SPACE then
  begin
    Click;
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TSwitch.CMMouseEnter(var Message: TMessage);
begin
  FHot := True;
  Invalidate;
end;

procedure TSwitch.CMMouseLeave(var Message: TMessage);
begin
  FHot := False;
  Invalidate;
end;

procedure TSwitch.CMEnabledChanged(var Message: TMessage);
begin
  inherited;
  Invalidate;
end;

procedure TSwitch.WMSetFocus(var Message: TWMSetFocus);
begin
  inherited;
  Invalidate;
end;

procedure TSwitch.WMKillFocus(var Message: TWMKillFocus);
begin
  inherited;
  Invalidate;
end;

procedure TSwitch.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  Message.Result := DLGC_WANTARROWS;
end;

procedure TSwitch.Paint;
var
  G: TGPGraphics;
  Fill, Thumb: TGPSolidBrush;
  Pen: TGPPen;
  Path: TGPGraphicsPath;
  Scale, TrackW, TrackH, ThumbD, ThumbX, Pad, TopPad, StrokeW: Single;
  Accent, Ink: Cardinal;

  procedure RoundTrack(X, Y, W, H: Single);
  begin
    Path.Reset;
    Path.AddArc(X, Y, H, H, 90, 180);
    Path.AddArc(X + W - H, Y, H, H, 270, 180);
    Path.CloseFigure;
  end;

begin
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  G := TGPGraphics.Create(Canvas.Handle);
  Path := TGPGraphicsPath.Create;
  try
    G.SetSmoothingMode(SmoothingModeAntiAlias);
    Scale := Height / 24.0;
    if Scale < 0.75 then
      Scale := 0.75;
    Pad := 1.5 * Scale;
    TopPad := 2.0 * Scale;
    StrokeW := 1.5 * Scale;
    TrackW := Width - 2 * Pad;
    TrackH := Height - 2 * TopPad;
    Accent := MakeColor(255, 0, 103, 192);
    Ink := MakeColor(255, 90, 90, 90);
    if not Enabled then
    begin
      Accent := MakeColor(255, 160, 160, 160);
      Ink := MakeColor(255, 170, 170, 170);
    end
    else if FHot and not FOn then
      Ink := MakeColor(255, 32, 32, 32);
    RoundTrack(Pad, TopPad, TrackW, TrackH);
    if FOn then
    begin
      Fill := TGPSolidBrush.Create(Accent);
      try
        G.FillPath(Fill, Path);
      finally
        Fill.Free;
      end;
      ThumbD := TrackH - 8.0 * Scale;
      ThumbX := Pad + TrackW - TrackH + 4.0 * Scale;
      Thumb := TGPSolidBrush.Create(MakeColor(255, 255, 255, 255));
    end
    else
    begin
      Pen := TGPPen.Create(Ink, StrokeW);
      try
        G.DrawPath(Pen, Path);
      finally
        Pen.Free;
      end;
      ThumbD := TrackH - 11.0 * Scale;
      ThumbX := Pad + 5.5 * Scale;
      Thumb := TGPSolidBrush.Create(Ink);
    end;
    try
      G.FillEllipse(Thumb, ThumbX, TopPad + (TrackH - ThumbD) / 2, ThumbD, ThumbD);
    finally
      Thumb.Free;
    end;
    if Focused then
    begin
      Pen := TGPPen.Create(MakeColor(255, 0, 0, 0), 1);
      try
        Pen.SetDashStyle(DashStyleDot);
        G.DrawRectangle(Pen, 0.5, 0.5, Width - 2, Height - 2);
      finally
        Pen.Free;
      end;
    end;
  finally
    Path.Free;
    G.Free;
  end;
end;

constructor THotkeyBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ReadOnly := True;
  SetHotkey(NoHotkey);
end;

destructor THotkeyBox.Destroy;
begin
  SetCapturing(False);
  inherited Destroy;
end;

procedure THotkeyBox.SetHotkey(const AValue: THotkey);
begin
  FHotkey := AValue;
  if FHotkey.Key = 0 then
    Text := 'не назначено'
  else
    Text := HotkeyToText(FHotkey);
end;

procedure THotkeyBox.SetCapturing(AValue: Boolean);
begin
  if HookManager <> nil then
    HookManager.CapturingHotkey := AValue;
end;

procedure THotkeyBox.DoEnter;
begin
  inherited DoEnter;
  SetCapturing(True);
end;

procedure THotkeyBox.DoExit;
begin
  SetCapturing(False);
  inherited DoExit;
end;

procedure THotkeyBox.KeyDown(var Key: Word; Shift: TShiftState);
var
  Modifiers: THotkeyModifiers;
  Pressed: THotkey;
begin
  Modifiers := [];
  if ssCtrl in Shift then
    Include(Modifiers, hmCtrl);
  if ssAlt in Shift then
    Include(Modifiers, hmAlt);
  if ssShift in Shift then
    Include(Modifiers, hmShift);
  if (GetKeyState(VK_LWIN) < 0) or (GetKeyState(VK_RWIN) < 0) then
    Include(Modifiers, hmWin);
  // Tab, Enter, Esc and Alt+F4 keep their meaning in the dialog.
  if IsModifierKey(Key) or
     ((Key in [VK_TAB, VK_RETURN, VK_ESCAPE]) and
      (Modifiers * [hmCtrl, hmAlt, hmWin] = [])) or
     ((Key = VK_F4) and (Modifiers = [hmAlt])) then
  begin
    inherited KeyDown(Key, Shift);
    Exit;
  end;
  Pressed := MakeHotkey(Key, Modifiers);
  Key := 0;
  if (Modifiers = []) and (Pressed.Key in [VK_BACK, VK_DELETE]) then
    Pressed := NoHotkey
  else if not IsAssignableHotkey(Pressed) then
  begin
    Text := 'нужен Ctrl, Alt или Win';
    Exit;
  end;
  SetHotkey(Pressed);
  if Assigned(FOnAssign) then
    FOnAssign(Self);
end;

procedure THotkeyBox.KeyPress(var Key: Char);
begin
  if Key <> #9 then
    Key := #0;
end;

end.
