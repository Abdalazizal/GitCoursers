param([string]$ProjectRoot=(Split-Path -Parent $PSScriptRoot), [switch]$BuildApk, [switch]$RunDevice, [string]$DeviceId='')
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $ProjectRoot).Path
if (!(Test-Path -LiteralPath (Join-Path $root 'pubspec.yaml'))) { throw 'ProjectRoot must contain pubspec.yaml' }
$flutter=(Get-Command flutter -ErrorAction Stop).Source
$logDir=Join-Path $root ('delivery\verification_v6202_'+(Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$results=[System.Collections.Generic.List[object]]::new()
function Invoke-Step([string]$Name,[string[]]$Arguments) {
    Write-Host "=== $Name ===" -ForegroundColor Cyan
    $log=Join-Path $logDir ($Name+'.log')
    & $flutter @Arguments 2>&1 | Tee-Object -FilePath $log
    $exitCode=$LASTEXITCODE
    $results.Add([pscustomobject]@{step=$Name;exitCode=$exitCode;log=$log})
    $results | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 -LiteralPath (Join-Path $logDir 'results.json')
    if ($exitCode -ne 0) { throw "$Name failed (exit $exitCode); review $log" }
}
Push-Location $root
try {
    Invoke-Step 'flutter_version' @('--version')
    Invoke-Step 'flutter_doctor' @('doctor','-v')
    Invoke-Step 'flutter_pub_get' @('pub','get')
    Invoke-Step 'flutter_analyze' @('analyze','--no-pub')
    Invoke-Step 'flutter_session_fence' @('test','--no-pub','test/v6179_session_fence_test.dart')
    Invoke-Step 'flutter_knowledge_sync' @('test','--no-pub','test/v6181_knowledge_preferences_sync_test.dart','test/v6181_knowledge_shared_revision_test.dart')
    Invoke-Step 'flutter_knowledge_resolution' @('test','--no-pub','test/v6182_knowledge_preferences_resolution_test.dart','test/v6182_knowledge_local_preferences_batch_test.dart')
    Invoke-Step 'flutter_v6183' @('test','--no-pub','test/v6183_workspace_restore_plan_test.dart','test/v6183_portable_policy_cipher_test.dart','test/v6183_cloud_backup_contract_test.dart','test/v6183_institution_theme_test.dart')
    Invoke-Step 'flutter_v6184' @('test','--no-pub','test/v6184_batch_recovery_journal_test.dart','test/v6184_workspace_backup_cipher_test.dart','test/v6184_workspace_field_merge_test.dart')
    Invoke-Step 'flutter_v6185' @('test','--no-pub','test/v6185_safe_csv_test.dart','test/v6185_knowledge_share_page_test.dart')
    Invoke-Step 'flutter_v6186' @('test','--no-pub','test/v6186_document_tools_test.dart','test/v6186_document_resolution_test.dart')
    Invoke-Step 'flutter_v6187' @('test','--no-pub','test/v6187_document_line_difference_test.dart','test/v6187_institution_issue_filter_test.dart')
    Invoke-Step 'flutter_v6188' @('test','--no-pub','test/v6188_recovery_inventory_entry_test.dart','test/v6188_recovery_inventory_report_test.dart','test/v6188_recovery_inventory_filter_test.dart','test/v6188_academy_snow_theme_test.dart','test/v6188_document_conflict_index_test.dart','test/v6188_recovery_inventory_coverage_test.dart','test/v6188_recovery_inventory_widgets_test.dart')
    Invoke-Step 'flutter_v6189' @('test','--no-pub','test/v6189_document_replace_test.dart','test/v6189_academy_snow_scope_test.dart','test/v6189_document_tools_dialog_test.dart','test/v6189_home_account_guard_test.dart')
    Invoke-Step 'flutter_v6190' @('test','--no-pub','test/v6190_institution_visual_options_test.dart','test/v6190_backup_grant_registry_test.dart','test/v6190_recovery_inventory_scenario_test.dart')
    Invoke-Step 'flutter_v6191' @('test','--no-pub','test/v6191_visual_profile_test.dart','test/v6191_template_layout_test.dart','test/v6191_sync_attempt_fence_test.dart','test/v6191_visual_local_transaction_test.dart','test/v6191_replica_report_test.dart','test/v6191_snow_tokens_test.dart')
    Invoke-Step 'flutter_v6192' @('test','--no-pub','test/v6192_visual_merge_test.dart','test/v6192_template_control_test.dart','test/v6192_recovery_cycle_report_test.dart','test/v6192_cycle_timeline_test.dart','test/v6192_snow_components_test.dart','test/v6192_visual_merge_dialog_test.dart')
    Invoke-Step 'flutter_v6193' @('test','--no-pub','test/v6193_recovery_bundle_report_test.dart','test/v6193_template_bulk_fields_test.dart')
    Invoke-Step 'flutter_v6194' @('test','--no-pub','test/v6194_template_pack_test.dart','test/v6194_template_sections_test.dart','test/v6194_bounded_json_test.dart','test/v6194_sync_session_lease_test.dart','test/v6194_bundle_cycle_report_test.dart','test/v6194_bundle_audit_report_test.dart')
    Invoke-Step 'flutter_v6195' @('test','--no-pub','test/v6195_document_preview_widget_test.dart','test/v6195_document_sections_test.dart','test/v6195_share_resolution_plan_test.dart','test/v6195_surface_metrics_test.dart','test/v6195_sync_run_monitor_test.dart','test/v6195_template_field_rules_test.dart','test/v6195_template_fill_widget_test.dart')
    Invoke-Step 'flutter_v6196' @('test','--no-pub','test/v6196_private_share_draft_test.dart','test/v6196_template_conditions_test.dart','test/v6196_sync_event_codec_test.dart','test/v6196_sync_history_storage_test.dart','test/v6196_private_draft_page_test.dart')
    Invoke-Step 'flutter_v6197' @('test','--no-pub','test/v6197_compound_conditions_test.dart','test/v6197_editor_design_test.dart','test/v6197_pending_operations_test.dart','test/v6197_preview_index_test.dart','test/v6197_private_checkpoint_test.dart','test/v6197_resolution_selection_test.dart','test/v6197_bundle_reconciliation_test.dart')
    Invoke-Step 'flutter_v6198' @('test','--no-pub','test/v6198_bounded_file_test.dart','test/v6198_share_receipt_presence_test.dart','test/v6198_visual_portable_test.dart','test/v6198_bundle_plan_test.dart')
    Invoke-Step 'flutter_v6199' @('test','--no-pub','test/v6199_document_table_test.dart','test/v6199_template_visibility_test.dart','test/v6199_bundle_stage_test.dart','test/v6199_presence_devices_test.dart')
    Invoke-Step 'flutter_v6200' @('test','--no-pub','test/v6200_bundle_rehearsal_report_test.dart','test/v6200_inventory_budget_test.dart','test/v6200_local_share_draft_test.dart','test/v6200_local_vault_storage_test.dart','test/v6200_template_dependencies_test.dart')
    Invoke-Step 'flutter_v6201' @('test','--no-pub','test/v6201_document_table_batch_test.dart','test/v6201_policy_archive_report_test.dart','test/v6201_policy_restore_delegation_test.dart','test/v6201_revision_poll_policy_test.dart','test/v6201_share_restore_preview_test.dart')
    Invoke-Step 'flutter_v6202' @('test','--no-pub','test/v6202_document_replacement_test.dart','test/v6202_enterprise_cycle_report_test.dart','test/v6202_local_flush_policy_test.dart','test/v6202_policy_restore_registry_test.dart','test/v6202_table_analysis_test.dart')
    Invoke-Step 'flutter_test' @('test','--no-pub')
    if ($BuildApk) { Invoke-Step 'apk_debug' @('build','apk','--debug','--no-pub') }
    if ($RunDevice) {
        if ([string]::IsNullOrWhiteSpace($DeviceId)) { throw 'RunDevice requires explicit -DeviceId (see flutter devices)' }
        Invoke-Step 'flutter_devices' @('devices')
        Invoke-Step 'flutter_run' @('run','--no-pub','-d',$DeviceId)
    }
    Write-Host "Verification logs: $logDir" -ForegroundColor Green
    Write-Host 'A successful build alone is not a visual or Firebase production acceptance test.'
} finally { Pop-Location }
