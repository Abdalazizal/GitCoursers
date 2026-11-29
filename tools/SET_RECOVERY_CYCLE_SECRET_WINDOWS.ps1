param([Parameter(Mandatory=$true)][string]$SecretPath)
$ErrorActionPreference='Stop'
# Windows DPAPI protects the archive password for this Windows user and machine.
# Run as the same limited user that will run the task. Never pass password in args.
if ($env:OS -ne 'Windows_NT') { throw 'Windows required' }
$full=[IO.Path]::GetFullPath($SecretPath)
if (!(Test-Path -LiteralPath (Split-Path -Parent $full) -PathType Container)) { throw 'Create a private directory first' }
if (Test-Path -LiteralPath $full) { throw 'Secret already exists; choose a new filename' }
$secure=Read-Host 'Archive password (12-128 characters)' -AsSecureString
try {
    if ($secure.Length -lt 12 -or $secure.Length -gt 128) { throw 'Invalid password length' }
    $blob=ConvertFrom-SecureString -SecureString $secure
    $file=[IO.File]::Open($full,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $bytes=[Text.Encoding]::UTF8.GetBytes($blob); $file.Write($bytes,0,$bytes.Length); $file.Flush($true) } finally { $file.Dispose() }
    Write-Host 'DPAPI secret saved. Keep its directory private; it is usable only by this Windows user on this machine.'
} finally { $secure.Dispose(); Remove-Variable blob -ErrorAction SilentlyContinue }
