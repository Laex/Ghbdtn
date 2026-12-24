unit Ghbdtn.Tests.Gestures;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TGestureStateMachineTests = class
  public
    [Test]
    procedure DoubleShiftFiresOnSecondRelease;
    [Test]
    procedure ShiftUsedAsModifierCancelsGesture;
    [Test]
    procedure ShiftRecoversAfterMissedKeyUp;
    [Test]
    procedure SelectionArmedRequiresTwoCleanTaps;
    [Test]
    procedure DoubleCtrlAndSingleRightCtrlRespectHoldLimit;
    [Test]
    procedure FilterHeldModifiersHandlesGenericReleaseAliases;
    [Test]
    procedure InputQueueDoesNotDelayModifierKeyUp;
    [Test]
    procedure InputBufferEnforcesLengthLimit;
  end;

implementation

uses
  Winapi.Windows,
  Ghbdtn.Buffer,
  Ghbdtn.Gestures,
  Ghbdtn.Hotkeys,
  Ghbdtn.InputQueue,
  Ghbdtn.Layout;

procedure TGestureStateMachineTests.DoubleShiftFiresOnSecondRelease;
var
  G: TShiftTapGesture;
begin
  G := Default(TShiftTapGesture);
  Assert.IsFalse(G.Process(True, False, True, False, False, True, 100, 0, 650));
  Assert.IsFalse(G.Process(False, True, False, False, False, True, 120, 0, 650));
  Assert.IsFalse(G.Process(True, False, True, False, False, True, 200, 0, 650));
  Assert.IsTrue(G.Process(False, True, False, False, False, True, 220, 0, 650));
end;

procedure TGestureStateMachineTests.ShiftUsedAsModifierCancelsGesture;
var
  G: TShiftTapGesture;
begin
  G := Default(TShiftTapGesture);
  Assert.IsFalse(G.Process(True, False, True, False, False, True, 100, 0, 650));
  G.MarkUsedAsModifier;
  Assert.IsFalse(G.Process(False, True, False, False, False, True, 120, 0, 650));
  // Next single tap must not fire a double tap.
  Assert.IsFalse(G.Process(True, False, True, False, False, True, 200, 0, 650));
  Assert.IsFalse(G.Process(False, True, False, False, False, True, 220, 0, 650));
end;

procedure TGestureStateMachineTests.ShiftRecoversAfterMissedKeyUp;
var
  G: TShiftTapGesture;
begin
  G := Default(TShiftTapGesture);
  Assert.IsFalse(G.Process(True, False, True, False, False, True, 100, 0, 650));
  // Missed KEYUP: PhysicallyDown=False on next KEYDOWN resyncs state.
  Assert.IsFalse(G.Process(True, False, False, False, False, True, 200, 0, 650));
  Assert.IsTrue(G.Process(False, True, False, False, False, True, 220, 0, 650));
end;

procedure TGestureStateMachineTests.SelectionArmedRequiresTwoCleanTaps;
var
  G: TShiftTapGesture;
begin
  G := Default(TShiftTapGesture);
  Assert.IsFalse(G.Process(True, False, True, True, False, True, 100, 0, 650));
  Assert.IsFalse(G.Process(False, True, False, True, False, True, 120, 0, 650));
  Assert.IsFalse(G.Process(True, False, True, True, False, True, 250, 0, 650));
  Assert.IsTrue(G.Process(False, True, False, True, False, True, 270, 0, 650));
end;

procedure TGestureStateMachineTests.DoubleCtrlAndSingleRightCtrlRespectHoldLimit;
var
  LeftCtrl, RightCtrl: TCtrlTapGesture;
begin
  LeftCtrl := Default(TCtrlTapGesture);
  Assert.IsFalse(LeftCtrl.ProcessDoubleTap(True, False, 100, 400, 650));
  Assert.IsFalse(LeftCtrl.ProcessDoubleTap(False, True, 150, 400, 650));
  Assert.IsFalse(LeftCtrl.ProcessDoubleTap(True, False, 300, 400, 650));
  Assert.IsTrue(LeftCtrl.ProcessDoubleTap(False, True, 340, 400, 650));

  // Long hold spoils the tap.
  RightCtrl := Default(TCtrlTapGesture);
  Assert.IsFalse(RightCtrl.ProcessSingleTap(True, False, 100, 400));
  Assert.IsFalse(RightCtrl.ProcessSingleTap(False, True, 600, 400));
  // Short clean tap fires.
  Assert.IsFalse(RightCtrl.ProcessSingleTap(True, False, 700, 400));
  Assert.IsTrue(RightCtrl.ProcessSingleTap(False, True, 750, 400));
end;

procedure TGestureStateMachineTests.FilterHeldModifiersHandlesGenericReleaseAliases;
var
  Mods: THotkeyModifiers;
begin
  // Releasing generic VK_SHIFT clears Shift even when L/R Shift still reads held.
  Mods := FilterHeldModifiers(False, False, False, False, False, True, True,
    False, False, VK_SHIFT);
  Assert.IsTrue(Mods = []);

  // Releasing VK_CONTROL clears Ctrl while keeping Alt.
  Mods := FilterHeldModifiers(True, False, True, False, False, False, False,
    False, False, VK_CONTROL);
  Assert.IsTrue(Mods = [hmAlt]);
end;

procedure TGestureStateMachineTests.InputQueueDoesNotDelayModifierKeyUp;
var
  Queue: TInputQueue;
  Work: TInputWorkItem;
  KeyUp, LetterDown: TQueuedInput;
  Swallowed: Word;
begin
  Queue := TInputQueue.Create;
  try
    FillChar(Work, SizeOf(Work), 0);
    Work.Kind := iwReplaceWord;
    Queue.EnqueueWork(Work);
    Swallowed := 0;

    KeyUp.VirtualKey := VK_LSHIFT;
    KeyUp.ScanCode := 0;
    KeyUp.Flags := KEYEVENTF_KEYUP;
    Assert.AreEqual(Integer(irProcess), Integer(Queue.RouteInput(Swallowed, KeyUp)));

    LetterDown.VirtualKey := Ord('A');
    LetterDown.ScanCode := 0;
    LetterDown.Flags := 0;
    Assert.AreEqual(Integer(irQueued), Integer(Queue.RouteInput(Swallowed, LetterDown)));
  finally
    Queue.Free;
  end;
end;

procedure TGestureStateMachineTests.InputBufferEnforcesLengthLimit;
var
  Buf: TInputBuffer;
  I: Integer;
begin
  Buf := TInputBuffer.Create;
  try
    for I := 1 to MaxWordBufferLength + 20 do
      Buf.AddChar('a', lkEN);
    Assert.IsTrue(Buf.Overflowed);
    Assert.AreEqual(MaxWordBufferLength, Buf.BufferLength);
    Buf.Clear;
    Assert.IsFalse(Buf.Overflowed);
    Assert.IsTrue(Buf.IsEmpty);
  finally
    Buf.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TGestureStateMachineTests);

end.
