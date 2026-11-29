param([switch]$BuildAndroid,[switch]$BuildWeb,[switch]$TestFirebaseRules)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
Push-Location $PSScriptRoot
try {
  if (!(Test-Path 'pubspec.yaml')) {throw 'Run this from the project root.'}
  if (!(Get-Command npm -ErrorAction SilentlyContinue)) {throw 'Node/npm required.'}
  Push-Location backend
  try {
    npm ci; if ($LASTEXITCODE -ne 0){throw 'npm ci failed'}
    npm run check; if ($LASTEXITCODE -ne 0){throw 'Node syntax checks failed'}
    npm run postcheck; if ($LASTEXITCODE -ne 0){throw 'Node postchecks failed'}
    npm test; if ($LASTEXITCODE -ne 0){throw 'Node tests failed'}
    npm run bench:attendance; if ($LASTEXITCODE -ne 0){throw 'Attendance CPU benchmark failed'}
    if ($TestFirebaseRules){
      npm run test:rules; if ($LASTEXITCODE -ne 0){throw 'Emulator rules tests failed'}
    }
  } finally {Pop-Location}
  if (!(Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Warning 'Flutter SDK not found; Flutter analyzer, tests and builds were NOT verified.'
  } else {
    flutter pub get; if ($LASTEXITCODE -ne 0){throw 'pub get failed'}
    flutter analyze; if ($LASTEXITCODE -ne 0){throw 'analyze failed'}
    flutter test; if ($LASTEXITCODE -ne 0){throw 'flutter test failed'}
    if ($BuildWeb){flutter build web; if ($LASTEXITCODE -ne 0){throw 'Web build failed'}}
    if ($BuildAndroid){flutter build apk; if ($LASTEXITCODE -ne 0){throw 'Android build failed'}}
  }
  Write-Host 'Selected checks passed. Firebase emulator, real devices and staging deployment remain separate gates.'
} finally {Pop-Location}
