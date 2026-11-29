$ErrorActionPreference='Stop'
# Syntax only: does not provision a secret, register a task, or run Firebase.
foreach($name in @('SET_RECOVERY_CYCLE_SECRET_WINDOWS.ps1','RUN_RECOVERY_CYCLE_WINDOWS.ps1','REGISTER_RECOVERY_CYCLE_WINDOWS.ps1','VERIFY_V6192_WINDOWS.ps1')) {
    $tokens=$null; $errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot $name),[ref]$tokens,[ref]$errors)
    if ($errors.Count -gt 0) { $errors | ForEach-Object { Write-Error $_.Message }; throw "$name syntax failed" }
    Write-Host "$name syntax passed"
}
