param([Parameter(Mandatory=$true)][string]$ConfigPath,[Parameter(Mandatory=$true)][string]$Approval,[Parameter(Mandatory=$true)][string]$SecretPath,[Parameter(Mandatory=$true)][string]$NodePath)
$ErrorActionPreference='Stop'
if ($env:OS -ne 'Windows_NT' -or $Approval -cnotmatch '^[a-f0-9]{64}$') { throw 'Invalid execution environment or approval' }
$root=(Split-Path -Parent $PSScriptRoot)
$cli=Join-Path $root 'backend\scripts\institution-recovery.cjs'
$config=(Resolve-Path -LiteralPath $ConfigPath).Path
$secret=(Resolve-Path -LiteralPath $SecretPath).Path
$node=(Resolve-Path -LiteralPath $NodePath).Path
# Recompute approved canonical paths before loading secret or credentials.
$previewText=& $node $cli cycle-preview $config
if ($LASTEXITCODE -ne 0) { throw 'Invalid cycle configuration' }
$preview=($previewText -join "`n") | ConvertFrom-Json
if ($preview.approval -cne $Approval) { throw 'Stale approval; review configuration again' }
$oldProject=$env:GOOGLE_CLOUD_PROJECT; $oldPassword=$env:SHCA_RECOVERY_PASSWORD
$secure=$null; $ptr=[IntPtr]::Zero; $exitCode=1
try {
    $secure=ConvertTo-SecureString ([IO.File]::ReadAllText($secret))
    $ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    $env:SHCA_RECOVERY_PASSWORD=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    $env:GOOGLE_CLOUD_PROJECT=$preview.config.sourceProject
    & $node $cli cycle-run $config $Approval --include-sensitive-academic-content
    $exitCode=$LASTEXITCODE
} finally {
    $env:GOOGLE_CLOUD_PROJECT=$oldProject; $env:SHCA_RECOVERY_PASSWORD=$oldPassword
    if ($ptr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
    if ($null -ne $secure) { $secure.Dispose() }
}
exit $exitCode
