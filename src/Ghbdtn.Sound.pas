unit Ghbdtn.Sound;

interface

uses
  Ghbdtn.Layout;

procedure InitializeSound;
procedure PlaySwitchBeep(ATarget: TLangKind);
{ Plays the switch tone at the given volume (0..SoundVolumeMax) so a volume
  control can be heard before it is saved. }
procedure PlaySoundPreview(AVolume: Integer);
procedure PlayKeyClickRU;
procedure ShutdownSound;

implementation

uses
  Winapi.Windows,
  Winapi.MMSystem,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.SyncObjs,
  Ghbdtn.Diagnostics,
  Ghbdtn.Settings;

type
  TSoundWorker = class(TThread)
  private
    FLock: TCriticalSection;
    FSignal: TEvent;
    FSwitchLang: TLangKind;
    FClickPending: Boolean;
    FSwitchVolume: Integer;
    FClickVolume: Integer;
    FShuttingDown: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure QueueSwitch(ATarget: TLangKind; AVolume: Integer);
    procedure QueueClick(AVolume: Integer);
    procedure Shutdown;
  end;

var
  SoundLock: TCriticalSection;
  SoundWorker: TSoundWorker;

constructor TSoundWorker.Create;
begin
  // Must stay suspended here: Start inside Create races AfterConstruction.
  inherited Create(True);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FSignal := TEvent.Create(nil, False, False, '');
end;

destructor TSoundWorker.Destroy;
begin
  FSignal.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TSoundWorker.QueueSwitch(ATarget: TLangKind; AVolume: Integer);
begin
  if ATarget = lkUnknown then
    Exit;
  FLock.Acquire;
  try
    if not FShuttingDown then
    begin
      FSwitchLang := ATarget;
      FSwitchVolume := AVolume;
      FSignal.SetEvent;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TSoundWorker.QueueClick(AVolume: Integer);
begin
  FLock.Acquire;
  try
    if not FShuttingDown then
    begin
      FClickPending := True;
      FClickVolume := AVolume;
      FSignal.SetEvent;
    end;
  finally
    FLock.Release;
  end;
end;

const
  // Full volume peaks at about 69% of the 16-bit range, which leaves room for
  // the fade shaping without clipping.
  AmplitudePerVolumeStep = 225;

procedure AppendSegment(var ASamples: TBytes; AFrequency, ADurationMs,
  AVolume: Integer);
const
  SampleRate = 44100;
var
  SampleCount, I, Fade, Base: Integer;
  Amplitude: Double;
begin
  if ADurationMs <= 0 then
    Exit;
  SampleCount := (SampleRate * ADurationMs) div 1000;
  if SampleCount < 1 then
    Exit;
  Base := Length(ASamples);
  SetLength(ASamples, Base + SampleCount * 2);
  Fade := SampleRate div 200;
  if Fade > SampleCount div 4 then
    Fade := SampleCount div 4;
  for I := 0 to SampleCount - 1 do
  begin
    if AFrequency <= 0 then
      Amplitude := 0
    else
    begin
      Amplitude := AmplitudePerVolumeStep * AVolume;
      if I < Fade then
        Amplitude := Amplitude * I / Fade
      else if I > SampleCount - Fade then
        Amplitude := Amplitude * (SampleCount - I) / Fade;
    end;
    PSmallInt(@ASamples[Base + I * 2])^ :=
      Round(Sin(2 * Pi * AFrequency * I / SampleRate) * Amplitude);
  end;
end;

const
  SampleRate = 44100;
  IdleSilenceMs = 100;
  ColdLeadInMs = 80;
  DeviceIdleCloseMs = 20000;

var
  // Owned by the sound thread. The output stream stays open (playing silence)
  // between tones: reopening it for every 12 ms click lets the audio endpoint
  // power down in between, and the next click is then swallowed while it wakes.
  GDevice: HWAVEOUT;
  GWaveEvent: THandle;
  GIdleHeader: TWaveHdr;
  GIdleBuffer: TBytes;
  GIdleActive: Boolean;
  GLastPlayTick: UInt64;

procedure StopIdleLoop;
begin
  if not GIdleActive then
    Exit;
  if GDevice <> 0 then
  begin
    waveOutReset(GDevice);
    waveOutUnprepareHeader(GDevice, @GIdleHeader, SizeOf(GIdleHeader));
  end;
  GIdleActive := False;
end;

procedure CloseDevice;
var
  Res: MMRESULT;
begin
  if GDevice <> 0 then
  begin
    StopIdleLoop;
    Res := waveOutClose(GDevice);
    if Res = WAVERR_STILLPLAYING then
    begin
      waveOutReset(GDevice);
      waveOutClose(GDevice);
    end;
    GDevice := 0;
  end;
  if GWaveEvent <> 0 then
  begin
    CloseHandle(GWaveEvent);
    GWaveEvent := 0;
  end;
end;

procedure StartIdleLoop;
begin
  if (GDevice = 0) or GIdleActive then
    Exit;
  if Length(GIdleBuffer) = 0 then
    SetLength(GIdleBuffer, (SampleRate * IdleSilenceMs div 1000) * 2);
  ZeroMemory(@GIdleHeader, SizeOf(GIdleHeader));
  GIdleHeader.lpData := PAnsiChar(@GIdleBuffer[0]);
  GIdleHeader.dwBufferLength := Length(GIdleBuffer);
  GIdleHeader.dwFlags := WHDR_BEGINLOOP or WHDR_ENDLOOP;
  GIdleHeader.dwLoops := High(Cardinal);
  if waveOutPrepareHeader(GDevice, @GIdleHeader, SizeOf(GIdleHeader)) <> MMSYSERR_NOERROR then
  begin
    CloseDevice;
    Exit;
  end;
  // PrepareHeader clears the flags it does not own, so set the loop bits again.
  GIdleHeader.dwFlags := GIdleHeader.dwFlags or WHDR_BEGINLOOP or WHDR_ENDLOOP;
  GIdleActive := True;
  if waveOutWrite(GDevice, @GIdleHeader, SizeOf(GIdleHeader)) <> MMSYSERR_NOERROR then
    CloseDevice;
end;

function OpenDevice: Boolean;
var
  Format: TWaveFormatEx;
begin
  if GDevice <> 0 then
    Exit(True);
  GWaveEvent := CreateEvent(nil, False, False, nil);
  if GWaveEvent = 0 then
    Exit(False);
  ZeroMemory(@Format, SizeOf(Format));
  Format.wFormatTag := WAVE_FORMAT_PCM;
  Format.nChannels := 1;
  Format.nSamplesPerSec := SampleRate;
  Format.wBitsPerSample := 16;
  Format.nBlockAlign := 2;
  Format.nAvgBytesPerSec := SampleRate * 2;
  // WAVE_MAPPER opens the current default endpoint. The device is closed after
  // a quiet spell, so a switch from speakers to headphones is picked up then.
  Result := waveOutOpen(@GDevice, WAVE_MAPPER, @Format, NativeUInt(GWaveEvent),
    0, CALLBACK_EVENT) = MMSYSERR_NOERROR;
  if not Result then
  begin
    GDevice := 0;
    CloseHandle(GWaveEvent);
    GWaveEvent := 0;
  end;
end;

procedure PlaySamples(const ASamples: TBytes; ADurationMs: Integer;
  AWorker: TSoundWorker);
var
  Header: TWaveHdr;
  Deadline, NowTick, WaitMs: UInt64;
  Buffer: TBytes;
  Cold, CloseAfter: Boolean;
  LeadIn: Integer;
begin
  if Length(ASamples) < 2 then
    Exit;
  Cold := GDevice = 0;
  if not OpenDevice then
    Exit;
  StopIdleLoop;
  Buffer := ASamples;
  if Cold then
  begin
    // A freshly opened stream clips its first milliseconds while the endpoint
    // starts, so the tone is preceded by silence.
    LeadIn := (SampleRate * ColdLeadInMs div 1000) * 2;
    SetLength(Buffer, LeadIn + Length(ASamples));
    FillChar(Buffer[0], LeadIn, 0);
    Move(ASamples[0], Buffer[LeadIn], Length(ASamples));
    Inc(ADurationMs, ColdLeadInMs);
  end;
  ZeroMemory(@Header, SizeOf(Header));
  Header.lpData := PAnsiChar(@Buffer[0]);
  Header.dwBufferLength := Length(Buffer);
  if waveOutPrepareHeader(GDevice, @Header, SizeOf(Header)) <> MMSYSERR_NOERROR then
  begin
    CloseDevice;
    Exit;
  end;
  CloseAfter := False;
  try
    ResetEvent(GWaveEvent);
    if waveOutWrite(GDevice, @Header, SizeOf(Header)) <> MMSYSERR_NOERROR then
    begin
      CloseAfter := True;
      Exit;
    end;
    Deadline := GetTickCount64 + Cardinal(ADurationMs) + 300;
    while ((Header.dwFlags and WHDR_DONE) = 0) and
          ((AWorker = nil) or not AWorker.Terminated) do
    begin
      NowTick := GetTickCount64;
      if NowTick >= Deadline then
        Break;
      WaitMs := Deadline - NowTick;
      if WaitMs > 25 then
        WaitMs := 25;
      WaitForSingleObject(GWaveEvent, DWORD(WaitMs));
    end;
    if (Header.dwFlags and WHDR_DONE) = 0 then
      waveOutReset(GDevice);
  finally
    // Always unprepare the stack-allocated header before closing the device.
    if GDevice <> 0 then
    begin
      if (Header.dwFlags and WHDR_DONE) = 0 then
        waveOutReset(GDevice);
      waveOutUnprepareHeader(GDevice, @Header, SizeOf(Header));
    end;
    if CloseAfter then
      CloseDevice;
  end;
  if GDevice = 0 then
    Exit;
  GLastPlayTick := GetTickCount64;
  if (AWorker = nil) or not AWorker.Terminated then
    StartIdleLoop;
end;

procedure PlayTone(AFrequency, ADurationMs, AVolume: Integer;
  AWorker: TSoundWorker);
var
  Samples: TBytes;
begin
  if (AFrequency <= 0) or (ADurationMs <= 0) or (AVolume <= 0) then
    Exit;
  AppendSegment(Samples, AFrequency, ADurationMs, AVolume);
  PlaySamples(Samples, ADurationMs, AWorker);
end;

procedure PlaySwitchTones(AToRussian: Boolean; AVolume: Integer;
  AWorker: TSoundWorker);
const
  LowHz = 784;
  HighHz = 1175;
  ToneMs = 42;
  GapMs = 26;
var
  Samples: TBytes;
  FirstHz, SecondHz: Integer;
begin
  // One buffer keeps the gap even: a second waveOutOpen would add its own pause.
  if AToRussian then
  begin
    FirstHz := LowHz;
    SecondHz := HighHz;
  end
  else
  begin
    FirstHz := HighHz;
    SecondHz := LowHz;
  end;
  if AVolume <= 0 then
    Exit;
  AppendSegment(Samples, FirstHz, ToneMs, AVolume);
  AppendSegment(Samples, 0, GapMs, AVolume);
  AppendSegment(Samples, SecondHz, ToneMs, AVolume);
  PlaySamples(Samples, ToneMs + GapMs + ToneMs, AWorker);
end;

procedure TSoundWorker.Execute;
var
  SwitchLang: TLangKind;
  DoClick: Boolean;
  SwitchVolume, ClickVolume: Integer;
  WaitMs: Cardinal;
begin
  while not Terminated do
  begin
    // Sleep indefinitely while no audio endpoint is open so idle sound costs
    // zero wakeups.
    if GDevice <> 0 then
      WaitMs := 250
    else
      WaitMs := INFINITE;
    FSignal.WaitFor(WaitMs);
    FLock.Acquire;
    try
      SwitchLang := FSwitchLang;
      DoClick := FClickPending;
      SwitchVolume := FSwitchVolume;
      ClickVolume := FClickVolume;
      FSwitchLang := lkUnknown;
      FClickPending := False;
    finally
      FLock.Release;
    end;
    if Terminated then
      Break;
    if SwitchLang <> lkUnknown then
      PlaySwitchTones(SwitchLang = lkRU, SwitchVolume, Self)
    else if DoClick then
      PlayTone(1800, 12, ClickVolume, Self);
    if (GDevice <> 0) and
       (GetTickCount64 - GLastPlayTick > DeviceIdleCloseMs) then
      CloseDevice;
  end;
  CloseDevice;
end;

procedure TSoundWorker.Shutdown;
begin
  FLock.Acquire;
  try
    FShuttingDown := True;
  finally
    FLock.Release;
  end;
  Terminate;
  FSignal.SetEvent;
  WaitFor;
end;

procedure InitializeSound;
begin
  if SoundLock = nil then
    Exit;
  SoundLock.Acquire;
  try
    if SoundWorker <> nil then
      Exit;
    SoundWorker := TSoundWorker.Create;
    SoundWorker.Start;
  finally
    SoundLock.Release;
  end;
end;

procedure PlaySwitchBeep(ATarget: TLangKind);
begin
  if SoundLock = nil then
    Exit;
  SoundLock.Acquire;
  try
    if SoundWorker <> nil then
      SoundWorker.QueueSwitch(ATarget, AppSettings.SoundVolume);
  finally
    SoundLock.Release;
  end;
end;

procedure PlaySoundPreview(AVolume: Integer);
begin
  if SoundLock = nil then
    Exit;
  SoundLock.Acquire;
  try
    if SoundWorker <> nil then
      SoundWorker.QueueSwitch(lkRU, Min(Max(AVolume, 0), SoundVolumeMax));
  finally
    SoundLock.Release;
  end;
end;

procedure PlayKeyClickRU;
begin
  if SoundLock = nil then
    Exit;
  SoundLock.Acquire;
  try
    if SoundWorker <> nil then
      SoundWorker.QueueClick(AppSettings.SoundVolume);
  finally
    SoundLock.Release;
  end;
end;

procedure ShutdownSound;
var
  Worker: TSoundWorker;
begin
  if SoundLock = nil then
    Exit;
  SoundLock.Acquire;
  try
    Worker := SoundWorker;
    SoundWorker := nil;
  finally
    SoundLock.Release;
  end;
  if Worker = nil then
    Exit;
  Worker.Shutdown;
  Worker.Free;
end;

initialization
  SoundLock := TCriticalSection.Create;
  SoundWorker := nil;
  GDevice := 0;
  GWaveEvent := 0;

finalization
  ShutdownSound;
  FreeAndNil(SoundLock);

end.
