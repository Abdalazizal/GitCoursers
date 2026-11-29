$ErrorActionPreference = 'Continue'
$project = Split-Path -Parent $PSScriptRoot
Set-Location $project
Write-Host 'V4.09 Flutter validation — source of truth is the tool output'
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze 2>&1 | Tee-Object -FilePath 'analyze_v409.txt'
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed; see analyze_v409.txt' }
flutter test 2>&1 | Tee-Object -FilePath 'test_v409.txt'
if ($LASTEXITCODE -ne 0) { throw 'flutter test failed; see test_v409.txt' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
Write-Host 'Validation passed.'
