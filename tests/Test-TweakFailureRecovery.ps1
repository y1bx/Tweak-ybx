param([string]$AppScript = (Join-Path (Split-Path $PSScriptRoot -Parent) 'PC-Tweak-Assistant.ps1'))

$ErrorActionPreference='Stop'
$tokens=$null;$parseErrors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath $AppScript).Path,[ref]$tokens,[ref]$parseErrors)
if($parseErrors.Count){throw ('Application syntax error: '+$parseErrors[0].Message)}

function Get-TestFunction([string]$Name) {
  $found=@($ast.FindAll({param($node)$node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $Name},$true))
  if($found.Count -ne 1){throw ('Expected one function named '+$Name)}
  return $found[0].Extent.Text
}
foreach($name in @('Get-RegistrySnapshot','Get-RegistryValueState','Test-RegistryValueEqual','Test-RegistryEntryMatches','Test-ObjectHasProperty','Set-RegistryValue','Remove-RegistryValue','Restore-RegistrySnapshot','Complete-ApplyTweaks')) { . ([scriptblock]::Create((Get-TestFunction $name))) }

# Replace the registry provider with an in-memory map. No Windows registry values are read or changed.
$script:FakeRegistry=@{}
$script:FakeSetCalls=[System.Collections.ArrayList]::new()
function Get-RegistryValueState([string]$Path,[string]$Name) {
  $id=('{0}|{1}' -f $Path,$Name)
  if($script:FakeRegistry.ContainsKey($id)){return $script:FakeRegistry[$id]}
  return @{Exists=$false;Value=$null;Kind=$null}
}
function Set-RegistryValue([string]$Path,[string]$Name,$Value,[string]$Kind) {
  [void]$script:FakeSetCalls.Add(('{0}|{1}' -f $Path,$Name))
  if($Path -eq 'HKLM:\Locked'){throw [System.UnauthorizedAccessException]::new('Simulated protected registry path.')}
  $script:FakeRegistry[('{0}|{1}' -f $Path,$Name)]=@{Exists=$true;Value=$Value;Kind=$Kind}
}
function Remove-RegistryValue([string]$Path,[string]$Name) {
  [void]$script:FakeRegistry.Remove(('{0}|{1}' -f $Path,$Name))
}
function Save-Backup {}
function Save-GamingSetupBackup {}
function Get-CurrentPowerScheme { return $null }
function Set-Status([string]$Message) {$script:TestStatus=$Message}
function Add-ChangeHistory([string]$Name,[string]$Result,[bool]$RestartRequired,[string]$Details) {$script:TestHistory=@{Name=$Name;Result=$Result;RestartRequired=$RestartRequired;Details=$Details}}
function Show-Notice([string]$Message,[string]$Title='Tweak ybx',[string]$Icon='Information') {$script:TestNotice=@{Message=$Message;Title=$Title;Icon=$Icon}}

$script:RegistryTweaks=@{
  Allowed=@(@{Path='HKCU:\Safe';Name='Good';Value=1;Kind='DWord'})
  Blocked=@(
    @{Path='HKCU:\Safe';Name='Partial';Value=1;Kind='DWord'}
    @{Path='HKLM:\Locked';Name='Protected';Value=1;Kind='DWord'}
  )
}
$script:FakeRegistry['HKCU:\Safe|Good']=@{Exists=$true;Value=0;Kind='DWord'}
$script:FakeRegistry['HKCU:\Safe|Partial']=@{Exists=$true;Value=0;Kind='DWord'}
$script:FakeRegistry['HKLM:\Locked|Protected']=@{Exists=$true;Value=0;Kind='DWord'}
$script:Items=@(
  [pscustomobject]@{Key='Allowed';Name='Allowed setting'}
  [pscustomobject]@{Key='Blocked';Name='Protected setting'}
)
$script:GamingSetupKeys=@()
$script:SafetyFuseSnapshot=$null
$script:SafetyFuseTimer=$null
$script:SafetyFuseFile=Join-Path $env:TEMP ('Tweak-ybx-test-pending-'+[guid]::NewGuid().ToString('N')+'.json')
$ApplyOnStart=$false

Complete-ApplyTweaks @('Allowed','Blocked')
if($script:FakeRegistry['HKCU:\Safe|Good'].Value -ne 1){throw 'A permitted tweak did not apply.'}
if($script:FakeRegistry['HKCU:\Safe|Partial'].Value -ne 0){throw 'A partially applied protected tweak was not rolled back.'}
if($script:FakeRegistry['HKLM:\Locked|Protected'].Value -ne 0){throw 'The protected value changed even though its write was denied.'}
if($script:TestHistory.Result -ne 'Partial' -or $script:TestNotice.Title -ne 'Some tweaks were skipped'){throw 'The UI did not report the partial application clearly.'}
if($script:TestNotice.Message -notmatch 'Applied 1 tweak\(s\)' -or $script:TestNotice.Message -notmatch 'Protected setting' -or $script:TestNotice.Message -match 'Rollback also reported'){throw ('Unexpected partial-result message: '+$script:TestNotice.Message)}
if(@($script:FakeSetCalls | Where-Object {$_ -eq 'HKLM:\Locked|Protected'}).Count -ne 1){throw 'The denied write was not isolated to the selected protected value.'}
Write-Output 'PASS: a denied tweak does not abort other tweaks; partial writes roll back; unchanged protected values do not cause a rollback error.'

# The timed undo file should include only changes that survived, not the rejected key.
$script:SafetyFuseTimer=[pscustomobject]@{Started=$false}
$script:SafetyFuseTimer | Add-Member -MemberType ScriptMethod -Name Start -Value {$this.Started=$true}
$script:SafetyFuseTimer | Add-Member -MemberType ScriptMethod -Name Stop -Value {$this.Started=$false}
$script:SafetyFusePanel=[pscustomobject]@{Visible=$false}
$script:SafetyFuseStateLabel=[pscustomobject]@{Text=''}
$script:SafetyFuseCountdownLabel=[pscustomobject]@{Text=''}
$script:SafetyFuseKeepButton=[pscustomobject]@{Enabled=$false}
$script:SafetyFuseUndoButton=[pscustomobject]@{Enabled=$false}
$script:SafetyFuseSeconds=0
$script:StateDir=Join-Path $env:TEMP ('Tweak-ybx-test-state-'+[guid]::NewGuid().ToString('N'))
$ApplyOnStart=$false
$script:FakeRegistry['HKCU:\Safe|Good']=@{Exists=$true;Value=0;Kind='DWord'}
Complete-ApplyTweaks @('Allowed','Blocked')
if(-not $script:SafetyFuseTimer.Started -or -not $script:SafetyFuseSnapshot){throw ('A successful tweak was not protected by the timed undo fuse. Started={0}; Snapshot={1}; Status={2}' -f $script:SafetyFuseTimer.Started,[bool]$script:SafetyFuseSnapshot,$script:TestStatus)}
$pending=Get-Content -LiteralPath $script:SafetyFuseFile -Raw | ConvertFrom-Json
if(@($pending.Keys).Count -ne 1 -or @($pending.Keys)[0] -ne 'Allowed' -or @($pending.Snapshot.Registry).Count -ne 1){throw 'The pending undo file included a rejected tweak or omitted the successful tweak.'}
Remove-Item -LiteralPath $script:SafetyFuseFile -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $script:StateDir -Force -ErrorAction SilentlyContinue
Write-Output 'PASS: the timed safety fuse records only the changes that survived a partial batch.'

# Restoring an unchanged protected value must skip the write, while changed accessible values restore normally.
$script:FakeSetCalls.Clear()
$snapshot=@{Registry=@(
  @{Path='HKCU:\Safe';Name='Good';Exists=$true;Value=0;Kind='DWord';Captured=$true}
  @{Path='HKLM:\Locked';Name='Protected';Exists=$true;Value=0;Kind='DWord';Captured=$true}
);PowerScheme=$null}
Restore-RegistrySnapshot $snapshot
if($script:FakeRegistry['HKCU:\Safe|Good'].Value -ne 0){throw 'Changed accessible registry data was not restored.'}
if(@($script:FakeSetCalls | Where-Object {$_ -eq 'HKLM:\Locked|Protected'}).Count){throw 'Restore attempted to rewrite an already-correct protected value.'}
Write-Output 'PASS: snapshot restore is idempotent and skips values already at their saved state.'

# A restore error on one item must not prevent attempts for later entries.
$script:FakeRegistry['HKCU:\Safe|Good']=@{Exists=$true;Value=8;Kind='DWord'}
$script:FakeRegistry['HKCU:\Safe|Later']=@{Exists=$true;Value=8;Kind='DWord'}
$script:FakeRegistry['HKLM:\Locked|Protected']=@{Exists=$true;Value=9;Kind='DWord'}
$restoreProbe=@{Registry=@(
  @{Path='HKLM:\Locked';Name='Protected';Exists=$true;Value=0;Kind='DWord';Captured=$true}
  @{Path='HKCU:\Safe';Name='Later';Exists=$true;Value=0;Kind='DWord';Captured=$true}
);PowerScheme=$null}
$restoreFailed=$false
try{Restore-RegistrySnapshot $restoreProbe}catch{$restoreFailed=$_.Exception.Message -match 'Could not restore every saved value'}
if(-not $restoreFailed -or $script:FakeRegistry['HKCU:\Safe|Later'].Value -ne 0){throw 'Restore did not continue after one access-denied entry.'}
Write-Output 'PASS: restore reports access errors after attempting every saved value.'
