unit Ghbdtn.SettingsDialogs;

interface

procedure EditLearningList;
procedure EditExclusions;
procedure EditApplicationRules;

implementation

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Ghbdtn.Analyzer,
  Ghbdtn.Hook,
  Ghbdtn.Settings,
  Ghbdtn.SettingsControls;

type
  TLearningRow = class
    Process: string;
    Word: string;
  end;

  TPatternRow = class
    Pattern: string;
  end;

  TExclusionDialog = class
  private
    FDpi: Integer;
    FList: TListBox;
    FPattern: TEdit;
    FDelete: TButton;
    function S(AValue: Integer): Integer;
    procedure Reload;
    procedure AddClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
  public
    procedure Show;
  end;

  TRuleDialog = class
  private
    FDpi: Integer;
    FList: TListBox;
    FPattern: TEdit;
    FAutoOverride: TCheckBox;
    FAutoValue: TCheckBox;
    FInputOverride: TCheckBox;
    FInputValue: TCheckBox;
    FSwitchOverride: TCheckBox;
    FSwitchValue: TCheckBox;
    FModeOverride: TCheckBox;
    FMode: TRadioGroup;
    FDelete: TButton;
    function S(AValue: Integer): Integer;
    procedure FreeRows;
    procedure Reload;
    procedure SelectClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
  public
    procedure Show;
  end;

  TLearningListDialog = class
  private
    FDpi: Integer;
    FForm: TForm;
    FList: TListBox;
    FDelete: TButton;
    FWord: TEdit;
    FProcess: TEdit;
    function S(AValue: Integer): Integer;
    procedure FreeRows;
    procedure Reload;
    procedure DeleteClick(Sender: TObject);
    procedure SelectClick(Sender: TObject);
    procedure AddClick(Sender: TObject);
  public
    procedure Show;
  end;

function LearningPlace(const AProcess: string): string;
begin
  if (AProcess = '') or (AProcess = AllApplicationsLearning) then
    Result := 'все приложения'
  else
    Result := AProcess;
end;

function LearningEffect(const AItem: TLearningView): string;
begin
  if AItem.Process = '' then
    Result := 'не действует'
  else if AItem.Forces then
    Result := 'переключать'
  else if AItem.Blocks then
    Result := 'не переключать'
  else
    Result := 'ещё не действует';
end;

function TLearningListDialog.S(AValue: Integer): Integer;
begin
  Result := ScaleDpi(AValue, FDpi);
end;

procedure TLearningListDialog.FreeRows;
var
  I: Integer;
begin
  if FList = nil then
    Exit;
  for I := 0 to FList.Count - 1 do
    FList.Items.Objects[I].Free;
end;

procedure TLearningListDialog.Reload;
var
  Item: TLearningView;
  Row: TLearningRow;
begin
  FList.Items.BeginUpdate;
  try
    FreeRows;
    FList.Clear;
    for Item in AppSettings.ListLearning do
    begin
      Row := TLearningRow.Create;
      Row.Process := Item.Process;
      Row.Word := Item.Word;
      FList.Items.AddObject(LearningPlace(Item.Process) + '  —  ' + Item.Word +
        '  —  ' + LearningEffect(Item), Row);
    end;
  finally
    FList.Items.EndUpdate;
  end;
  FDelete.Enabled := FList.Count > 0;
  if FList.Count > 0 then
    FList.ItemIndex := 0;
end;

procedure TLearningListDialog.DeleteClick(Sender: TObject);
var
  Row: TLearningRow;
begin
  if FList.ItemIndex < 0 then
    Exit;
  Row := TLearningRow(FList.Items.Objects[FList.ItemIndex]);
  AppSettings.ForgetLearning(Row.Process, Row.Word);
  SaveSettingsWithFeedback;
  Reload;
end;

procedure TLearningListDialog.SelectClick(Sender: TObject);
begin
  FDelete.Enabled := FList.ItemIndex >= 0;
end;

procedure TLearningListDialog.AddClick(Sender: TObject);
var
  Process: string;
begin
  Process := Trim(FProcess.Text);
  AppSettings.PinLearning(Trim(FWord.Text), Process, TButton(Sender).Tag = 1);
  SaveSettingsWithFeedback;
  Reload;
end;

procedure TLearningListDialog.Show;
var
  CloseButton, NeverButton, PreferButton: TButton;
  WordLabel, ProcessLabel, HintLabel: TLabel;
begin
  FDpi := CurrentSystemDpi;
  FForm := TForm.CreateNew(nil);
  FList := nil;
  try
    try
      FForm.Caption := 'Обучение';
      FForm.BorderStyle := bsDialog;
      FForm.Position := poScreenCenter;
      FForm.Font.Name := 'Segoe UI';
      FForm.Font.Size := 9;
      FForm.ClientWidth := S(560);
      FForm.ClientHeight := S(468);

      FList := TListBox.Create(FForm);
      FList.Parent := FForm;
      FList.SetBounds(S(16), S(16), S(528), S(248));
      FList.OnClick := SelectClick;

      WordLabel := TLabel.Create(FForm);
      WordLabel.Parent := FForm;
      WordLabel.Caption := 'Слово';
      WordLabel.SetBounds(S(16), S(274), S(80), S(16));

      FWord := TEdit.Create(FForm);
      FWord.Parent := FForm;
      FWord.SetBounds(S(100), S(270), S(444), S(24));

      ProcessLabel := TLabel.Create(FForm);
      ProcessLabel.Parent := FForm;
      ProcessLabel.Caption := 'Приложение';
      ProcessLabel.SetBounds(S(16), S(306), S(80), S(16));

      FProcess := TEdit.Create(FForm);
      FProcess.Parent := FForm;
      FProcess.SetBounds(S(100), S(302), S(444), S(24));
      if HookManager <> nil then
        FProcess.Text := HookManager.CurrentLearningProcess;

      HintLabel := TLabel.Create(FForm);
      HintLabel.Parent := FForm;
      HintLabel.Caption := 'Пустое приложение действует во всех, где нет своей записи';
      HintLabel.SetBounds(S(100), S(330), S(444), S(16));

      NeverButton := TButton.Create(FForm);
      NeverButton.Parent := FForm;
      NeverButton.Caption := 'Не переключать';
      NeverButton.SetBounds(S(16), S(356), S(140), S(28));
      NeverButton.Tag := 0;
      NeverButton.OnClick := AddClick;

      PreferButton := TButton.Create(FForm);
      PreferButton.Parent := FForm;
      PreferButton.Caption := 'Переключать';
      PreferButton.SetBounds(S(164), S(356), S(120), S(28));
      PreferButton.Tag := 1;
      PreferButton.OnClick := AddClick;

      FDelete := TButton.Create(FForm);
      FDelete.Parent := FForm;
      FDelete.Caption := 'Удалить';
      FDelete.SetBounds(S(16), S(424), S(100), S(28));
      FDelete.OnClick := DeleteClick;

      CloseButton := TButton.Create(FForm);
      CloseButton.Parent := FForm;
      CloseButton.Caption := 'Закрыть';
      CloseButton.SetBounds(S(444), S(424), S(100), S(28));
      CloseButton.Cancel := True;
      CloseButton.ModalResult := mrClose;

      Reload;
      FForm.ShowModal;
    finally
      FreeRows;
    end;
  finally
    FForm.Free;
  end;
end;

function TExclusionDialog.S(AValue: Integer): Integer;
begin
  Result := ScaleDpi(AValue, FDpi);
end;

procedure TExclusionDialog.Reload;
var
  Item: string;
begin
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for Item in AppSettings.ListExclusions do
      FList.Items.Add(Item);
  finally
    FList.Items.EndUpdate;
  end;
  FDelete.Enabled := FList.Count > 0;
  if FList.Count > 0 then
    FList.ItemIndex := 0;
end;

procedure TExclusionDialog.AddClick(Sender: TObject);
begin
  AppSettings.AddExclusion(Trim(FPattern.Text));
  SaveSettingsWithFeedback;
  FPattern.Text := '';
  Reload;
end;

procedure TExclusionDialog.DeleteClick(Sender: TObject);
begin
  if FList.ItemIndex < 0 then
    Exit;
  AppSettings.RemoveExclusion(FList.Items[FList.ItemIndex]);
  SaveSettingsWithFeedback;
  Reload;
end;

procedure TExclusionDialog.Show;
var
  Form: TForm;
  AddButton, CloseButton: TButton;
begin
  FDpi := CurrentSystemDpi;
  Form := TForm.CreateNew(nil);
  try
    Form.Caption := 'Исключения';
    Form.BorderStyle := bsDialog;
    Form.Position := poScreenCenter;
    Form.Font.Name := 'Segoe UI';
    Form.Font.Size := 9;
    Form.ClientWidth := S(420);
    Form.ClientHeight := S(360);

    FList := TListBox.Create(Form);
    FList.Parent := Form;
    FList.SetBounds(S(16), S(16), S(388), S(240));

    FPattern := TEdit.Create(Form);
    FPattern.Parent := Form;
    FPattern.SetBounds(S(16), S(268), S(388), S(24));

    AddButton := TButton.Create(Form);
    AddButton.Parent := Form;
    AddButton.Caption := 'Добавить';
    AddButton.SetBounds(S(16), S(308), S(100), S(28));
    AddButton.OnClick := AddClick;

    FDelete := TButton.Create(Form);
    FDelete.Parent := Form;
    FDelete.Caption := 'Удалить';
    FDelete.SetBounds(S(124), S(308), S(100), S(28));
    FDelete.OnClick := DeleteClick;

    CloseButton := TButton.Create(Form);
    CloseButton.Parent := Form;
    CloseButton.Caption := 'Закрыть';
    CloseButton.SetBounds(S(304), S(308), S(100), S(28));
    CloseButton.Cancel := True;
    CloseButton.ModalResult := mrClose;

    Reload;
    Form.ShowModal;
  finally
    Form.Free;
  end;
end;

function ModeCaption(AMode: THeuristicMode): string;
begin
  case AMode of
    hmCautious: Result := 'осторожный';
    hmAggressive: Result := 'агрессивный';
  else
    Result := 'сбалансированный';
  end;
end;

function RuleSummary(const ARule: TApplicationRuleView): string;
begin
  Result := ARule.Pattern;
  if ARule.HasAutoSwitch then
  begin
    if ARule.AutoSwitchEnabled then
      Result := Result + ', авто'
    else
      Result := Result + ', без авто';
  end;
  if ARule.HasHeuristicMode then
    Result := Result + ', ' + ModeCaption(ARule.HeuristicMode);
end;

function TRuleDialog.S(AValue: Integer): Integer;
begin
  Result := ScaleDpi(AValue, FDpi);
end;

procedure TRuleDialog.FreeRows;
var
  I: Integer;
begin
  if FList = nil then
    Exit;
  for I := 0 to FList.Count - 1 do
    FList.Items.Objects[I].Free;
end;

procedure TRuleDialog.Reload;
var
  Rule: TApplicationRuleView;
  Row: TPatternRow;
begin
  FList.Items.BeginUpdate;
  try
    FreeRows;
    FList.Clear;
    for Rule in AppSettings.ListApplicationRules do
    begin
      Row := TPatternRow.Create;
      Row.Pattern := Rule.Pattern;
      FList.Items.AddObject(RuleSummary(Rule), Row);
    end;
  finally
    FList.Items.EndUpdate;
  end;
  FDelete.Enabled := FList.Count > 0;
  if FList.Count > 0 then
    FList.ItemIndex := 0;
end;

procedure TRuleDialog.SelectClick(Sender: TObject);
var
  Rules: TArray<TApplicationRuleView>;
  Rule: TApplicationRuleView;
  Row: TPatternRow;
begin
  FDelete.Enabled := FList.ItemIndex >= 0;
  if (FList.ItemIndex < 0) or (FList.Items.Objects[FList.ItemIndex] = nil) then
    Exit;
  Row := TPatternRow(FList.Items.Objects[FList.ItemIndex]);
  FPattern.Text := Row.Pattern;
  Rules := AppSettings.ListApplicationRules;
  for Rule in Rules do
    if SameText(Rule.Pattern, Row.Pattern) then
    begin
      FAutoOverride.Checked := Rule.HasAutoSwitch;
      FAutoValue.Checked := Rule.AutoSwitchEnabled;
      FInputOverride.Checked := Rule.HasSoundOnRussianInput;
      FInputValue.Checked := Rule.SoundOnRussianInput;
      FSwitchOverride.Checked := Rule.HasSoundOnSwitch;
      FSwitchValue.Checked := Rule.SoundOnSwitch;
      FModeOverride.Checked := Rule.HasHeuristicMode;
      FMode.ItemIndex := Ord(Rule.HeuristicMode);
      Break;
    end;
end;

procedure TRuleDialog.SaveClick(Sender: TObject);
var
  Name: string;
begin
  Name := Trim(FPattern.Text);
  if Name = '' then
    Exit;
  if FMode.ItemIndex < 0 then
    FMode.ItemIndex := Ord(hmBalanced);
  if not FAutoOverride.Checked and not FInputOverride.Checked and
     not FSwitchOverride.Checked and not FModeOverride.Checked then
    AppSettings.RemoveApplicationRule(Name)
  else
    AppSettings.SetApplicationRuleOverrides(Name,
      FAutoOverride.Checked, FAutoValue.Checked,
      FInputOverride.Checked, FInputValue.Checked,
      FSwitchOverride.Checked, FSwitchValue.Checked,
      FModeOverride.Checked, THeuristicMode(FMode.ItemIndex));
  SaveSettingsWithFeedback;
  Reload;
end;

procedure TRuleDialog.DeleteClick(Sender: TObject);
var
  Row: TPatternRow;
begin
  if FList.ItemIndex < 0 then
    Exit;
  Row := TPatternRow(FList.Items.Objects[FList.ItemIndex]);
  AppSettings.RemoveApplicationRule(Row.Pattern);
  SaveSettingsWithFeedback;
  Reload;
end;

procedure TRuleDialog.Show;
var
  Form: TForm;
  SaveButton, CloseButton: TButton;
begin
  FDpi := CurrentSystemDpi;
  Form := TForm.CreateNew(nil);
  FList := nil;
  try
    try
      Form.Caption := 'Правила приложений';
      Form.BorderStyle := bsDialog;
      Form.Position := poScreenCenter;
      Form.Font.Name := 'Segoe UI';
      Form.Font.Size := 9;
      Form.ClientWidth := S(460);
      Form.ClientHeight := S(520);

      FList := TListBox.Create(Form);
      FList.Parent := Form;
      FList.SetBounds(S(16), S(16), S(428), S(140));
      FList.OnClick := SelectClick;

      FPattern := TEdit.Create(Form);
      FPattern.Parent := Form;
      FPattern.SetBounds(S(16), S(164), S(428), S(24));

      FAutoOverride := TCheckBox.Create(Form);
      FAutoOverride.Parent := Form;
      FAutoOverride.Caption := 'Своё автопереключение';
      FAutoOverride.SetBounds(S(16), S(200), S(220), S(20));
      FAutoValue := TCheckBox.Create(Form);
      FAutoValue.Parent := Form;
      FAutoValue.Caption := 'Включено';
      FAutoValue.SetBounds(S(250), S(200), S(160), S(20));

      FInputOverride := TCheckBox.Create(Form);
      FInputOverride.Parent := Form;
      FInputOverride.Caption := 'Свой звук ввода RU';
      FInputOverride.SetBounds(S(16), S(228), S(220), S(20));
      FInputValue := TCheckBox.Create(Form);
      FInputValue.Parent := Form;
      FInputValue.Caption := 'Включено';
      FInputValue.SetBounds(S(250), S(228), S(160), S(20));

      FSwitchOverride := TCheckBox.Create(Form);
      FSwitchOverride.Parent := Form;
      FSwitchOverride.Caption := 'Свой звук переключения';
      FSwitchOverride.SetBounds(S(16), S(256), S(220), S(20));
      FSwitchValue := TCheckBox.Create(Form);
      FSwitchValue.Parent := Form;
      FSwitchValue.Caption := 'Включено';
      FSwitchValue.SetBounds(S(250), S(256), S(160), S(20));

      FModeOverride := TCheckBox.Create(Form);
      FModeOverride.Parent := Form;
      FModeOverride.Caption := 'Свой режим эвристики';
      FModeOverride.SetBounds(S(16), S(284), S(220), S(20));

      FMode := TRadioGroup.Create(Form);
      FMode.Parent := Form;
      FMode.Caption := 'Эвристика';
      FMode.SetBounds(S(16), S(312), S(428), S(90));
      FMode.Items.Add('Осторожный');
      FMode.Items.Add('Сбалансированный');
      FMode.Items.Add('Агрессивный');
      FMode.ItemIndex := 1;

      SaveButton := TButton.Create(Form);
      SaveButton.Parent := Form;
      SaveButton.Caption := 'Сохранить';
      SaveButton.SetBounds(S(16), S(476), S(110), S(28));
      SaveButton.OnClick := SaveClick;

      FDelete := TButton.Create(Form);
      FDelete.Parent := Form;
      FDelete.Caption := 'Удалить';
      FDelete.SetBounds(S(134), S(476), S(100), S(28));
      FDelete.OnClick := DeleteClick;

      CloseButton := TButton.Create(Form);
      CloseButton.Parent := Form;
      CloseButton.Caption := 'Закрыть';
      CloseButton.SetBounds(S(344), S(476), S(100), S(28));
      CloseButton.Cancel := True;
      CloseButton.ModalResult := mrClose;

      Reload;
      Form.ShowModal;
    finally
      FreeRows;
    end;
  finally
    Form.Free;
  end;
end;

procedure EditLearningList;
var
  Dialog: TLearningListDialog;
begin
  Dialog := TLearningListDialog.Create;
  try
    Dialog.Show;
  finally
    Dialog.Free;
  end;
end;

procedure EditExclusions;
var
  Dialog: TExclusionDialog;
begin
  Dialog := TExclusionDialog.Create;
  try
    Dialog.Show;
  finally
    Dialog.Free;
  end;
end;

procedure EditApplicationRules;
var
  Dialog: TRuleDialog;
begin
  Dialog := TRuleDialog.Create;
  try
    Dialog.Show;
  finally
    Dialog.Free;
  end;
end;

end.
