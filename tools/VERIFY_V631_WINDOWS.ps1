param(
  [string]$ProjectPath = '.',
  [switch]$BuildAndroid,
  [switch]$BuildWeb,
  [switch]$TestFirebaseRules
)
$ErrorActionPreference = 'Stop'
Push-Location $ProjectPath
try {
  Write-Host 'Smart Horizons Academy V6.31 verification'
  if (-not (Select-String -Path 'pubspec.yaml' -Pattern '^version: 6\.31\.0\+234$' -Quiet)) { throw 'Wrong source version' }
  Push-Location 'backend'
  try {
    npm test
    if ($LASTEXITCODE -ne 0) { throw 'Node tests failed' }
    npm run check
    if ($LASTEXITCODE -ne 0) { throw 'Node check failed' }
  } finally { Pop-Location }
  python tools/verify_flutter_imports.py .
  if ($LASTEXITCODE -ne 0) { throw 'Dart local import preflight failed' }
  if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter SDK is missing: Flutter tests not run' }
  flutter pub get
  if ($LASTEXITCODE -ne 0) { throw 'Flutter pub get failed' }
  flutter analyze
  if ($LASTEXITCODE -ne 0) { throw 'Flutter analyzer failed' }
  flutter test
  if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed' }
  if ($TestFirebaseRules) {
    if (-not (Get-Command firebase -ErrorAction SilentlyContinue)) { throw 'Firebase CLI is missing' }
    Push-Location 'backend'
    try { npm run test:rules; if ($LASTEXITCODE -ne 0) { throw 'Firebase emulator security rules tests failed' } }
    finally { Pop-Location }
  }
  if ($BuildAndroid) {
    flutter build apk --debug
    if ($LASTEXITCODE -ne 0) { throw 'Android build failed' }
  }
  if ($BuildWeb) {
    flutter build web
    if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
  }
  Write-Host 'Requested local checks finished. Deploy indexes only after emulator approval.'
} finally { Pop-Location }
