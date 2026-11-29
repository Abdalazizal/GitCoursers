param([Parameter(Mandatory=$true)][string]$ConfigPath,[Parameter(Mandatory=$true)][string]$Approval,[Parameter(Mandatory=$true)][string]$SecretPath,[Parameter(Mandatory=$true)][string]$MediaSecretPath,[Parameter(Mandatory=$true)][string]$NodePath)
$ErrorActionPreference='Stop'
if ($env:OS -ne 'Windows_NT' -or $Approval -cnotmatch '^[a-f0-9]{64}$') { throw 'Invalid execution environment or approval' }
$root=(Split-Path -Parent $PSScriptRoot)
$cli=Join-Path $root 'backend\scripts\institution-recovery.cjs'
$config=(Resolve-Path -LiteralPath $ConfigPath).Path
$secret=(Resolve-Path -LiteralPath $SecretPath).Path
$mediaSecret=(Resolve-Path -LiteralPath $MediaSecretPath).Path
if ($secret -eq $mediaSecret) { throw 'Use distinct secret files' }
$node=(Resolve-Path -LiteralPath $NodePath).Path
# Recompute approved canonical paths before loading secret or credentials.
$previewText=& $node $cli bundle-cycle-preview $config
if ($LASTEXITCODE -ne 0) { throw 'Invalid cycle configuration' }
$preview=($previewText -join "`n") | ConvertFrom-Json
if ($preview.approval -cne $Approval) { throw 'Stale approval; review configuration again' }
$oldProject=$env:GOOGLE_CLOUD_PROJECT; $oldPassword=$env:SHCA_RECOVERY_PASSWORD; $oldMedia=$env:SHCA_MEDIA_BACKUP_PASSWORD
$secure=$null; $mediaSecure=$null; $ptr=[IntPtr]::Zero; $mediaPtr=[IntPtr]::Zero; $exitCode=1
try {
    $secure=ConvertTo-SecureString ([IO.File]::ReadAllText($secret))
    $ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    $env:SHCA_RECOVERY_PASSWORD=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    $mediaSecure=ConvertTo-SecureString ([IO.File]::ReadAllText($mediaSecret))
    $mediaPtr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($mediaSecure)
    $env:SHCA_MEDIA_BACKUP_PASSWORD=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($mediaPtr)
    $env:GOOGLE_CLOUD_PROJECT=$preview.config.sourceProject
    & $node $cli bundle-cycle-run $config $Approval --include-sensitive-academic-content
    $exitCode=$LASTEXITCODE
} finally {
    $env:GOOGLE_CLOUD_PROJECT=$oldProject; $env:SHCA_RECOVERY_PASSWORD=$oldPassword; $env:SHCA_MEDIA_BACKUP_PASSWORD=$oldMedia
    if ($ptr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
    if ($mediaPtr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($mediaPtr) }
    if ($null -ne $mediaSecure) { $mediaSecure.Dispose() }
    if ($null -ne $secure) { $secure.Dispose() }
}
exit $exitCode
