param([Parameter(Mandatory=$true)][string]$ConfigPath,[Parameter(Mandatory=$true)][string]$Approval,[Parameter(Mandatory=$true)][string]$SecretPath,[Parameter(Mandatory=$true)][string]$MediaSecretPath,[string]$At='02:00',[switch]$Install)
$ErrorActionPreference='Stop'
if ($env:OS -ne 'Windows_NT' -or $Approval -cnotmatch '^[a-f0-9]{64}$' -or $At -notmatch '^([01][0-9]|2[0-3]):[0-5][0-9]$') { throw 'Invalid task options' }
$root=Split-Path -Parent $PSScriptRoot
$runner=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot 'RUN_BUNDLE_CYCLE_WINDOWS.ps1')).Path
$cli=Join-Path $root 'backend\scripts\institution-recovery.cjs'
$config=(Resolve-Path -LiteralPath $ConfigPath).Path
$secret=(Resolve-Path -LiteralPath $SecretPath).Path
$mediaSecret=(Resolve-Path -LiteralPath $MediaSecretPath).Path
if ($secret -eq $mediaSecret) { throw 'Use distinct secret files' }
$node=(Get-Command node.exe -CommandType Application -ErrorAction Stop).Source
$ps=(Get-Command powershell.exe -CommandType Application -ErrorAction Stop).Source
foreach($v in @($runner,$config,$secret,$mediaSecret,$node)) { if ($v -match '["\r\n]' -or $v.EndsWith('\')) { throw 'Unsupported task path' } }
$raw=& $node $cli bundle-cycle-preview $config
if ($LASTEXITCODE -ne 0) { throw 'Invalid cycle configuration' }
$preview=($raw -join "`n") | ConvertFrom-Json
if ($preview.approval -cne $Approval) { throw 'Stale approval' }
$taskName='SHCA-BundleRecovery-'+$Approval.Substring(0,16)
$user=[Security.Principal.WindowsIdentity]::GetCurrent().Name
$arguments='-NoProfile -NonInteractive -File "'+$runner+'" -ConfigPath "'+$config+'" -Approval '+$Approval+' -SecretPath "'+$secret+'" -MediaSecretPath "'+$mediaSecret+'" -NodePath "'+$node+'"'
# Preview by default; do not register or execute anything without -Install.
if (!$Install) { [pscustomobject]@{Task=$taskName;User=$user;DailyAt=$At;Logon='Interactive';Institution=$preview.config.institutionId;Project=$preview.config.sourceProject;Installed=$false}; return }
if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) { throw 'Task already exists; review it in Task Scheduler' }
$action=New-ScheduledTaskAction -Execute $ps -Argument $arguments -WorkingDirectory $root
$trigger=New-ScheduledTaskTrigger -Daily -At ([DateTime]::Today.Add([TimeSpan]::ParseExact($At,'hh\:mm',[Globalization.CultureInfo]::InvariantCulture)))
$principal=New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 2) -StartWhenAvailable
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'SHCA verified academic and media bundle cycle; no deletion' -ErrorAction Stop | Out-Null
Write-Host "Registered $taskName for current user while logged in. Test manually and review reports. No execution performed."
