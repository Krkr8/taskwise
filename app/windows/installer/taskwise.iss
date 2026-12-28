; The Windows setup program (Inno Setup 6.7): taskwise-<version>-windows-x64-setup.exe.
; Built by tool/package_windows.ps1 and tested by tool/test_windows_installer.ps1.
; See docs/install-windows.md for what people see.
;
; - For this user only, no admin rights, always in %LOCALAPPDATA%\Programs\Taskwise:
;   the folder the zip's guide names, so setup takes over a zip install there.
; - Updates inside Taskwise copy the new zip over this folder
;   (app/lib/update/windows_update.dart), so uninstalling removes files by
;   name, not only the ones setup itself copied.
;
; ISCC /DSourceDir=<folder with taskwise.exe> /O<output folder> taskwise.iss

#ifndef SourceDir
  #error Pass /DSourceDir=<folder with taskwise.exe>
#endif
#define AppExe SourceDir + "\taskwise.exe"
; "2.1.0.33" (with the build number), to compare with an installed Taskwise.
#ifndef FullVersion
  #define FullVersion GetVersionNumbersString(AppExe)
#endif
; "2.1.0", from the "2.1.0+33" Flutter writes into taskwise.exe.
#define ProductVersion GetStringFileInfo(AppExe, "ProductVersion")
#define AppVersion Copy(ProductVersion, 1, Pos("+", ProductVersion + "+") - 1)

[Setup]
; Never change the AppId: Windows would list Taskwise twice. The update helper
; looks for it too (windowsSetupAppId in windows_update.dart).
AppId={{94DC726B-AD65-4140-912A-D2B19C5FC9ED}
AppName=Taskwise
AppVersion={#AppVersion}
AppPublisher=Krkr8
AppPublisherURL=https://github.com/Krkr8/taskwise
AppSupportURL=https://github.com/Krkr8/taskwise/blob/main/docs/install-windows.md
UninstallDisplayName=Taskwise
UninstallDisplayIcon={app}\taskwise.exe
VersionInfoVersion={#FullVersion}
VersionInfoProductTextVersion={#AppVersion}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
DefaultDirName={localappdata}\Programs\Taskwise
UsePreviousAppDir=no
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
; Windows' language; it asks only when that is neither English nor Arabic.
ShowLanguageDialog=auto
; [Code] closes Taskwise itself: its window hides to the tray when asked to
; close, so Windows' Restart Manager would wait in vain.
CloseApplications=no
SetupMutex=TaskwiseSetup
OutputBaseFilename=taskwise-{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
WizardStyle=modern dynamic
Compression=lzma2/max
SolidCompression=yes

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "ar"; MessagesFile: "compiler:Languages\Arabic.isl"

[CustomMessages]
en.CloseRunning=Taskwise is open, or running in the tray. Setup closes it and then goes on.
ar.CloseRunning=تطبيق Taskwise مفتوح أو يعمل في علبة النظام. سيغلقه برنامج التثبيت ثم يتابع.
en.StillRunning=Taskwise is still running. Right-click its icon in the tray, choose Quit Taskwise, and try again.
ar.StillRunning=ما زال Taskwise يعمل. انقر بالزر الأيمن على أيقونته في علبة النظام، واختر إنهاء Taskwise، ثم حاول مجددًا.
en.NewerInstalled=A newer Taskwise (%1) is already installed. This setup is for %2, so nothing was changed.
ar.NewerInstalled=لديك إصدار أحدث من Taskwise (%1). برنامج التثبيت هذا للإصدار %2، لذا لم يتغيّر شيء.
en.DeleteTasks=Delete your tasks and settings on this PC too?%n%nChoose No to keep them for the next time you install Taskwise. If you don't sync with a server, Yes deletes your only copy.
ar.DeleteTasks=هل تريد أيضًا حذف مهامك وإعداداتك من هذا الحاسوب؟%n%nاختر «لا» للاحتفاظ بها إلى أن تثبّت Taskwise مرة أخرى. إن كنت لا تزامن مع خادم، فاختيار «نعم» يحذف نسختك الوحيدة.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Taskwise"; Filename: "{app}\taskwise.exe"
Name: "{autodesktop}\Taskwise"; Filename: "{app}\taskwise.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\taskwise.exe"; Description: "{cm:LaunchProgram,Taskwise}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Also what later updates added. By name, so nothing else is ever deleted.
Type: filesandordirs; Name: "{app}\data"
Type: files; Name: "{app}\*.dll"
Type: files; Name: "{app}\taskwise.exe"
Type: dirifempty; Name: "{app}"

[Code]
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  StartupApprovedKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';
  { The notifications' id (appUserModelId in desktop_notifier.dart). }
  NotificationId = 'Taskwise.Taskwise.Desktop';

var
  DeleteTasks: Boolean;

function GetCurrentProcessId: DWORD;
  external 'GetCurrentProcessId@kernel32.dll stdcall';
function ProcessIdToSessionId(ProcessId: DWORD; var SessionId: DWORD): BOOL;
  external 'ProcessIdToSessionId@kernel32.dll stdcall';

{ How many Taskwise this person has running (not other people's on the same
  PC). With Stop, ends them. 0 if Windows doesn't say. }
function RunningTaskwise(Stop: Boolean): Integer;
var
  Session: DWORD;
  Locator, Service, Processes, Process: Variant;
  I: Integer;
begin
  Result := 0;
  try
    if not ProcessIdToSessionId(GetCurrentProcessId, Session) then Exit;
    Locator := CreateOleObject('WbemScripting.SWbemLocator');
    Service := Locator.ConnectServer('', 'root\CIMV2');
    Processes := Service.ExecQuery(
      'SELECT * FROM Win32_Process WHERE Name = ''taskwise.exe'' AND SessionId = ' + IntToStr(Session));
    Result := Processes.Count;
    if Stop then
      for I := 0 to Result - 1 do
      begin
        Process := Processes.ItemIndex(I);
        Process.Terminate(0);
      end;
  except
    Log('Could not look for a running Taskwise: ' + GetExceptionMessage);
  end;
end;

{ Ends Taskwise. False if it still runs after 10 s. What it saved is safe:
  every change is written to the database at once. }
function CloseTaskwise: Boolean;
var
  Tries: Integer;
begin
  Result := RunningTaskwise(True) = 0;
  Tries := 0;
  while not Result and (Tries < 20) do
  begin
    Sleep(500);
    Tries := Tries + 1;
    Result := RunningTaskwise(False) = 0;
  end;
end;

function InitializeSetup: Boolean;
var
  Installed, This: Int64;
  Major, Minor, Patch, Build: Word;
begin
  Result := True;
  if GetPackedVersion(ExpandConstant('{localappdata}\Programs\Taskwise\taskwise.exe'), Installed)
    and StrToVersion('{#FullVersion}', This)
    and (ComparePackedVersion(Installed, This) > 0) then
  begin
    { An older Taskwise may not open what a newer one saved. }
    UnpackVersionComponents(Installed, Major, Minor, Patch, Build);
    SuppressibleMsgBox(
      FmtMessage(CustomMessage('NewerInstalled'), [Format('%d.%d.%d', [Major, Minor, Patch]), '{#AppVersion}']),
      mbError, MB_OK, IDOK);
    Result := False;
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpSelectTasks) and not WizardSilent and (RunningTaskwise(False) > 0) then
    Result := MsgBox(CustomMessage('CloseRunning'), mbInformation, MB_OKCANCEL) = IDOK;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not CloseTaskwise then
    Result := CustomMessage('StillRunning');
end;

{ What Taskwise itself put in the registry: "Start on login" (only if it
  starts this copy) and its notifications. }
procedure RemoveRegistryEntries;
var
  Command: String;
begin
  if RegQueryStringValue(HKCU, RunKey, 'Taskwise', Command)
    and (Pos(Lowercase(ExpandConstant('{app}\')), Lowercase(Command)) > 0) then
  begin
    RegDeleteValue(HKCU, RunKey, 'Taskwise');
    RegDeleteValue(HKCU, StartupApprovedKey, 'Taskwise');
  end;
  RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Classes\AppUserModelId\' + NotificationId);
  RegDeleteKeyIncludingSubkeys(HKCU,
    'Software\Microsoft\Windows\CurrentVersion\PushNotifications\Backup\' + NotificationId);
end;

procedure DeleteTaskData;
var
  Code: Integer;
begin
  DelTree(ExpandConstant('{userappdata}\io.github.krkr8\Taskwise'), True, True, True);
  RemoveDir(ExpandConstant('{userappdata}\io.github.krkr8'));
  { The key of the saved sign-in, which was in that folder
    (flutter_secure_storage_windows). }
  Exec(ExpandConstant('{sys}\cmdkey.exe'),
    '/delete:key_taskwise_VGhpcyBpcyB0aGUgcHJlZml4IGZv_', '', SW_HIDE, ewWaitUntilTerminated, Code);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    { A silent uninstall always keeps the tasks. }
    if not UninstallSilent then
      DeleteTasks := MsgBox(CustomMessage('DeleteTasks'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
    if not CloseTaskwise then
    begin
      SuppressibleMsgBox(CustomMessage('StillRunning'), mbError, MB_OK, IDOK);
      Abort;
    end;
  end
  else if CurUninstallStep = usPostUninstall then
  begin
    RemoveRegistryEntries;
    if DeleteTasks then DeleteTaskData;
  end;
end;
