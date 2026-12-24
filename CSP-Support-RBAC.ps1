<#
.SYNOPSIS
  Interactive CSP support ForeignGroup RBAC assignment.
.DESCRIPTION
  Signs in, discovers accessible tenants, lets the operator select a customer tenant,
  enumerates enabled subscriptions in that tenant, and selects all or some.
  Adds Reader and Support Request Contributor to the specified foreign support group.
  Requires authorized role-assignment access.
.EXAMPLE
  ./CSP-Support-RBAC.ps1 -DryRun
.EXAMPLE
  ./CSP-Support-RBAC.ps1 -ForeignGroupId 'be91da48-b70b-4c1c-a8d5-4c4f3378db36'
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
 [switch]$DryRun,
 [string]$ForeignGroupId = 'be91da48-b70b-4c1c-a8d5-4c4f3378db36',
 [string]$ReportPath
)
$ErrorActionPreference='Stop'
$RoleNames=@('Reader','Support Request Contributor')
function Select-Items([object[]]$Items,[string]$Title,[scriptblock]$Label) {
 if ($Items.Count -eq 0) { throw "No $Title available." }
 Write-Host "`n$Title" -ForegroundColor Cyan
 for($i=0;$i -lt $Items.Count;$i++){ Write-Host (' {0,3}. {1}' -f ($i+1), (& $Label $Items[$i])) }
 while($true){
  $value=(Read-Host 'Choose A for all, comma-separated numbers (1,3), or Q to quit').Trim()
  if($value -match '^(?i:q|quit)$'){ return @() }
  if($value -match '^(?i:a|all)$'){ return @($Items) }
  if($value -notmatch '^\d+(\s*,\s*\d+)*$'){ Write-Warning 'Invalid selection.';continue }
  $nums=@($value -split ',' | ForEach-Object { [int]$_.Trim() } | Select-Object -Unique)
  if(@($nums | Where-Object { $_ -lt 1 -or $_ -gt $Items.Count }).Count){Write-Warning 'Number out of range.';continue}
  return @($nums | ForEach-Object { $Items[$_-1] })
 }
}
$guid=[guid]::Empty
if(-not [guid]::TryParse($ForeignGroupId,[ref]$guid) -or $guid -eq [guid]::Empty){throw 'Invalid ForeignGroupId.'}
foreach($mod in @('Az.Accounts','Az.Resources')){
 if(-not (Get-Module -ListAvailable $mod)){throw "Missing $mod. Install Az PowerShell modules."}
 Import-Module $mod -ErrorAction Stop
}
Write-Host 'Sign in with an identity authorized for the intended customer subscriptions.' -ForegroundColor Cyan
Connect-AzAccount -ErrorAction Stop | Out-Null
# Tenant discovery does not assume a customer tenant GUID or a hardcoded customer name.
$tenants=@(Get-AzTenant -ErrorAction Stop | Sort-Object Id)
$chosenTenants=@(Select-Items $tenants 'Accessible tenants (select ONE customer tenant)' {param($t) "$($t.Name) [$($t.Id)]"})
if($chosenTenants.Count -eq 0){Write-Host 'Cancelled.';return}
if($chosenTenants.Count -ne 1){throw 'Select exactly one customer tenant. Rerun and choose its number.'}
$tenantId=$chosenTenants[0].Id.ToString()
Write-Host "Selected tenant: $tenantId"
# Reauthenticate against selected tenant if necessary. This does not create access.
Connect-AzAccount -Tenant $tenantId -ErrorAction Stop | Out-Null
$subs=@(Get-AzSubscription -TenantId $tenantId -ErrorAction Stop |
 Where-Object { $_.State -eq 'Enabled' -and $_.TenantId.ToString() -eq $tenantId } | Sort-Object Name,Id)
if($subs.Count -eq 0){throw 'No enabled subscriptions available to this identity in the selected tenant.'}
$selected=@(Select-Items $subs 'Enabled subscriptions' {param($s) "$($s.Name) [$($s.Id)]"})
if($selected.Count -eq 0){Write-Host 'Cancelled.';return}
Write-Host "`nTenant: $tenantId`nForeign group: $ForeignGroupId`nRoles: $($RoleNames -join ', ')`nSelected subscriptions:"
$selected | ForEach-Object {Write-Host "  $($_.Name) [$($_.Id)]"}
Write-Warning 'Verify this is the intended customer.'
if((Read-Host 'Type APPLY to confirm this tenant, foreign group and selection') -cne 'APPLY'){
 Write-Host 'Cancelled. No changes made.';return
}
$results=[System.Collections.Generic.List[object]]::new()
foreach($sub in $selected){
 $scope="/subscriptions/$($sub.Id)"
 foreach($RoleName in $RoleNames){
  $status='FAILED';$detail=''
  try{
   Set-AzContext -TenantId $tenantId -SubscriptionId $sub.Id -ErrorAction Stop | Out-Null
   $existing=@(Get-AzRoleAssignment -Scope $scope -ErrorAction Stop | Where-Object {
    $_.Scope -eq $scope -and $_.ObjectId -eq $ForeignGroupId -and $_.RoleDefinitionName -eq $RoleName
   })
   if($existing.Count){$status='EXISTS';$detail='Assignment already exists.'}
   elseif($DryRun -or $WhatIfPreference){$status='DRY RUN';$detail="Would create $RoleName role assignment."}
   elseif($PSCmdlet.ShouldProcess("$scope / $ForeignGroupId", "Assign $RoleName")){
    New-AzRoleAssignment -ObjectId $ForeignGroupId -ObjectType 'ForeignGroup' `
     -RoleDefinitionName $RoleName -Scope $scope -ErrorAction Stop | Out-Null
    $status='CREATED';$detail='Submitted; validate effective delegated access.'
   }else{$status='SKIPPED';$detail='Confirmation declined.'}
  }catch{
   $detail=$_.Exception.Message
   if($detail -match 'RoleAssignmentExists'){$status='EXISTS';$detail='Azure reports existing assignment.'}
  }
  $results.Add([pscustomobject]@{TimestampUtc=[datetime]::UtcNow.ToString('o');TenantId=$tenantId;
   Subscription=$sub.Name;SubscriptionId=$sub.Id;PrincipalId=$ForeignGroupId;
   PrincipalType='ForeignGroup';Role=$RoleName;Status=$status;Detail=$detail})
  Write-Host "[$status] $($sub.Name) / ${RoleName}: $detail"
 }
}
if(-not $ReportPath){$ReportPath=Join-Path (Get-Location).Path ("CSP-Support-RBAC-{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))}
$results | Export-Csv -Path $ReportPath -NoTypeInformation -Encoding utf8
Write-Host "Report: $ReportPath"
Write-Host 'Validate subscription support ticket creation through Partner Center and confirm support entitlement separately.'
