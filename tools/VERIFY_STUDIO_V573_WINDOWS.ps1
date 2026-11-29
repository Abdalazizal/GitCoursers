param(
  [switch]$BuildWeb,
  [switch]$BuildAndroid
)
$ErrorActionPreference = 'Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..'))
New-Item -ItemType Directory -Force -Path '.\verification_logs' | Out-Null
function Run-Step([string]$Name, [string[]]$Args, [string]$LogName) {
  Write-Host "== $Name ==" -ForegroundColor Cyan
  & flutter @Args 2>&1 | Tee-Object -FilePath (Join-Path '.\verification_logs' $LogName)
  if ($LASTEXITCODE -ne 0) { throw "$Name failed with exit code $LASTEXITCODE; see $LogName" }
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter SDK not found in PATH. Set up Flutter SDK and restart PowerShell.'
}
Run-Step 'Dependencies' @('pub','get') 'V573_pub_get_windows.log'
Run-Step 'Static analyzer' @('analyze','--no-pub') 'V573_flutter_analyze_windows.log'
Run-Step 'Studio regression suite' @('test','test/v570_studio_device_order_requirements_test.dart','test/v571_studio_enterprise_batch_test.dart','test/v572_enterprise_studio_test.dart','test/v573_enterprise_studio_test.dart') 'V573_flutter_test_windows.log'
if ($BuildWeb) { Run-Step 'Web build' @('build','web') 'V573_flutter_build_web_windows.log' }
if ($BuildAndroid) { Run-Step 'APK build' @('build','apk','--debug') 'V573_flutter_build_apk_windows.log' }
Write-Host 'All requested commands passed on this machine. Inspect logs before release.' -ForegroundColor Green
