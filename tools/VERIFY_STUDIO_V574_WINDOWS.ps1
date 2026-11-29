$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter SDK must be installed on PATH.' }
flutter --version
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
flutter analyze
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
flutter test
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
flutter build web --release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
flutter build apk --debug
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host 'All V5.74 checks passed.'
