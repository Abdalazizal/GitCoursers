param([Parameter(Mandatory=$true)][string]$Institution,[Parameter(Mandatory=$true)][string]$Archive,[Parameter(Mandatory=$true)][string]$Approval,[switch]$CheckOnly)
$ErrorActionPreference='Stop'
if($Institution -notmatch '^[A-Za-z0-9_-]{3,80}$' -or $Institution -match '^__.*__$'){throw 'Invalid institution'}
if($Approval -notmatch '^[a-f0-9]{64}$'){throw 'Invalid preview approval'}
if(!$env:SHCA_RECOVERY_PASSWORD){throw 'Set SHCA_RECOVERY_PASSWORD securely in this process first'}
$archivePath=(Resolve-Path -LiteralPath $Archive).Path
$root=Split-Path -Parent $PSScriptRoot
$old=@{};foreach($key in @('GCLOUD_PROJECT','GOOGLE_CLOUD_PROJECT','FIRESTORE_EMULATOR_HOST')){$old[$key]=[Environment]::GetEnvironmentVariable($key,'Process')}
try{
 $env:GCLOUD_PROJECT='demo-shca-rehearsal';$env:GOOGLE_CLOUD_PROJECT=$env:GCLOUD_PROJECT;$env:FIRESTORE_EMULATOR_HOST='127.0.0.1:8188'
 Push-Location $root
 try{
  if($CheckOnly){& npm --prefix backend run recovery -- rehearsal-check $Institution $archivePath $env:GCLOUD_PROJECT "REHEARSE:$($env:GCLOUD_PROJECT):$Institution"}
  else{& npm --prefix backend run recovery -- rehearse $Institution $archivePath $env:GCLOUD_PROJECT "REHEARSE:$($env:GCLOUD_PROJECT):$Institution" $Approval}
  if($LASTEXITCODE -ne 0){throw 'Rehearsal failed. Review local output.'}
 }finally{Pop-Location}
}finally{foreach($key in $old.Keys){[Environment]::SetEnvironmentVariable($key,$old[$key],'Process')}}
