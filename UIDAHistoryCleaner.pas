unit UIDAHistoryCleaner;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows;

type
  TIDAHistoryStore = (ihsHistory, ihsHistory64);
  TIDAHistoryStores = set of TIDAHistoryStore;

  TIDAHistoryItem = record
    Store: TIDAHistoryStore;
    ValueName: string;
    ValueData: string;
  end;

  TIDAHistoryItemList = TList<TIDAHistoryItem>;

  TIDAHistoryCleaner = class
  private
    class function CreateRegistry(ARootKey: HKEY; AAccess: REGSAM; AWow64Flag: REGSAM): TRegistry;
    class function GetAppPathRegistryKey(const AExecutableName: string): string;
    class function GetStoreRegistryPath(AStore: TIDAHistoryStore): string;
    class function MatchIDAName(const AValue: string): Boolean;
    class function NormalizeExecutablePath(const AValue: string): string;
    class function RewriteStore(AStore: TIDAHistoryStore; const AItems: TIDAHistoryItemList): Integer;
    class function TryReadStore(AStore: TIDAHistoryStore; const AItems: TIDAHistoryItemList): Integer;
    class function TryReadInstallLocationFromAppPaths(out AInstallLocation: string): Boolean;
    class function TryReadInstallLocationFromUninstall(out AInstallLocation: string): Boolean;
  public
    class function ClearStores(AStores: TIDAHistoryStores): Integer;
    class function DeleteHistoryItems(const AItems: TArray<TIDAHistoryItem>): Integer;
    class procedure EnumerateHistories(AStores: TIDAHistoryStores; const AItems: TIDAHistoryItemList);
    class function HasIDAUserRegistryData: Boolean;
    class function IsIDAInstalled(out AInstallLocation: string): Boolean;
    class function StoreExists(AStore: TIDAHistoryStore): Boolean;
  end;

implementation

const
  CIDARegistryBase = 'Software\Hex-Rays\IDA';
  CIDAUninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall';
  CIDAAppPathsBase = 'Software\Microsoft\Windows\CurrentVersion\App Paths\';

class function TIDAHistoryCleaner.ClearStores(AStores: TIDAHistoryStores): Integer;
var
  EmptyItems: TIDAHistoryItemList;
  Store: TIDAHistoryStore;
begin
  Result := 0;
  EmptyItems := TIDAHistoryItemList.Create;
  try
    for Store := Low(TIDAHistoryStore) to High(TIDAHistoryStore) do
      if Store in AStores then
        Inc(Result, RewriteStore(Store, EmptyItems));
  finally
    EmptyItems.Free;
  end;
end;

class function TIDAHistoryCleaner.CreateRegistry(ARootKey: HKEY; AAccess,
  AWow64Flag: REGSAM): TRegistry;
begin
  Result := TRegistry.Create(AAccess or AWow64Flag);
  Result.RootKey := ARootKey;
end;

class function TIDAHistoryCleaner.DeleteHistoryItems(
  const AItems: TArray<TIDAHistoryItem>): Integer;
var
  CurrentItems: TIDAHistoryItemList;
  FilteredItems: TIDAHistoryItemList;
  SelectedNames: TStringList;
  I: Integer;
  Item: TIDAHistoryItem;
  Store: TIDAHistoryStore;
begin
  Result := 0;

  for Store := Low(TIDAHistoryStore) to High(TIDAHistoryStore) do
  begin
    SelectedNames := TStringList.Create;
    CurrentItems := TIDAHistoryItemList.Create;
    FilteredItems := TIDAHistoryItemList.Create;
    try
      SelectedNames.Sorted := True;
      SelectedNames.Duplicates := dupIgnore;

      for I := Low(AItems) to High(AItems) do
        if AItems[I].Store = Store then
          SelectedNames.Add(AItems[I].ValueName);

      if SelectedNames.Count = 0 then
        Continue;

      TryReadStore(Store, CurrentItems);
      for Item in CurrentItems do
        if SelectedNames.IndexOf(Item.ValueName) < 0 then
          FilteredItems.Add(Item);

      Inc(Result, RewriteStore(Store, FilteredItems));
    finally
      FilteredItems.Free;
      CurrentItems.Free;
      SelectedNames.Free;
    end;
  end;
end;

class procedure TIDAHistoryCleaner.EnumerateHistories(AStores: TIDAHistoryStores;
  const AItems: TIDAHistoryItemList);
var
  Store: TIDAHistoryStore;
begin
  AItems.Clear;
  for Store := Low(TIDAHistoryStore) to High(TIDAHistoryStore) do
    if Store in AStores then
      TryReadStore(Store, AItems);
end;

class function TIDAHistoryCleaner.GetAppPathRegistryKey(
  const AExecutableName: string): string;
begin
  Result := CIDAAppPathsBase + AExecutableName;
end;

class function TIDAHistoryCleaner.GetStoreRegistryPath(
  AStore: TIDAHistoryStore): string;
begin
  case AStore of
    ihsHistory:
      Result := CIDARegistryBase + '\History';
    ihsHistory64:
      Result := CIDARegistryBase + '\History64';
  else
    raise EArgumentOutOfRangeException.Create('Unsupported IDA history store.');
  end;
end;

class function TIDAHistoryCleaner.HasIDAUserRegistryData: Boolean;
var
  Reg: TRegistry;
begin
  Reg := CreateRegistry(HKEY_CURRENT_USER, KEY_READ, 0);
  try
    Result := Reg.KeyExists(CIDARegistryBase) or
      Reg.KeyExists(GetStoreRegistryPath(ihsHistory)) or
      Reg.KeyExists(GetStoreRegistryPath(ihsHistory64));
  finally
    Reg.Free;
  end;
end;

class function TIDAHistoryCleaner.IsIDAInstalled(
  out AInstallLocation: string): Boolean;
begin
  AInstallLocation := '';
  Result := TryReadInstallLocationFromAppPaths(AInstallLocation);
  if not Result then
    Result := TryReadInstallLocationFromUninstall(AInstallLocation);
end;

class function TIDAHistoryCleaner.MatchIDAName(const AValue: string): Boolean;
var
  DisplayName: string;
begin
  DisplayName := Trim(AValue);
  Result := ContainsText(DisplayName, 'Hex-Rays') or
    StartsText('IDA', DisplayName) or
    ContainsText(DisplayName, 'IDA Professional') or
    ContainsText(DisplayName, 'IDA Free') or
    ContainsText(DisplayName, 'IDA Home');
end;

class function TIDAHistoryCleaner.NormalizeExecutablePath(
  const AValue: string): string;
var
  CommaIndex: Integer;
begin
  Result := Trim(AValue);
  if Result = '' then
    Exit;

  if Result[1] = '"' then
  begin
    Delete(Result, 1, 1);
    CommaIndex := Pos('"', Result);
    if CommaIndex > 0 then
      Result := Copy(Result, 1, CommaIndex - 1);
    Exit;
  end;

  CommaIndex := Result.LastIndexOf(',');
  if (CommaIndex > 2) and (Pos(':\', Result) > 0) then
    Result := Trim(Result.Substring(0, CommaIndex));
end;

class function TIDAHistoryCleaner.RewriteStore(AStore: TIDAHistoryStore;
  const AItems: TIDAHistoryItemList): Integer;
var
  CurrentItems: TIDAHistoryItemList;
  Names: TStringList;
  Reg: TRegistry;
  I: Integer;
begin
  Result := 0;
  if not StoreExists(AStore) then
    Exit;

  CurrentItems := TIDAHistoryItemList.Create;
  Names := TStringList.Create;
  Reg := CreateRegistry(HKEY_CURRENT_USER, KEY_READ or KEY_WRITE, 0);
  try
    TryReadStore(AStore, CurrentItems);
    Result := CurrentItems.Count - AItems.Count;
    if Result < 0 then
      Result := 0;

    if not Reg.OpenKey(GetStoreRegistryPath(AStore), False) then
      Exit;

    Reg.GetValueNames(Names);
    for I := 0 to Names.Count - 1 do
      Reg.DeleteValue(Names[I]);

    for I := 0 to AItems.Count - 1 do
      Reg.WriteString(I.ToString, AItems[I].ValueData);
  finally
    Reg.CloseKey;
    Reg.Free;
    Names.Free;
    CurrentItems.Free;
  end;
end;

class function TIDAHistoryCleaner.StoreExists(AStore: TIDAHistoryStore): Boolean;
var
  Reg: TRegistry;
begin
  Reg := CreateRegistry(HKEY_CURRENT_USER, KEY_READ, 0);
  try
    Result := Reg.OpenKeyReadOnly(GetStoreRegistryPath(AStore));
  finally
    Reg.CloseKey;
    Reg.Free;
  end;
end;

class function TIDAHistoryCleaner.TryReadInstallLocationFromAppPaths(
  out AInstallLocation: string): Boolean;
const
  ExecutableNames: array[0..1] of string = ('ida64.exe', 'ida.exe');
  Roots: array[0..1] of HKEY = (HKEY_LOCAL_MACHINE, HKEY_CURRENT_USER);
  Views: array[0..1] of REGSAM = (KEY_WOW64_64KEY, KEY_WOW64_32KEY);
var
  ExecutableName: string;
  RootKey: HKEY;
  Wow64Flag: REGSAM;
  Reg: TRegistry;
  ExecutablePath: string;
begin
  AInstallLocation := '';
  Result := False;

  for ExecutableName in ExecutableNames do
    for RootKey in Roots do
      for Wow64Flag in Views do
      begin
        Reg := CreateRegistry(RootKey, KEY_READ, Wow64Flag);
        try
          if not Reg.OpenKeyReadOnly(GetAppPathRegistryKey(ExecutableName)) then
            Continue;

          if not Reg.ValueExists('') then
            Continue;

          ExecutablePath := NormalizeExecutablePath(Reg.ReadString(''));
          if FileExists(ExecutablePath) then
          begin
            AInstallLocation := ExtractFileDir(ExecutablePath);
            Exit(True);
          end;
        finally
          Reg.CloseKey;
          Reg.Free;
        end;
      end;
end;

class function TIDAHistoryCleaner.TryReadInstallLocationFromUninstall(
  out AInstallLocation: string): Boolean;
const
  Roots: array[0..1] of HKEY = (HKEY_LOCAL_MACHINE, HKEY_CURRENT_USER);
  Views: array[0..1] of REGSAM = (KEY_WOW64_64KEY, KEY_WOW64_32KEY);
var
  RootKey: HKEY;
  Wow64Flag: REGSAM;
  Reg: TRegistry;
  Keys: TStringList;
  KeyName: string;
  DisplayName: string;
  DisplayIcon: string;
begin
  AInstallLocation := '';
  Result := False;

  for RootKey in Roots do
    for Wow64Flag in Views do
    begin
      Reg := CreateRegistry(RootKey, KEY_READ, Wow64Flag);
      Keys := TStringList.Create;
      try
        if not Reg.OpenKeyReadOnly(CIDAUninstallKey) then
          Continue;

        Reg.GetKeyNames(Keys);
        for KeyName in Keys do
        begin
          if not Reg.OpenKeyReadOnly(CIDAUninstallKey + '\' + KeyName) then
            Continue;

          DisplayName := '';
          if Reg.ValueExists('DisplayName') then
            DisplayName := Trim(Reg.ReadString('DisplayName'));

          if not MatchIDAName(DisplayName) then
            Continue;

          if Reg.ValueExists('InstallLocation') then
            AInstallLocation := Trim(Reg.ReadString('InstallLocation'));

          if DirectoryExists(AInstallLocation) then
            Exit(True);

          DisplayIcon := '';
          if Reg.ValueExists('DisplayIcon') then
            DisplayIcon := NormalizeExecutablePath(Reg.ReadString('DisplayIcon'));

          if FileExists(DisplayIcon) then
          begin
            AInstallLocation := ExtractFileDir(DisplayIcon);
            Exit(True);
          end;

          Exit(True);
        end;
      finally
        Reg.CloseKey;
        Keys.Free;
        Reg.Free;
      end;
    end;
end;

class function TIDAHistoryCleaner.TryReadStore(AStore: TIDAHistoryStore;
  const AItems: TIDAHistoryItemList): Integer;
var
  Reg: TRegistry;
  StoreItems: TIDAHistoryItemList;
  ValueNames: TStringList;
  I: Integer;
  Item: TIDAHistoryItem;
begin
  Result := 0;
  Reg := CreateRegistry(HKEY_CURRENT_USER, KEY_READ, 0);
  StoreItems := TIDAHistoryItemList.Create;
  ValueNames := TStringList.Create;
  try
    if not Reg.OpenKeyReadOnly(GetStoreRegistryPath(AStore)) then
      Exit;

    Reg.GetValueNames(ValueNames);
    for I := 0 to ValueNames.Count - 1 do
      if Reg.GetDataType(ValueNames[I]) in [rdString, rdExpandString] then
      begin
        Item.Store := AStore;
        Item.ValueName := ValueNames[I];
        Item.ValueData := Reg.ReadString(ValueNames[I]);
        StoreItems.Add(Item);
      end;

    StoreItems.Sort(
      TComparer<TIDAHistoryItem>.Construct(
        function(const Left, Right: TIDAHistoryItem): Integer
        var
          LeftIndex: Integer;
          RightIndex: Integer;
          LeftIsNumber: Boolean;
          RightIsNumber: Boolean;
        begin
          LeftIsNumber := TryStrToInt(Left.ValueName, LeftIndex);
          RightIsNumber := TryStrToInt(Right.ValueName, RightIndex);
          if LeftIsNumber and RightIsNumber then
            Exit(LeftIndex - RightIndex);

          if LeftIsNumber then
            Exit(-1);

          if RightIsNumber then
            Exit(1);

          Result := CompareText(Left.ValueName, Right.ValueName);
        end));

    AItems.AddRange(StoreItems);
    Result := ValueNames.Count;
  finally
    Reg.CloseKey;
    StoreItems.Free;
    ValueNames.Free;
    Reg.Free;
  end;
end;

end.
