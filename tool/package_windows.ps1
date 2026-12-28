# Packages the built Windows app (app/build/windows/x64/runner/Release) into
#   dist/taskwise-<version>-windows-x64.zip        the portable folder, and
#   dist/taskwise-<version>-windows-x64-setup.exe  the setup program.
# Run it after `flutter build windows --release`. It needs Inno Setup 6.5 or
# newer (GitHub's Windows runners have it). Used by release.yml and ci.yml.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$release = Join-Path $root 'app/build/windows/x64/runner/Release'
$dist = Join-Path $root 'dist'
$match = Select-String -Path (Join-Path $root 'app/pubspec.yaml') -Pattern '^version: *([^+\s]+)'
$version = $match.Matches[0].Groups[1].Value

# Bundle the VC++ runtime so the app runs on PCs without it installed.
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  Copy-Item "$env:WINDIR/System32/$dll" $release
}

New-Item -ItemType Directory -Force $dist | Out-Null
$stage = Join-Path $dist 'Taskwise'
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
Copy-Item -Recurse $release $stage

$name = "taskwise-$version-windows-x64"
Compress-Archive -Force -Path $stage -DestinationPath (Join-Path $dist "$name.zip")

$iscc = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6/ISCC.exe'
if (-not (Test-Path $iscc)) { throw "Inno Setup 6 not found ($iscc)" }
& $iscc /Qp "/DSourceDir=$stage" "/O$dist" (Join-Path $root 'app/windows/installer/taskwise.iss')
if ($LASTEXITCODE) { throw "Inno Setup failed with exit code $LASTEXITCODE" }
$setup = Join-Path $dist "$name-setup.exe"
if (-not (Test-Path $setup)) { throw "Inno Setup did not make $setup (is taskwise.exe version $version?)" }
Get-ChildItem $dist -File | Format-Table Name, Length
