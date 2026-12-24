unit Ghbdtn.Gestures;

interface

uses
  Winapi.Windows,
  Ghbdtn.Hotkeys,
  Ghbdtn.KeyState;

type
  { Pure state machine for double-Shift gestures (shared by Left Shift and
    Right Shift). Holds no WinAPI calls so every edge case (missed KEYUP,
    layout chords, armed selection) can be unit-tested deterministically. }
  TShiftTapGesture = record
    IsDown: Boolean;
    LastPressTime: UInt64;
    PendingDouble: Boolean;
    UsedAsModifier: Boolean;
    SelectionTapCount: Integer;
    SelectionTapTick: UInt64;
    procedure ResetAll;
    procedure ClearPressFlags;
    procedure ClearSelectionTaps;
    procedure MarkUsedAsModifier;
    { Advances the state machine and returns True when a double tap completed. }
    function Process(AIsKeyDown, AIsKeyUp, APhysicallyDown, ASelectionArmed,
      AIsLayoutChord, ASoloEnabled: Boolean; ANowTick, AMinInterval,
      AMaxInterval: UInt64): Boolean;
  end;

  { Pure state machine for Left Ctrl double tap and Right Ctrl single tap. }
  TCtrlTapGesture = record
    IsDown: Boolean;
    Clean: Boolean;
    DownTick: UInt64;
    LastTapTick: UInt64;
    procedure Reset;
    procedure Spoil;
    function ProcessDoubleTap(AIsKeyDown, AIsKeyUp: Boolean;
      ANowTick, AMaxHoldMs, AMaxIntervalMs: UInt64): Boolean;
    function ProcessSingleTap(AIsKeyDown, AIsKeyUp: Boolean;
      ANowTick, AMaxHoldMs: UInt64): Boolean;
  end;

{ Computes the held hotkey modifiers, excluding AReleasedKey (including generic
  VK_SHIFT / VK_CONTROL / VK_MENU aliases when Windows reports a generic code
  on release in WH_KEYBOARD_LL). }
function FilterHeldModifiers(ALCtrl, ARCtrl, ALAlt, ARAlt, ALShift, ARShift,
  AAnyShift, ALWin, ARWin: Boolean; AReleasedKey: Word): THotkeyModifiers;

implementation

procedure TShiftTapGesture.ResetAll;
begin
  IsDown := False;
  LastPressTime := 0;
  PendingDouble := False;
  UsedAsModifier := False;
  SelectionTapCount := 0;
  SelectionTapTick := 0;
end;

procedure TShiftTapGesture.ClearPressFlags;
begin
  UsedAsModifier := False;
  PendingDouble := False;
  LastPressTime := 0;
  SelectionTapCount := 0;
  SelectionTapTick := 0;
end;

procedure TShiftTapGesture.ClearSelectionTaps;
begin
  LastPressTime := 0;
  PendingDouble := False;
  SelectionTapCount := 0;
  SelectionTapTick := 0;
end;

procedure TShiftTapGesture.MarkUsedAsModifier;
begin
  UsedAsModifier := True;
  LastPressTime := 0;
  PendingDouble := False;
  SelectionTapCount := 0;
  SelectionTapTick := 0;
end;

function TShiftTapGesture.Process(AIsKeyDown, AIsKeyUp, APhysicallyDown,
  ASelectionArmed, AIsLayoutChord, ASoloEnabled: Boolean; ANowTick,
  AMinInterval, AMaxInterval: UInt64): Boolean;
var
  Transition: TLeftShiftTransition;
begin
  Result := False;
  // A missed KEYUP leaves IsDown set; resync when the physical key is up.
  if AIsKeyDown and IsDown and not APhysicallyDown then
    IsDown := False;
  if AIsKeyUp then
    IsDown := False;
  Transition := TrackLeftShiftState(IsDown, AIsKeyDown, AIsKeyUp);
  if AIsKeyUp then
    IsDown := False;

  if (Transition = lstReleased) and UsedAsModifier then
  begin
    ClearPressFlags;
    Exit;
  end;

  if ASelectionArmed then
  begin
    case Transition of
      lstPressed:
        begin
          UsedAsModifier := AIsLayoutChord;
          if UsedAsModifier then
            SelectionTapCount := 0
          else
          begin
            if (SelectionTapCount > 0) and
               (ANowTick - SelectionTapTick > AMaxInterval) then
              SelectionTapCount := 0;
            Inc(SelectionTapCount);
            SelectionTapTick := ANowTick;
          end;
        end;
      lstReleased:
        if SelectionTapCount >= 2 then
        begin
          ClearPressFlags;
          Result := True;
        end
        else if SelectionTapCount = 0 then
          ClearPressFlags;
    end;
    Exit;
  end;

  if Transition = lstReleased then
  begin
    if PendingDouble then
    begin
      ClearPressFlags;
      Result := True;
    end;
    Exit;
  end;
  if Transition <> lstPressed then
    Exit;

  UsedAsModifier := False;
  SelectionTapCount := 0;
  SelectionTapTick := 0;
  if not ASoloEnabled then
    Exit;
  if AIsLayoutChord then
  begin
    MarkUsedAsModifier;
    Exit;
  end;
  if IsDoubleLeftShift(LastPressTime, ANowTick, AMinInterval, AMaxInterval) then
    PendingDouble := True;
end;

procedure TCtrlTapGesture.Reset;
begin
  IsDown := False;
  Clean := False;
  DownTick := 0;
  LastTapTick := 0;
end;

procedure TCtrlTapGesture.Spoil;
begin
  Clean := False;
  LastTapTick := 0;
end;

function TCtrlTapGesture.ProcessDoubleTap(AIsKeyDown, AIsKeyUp: Boolean;
  ANowTick, AMaxHoldMs, AMaxIntervalMs: UInt64): Boolean;
begin
  Result := False;
  if AIsKeyDown then
  begin
    if not IsDown then
    begin
      IsDown := True;
      Clean := True;
      DownTick := ANowTick;
    end;
    Exit;
  end;
  if not AIsKeyUp then
    Exit;
  IsDown := False;
  if (not Clean) or (ANowTick - DownTick > AMaxHoldMs) then
  begin
    Clean := False;
    LastTapTick := 0;
    Exit;
  end;
  Clean := False;
  if (LastTapTick <> 0) and (ANowTick - LastTapTick <= AMaxIntervalMs) then
  begin
    LastTapTick := 0;
    Result := True;
  end
  else
    LastTapTick := ANowTick;
end;

function TCtrlTapGesture.ProcessSingleTap(AIsKeyDown, AIsKeyUp: Boolean;
  ANowTick, AMaxHoldMs: UInt64): Boolean;
begin
  Result := False;
  if AIsKeyDown then
  begin
    if not IsDown then
    begin
      IsDown := True;
      Clean := True;
      DownTick := ANowTick;
    end;
    Exit;
  end;
  if not AIsKeyUp then
    Exit;
  IsDown := False;
  if Clean and (ANowTick - DownTick <= AMaxHoldMs) then
  begin
    Clean := False;
    Result := True;
  end
  else
    Clean := False;
end;

function FilterHeldModifiers(ALCtrl, ARCtrl, ALAlt, ARAlt, ALShift, ARShift,
  AAnyShift, ALWin, ARWin: Boolean; AReleasedKey: Word): THotkeyModifiers;

  function NotReleased(AVirtualKey: Word): Boolean;
  begin
    Result := (AVirtualKey <> AReleasedKey) and
      not ((AReleasedKey = VK_SHIFT) and (AVirtualKey in [VK_LSHIFT, VK_RSHIFT])) and
      not ((AReleasedKey = VK_CONTROL) and (AVirtualKey in [VK_LCONTROL, VK_RCONTROL])) and
      not ((AReleasedKey = VK_MENU) and (AVirtualKey in [VK_LMENU, VK_RMENU]));
  end;

begin
  Result := [];
  if (ALCtrl and NotReleased(VK_LCONTROL)) or
     (ARCtrl and NotReleased(VK_RCONTROL)) then
    Include(Result, hmCtrl);
  if (ALAlt and NotReleased(VK_LMENU)) or
     (ARAlt and NotReleased(VK_RMENU)) then
    Include(Result, hmAlt);
  if (ALShift and NotReleased(VK_LSHIFT)) or
     (ARShift and NotReleased(VK_RSHIFT)) or
     ((AReleasedKey = 0) and AAnyShift) then
    Include(Result, hmShift);
  if (ALWin and NotReleased(VK_LWIN)) or
     (ARWin and NotReleased(VK_RWIN)) then
    Include(Result, hmWin);
end;

end.
