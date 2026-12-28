# Tests the setup program on real Windows (ci.yml, job windows-build), after
# tool/package_windows.ps1:
#   1. setup over the released 2.0.1 zip, while it runs: replaced, tasks kept;
#   2. an update by the helper of windows_update.dart also reaches Windows'
#      list of installed apps;
#   3. an older setup over it: refused, nothing changed;
#   4. uninstall, while Taskwise runs: gone, tasks kept;
#   5. a fresh install with a desktop icon.
# It installs and removes Taskwise for the current user: never run it on a PC
# where Taskwise is in use. Needs `gh` (with GH_TOKEN) and `dart`.
$ErrorActionPreference = 'Stop'
if (-not $env:CI) { throw 'This removes the Taskwise installed here. It is meant for CI.' }
$root = Split-Path $PSScriptRoot
$dist = Join-Path $root 'dist'
$build = Join-Path $dist 'Taskwise'
$setup = (Get-Item (Join-Path $dist 'taskwise-*-windows-x64-setup.exe')).FullName
$zip = (Get-Item (Join-Path $dist 'taskwise-*-windows-x64.zip')).FullName
$version = (Split-Path $setup -Leaf) -replace '^taskwise-(.+)-windows-x64-setup\.exe$', '$1'

$programs = Join-Path $env:LOCALAPPDATA 'Programs'
$installed = Join-Path $programs 'Taskwise'
$exe = Join-Path $installed 'taskwise.exe'
$data = Join-Path $env:APPDATA 'io.github.krkr8\Taskwise'
$database = Join-Path $data 'taskwise.sqlite'
$startMenu = Join-Path ([Environment]::GetFolderPath('Programs')) 'Taskwise.lnk'
$desktop = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Taskwise.lnk'
$list = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{94DC726B-AD65-4140-912A-D2B19C5FC9ED}_is1'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
$notifications = 'HKCU:\Software\Classes\AppUserModelId\Taskwise.Taskwise.Desktop'
$work = Join-Path $env:RUNNER_TEMP 'installer-test'
New-Item -ItemType Directory -Force $work | Out-Null

$failed = 0
function Check([bool]$Ok, [string]$What) {
  if ($Ok) { Write-Host "  ok    $What" }
  else { Write-Host "::error::$What"; $script:failed++ }
}
function Running { @(Get-Process -Name taskwise -ErrorAction SilentlyContinue).Count }
function RunValue { (Get-ItemProperty $run -ErrorAction SilentlyContinue).Taskwise }
function StartTaskwise {
  Start-Process $exe
  $end = (Get-Date).AddSeconds(60)
  # The database and the notification entry show that it really started.
  while ((Get-Date) -lt $end -and -not ((Test-Path $database) -and (Test-Path $notifications))) { Start-Sleep 1 }
  Start-Sleep 5
  Check ((Running) -eq 1) 'Taskwise starts and keeps running'
}
function RunSetup([string]$File, [string]$Log, [string[]]$More = @()) {
  $arguments = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/LOG=`"$(Join-Path $work $Log)`"") + $More
  $p = Start-Process $File -ArgumentList $arguments -PassThru
  if (-not $p.WaitForExit(120000)) { $p.Kill(); throw "$File still ran after 2 minutes" }
  return $p.ExitCode
}
function CheckFiles([string]$What) {
  $files = @(Get-ChildItem $build -Recurse -File)
  $wrong = @($files | Where-Object {
      $other = Join-Path $installed $_.FullName.Substring($build.Length + 1)
      -not (Test-Path -LiteralPath $other) -or
      (Get-FileHash -LiteralPath $other).Hash -ne (Get-FileHash -LiteralPath $_.FullName).Hash
    })
  Check ($files.Count -gt 20 -and $wrong.Count -eq 0) "$What ($($files.Count) files, $($wrong.Count) wrong)"
}

try {
  Write-Host "== 1. Setup $version over the 2.0.1 zip, while it runs"
  gh release download v2.0.1 --repo $env:GITHUB_REPOSITORY -p '*windows-x64.zip' -D $work
  if ($LASTEXITCODE) { throw 'download of 2.0.1 failed' }
  Expand-Archive (Join-Path $work 'taskwise-2.0.1-windows-x64.zip') $programs
  $oldHash = (Get-FileHash $exe).Hash
  Check ($oldHash -ne (Get-FileHash (Join-Path $build 'taskwise.exe')).Hash) '2.0.1 is a different taskwise.exe'
  StartTaskwise
  Set-Content (Join-Path $data 'marker.txt') 'mine'
  Check ((RunSetup $setup 'over-zip.log') -eq 0) 'setup succeeds'
  Check ((Running) -eq 0) 'setup closed Taskwise'
  CheckFiles 'the program is the new one'
  Check (Test-Path $database) 'the database is still there'
  Check ((Get-Content (Join-Path $data 'marker.txt')) -eq 'mine') 'the data folder was left alone'
  Check (Test-Path $startMenu) 'there is a Start menu entry'
  Check (-not (Test-Path $desktop)) 'there is no desktop icon unless asked for'
  $entry = Get-ItemProperty $list -ErrorAction SilentlyContinue
  Check ($entry.DisplayName -eq 'Taskwise') "Windows lists it as '$($entry.DisplayName)'"
  Check ($entry.DisplayVersion -eq $version) "Windows lists version '$($entry.DisplayVersion)'"
  Check ("$($entry.InstallLocation)".TrimEnd('\') -eq $installed) "Windows lists the folder '$($entry.InstallLocation)'"
  StartTaskwise
  Stop-Process -Name taskwise -Force

  Write-Host '== 2. An update inside Taskwise'
  # The app's own helper script, written out by Dart outside the repo (inside
  # it, `dart run` would resolve the whole workspace).
  Copy-Item (Join-Path $root 'app/lib/update/windows_update.dart') $work
  Set-Content (Join-Path $work 'write.dart') @'
import 'dart:io';
import 'windows_update.dart';
void main(List<String> args) => File(args.single).writeAsStringSync(windowsUpdateScript);
'@
  $helper = Join-Path $work 'helper.ps1'
  Push-Location $work
  dart run write.dart $helper
  Pop-Location
  Set-ItemProperty $list DisplayVersion '0.0.1'
  Set-Content (Join-Path $installed 'dartjni.dll') 'an old file'
  $copy = Join-Path $work 'update.zip'
  $log = Join-Path $work 'helper.log'
  Copy-Item $zip $copy
  $gone = Start-Process cmd.exe '/c exit' -PassThru -WindowStyle Hidden
  $gone.WaitForExit()
  $modules = $env:PSModulePath
  $env:PSModulePath = $null # as windowsHelperEnvironment does
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File $helper -ProcessId $gone.Id -Zip $copy -Target $installed -Exe $exe -Log $log
  $env:PSModulePath = $modules
  Get-Content $log | ForEach-Object { Write-Host "  helper: $_" }
  Check (-not (Select-String -Path $log -Pattern 'FAILED' -Quiet)) 'no step failed'
  CheckFiles 'the update replaced the files'
  $now = (Get-ItemProperty $list).DisplayVersion
  Check ($now -eq $version) "Windows now lists version '$now'"
  Start-Sleep 5
  Check ((Running) -eq 1) 'the helper started Taskwise again'

  Write-Host '== 3. An older setup over a newer Taskwise'
  $iscc = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6/ISCC.exe'
  # (/F names the file: older-setup.exe.)
  & $iscc /Qp "/DSourceDir=$build" /DFullVersion=0.0.1.1 "/O$work" /Folder-setup (Join-Path $root 'app/windows/installer/taskwise.iss')
  if ($LASTEXITCODE) { throw 'could not build the older setup' }
  Check ((RunSetup (Join-Path $work 'older-setup.exe') 'older.log') -ne 0) 'it refuses'
  Check ((Running) -eq 1) 'Taskwise was not closed for it'
  CheckFiles 'nothing changed'

  Write-Host '== 4. Uninstall, while Taskwise runs'
  # What a later version might add.
  Set-Content (Join-Path $installed 'added_later.dll') 'x'
  Set-Content (Join-Path $installed 'data\added_later.txt') 'x'
  # What "Start on login" writes (launch_at_startup). Only now: Taskwise
  # clears it when it starts with that setting off.
  Set-ItemProperty $run Taskwise "$exe --hidden"
  if (-not (Test-Path $approved)) { New-Item -Force $approved | Out-Null }
  Set-ItemProperty $approved Taskwise ([byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) -Type Binary
  Check ($null -ne (RunValue)) '"Start on login" is set'
  Check ((RunSetup (Join-Path $installed 'unins000.exe') 'uninstall.log') -eq 0) 'uninstalling succeeds'
  # The uninstaller goes on as a copy of itself for a moment.
  $end = (Get-Date).AddSeconds(30)
  while ((Get-Date) -lt $end -and (Test-Path $installed)) { Start-Sleep 1 }
  Check ((Running) -eq 0) 'Taskwise was closed'
  Check (-not (Test-Path $installed)) 'the program folder is gone, with what updates added'
  Check (-not (Test-Path $startMenu)) 'the Start menu entry is gone'
  Check (-not (Test-Path $list)) "Taskwise is gone from Windows' list"
  Check ($null -eq (RunValue)) '"Start on login" is gone'
  Check ($null -eq (Get-ItemProperty $approved -ErrorAction SilentlyContinue).Taskwise) 'and its switch in Task Manager'
  Check (-not (Test-Path $notifications)) 'the notification entry is gone'
  Check (Test-Path $database) 'the tasks are still there'
  Check ((Get-Content (Join-Path $data 'marker.txt')) -eq 'mine') 'the data folder was left alone'

  Write-Host '== 5. A fresh install with a desktop icon'
  Check ((RunSetup $setup 'fresh.log' @('/TASKS=desktopicon', '/LANG=ar')) -eq 0) 'setup succeeds'
  CheckFiles 'every file is there'
  Check (Test-Path $startMenu) 'there is a Start menu entry'
  Check (Test-Path $desktop) 'there is a desktop icon'
  StartTaskwise
  # A file Taskwise doesn't know stays, and the folder with it.
  Set-Content (Join-Path $installed 'notes.txt') 'mine'
  Check ((RunSetup (Join-Path $installed 'unins000.exe') 'uninstall2.log') -eq 0) 'uninstalling succeeds'
  Start-Sleep 5
  Check (-not (Test-Path $desktop)) 'the desktop icon is gone'
  $left = @(Get-ChildItem $installed -Recurse -File | ForEach-Object Name)
  Check ("$left" -eq 'notes.txt') "someone's own file in the folder is kept (left: $left)"
} finally {
  if ($failed) {
    Get-ChildItem $work -Filter *.log | ForEach-Object {
      Write-Host "::group::$($_.Name)"; Get-Content $_ -Tail 60; Write-Host '::endgroup::'
    }
  }
}
if ($failed) { throw "$failed checks failed" }
Write-Host 'The setup program works'
