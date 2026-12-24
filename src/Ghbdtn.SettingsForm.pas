unit Ghbdtn.SettingsForm;

interface

function EditAppSettings: Boolean;

implementation

uses
  Winapi.Windows,
  Winapi.ShellAPI,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.IOUtils,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.StdCtrls,
  Vcl.ComCtrls,
  Vcl.ExtCtrls,
  Vcl.Dialogs,
  Ghbdtn.Analyzer,
  Ghbdtn.AutoStart,
  Ghbdtn.CaretHint,
  Ghbdtn.Diagnostics,
  Ghbdtn.Hotkeys,
  Ghbdtn.LayoutIndicator,
  Ghbdtn.Settings,
  Ghbdtn.SettingsControls,
  Ghbdtn.SettingsDialogs,
  Ghbdtn.Sound,
  Ghbdtn.Update;

const
  HotkeyCaptions: array[TAppAction] of string = (
    'Конвертировать слово или выделение',
    'Конвертировать набранную строку',
    'Инвертировать регистр',
    'ВЕРХНИЙ РЕГИСТР',
    'нижний регистр',
    'Первая заглавная',
    'В транслит',
    'Из транслита',
    'Пауза');

  // Layout values are in pixels at 96 DPI and scaled by the form.
  PageMargin = 24;
  RowHeight = 36;
  SectionGap = 14;
  SectionHeight = 30;
  ComboWidth = 190;
  SwitchBoxWidth = 46;
  ButtonBarHeight = 56;

type
  // DisplayRect, the page area inside the tab strip, is protected.
  TTabsCracker = class(TPageControl);

  TPageBuilder = procedure(ALeft, ARight: TWinControl;
    var ALeftY, ARightY: Integer) of object;

  TfrmSettings = class(TForm)
  private
    FDpi: Integer;
    FTabs: TPageControl;
    FBar: TPanel;
    FApplyButton: TButton;
    FAutoSwitch: TSwitch;
    FSoundRU: TSwitch;
    FSoundSwitch: TSwitch;
    FVolume: TTrackBar;
    FVolumeLabel: TLabel;
    FDoubleShift: TSwitch;
    FSelectionLayout: TSwitch;
    FAutoStart: TSwitch;
    FFixCaps: TSwitch;
    FFixCapsLock: TSwitch;
    FFixSpacing: TSwitch;
    FFixTypos: TSwitch;
    FCapSentences: TSwitch;
    FDash: TSwitch;
    FQuotes: TSwitch;
    FRepeated: TSwitch;
    FPauseFullscreen: TSwitch;
    FEnglishSecure: TSwitch;
    FDoubleCtrl: TSwitch;
    FRightCtrlSwitch: TSwitch;
    FEarlySwitch: TSwitch;
    FEarlyLetters: TComboBox;
    FHintFlash: TSwitch;
    FHintAnimate: TSwitch;
    FMarkerAnimate: TSwitch;
    FMarkerAnimation: TComboBox;
    FHideIndicator: TSwitch;
    FMouseMarker: TComboBox;
    FHintOnFocus: TSwitch;
    FMode: TComboBox;
    FHintMode: TComboBox;
    FDiagnostics: TComboBox;
    FHotkeyBoxes: array[TAppAction] of THotkeyBox;
    FHotkeys: THotkeyMap;
    procedure AddHotkeyRow(AParent: TWinControl; var AY: Integer;
      AAction: TAppAction);
    procedure ShowHotkeys;
    procedure HotkeyAssigned(Sender: TObject);
    procedure DefaultHotkeysClick(Sender: TObject);
    procedure BuildHotkeys(ALeft, ARight: TWinControl; var ALeftY,
      ARightY: Integer);
    function S(AValue: Integer): Integer;
    function AddSection(AParent: TWinControl; var AY: Integer;
      const ATitle: string): TLabel;
    function AddToggle(AParent: TWinControl; var AY: Integer;
      const ACaption: string): TSwitch;
    function AddCombo(AParent: TWinControl; var AY: Integer;
      const ACaption: string; const AItems: array of string): TComboBox;
    function AddVolume(AParent: TWinControl; var AY: Integer): TTrackBar;
    function AddButton(AParent: TWinControl; const ACaption: string;
      ALeft, ATop: Integer; AOnClick: TNotifyEvent): TButton;
    procedure VolumeChange(Sender: TObject);
    procedure ShowVolume;
    function AddColumn(AParent: TWinControl; ALeft, AWidth: Integer): TPanel;
    function AddPage(const ACaption: string; ABuild: TPageBuilder): Integer;
    procedure BuildCorrections(ALeft, ARight: TWinControl; var ALeftY,
      ARightY: Integer);
    procedure BuildInput(ALeft, ARight: TWinControl; var ALeftY,
      ARightY: Integer);
    procedure BuildService(ALeft, ARight: TWinControl; var ALeftY,
      ARightY: Integer);
    procedure ApplyClick(Sender: TObject);
    procedure OkClick(Sender: TObject);
    procedure LoadValues;
    function ApplyValues: Boolean;
    procedure ResetLearningClick(Sender: TObject);
    procedure LearningListClick(Sender: TObject);
    procedure ExclusionsClick(Sender: TObject);
    procedure RulesClick(Sender: TObject);
    procedure ResetDiagnosticsClick(Sender: TObject);
    procedure OpenLogClick(Sender: TObject);
    procedure OpenConfigClick(Sender: TObject);
{$IFDEF GHBDTN_UPDATE}
    procedure CheckUpdatesClick(Sender: TObject);
{$ENDIF}
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  ActiveSettingsForm: TfrmSettings;

function DiagnosticsLogPath: string;
begin
  Result := TPath.Combine(ExtractFilePath(AppSettings.ConfigFilePath),
    'diagnostics.log');
end;

function TfrmSettings.S(AValue: Integer): Integer;
begin
  Result := ScaleDpi(AValue, FDpi);
end;

function TfrmSettings.AddSection(AParent: TWinControl; var AY: Integer;
  const ATitle: string): TLabel;
begin
  Inc(AY, S(SectionGap));
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ATitle;
  Result.Font.Style := [fsBold];
  Result.Font.Size := 10;
  Result.Font.Color := TColor($9E5A00);
  Result.Left := S(PageMargin);
  Result.Top := AY;
  Inc(AY, S(SectionHeight));
end;

function TfrmSettings.AddToggle(AParent: TWinControl; var AY: Integer;
  const ACaption: string): TSwitch;
var
  Caption: TLabel;
begin
  Result := TSwitch.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(AParent.ClientWidth - S(PageMargin) - S(SwitchBoxWidth),
    AY + (S(RowHeight) - S(24)) div 2, S(SwitchBoxWidth), S(24));
  Result.Anchors := [akTop, akRight];
  Caption := TLabel.Create(Self);
  Caption.Parent := AParent;
  Caption.Caption := ACaption;
  Caption.AutoSize := False;
  Caption.WordWrap := True;
  Caption.Layout := tlCenter;
  Caption.SetBounds(S(PageMargin), AY,
    Result.Left - S(PageMargin) - S(12), S(RowHeight));
  Caption.Anchors := [akLeft, akTop, akRight];
  Caption.FocusControl := Result;
  Inc(AY, S(RowHeight));
end;

function TfrmSettings.AddCombo(AParent: TWinControl; var AY: Integer;
  const ACaption: string; const AItems: array of string): TComboBox;
var
  Caption: TLabel;
  Item: string;
begin
  Result := TComboBox.Create(Self);
  Result.Parent := AParent;
  Result.Style := csDropDownList;
  for Item in AItems do
    Result.Items.Add(Item);
  Result.SetBounds(AParent.ClientWidth - S(PageMargin) - S(ComboWidth),
    AY + (S(RowHeight) - Result.Height) div 2, S(ComboWidth), Result.Height);
  Result.Anchors := [akTop, akRight];
  Caption := TLabel.Create(Self);
  Caption.Parent := AParent;
  Caption.Caption := ACaption;
  Caption.AutoSize := False;
  Caption.Layout := tlCenter;
  Caption.SetBounds(S(PageMargin), AY,
    Result.Left - S(PageMargin) - S(12), S(RowHeight));
  Caption.Anchors := [akLeft, akTop, akRight];
  Caption.FocusControl := Result;
  Inc(AY, S(RowHeight));
end;

function TfrmSettings.AddVolume(AParent: TWinControl;
  var AY: Integer): TTrackBar;
begin
  Result := TTrackBar.Create(Self);
  Result.Parent := AParent;
  Result.Min := 0;
  Result.Max := SoundVolumeMax;
  Result.Frequency := 10;
  Result.PageSize := 10;
  Result.TickStyle := tsNone;
  Result.SetBounds(AParent.ClientWidth - S(PageMargin) - S(ComboWidth),
    AY + (S(RowHeight) - S(28)) div 2, S(ComboWidth), S(28));
  Result.Anchors := [akTop, akRight];
  FVolumeLabel := TLabel.Create(Self);
  FVolumeLabel.Parent := AParent;
  FVolumeLabel.AutoSize := False;
  FVolumeLabel.Layout := tlCenter;
  FVolumeLabel.SetBounds(S(PageMargin), AY,
    Result.Left - S(PageMargin) - S(12), S(RowHeight));
  FVolumeLabel.Anchors := [akLeft, akTop, akRight];
  FVolumeLabel.FocusControl := Result;
  Inc(AY, S(RowHeight));
end;

procedure TfrmSettings.ShowVolume;
begin
  FVolumeLabel.Caption := 'Громкость звуков: ' + IntToStr(FVolume.Position) + '%';
end;

procedure TfrmSettings.VolumeChange(Sender: TObject);
begin
  ShowVolume;
  PlaySoundPreview(FVolume.Position);
end;

function TfrmSettings.AddButton(AParent: TWinControl; const ACaption: string;
  ALeft, ATop: Integer; AOnClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.OnClick := AOnClick;
  Result.Height := S(30);
  Result.Width := Max(S(96), Canvas.TextWidth(ACaption) + S(32));
  Result.Left := ALeft;
  Result.Top := ATop;
end;

function TfrmSettings.AddColumn(AParent: TWinControl; ALeft,
  AWidth: Integer): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := AParent;
  Result.BevelOuter := bvNone;
  Result.ParentBackground := False;
  Result.Color := clWindow;
  // Tall enough for any content; the page height is set from the rows added.
  Result.SetBounds(ALeft, 0, AWidth, S(2000));
end;

procedure TfrmSettings.BuildCorrections(ALeft, ARight: TWinControl;
  var ALeftY, ARightY: Integer);
begin
  AddSection(ALeft, ALeftY, 'Основное');
  FAutoSwitch := AddToggle(ALeft, ALeftY, 'Исправлять раскладку автоматически');
  FMode := AddCombo(ALeft, ALeftY, 'Уверенность исправления',
    ['Осторожно', 'Сбалансированно', 'Агрессивно']);
  FAutoStart := AddToggle(ALeft, ALeftY, 'Запускать вместе с Windows');

  AddSection(ALeft, ALeftY, 'Раскладка при наборе');
  FEarlySwitch := AddToggle(ALeft, ALeftY,
    'Переключать раскладку, не дожидаясь конца слова');
  FEarlyLetters := AddCombo(ALeft, ALeftY, 'Букв до раннего переключения',
    ['3', '4', '5', '6', '7', '8']);
  FEnglishSecure := AddToggle(ALeft, ALeftY,
    'Английская раскладка в полях пароля и e-mail');

  AddSection(ARight, ARightY, 'Текст при наборе');
  FFixCaps := AddToggle(ARight, ARightY,
    'Две заглавные в начале слова (ТОлько -> Только)');
  FFixCapsLock := AddToggle(ARight, ARightY,
    'Слово с нажатым Caps Lock (пРИВЕТ -> Привет)');
  FFixSpacing := AddToggle(ARight, ARightY,
    'Лишние пробелы и запятые (слово , -> слово,; ,, -> ,)');
  FFixTypos := AddToggle(ARight, ARightY,
    'Опечатки в буквах: перестановка, двойная буква');

  AddSection(ARight, ARightY, 'Спорные исправления');
  FCapSentences := AddToggle(ARight, ARightY,
    'Заглавная буква после конца предложения');
  FDash := AddToggle(ARight, ARightY, 'Тире вместо дефиса между словами');
  FQuotes := AddToggle(ARight, ARightY, 'Кавычки-ёлочки вместо "');
  FRepeated := AddToggle(ARight, ARightY, 'Удалять повтор слова (в в -> в)');
end;

procedure TfrmSettings.BuildInput(ALeft, ARight: TWinControl; var ALeftY,
  ARightY: Integer);
begin
  AddSection(ALeft, ALeftY, 'Жесты');
  FDoubleShift := AddToggle(ALeft, ALeftY,
    'Двойной Left Shift: конвертировать слово или выделение');
  FDoubleCtrl := AddToggle(ALeft, ALeftY,
    'Двойной Left Ctrl: конвертировать набранную строку');
  FRightCtrlSwitch := AddToggle(ALeft, ALeftY,
    'Одинарный Right Ctrl: переключает раскладку');

  AddSection(ALeft, ALeftY, 'Звук');
  FSoundSwitch := AddToggle(ALeft, ALeftY, 'Звук при переключении');
  FSoundRU := AddToggle(ALeft, ALeftY, 'Звук при вводе в русской раскладке');
  FVolume := AddVolume(ALeft, ALeftY);

  AddSection(ARight, ARightY, 'Подсказки');
  FHintMode := AddCombo(ARight, ARightY, 'Подсказка у каретки',
    ['На время', 'Постоянно (следует за кареткой)', 'Не показывать']);
  FMouseMarker := AddCombo(ARight, ARightY, 'Метка у курсора мыши',
    ['Цветная точка', 'Буквы en / EN',
      'Буквы en / EN на фоне', 'Не показывать']);
  FHintOnFocus := AddToggle(ARight, ARightY,
    'Подсказка языка при переходе в другое окно');
  FHintFlash := AddToggle(ARight, ARightY, 'Вспышка подсказки при появлении');
  FHintAnimate := AddToggle(ARight, ARightY, 'Анимация размера подсказки');
  FMarkerAnimate := AddToggle(ARight, ARightY, 'Анимация метки у курсора мыши');
  FMarkerAnimation := AddCombo(ARight, ARightY, 'Вид анимации метки',
    ['Увеличение и уменьшение', 'Уменьшение и увеличение',
      'Квадрат с поворотом', 'Переворот монеты', 'Волна', 'Плавная смена цвета']);
  FHideIndicator := AddToggle(ARight, ARightY,
    'Скрывать системный индикатор раскладки');

  AddSection(ARight, ARightY, 'Поведение');
  FSelectionLayout := AddToggle(ARight, ARightY,
    'Менять раскладку после конвертации выделения');
  FPauseFullscreen := AddToggle(ARight, ARightY,
    'Не вмешиваться в полноэкранных приложениях');
end;

procedure TfrmSettings.BuildService(ALeft, ARight: TWinControl; var ALeftY,
  ARightY: Integer);
var
  X: Integer;
  First: TButton;
begin
  X := S(PageMargin);
  AddSection(ALeft, ALeftY, 'Слова и приложения');
  First := AddButton(ALeft, 'Список обучения', X, ALeftY, LearningListClick);
  AddButton(ALeft, 'Исключения', First.BoundsRect.Right + S(8), ALeftY,
    ExclusionsClick);
  Inc(ALeftY, S(38));
  First := AddButton(ALeft, 'Правила приложений', X, ALeftY, RulesClick);
  AddButton(ALeft, 'Сбросить обучение', First.BoundsRect.Right + S(8),
    ALeftY, ResetLearningClick);
  Inc(ALeftY, S(38));

  AddSection(ALeft, ALeftY, 'Программа');
{$IFDEF GHBDTN_UPDATE}
  First := AddButton(ALeft, 'Открыть config.json', X, ALeftY, OpenConfigClick);
  AddButton(ALeft, 'Проверить обновления', First.BoundsRect.Right + S(8),
    ALeftY, CheckUpdatesClick);
{$ELSE}
  AddButton(ALeft, 'Открыть config.json', X, ALeftY, OpenConfigClick);
{$ENDIF}
  Inc(ALeftY, S(38));

  AddSection(ARight, ARightY, 'Диагностика');
{$IFDEF RELEASE}
  FDiagnostics := AddCombo(ARight, ARightY, 'Журнал',
    ['Выключен', 'Ошибки']);
{$ELSE}
  FDiagnostics := AddCombo(ARight, ARightY, 'Журнал',
    ['Выключен', 'Ошибки', 'Информация', 'Подробно']);
{$ENDIF}
  First := AddButton(ARight, 'Открыть журнал', X, ARightY, OpenLogClick);
  AddButton(ARight, 'Очистить журнал', First.BoundsRect.Right + S(8),
    ARightY, ResetDiagnosticsClick);
  Inc(ARightY, S(38));
end;

procedure TfrmSettings.AddHotkeyRow(AParent: TWinControl; var AY: Integer;
  AAction: TAppAction);
var
  Box: THotkeyBox;
  Caption: TLabel;
begin
  Box := THotkeyBox.Create(Self);
  Box.Parent := AParent;
  Box.Action := AAction;
  Box.OnAssign := HotkeyAssigned;
  Box.SetBounds(AParent.ClientWidth - S(PageMargin) - S(ComboWidth),
    AY + (S(RowHeight) - Box.Height) div 2, S(ComboWidth), Box.Height);
  Box.Anchors := [akTop, akRight];
  Caption := TLabel.Create(Self);
  Caption.Parent := AParent;
  Caption.Caption := HotkeyCaptions[AAction];
  Caption.AutoSize := False;
  Caption.WordWrap := True;
  Caption.Layout := tlCenter;
  Caption.SetBounds(S(PageMargin), AY,
    Box.Left - S(PageMargin) - S(12), S(RowHeight));
  Caption.Anchors := [akLeft, akTop, akRight];
  Caption.FocusControl := Box;
  FHotkeyBoxes[AAction] := Box;
  Inc(AY, S(RowHeight));
end;

procedure TfrmSettings.BuildHotkeys(ALeft, ARight: TWinControl; var ALeftY,
  ARightY: Integer);
var
  Hint: TLabel;
begin
  AddSection(ALeft, ALeftY, 'Раскладка');
  AddHotkeyRow(ALeft, ALeftY, aaConvert);
  AddHotkeyRow(ALeft, ALeftY, aaConvertLine);
  AddHotkeyRow(ALeft, ALeftY, aaPause);

  Hint := TLabel.Create(Self);
  Hint.Parent := ALeft;
  Hint.AutoSize := False;
  Hint.WordWrap := True;
  Hint.Font.Color := clGrayText;
  Hint.Caption := 'Щёлкните поле и нажмите клавишу или сочетание. Pause, ' +
    'Scroll Lock, Insert и F1-F24 назначаются сами по себе, остальные ' +
    'клавиши - вместе с Ctrl, Alt или Win. Backspace или Delete убирает ' +
    'назначение. Жесты с двойным нажатием действуют и без назначенных клавиш.';
  Inc(ALeftY, S(SectionGap));
  Hint.SetBounds(S(PageMargin), ALeftY,
    ALeft.ClientWidth - 2 * S(PageMargin), S(80));
  Inc(ALeftY, S(84));
  AddButton(ALeft, 'Вернуть по умолчанию', S(PageMargin), ALeftY,
    DefaultHotkeysClick);
  Inc(ALeftY, S(38));

  AddSection(ARight, ARightY, 'Выделение или слово');
  AddHotkeyRow(ARight, ARightY, aaCaseInvert);
  AddHotkeyRow(ARight, ARightY, aaCaseUpper);
  AddHotkeyRow(ARight, ARightY, aaCaseLower);
  AddHotkeyRow(ARight, ARightY, aaCaseCapitalize);
  AddHotkeyRow(ARight, ARightY, aaTranslitToLatin);
  AddHotkeyRow(ARight, ARightY, aaTranslitToCyrillic);
end;

procedure TfrmSettings.ShowHotkeys;
var
  Action: TAppAction;
begin
  for Action := Low(TAppAction) to High(TAppAction) do
    FHotkeyBoxes[Action].Hotkey := FHotkeys[Action];
end;

procedure TfrmSettings.HotkeyAssigned(Sender: TObject);
var
  Box: THotkeyBox;
begin
  Box := THotkeyBox(Sender);
  AssignHotkey(FHotkeys, Box.Action, Box.Hotkey);
  ShowHotkeys;
end;

procedure TfrmSettings.DefaultHotkeysClick(Sender: TObject);
begin
  FHotkeys := DefaultHotkeys;
  ShowHotkeys;
end;

{ A page is two columns inside a borderless scroll box so high-DPI or short
  screens can still reach every row while the dialog never grows past the
  work area. }
function TfrmSettings.AddPage(const ACaption: string;
  ABuild: TPageBuilder): Integer;
var
  Sheet: TTabSheet;
  Scroller: TScrollBox;
  Area: TRect;
  W, LeftY, RightY: Integer;
  LeftColumn, RightColumn: TPanel;
begin
  Sheet := TTabSheet.Create(Self);
  Sheet.PageControl := FTabs;
  Sheet.Caption := ACaption;
  Scroller := TScrollBox.Create(Self);
  Scroller.Parent := Sheet;
  Scroller.Align := alClient;
  Scroller.BorderStyle := bsNone;
  Scroller.Color := clWindow;
  Scroller.HorzScrollBar.Visible := False;
  Scroller.VertScrollBar.Tracking := True;
  Area := TTabsCracker(FTabs).DisplayRect;
  W := Area.Right - Area.Left;
  LeftColumn := AddColumn(Scroller, 0, W div 2);
  RightColumn := AddColumn(Scroller, W div 2, W - W div 2);
  LeftY := 0;
  RightY := 0;
  ABuild(LeftColumn, RightColumn, LeftY, RightY);
  LeftColumn.Height := LeftY;
  RightColumn.Height := RightY;
  Result := Max(LeftY, RightY);
end;

constructor TfrmSettings.Create(AOwner: TComponent);
var
  Content, Chrome, MaxHeight, FrameHeight: Integer;
  Area: TRect;
  Version: string;
  VersionLabel: TLabel;
  OkButton, CancelButton: TButton;
begin
  inherited CreateNew(AOwner);
  FDpi := CurrentSystemDpi;
  Caption := 'Настройки Ghbdtn';
  BorderStyle := bsSingle;
  BorderIcons := [biSystemMenu];
  Position := poScreenCenter;
  Font.Name := 'Segoe UI';
  Font.Size := 9;
  Color := clWindow;
  ClientWidth := Min(S(940), Screen.WorkAreaWidth - S(40));
  ClientHeight := S(600);
  KeyPreview := True;

  FBar := TPanel.Create(Self);
  FBar.Parent := Self;
  FBar.Align := alBottom;
  FBar.Height := S(ButtonBarHeight);
  FBar.BevelOuter := bvNone;
  FBar.ParentBackground := False;
  FBar.Color := clBtnFace;

  FTabs := TPageControl.Create(Self);
  FTabs.Parent := Self;
  FTabs.Align := alClient;
  FTabs.HandleNeeded;

  Content := AddPage('Исправления', BuildCorrections);
  Content := Max(Content, AddPage('Ввод и подсказки', BuildInput));
  Content := Max(Content, AddPage('Горячие клавиши', BuildHotkeys));
  Content := Max(Content, AddPage('Слова и сервис', BuildService));
  Area := TTabsCracker(FTabs).DisplayRect;
  Chrome := FTabs.Height - (Area.Bottom - Area.Top);
  FrameHeight := Height - ClientHeight;
  MaxHeight := Screen.WorkAreaHeight - FrameHeight - S(24);
  ClientHeight := Min(Content + Chrome + S(8) + S(ButtonBarHeight), MaxHeight);

  Version := AppVersionString;
  if Version <> '' then
  begin
    VersionLabel := TLabel.Create(Self);
    VersionLabel.Parent := FBar;
    VersionLabel.Caption := 'Версия ' + Version;
    VersionLabel.Font.Color := clGrayText;
    VersionLabel.Left := S(PageMargin);
    VersionLabel.Top := (S(ButtonBarHeight) - VersionLabel.Height) div 2;
  end;

  CancelButton := TButton.Create(Self);
  CancelButton.Parent := FBar;
  CancelButton.Caption := 'Отмена';
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;
  CancelButton.SetBounds(ClientWidth - S(16) - S(96), S(13), S(96), S(30));
  CancelButton.Anchors := [akTop, akRight];

  FApplyButton := TButton.Create(Self);
  FApplyButton.Parent := FBar;
  FApplyButton.Caption := 'Применить';
  FApplyButton.OnClick := ApplyClick;
  FApplyButton.SetBounds(CancelButton.Left - S(8) - S(96), S(13), S(96), S(30));
  FApplyButton.Anchors := [akTop, akRight];

  OkButton := TButton.Create(Self);
  OkButton.Parent := FBar;
  OkButton.Caption := 'ОК';
  OkButton.Default := True;
  OkButton.OnClick := OkClick;
  OkButton.SetBounds(FApplyButton.Left - S(8) - S(96), S(13), S(96), S(30));
  OkButton.Anchors := [akTop, akRight];

  LoadValues;
  FVolume.OnChange := VolumeChange;
end;

procedure TfrmSettings.LoadValues;

  procedure SetOn(ASwitch: TSwitch; AValue: Boolean);
  begin
    ASwitch.Checked := AValue;
  end;

var
  DiagIdx: Integer;
begin
  SetOn(FAutoSwitch, AppSettings.AutoSwitchEnabled);
  SetOn(FSoundRU, AppSettings.SoundOnRussianInput);
  SetOn(FSoundSwitch, AppSettings.SoundOnSwitch);
  FVolume.Position := AppSettings.SoundVolume;
  ShowVolume;
  SetOn(FDoubleShift, AppSettings.DoubleLeftShiftEnabled);
  SetOn(FSelectionLayout, AppSettings.SwitchLayoutAfterSelection);
  SetOn(FAutoStart, AppSettings.AutoStart);
  SetOn(FFixCaps, AppSettings.FixInitialCaps);
  SetOn(FFixCapsLock, AppSettings.FixCapsLock);
  SetOn(FFixSpacing, AppSettings.FixPunctuationSpacing);
  SetOn(FFixTypos, AppSettings.FixLetterTypos);
  SetOn(FCapSentences, AppSettings.CapitalizeSentences);
  SetOn(FDash, AppSettings.TypographicDash);
  SetOn(FQuotes, AppSettings.TypographicQuotes);
  SetOn(FRepeated, AppSettings.RemoveRepeatedWords);
  SetOn(FPauseFullscreen, AppSettings.PauseInFullscreen);
  SetOn(FEnglishSecure, AppSettings.EnglishInSecureFields);
  SetOn(FDoubleCtrl, AppSettings.DoubleCtrlEnabled);
  SetOn(FRightCtrlSwitch, AppSettings.RightCtrlSwitchEnabled);
  SetOn(FEarlySwitch, AppSettings.EarlySwitchEnabled);
  FEarlyLetters.ItemIndex := AppSettings.EarlySwitchLetters - EarlyLettersMin;
  SetOn(FHintFlash, AppSettings.CaretHintFlash);
  SetOn(FHintAnimate, AppSettings.CaretHintAnimate);
  SetOn(FMarkerAnimate, AppSettings.MouseMarkerAnimate);
  FMarkerAnimation.ItemIndex := Ord(AppSettings.MouseMarkerAnimation);
  SetOn(FHideIndicator, AppSettings.HideSystemIndicator);
  FMouseMarker.ItemIndex := Ord(AppSettings.MouseMarker);
  SetOn(FHintOnFocus, AppSettings.HintOnFocusChange);
  FMode.ItemIndex := Ord(AppSettings.HeuristicMode);
  FHintMode.ItemIndex := Ord(AppSettings.CaretHintMode);
  DiagIdx := Ord(AppSettings.DiagnosticsLevel);
  if DiagIdx >= FDiagnostics.Items.Count then
    DiagIdx := FDiagnostics.Items.Count - 1;
  FDiagnostics.ItemIndex := DiagIdx;
  FHotkeys := AppSettings.Hotkeys;
  ShowHotkeys;
end;

function TfrmSettings.ApplyValues: Boolean;
begin
  AppSettings.AutoSwitchEnabled := FAutoSwitch.Checked;
  AppSettings.SoundOnRussianInput := FSoundRU.Checked;
  AppSettings.SoundOnSwitch := FSoundSwitch.Checked;
  AppSettings.SoundVolume := FVolume.Position;
  AppSettings.DoubleLeftShiftEnabled := FDoubleShift.Checked;
  AppSettings.SwitchLayoutAfterSelection := FSelectionLayout.Checked;
  AppSettings.AutoStart := FAutoStart.Checked;
  AppSettings.FixInitialCaps := FFixCaps.Checked;
  AppSettings.FixCapsLock := FFixCapsLock.Checked;
  AppSettings.FixPunctuationSpacing := FFixSpacing.Checked;
  AppSettings.FixLetterTypos := FFixTypos.Checked;
  AppSettings.CapitalizeSentences := FCapSentences.Checked;
  AppSettings.TypographicDash := FDash.Checked;
  AppSettings.TypographicQuotes := FQuotes.Checked;
  AppSettings.RemoveRepeatedWords := FRepeated.Checked;
  AppSettings.PauseInFullscreen := FPauseFullscreen.Checked;
  AppSettings.EnglishInSecureFields := FEnglishSecure.Checked;
  AppSettings.DoubleCtrlEnabled := FDoubleCtrl.Checked;
  AppSettings.RightCtrlSwitchEnabled := FRightCtrlSwitch.Checked;
  AppSettings.EarlySwitchEnabled := FEarlySwitch.Checked;
  if FEarlyLetters.ItemIndex >= 0 then
    AppSettings.EarlySwitchLetters := FEarlyLetters.ItemIndex + EarlyLettersMin;
  AppSettings.CaretHintFlash := FHintFlash.Checked;
  AppSettings.CaretHintAnimate := FHintAnimate.Checked;
  AppSettings.MouseMarkerAnimate := FMarkerAnimate.Checked;
  if FMarkerAnimation.ItemIndex >= 0 then
    AppSettings.MouseMarkerAnimation :=
      TMarkerAnimation(FMarkerAnimation.ItemIndex);
  AppSettings.HideSystemIndicator := FHideIndicator.Checked;
  if FMouseMarker.ItemIndex >= 0 then
    AppSettings.MouseMarker := TMouseMarkerMode(FMouseMarker.ItemIndex);
  AppSettings.HintOnFocusChange := FHintOnFocus.Checked;
  if FMode.ItemIndex >= 0 then
    AppSettings.HeuristicMode := THeuristicMode(FMode.ItemIndex);
  if FHintMode.ItemIndex >= 0 then
    AppSettings.CaretHintMode := TCaretHintMode(FHintMode.ItemIndex);
  if FDiagnostics.ItemIndex >= 0 then
    AppSettings.DiagnosticsLevel := TDiagnosticsLevel(FDiagnostics.ItemIndex);
  AppSettings.Hotkeys := FHotkeys;
  Result := SaveSettingsWithFeedback;
  ApplyAutoStart(AppSettings.AutoStart);
  ApplySystemIndicatorHidden(AppSettings.HideSystemIndicator);
  ConfigureDiagnostics(DiagnosticsLogPath, AppSettings.DiagnosticsLevel);
  RefreshCaretIndicators;
end;

procedure TfrmSettings.ApplyClick(Sender: TObject);
begin
  ApplyValues;
end;

procedure TfrmSettings.OkClick(Sender: TObject);
begin
  if ApplyValues then
    ModalResult := mrOk;
end;

procedure TfrmSettings.ExclusionsClick(Sender: TObject);
begin
  EditExclusions;
end;

procedure TfrmSettings.RulesClick(Sender: TObject);
begin
  EditApplicationRules;
end;

procedure TfrmSettings.LearningListClick(Sender: TObject);
begin
  EditLearningList;
end;

procedure TfrmSettings.ResetLearningClick(Sender: TObject);
begin
  if MessageDlg('Забыть всё, чему программа научилась на ваших отменах?',
     mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  AppSettings.ResetLearning;
  SaveSettingsWithFeedback;
end;

procedure TfrmSettings.ResetDiagnosticsClick(Sender: TObject);
begin
  ResetDiagnostics;
end;

procedure TfrmSettings.OpenLogClick(Sender: TObject);
begin
  if TFile.Exists(DiagnosticsLogPath) then
    ShellExecute(0, 'open', PChar(DiagnosticsLogPath), nil, nil, SW_SHOWNORMAL)
  else
    MessageDlg('Журнал пуст.', mtInformation, [mbOK], 0);
end;

procedure TfrmSettings.OpenConfigClick(Sender: TObject);
begin
  ShellExecute(0, 'open', PChar(AppSettings.ConfigFilePath), nil, nil,
    SW_SHOWNORMAL);
end;

{$IFDEF GHBDTN_UPDATE}
procedure TfrmSettings.CheckUpdatesClick(Sender: TObject);
begin
  CheckForUpdatesNow;
end;
{$ENDIF}

function EditAppSettings: Boolean;
var
  Dialog: TfrmSettings;
begin
  if ActiveSettingsForm <> nil then
  begin
    if IsIconic(ActiveSettingsForm.Handle) then
      ShowWindow(ActiveSettingsForm.Handle, SW_RESTORE);
    SetForegroundWindow(ActiveSettingsForm.Handle);
    Exit(False);
  end;
  Dialog := TfrmSettings.Create(Application);
  ActiveSettingsForm := Dialog;
  try
    Result := Dialog.ShowModal = mrOk;
  finally
    ActiveSettingsForm := nil;
    Dialog.Free;
  end;
end;

end.
