unit Ghbdtn.FieldWatch;

interface

uses
  Winapi.Windows,
  System.Classes,
  System.SyncObjs,
  System.SysUtils;

type
  TSecureFieldKind = (sfPassword, sfEmail);
  TSecureFieldEvent = reference to procedure(AKind: TSecureFieldKind);

{ Labels that mark an e-mail input. The label has to start with the marker:
  a search box named "Search mail" takes ordinary text. }
function IsEmailFieldName(const AName: string): Boolean;

{ Lock-free read of the password state last reported by UI Automation for the
  currently focused control. Works across controls that share a single HWND
  (browsers, Electron, WPF, Qt) without calling COM from the keyboard hook. }
function IsTrackedPasswordField(AForegroundWindow: HWND): Boolean;

{ Resets tracked password state (used on shutdown and in tests). }
procedure ResetTrackedPasswordField;

{ Watches which control has the keyboard focus (through UI Automation, on its
  own thread, so a slow application cannot stall typing) and reports each
  time focus moves into a password or an e-mail field. The event runs on the
  main thread. }
type
  TFieldWatcher = class(TThread)
  private
    FOnEntered: TSecureFieldEvent;
    FStop: TEvent;
    FHandlerLock: TCriticalSection;
    FHandler: TObject;
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create(const AOnEntered: TSecureFieldEvent);
    destructor Destroy; override;
  end;

implementation

uses
  Winapi.ActiveX,
  System.StrUtils,
  Winapi.UIAutomation,
  Ghbdtn.Settings;

const
  EmailPrefixes: array[0..7] of string = (
    'email', 'e-mail', 'e mail', 'электронная почта',
    'электронный адрес', 'адрес электронной почты', 'эл. почта', 'эл.почта');

var
  GTrackedPassword: Integer;
  GTrackedPasswordRoot: NativeInt;

procedure UpdateTrackedPassword(AIsPassword: Boolean; AHandle: HWND);
var
  Root: HWND;
begin
  if AIsPassword then
  begin
    if AHandle <> 0 then
      Root := GetAncestor(AHandle, GA_ROOT)
    else
      Root := GetForegroundWindow;
    TInterlocked.Exchange(GTrackedPasswordRoot, NativeInt(Root));
    TInterlocked.Exchange(GTrackedPassword, 1);
  end
  else
  begin
    TInterlocked.Exchange(GTrackedPassword, 0);
    TInterlocked.Exchange(GTrackedPasswordRoot, 0);
  end;
end;

function IsTrackedPasswordField(AForegroundWindow: HWND): Boolean;
var
  TrackedRoot: NativeInt;
begin
  if TInterlocked.CompareExchange(GTrackedPassword, 0, 0) = 0 then
    Exit(False);
  TrackedRoot := TInterlocked.CompareExchange(GTrackedPasswordRoot, 0, 0);
  Result := (TrackedRoot = 0) or (AForegroundWindow = 0) or
    (HWND(TrackedRoot) = AForegroundWindow);
end;

procedure ResetTrackedPasswordField;
begin
  TInterlocked.Exchange(GTrackedPassword, 0);
  TInterlocked.Exchange(GTrackedPasswordRoot, 0);
end;

function IsEmailFieldName(const AName: string): Boolean;
var
  Name, Prefix: string;
begin
  Name := Trim(AName).ToLower;
  if Name = '' then
    Exit(False);
  if (Name = 'почта') or (Name = 'mail') then
    Exit(True);
  for Prefix in EmailPrefixes do
    if StartsStr(Prefix, Name) then
      Exit(True);
  Result := False;
end;

type
  { Receives focus-change notifications from UI Automation on one of its own
    threads. Detach makes a late notification a no-op once the watcher is
    stopping, and callbacks are queued with FOwnerThread so RemoveQueuedEvents
    drops them cleanly on shutdown. }
  TFocusHandler = class(TInterfacedObject, IUIAutomationFocusChangedEventHandler)
  private
    FLock: TCriticalSection;
    FOwnerThread: TThread;
    FOnEntered: TSecureFieldEvent;
    FLastIdentity: string;
    FUseCache: Boolean;
    procedure Report(AKind: TSecureFieldKind);
  public
    constructor Create(AOwnerThread: TThread;
      const AOnEntered: TSecureFieldEvent; AUseCache: Boolean);
    destructor Destroy; override;
    procedure Detach;
    function HandleFocusChangedEvent(sender: IUIAutomationElement): HRESULT; stdcall;
  end;

constructor TFocusHandler.Create(AOwnerThread: TThread;
  const AOnEntered: TSecureFieldEvent; AUseCache: Boolean);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FOwnerThread := AOwnerThread;
  FOnEntered := AOnEntered;
  FUseCache := AUseCache;
end;

destructor TFocusHandler.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TFocusHandler.Detach;
begin
  FLock.Enter;
  try
    FOnEntered := nil;
  finally
    FLock.Leave;
  end;
end;

procedure TFocusHandler.Report(AKind: TSecureFieldKind);
var
  Callback: TSecureFieldEvent;
begin
  FLock.Enter;
  try
    Callback := FOnEntered;
  finally
    FLock.Leave;
  end;
  if not Assigned(Callback) then
    Exit;
  // Queue with FOwnerThread outside FLock so shutdown can purge pending items
  // via TThread.RemoveQueuedEvents(FFieldWatcher) without deadlocking.
  TThread.Queue(FOwnerThread,
    procedure
    begin
      Callback(AKind);
    end);
end;

function TFocusHandler.HandleFocusChangedEvent(
  sender: IUIAutomationElement): HRESULT;
var
  Identity: string;
  NamePtr, IdPtr: PWideChar;
  Name, AutomationId: string;
  ControlType: Cardinal;
  IsPassword: BOOL;
  Handle: HWND;
  Kind: TSecureFieldKind;
  Entered: Boolean;
  OkName, OkId: Boolean;
begin
  Result := S_OK;
  if sender = nil then
  begin
    UpdateTrackedPassword(False, 0);
    FLock.Enter;
    try
      FLastIdentity := '';
    finally
      FLock.Leave;
    end;
    Exit;
  end;
  try
    NamePtr := nil;
    IdPtr := nil;
    Handle := 0;
    ControlType := 0;
    IsPassword := False;
    if FUseCache then
    begin
      OkName := Succeeded(sender.get_CachedName(NamePtr));
      OkId := Succeeded(sender.get_CachedAutomationId(IdPtr));
      sender.get_CachedNativeWindowHandle(Handle);
      sender.get_CachedControlType(ControlType);
      sender.get_CachedIsPassword(IsPassword);
    end
    else
    begin
      OkName := Succeeded(sender.get_CurrentName(NamePtr));
      OkId := Succeeded(sender.get_CurrentAutomationId(IdPtr));
      sender.get_CurrentNativeWindowHandle(Handle);
      sender.get_CurrentControlType(ControlType);
      sender.get_CurrentIsPassword(IsPassword);
    end;
    if OkName and (NamePtr <> nil) then
    try
      Name := NamePtr;
    finally
      SysFreeString(NamePtr);
    end
    else
      Name := '';
    if OkId and (IdPtr <> nil) then
    try
      AutomationId := IdPtr;
    finally
      SysFreeString(IdPtr);
    end
    else
      AutomationId := '';

    // Always track password focus for the hook regardless of whether automatic
    // English switching in secure fields is enabled.
    UpdateTrackedPassword(IsPassword, Handle);

    if not AppSettings.EnglishInSecureFields then
    begin
      FLock.Enter;
      try
        FLastIdentity := '';
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    Identity := IntToStr(Handle) + '|' + AutomationId + '|' + Name + '|' +
      IntToStr(ControlType) + '|' + IntToStr(Ord(IsPassword));
    Entered := False;
    Kind := sfPassword;
    FLock.Enter;
    try
      if Identity = FLastIdentity then
        Exit;
      FLastIdentity := Identity;
      if IsPassword then
        Entered := True
      else if (ControlType = UIA_EditControlTypeId) and
              IsEmailFieldName(Name) then
      begin
        Entered := True;
        Kind := sfEmail;
      end;
    finally
      FLock.Leave;
    end;
    if Entered then
      Report(Kind);
  except
    UpdateTrackedPassword(False, 0);
    FLock.Enter;
    try
      FLastIdentity := '';
    finally
      FLock.Leave;
    end;
  end;
end;

function CreateFocusCacheRequest(const AClient: IUIAutomation): IUIAutomationCacheRequest;
begin
  Result := nil;
  if (AClient = nil) or Failed(AClient.CreateCacheRequest(Result)) or
     (Result = nil) then
    Exit(nil);
  if Failed(Result.AddProperty(UIA_NamePropertyId)) or
     Failed(Result.AddProperty(UIA_AutomationIdPropertyId)) or
     Failed(Result.AddProperty(UIA_NativeWindowHandlePropertyId)) or
     Failed(Result.AddProperty(UIA_ControlTypePropertyId)) or
     Failed(Result.AddProperty(UIA_IsPasswordPropertyId)) then
    Result := nil;
end;

constructor TFieldWatcher.Create(const AOnEntered: TSecureFieldEvent);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FOnEntered := AOnEntered;
  FStop := TEvent.Create(nil, True, False, '');
  FHandlerLock := TCriticalSection.Create;
end;

destructor TFieldWatcher.Destroy;
begin
  FHandlerLock.Free;
  FStop.Free;
  inherited;
end;

procedure TFieldWatcher.TerminatedSet;
begin
  inherited;
  // Detach before RemoveFocusChangedEventHandler so in-flight notifications
  // cannot enqueue callbacks on the main thread during shutdown.
  FHandlerLock.Enter;
  try
    if FHandler <> nil then
      TFocusHandler(FHandler).Detach;
  finally
    FHandlerLock.Leave;
  end;
  FStop.SetEvent;
end;

{ The thread only owns the COM apartment and the subscription; it sleeps until
  stopped, so an idle watcher costs no CPU. }
procedure TFieldWatcher.Execute;
var
  Init: HRESULT;
  Client: IUIAutomation;
  CacheReq: IUIAutomationCacheRequest;
  Handler: TFocusHandler;
  HandlerIntf: IUIAutomationFocusChangedEventHandler;
begin
  Init := CoInitializeEx(nil, COINIT_MULTITHREADED);
  try
    if Failed(CoCreateInstance(CLSID_CUIAutomation, nil, CLSCTX_INPROC_SERVER,
      IUIAutomation, Client)) then
      Exit;
    CacheReq := CreateFocusCacheRequest(Client);
    Handler := TFocusHandler.Create(Self, FOnEntered, CacheReq <> nil);
    HandlerIntf := Handler;
    FHandlerLock.Enter;
    try
      FHandler := Handler;
      if Terminated then
        Handler.Detach;
    finally
      FHandlerLock.Leave;
    end;
    try
      if not Terminated and
         Succeeded(Client.AddFocusChangedEventHandler(CacheReq, HandlerIntf)) then
      try
        FStop.WaitFor(INFINITE);
      finally
        Handler.Detach;
        Client.RemoveFocusChangedEventHandler(HandlerIntf);
      end;
    finally
      FHandlerLock.Enter;
      try
        FHandler := nil;
      finally
        FHandlerLock.Leave;
      end;
      Handler.Detach;
      HandlerIntf := nil;
      CacheReq := nil;
      Client := nil;
      ResetTrackedPasswordField;
    end;
  finally
    if (Init = S_OK) or (Init = S_FALSE) then
      CoUninitialize;
  end;
end;

end.
