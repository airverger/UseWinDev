unit umain;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SysUtils,
  System.UITypes,
  FMX.Controls,
  FMX.Controls.Presentation,
  FMX.DialogService.Sync,
  FMX.Forms,
  FMX.Layouts,
  FMX.ListBox,
  FMX.StdCtrls,
  FMX.Types,
  UIDAHistoryCleaner;

type
  TForm1 = class(TForm)
    procedure FormCreate(Sender: TObject);
  private
    FSidebar: TLayout;
    FContentLayout: TLayout;
    FSidebarTitle: TLabel;
    FToolList: TListBox;
    FHeaderLabel: TLabel;
    FHeaderHintLabel: TLabel;
    FCleanerGroup: TGroupBox;
    FCleanerContent: TLayout;
    FStatusLabel: TLabel;
    FScopeLayout: TLayout;
    FHistoryCheckBox: TCheckBox;
    FHistory64CheckBox: TCheckBox;
    FActionLayout: TLayout;
    FRefreshButton: TButton;
    FDeleteSelectedButton: TButton;
    FDeleteAllButton: TButton;
    FSelectionHintLabel: TLabel;
    FHistoryList: TListBox;
    FSummaryLabel: TLabel;
    FCanManageHistory: Boolean;
    FHasIDAInstallInfo: Boolean;
    FHasIDARegistryData: Boolean;
    FIDAInstallLocation: string;
    FVisibleHistoryCount: Integer;
    FVisibleHistory64Count: Integer;
    procedure BranchFilterChanged(Sender: TObject);
    procedure BuildUI;
    procedure DeleteAllButtonClick(Sender: TObject);
    procedure DeleteSelectedButtonClick(Sender: TObject);
    procedure EnableCleanerControls(AEnabled: Boolean);
    function EncodeHistoryTag(const AItem: TIDAHistoryItem): string;
    function GetSelectedHistories: TArray<TIDAHistoryItem>;
    function GetSelectedHistoryCount: Integer;
    function GetSelectedStores: TIDAHistoryStores;
    procedure HistoryListChange(Sender: TObject);
    procedure RefreshButtonClick(Sender: TObject);
    procedure RefreshHistoryList;
    procedure RefreshInstallState;
    procedure ShowInfo(const AMessage: string);
    function ShowQuestion(const AMessage: string): Boolean;
    procedure ShowWarning(const AMessage: string);
    procedure UpdateActionState;
    procedure UpdateSummary;
  public
  end;

var
  Form1: TForm1;

resourcestring
  SAppTitle = 'UseWinDev';
  SToolListTitle = '工具';
  SToolIDAHistoryCleaner = 'IDA 历史记录清理';
  SHeaderTitle = 'IDA 历史记录清理';
  SHeaderHint = '左侧工具栏预留给后续工具，当前页面只负责清理 IDA 的 History / History64。';
  SCleanerGroupTitle = '清理配置';
  SStatusInstalled = '检测到 IDA 安装路径：%s';
  SStatusInstalledUnknown = '检测到 IDA 安装，但未读取到安装路径。';
  SStatusInstalledNoHistory = '检测到 IDA 安装路径：%s；当前未发现历史记录。';
  SStatusInstalledUnknownNoHistory = '检测到 IDA 安装，但未读取到安装路径；当前未发现历史记录。';
  SStatusRegistryOnly = '检测到 IDA 用户配置，可管理当前环境（可能是绿色版/便携版）。';
  SStatusNotInstalled = '未检测到 IDA 安装信息或用户配置，清理功能已禁用。';
  SFilterHint = '勾选要操作的分支后，可清理选中项或全部项。';
  SSelectionHint = '历史列表支持 Ctrl / Shift 多选。';
  SRefreshButton = '刷新';
  SDeleteSelectedButton = '清理选中项';
  SDeleteAllButton = '清理当前分支全部';
  SHistoryCaption = 'History';
  SHistory64Caption = 'History64';
  SNoStoreSelected = '请至少勾选一个历史分支。';
  SNoHistorySelected = '请先在列表中选择要清理的历史记录。';
  SConfirmDeleteSelected = '确认清理选中的 %d 条历史记录吗？';
  SConfirmDeleteAll = '确认清理当前勾选分支中的全部历史记录吗？';
  SDeleteCompleted = '已清理 %d 条历史记录。';
  SSummaryNoStore = '未选择任何历史分支。';
  SSummaryEmpty = '当前筛选条件下没有历史记录。';
  SSummaryFormat = '当前显示 %d 条，已选择 %d 条；History %d 条，History64 %d 条。';

implementation

{$R *.fmx}

procedure TForm1.BranchFilterChanged(Sender: TObject);
begin
  RefreshHistoryList;
end;

procedure TForm1.BuildUI;
var
  ToolItem: TListBoxItem;
begin
  Caption := SAppTitle;
  ClientWidth := 980;
  ClientHeight := 620;

  FSidebar := TLayout.Create(Self);
  FSidebar.Parent := Self;
  FSidebar.Align := TAlignLayout.Left;
  FSidebar.Width := 220;
  FSidebar.Padding.Left := 12;
  FSidebar.Padding.Top := 12;
  FSidebar.Padding.Right := 8;
  FSidebar.Padding.Bottom := 12;

  FSidebarTitle := TLabel.Create(Self);
  FSidebarTitle.Parent := FSidebar;
  FSidebarTitle.Align := TAlignLayout.Top;
  FSidebarTitle.Height := 28;
  FSidebarTitle.Text := SToolListTitle;

  FToolList := TListBox.Create(Self);
  FToolList.Parent := FSidebar;
  FToolList.Align := TAlignLayout.Client;

  ToolItem := TListBoxItem.Create(Self);
  ToolItem.Parent := FToolList;
  ToolItem.Text := SToolIDAHistoryCleaner;
  FToolList.ItemIndex := 0;

  FContentLayout := TLayout.Create(Self);
  FContentLayout.Parent := Self;
  FContentLayout.Align := TAlignLayout.Client;
  FContentLayout.Padding.Left := 8;
  FContentLayout.Padding.Top := 12;
  FContentLayout.Padding.Right := 12;
  FContentLayout.Padding.Bottom := 12;

  FHeaderLabel := TLabel.Create(Self);
  FHeaderLabel.Parent := FContentLayout;
  FHeaderLabel.Align := TAlignLayout.Top;
  FHeaderLabel.Height := 30;
  FHeaderLabel.Text := SHeaderTitle;

  FHeaderHintLabel := TLabel.Create(Self);
  FHeaderHintLabel.Parent := FContentLayout;
  FHeaderHintLabel.Align := TAlignLayout.Top;
  FHeaderHintLabel.Height := 44;
  FHeaderHintLabel.WordWrap := True;
  FHeaderHintLabel.Text := SHeaderHint;

  FCleanerGroup := TGroupBox.Create(Self);
  FCleanerGroup.Parent := FContentLayout;
  FCleanerGroup.Align := TAlignLayout.Client;
  FCleanerGroup.Text := SCleanerGroupTitle;

  FCleanerContent := TLayout.Create(Self);
  FCleanerContent.Parent := FCleanerGroup;
  FCleanerContent.Align := TAlignLayout.Client;
  FCleanerContent.Padding.Left := 12;
  FCleanerContent.Padding.Top := 16;
  FCleanerContent.Padding.Right := 12;
  FCleanerContent.Padding.Bottom := 12;

  FStatusLabel := TLabel.Create(Self);
  FStatusLabel.Parent := FCleanerContent;
  FStatusLabel.Align := TAlignLayout.Top;
  FStatusLabel.Height := 46;
  FStatusLabel.WordWrap := True;

  FScopeLayout := TLayout.Create(Self);
  FScopeLayout.Parent := FCleanerContent;
  FScopeLayout.Align := TAlignLayout.Top;
  FScopeLayout.Height := 36;

  FHistoryCheckBox := TCheckBox.Create(Self);
  FHistoryCheckBox.Parent := FScopeLayout;
  FHistoryCheckBox.Position.X := 0;
  FHistoryCheckBox.Position.Y := 4;
  FHistoryCheckBox.Width := 120;
  FHistoryCheckBox.IsChecked := True;
  FHistoryCheckBox.Text := SHistoryCaption;
  FHistoryCheckBox.OnChange := BranchFilterChanged;

  FHistory64CheckBox := TCheckBox.Create(Self);
  FHistory64CheckBox.Parent := FScopeLayout;
  FHistory64CheckBox.Position.X := 132;
  FHistory64CheckBox.Position.Y := 4;
  FHistory64CheckBox.Width := 120;
  FHistory64CheckBox.IsChecked := True;
  FHistory64CheckBox.Text := SHistory64Caption;
  FHistory64CheckBox.OnChange := BranchFilterChanged;

  FSelectionHintLabel := TLabel.Create(Self);
  FSelectionHintLabel.Parent := FCleanerContent;
  FSelectionHintLabel.Align := TAlignLayout.Top;
  FSelectionHintLabel.Height := 42;
  FSelectionHintLabel.WordWrap := True;
  FSelectionHintLabel.Text := SFilterHint + sLineBreak + SSelectionHint;

  FActionLayout := TLayout.Create(Self);
  FActionLayout.Parent := FCleanerContent;
  FActionLayout.Align := TAlignLayout.Top;
  FActionLayout.Height := 40;

  FRefreshButton := TButton.Create(Self);
  FRefreshButton.Parent := FActionLayout;
  FRefreshButton.Position.X := 0;
  FRefreshButton.Position.Y := 4;
  FRefreshButton.Width := 96;
  FRefreshButton.Text := SRefreshButton;
  FRefreshButton.OnClick := RefreshButtonClick;

  FDeleteSelectedButton := TButton.Create(Self);
  FDeleteSelectedButton.Parent := FActionLayout;
  FDeleteSelectedButton.Position.X := 108;
  FDeleteSelectedButton.Position.Y := 4;
  FDeleteSelectedButton.Width := 132;
  FDeleteSelectedButton.Text := SDeleteSelectedButton;
  FDeleteSelectedButton.OnClick := DeleteSelectedButtonClick;

  FDeleteAllButton := TButton.Create(Self);
  FDeleteAllButton.Parent := FActionLayout;
  FDeleteAllButton.Position.X := 252;
  FDeleteAllButton.Position.Y := 4;
  FDeleteAllButton.Width := 168;
  FDeleteAllButton.Text := SDeleteAllButton;
  FDeleteAllButton.OnClick := DeleteAllButtonClick;

  FHistoryList := TListBox.Create(Self);
  FHistoryList.Parent := FCleanerContent;
  FHistoryList.Align := TAlignLayout.Client;
  FHistoryList.MultiSelect := True;
  FHistoryList.OnChange := HistoryListChange;

  FSummaryLabel := TLabel.Create(Self);
  FSummaryLabel.Parent := FCleanerContent;
  FSummaryLabel.Align := TAlignLayout.Bottom;
  FSummaryLabel.Height := 28;
end;

procedure TForm1.DeleteAllButtonClick(Sender: TObject);
var
  DeletedCount: Integer;
  Stores: TIDAHistoryStores;
begin
  if not FCanManageHistory then
  begin
    ShowWarning(SStatusNotInstalled);
    Exit;
  end;

  Stores := GetSelectedStores;
  if Stores = [] then
  begin
    ShowWarning(SNoStoreSelected);
    Exit;
  end;

  if not ShowQuestion(SConfirmDeleteAll) then
    Exit;

  DeletedCount := TIDAHistoryCleaner.ClearStores(Stores);
  RefreshHistoryList;
  ShowInfo(Format(SDeleteCompleted, [DeletedCount]));
end;

procedure TForm1.DeleteSelectedButtonClick(Sender: TObject);
var
  DeletedCount: Integer;
  SelectedItems: TArray<TIDAHistoryItem>;
begin
  if not FCanManageHistory then
  begin
    ShowWarning(SStatusNotInstalled);
    Exit;
  end;

  SelectedItems := GetSelectedHistories;
  if Length(SelectedItems) = 0 then
  begin
    ShowWarning(SNoHistorySelected);
    Exit;
  end;

  if not ShowQuestion(Format(SConfirmDeleteSelected, [Length(SelectedItems)])) then
    Exit;

  DeletedCount := TIDAHistoryCleaner.DeleteHistoryItems(SelectedItems);
  RefreshHistoryList;
  ShowInfo(Format(SDeleteCompleted, [DeletedCount]));
end;

procedure TForm1.EnableCleanerControls(AEnabled: Boolean);
begin
  FHistoryCheckBox.Enabled := AEnabled;
  FHistory64CheckBox.Enabled := AEnabled;
  FDeleteSelectedButton.Enabled := AEnabled;
  FDeleteAllButton.Enabled := AEnabled;
  FHistoryList.Enabled := AEnabled;
end;

function TForm1.EncodeHistoryTag(const AItem: TIDAHistoryItem): string;
begin
  Result := IntToStr(Ord(AItem.Store)) + '|' + AItem.ValueName;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  BuildUI;
  RefreshInstallState;
  RefreshHistoryList;
end;

function TForm1.GetSelectedHistories: TArray<TIDAHistoryItem>;
var
  I: Integer;
  Item: TListBoxItem;
  TagParts: TArray<string>;
  HistoryItem: TIDAHistoryItem;
  SelectedItems: TList<TIDAHistoryItem>;
  StoreOrdinal: Integer;
begin
  SelectedItems := TList<TIDAHistoryItem>.Create;
  try
    for I := 0 to FHistoryList.Count - 1 do
    begin
      Item := FHistoryList.ItemByIndex(I);
      if (Item = nil) or (not Item.IsSelected) then
        Continue;

      TagParts := Item.TagString.Split(['|']);
      if Length(TagParts) <> 2 then
        Continue;

      StoreOrdinal := StrToIntDef(TagParts[0], -1);
      if (StoreOrdinal < Ord(Low(TIDAHistoryStore))) or
        (StoreOrdinal > Ord(High(TIDAHistoryStore))) then
        Continue;

      HistoryItem.Store := TIDAHistoryStore(StoreOrdinal);
      HistoryItem.ValueName := TagParts[1];
      HistoryItem.ValueData := Item.Text;
      SelectedItems.Add(HistoryItem);
    end;

    Result := SelectedItems.ToArray;
  finally
    SelectedItems.Free;
  end;
end;

function TForm1.GetSelectedHistoryCount: Integer;
var
  I: Integer;
  Item: TListBoxItem;
begin
  Result := 0;
  for I := 0 to FHistoryList.Count - 1 do
  begin
    Item := FHistoryList.ItemByIndex(I);
    if (Item <> nil) and Item.IsSelected then
      Inc(Result);
  end;
end;

function TForm1.GetSelectedStores: TIDAHistoryStores;
begin
  Result := [];
  if FHistoryCheckBox.IsChecked then
    Include(Result, ihsHistory);
  if FHistory64CheckBox.IsChecked then
    Include(Result, ihsHistory64);
end;

procedure TForm1.HistoryListChange(Sender: TObject);
begin
  UpdateActionState;
end;

procedure TForm1.RefreshButtonClick(Sender: TObject);
begin
  RefreshInstallState;
  RefreshHistoryList;
end;

procedure TForm1.RefreshHistoryList;
var
  HistoryItem: TIDAHistoryItem;
  HistoryItems: TIDAHistoryItemList;
  ListItem: TListBoxItem;
  Stores: TIDAHistoryStores;
begin
  FHistoryList.BeginUpdate;
  HistoryItems := TIDAHistoryItemList.Create;
  try
    FHistoryList.Clear;
    Stores := GetSelectedStores;
    FVisibleHistoryCount := 0;
    FVisibleHistory64Count := 0;

    if not FCanManageHistory then
    begin
      UpdateSummary;
      UpdateActionState;
      Exit;
    end;

    if Stores = [] then
    begin
      UpdateSummary;
      UpdateActionState;
      Exit;
    end;

    TIDAHistoryCleaner.EnumerateHistories(Stores, HistoryItems);
    for HistoryItem in HistoryItems do
    begin
      ListItem := TListBoxItem.Create(Self);
      ListItem.Parent := FHistoryList;
      if HistoryItem.Store = ihsHistory then
      begin
        ListItem.Text := '[' + SHistoryCaption + '] ' + HistoryItem.ValueData;
        Inc(FVisibleHistoryCount);
      end
      else
      begin
        ListItem.Text := '[' + SHistory64Caption + '] ' + HistoryItem.ValueData;
        Inc(FVisibleHistory64Count);
      end;
      ListItem.TagString := EncodeHistoryTag(HistoryItem);
    end;

    UpdateSummary;
  finally
    HistoryItems.Free;
    FHistoryList.EndUpdate;
  end;

  UpdateActionState;
end;

procedure TForm1.RefreshInstallState;
begin
  FHasIDAInstallInfo := TIDAHistoryCleaner.IsIDAInstalled(FIDAInstallLocation);
  FHasIDARegistryData := TIDAHistoryCleaner.HasIDAUserRegistryData;
  FCanManageHistory := FHasIDAInstallInfo or FHasIDARegistryData;

  if FHasIDARegistryData then
  begin
    if FHasIDAInstallInfo and (FIDAInstallLocation <> '') then
      FStatusLabel.Text := Format(SStatusInstalled, [FIDAInstallLocation])
    else if FHasIDAInstallInfo then
      FStatusLabel.Text := SStatusInstalledUnknown
    else
      FStatusLabel.Text := SStatusRegistryOnly;
  end
  else if FHasIDAInstallInfo then
  begin
    if FIDAInstallLocation <> '' then
      FStatusLabel.Text := Format(SStatusInstalledNoHistory, [FIDAInstallLocation])
    else
      FStatusLabel.Text := SStatusInstalledUnknownNoHistory;
  end
  else
    FStatusLabel.Text := SStatusNotInstalled;

  EnableCleanerControls(FCanManageHistory);
end;

procedure TForm1.ShowInfo(const AMessage: string);
begin
  TDialogServiceSync.MessageDialog(AMessage, TMsgDlgType.mtInformation,
    [TMsgDlgBtn.mbOK], TMsgDlgBtn.mbOK, 0);
end;

function TForm1.ShowQuestion(const AMessage: string): Boolean;
begin
  Result := TDialogServiceSync.MessageDialog(AMessage,
    TMsgDlgType.mtConfirmation, [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo],
    TMsgDlgBtn.mbNo, 0) = mrYes;
end;

procedure TForm1.ShowWarning(const AMessage: string);
begin
  TDialogServiceSync.MessageDialog(AMessage, TMsgDlgType.mtWarning,
    [TMsgDlgBtn.mbOK], TMsgDlgBtn.mbOK, 0);
end;

procedure TForm1.UpdateActionState;
var
  HasStore: Boolean;
  HasSelection: Boolean;
begin
  HasStore := GetSelectedStores <> [];
  HasSelection := GetSelectedHistoryCount > 0;

  FDeleteSelectedButton.Enabled := FCanManageHistory and HasStore and HasSelection;
  FDeleteAllButton.Enabled := FCanManageHistory and HasStore;
  UpdateSummary;
end;

procedure TForm1.UpdateSummary;
begin
  if not FCanManageHistory then
  begin
    FSummaryLabel.Text := SStatusNotInstalled;
    Exit;
  end;

  if GetSelectedStores = [] then
  begin
    FSummaryLabel.Text := SSummaryNoStore;
    Exit;
  end;

  if (FVisibleHistoryCount + FVisibleHistory64Count) = 0 then
  begin
    FSummaryLabel.Text := SSummaryEmpty;
    Exit;
  end;

  FSummaryLabel.Text := Format(SSummaryFormat,
    [FVisibleHistoryCount + FVisibleHistory64Count, GetSelectedHistoryCount,
     FVisibleHistoryCount, FVisibleHistory64Count]);
end;

end.
