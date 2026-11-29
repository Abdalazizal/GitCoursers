# Quality gate for Windows: produces evidence, exits non-zero on any failure.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
New-Item -ItemType Directory -Force -Path 'verification_logs' | Out-Null
function Check($name, $call) {
  Write-Host "=== $name ==="
  & $call
  if ($LASTEXITCODE -ne 0) { throw "FAILED: $name (exit $LASTEXITCODE)" }
}
Check 'Node unit tests' { npm --prefix backend test }
Check 'Node syntax' { npm --prefix backend run check }
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter SDK not found' }
Check 'Dependencies' { flutter pub get }
Check 'Flutter analyzer' { flutter analyze }
Check 'Flutter unit/widget tests' { flutter test }
Check 'Build Web' { flutter build web --release }
Check 'Build Android' { flutter build apk --debug }
Write-Host 'Local gates passed. Firebase Emulator, real devices and deployment still require independent evidence.'
