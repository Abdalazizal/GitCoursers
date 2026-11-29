$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
function CheckFlutter([string[]]$Params) {
  & flutter @Params
  if ($LASTEXITCODE -ne 0) { throw "flutter $($Params -join ' ') failed: $LASTEXITCODE" }
}
CheckFlutter @('pub','get')
CheckFlutter @('analyze')
CheckFlutter @('test','test/v401_section_calendar_interactions_test.dart')
CheckFlutter @('test')
CheckFlutter @('build','web','--release')
Write-Host 'Flutter checks passed. Visual inspection on Chrome and Android is still required.'
