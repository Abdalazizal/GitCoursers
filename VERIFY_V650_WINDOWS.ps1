param([switch]$BuildFlutter)
$ErrorActionPreference = 'Stop'
$Project = Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Host 'Smart Horizons V6.50 — source verification' -ForegroundColor Cyan
Push-Location (Join-Path $Project 'backend')
try {
  npm ci
  if ($LASTEXITCODE -ne 0) { throw 'npm ci failed' }
  npm run check
  if ($LASTEXITCODE -ne 0) { throw 'Node check failed' }
  npm run postcheck
  if ($LASTEXITCODE -ne 0) { throw 'Node postcheck failed' }
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'Node test suite failed' }
} finally { Pop-Location }
if (Get-Command flutter -ErrorAction SilentlyContinue) {
  Push-Location $Project
  try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Flutter pub get failed' }
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw 'Flutter analyze failed' }
    flutter test
    if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed' }
    if ($BuildFlutter) {
      flutter build apk --release
      if ($LASTEXITCODE -ne 0) { throw 'Android build failed' }
      flutter build web --release
      if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
    }
  } finally { Pop-Location }
} else {
  Write-Warning 'Flutter SDK not found; Flutter analyzer, tests and builds NOT executed.'
}
Write-Host 'Local checks completed. Firebase Emulator/deployment must be verified separately.' -ForegroundColor Yellow
