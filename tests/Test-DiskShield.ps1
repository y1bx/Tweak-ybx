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
foreach($name in @('Save-DiskShieldState','Restore-DiskShieldTargets','Restore-PendingDiskShieldSession','Update-DiskShieldPressure','Stop-DiskShieldSession')) { . ([scriptblock]::Create((Get-TestFunction $name))) }

# Keep all state in a unique temp folder; native process APIs and Windows settings are mocked.
$script:StateDir=Join-Path $env:TEMP ('Tweak-ybx-disk-shield-test-'+[guid]::NewGuid().ToString('N'))
$script:DiskShieldStateFile=Join-Path $script:StateDir 'disk-shield-session.json'
$script:DiskShieldHighSamples=0;$script:DiskShieldLowSamples=0;$script:DiskShieldApplyCalls=0;$script:DiskShieldRestoreCalls=0;$script:DiskShieldSaveCalls=0
$script:DiskShieldStatusLabel=[pscustomobject]@{Text=''}
$script:DiskShieldMetricLabel=[pscustomobject]@{Text=''}
$script:DiskShieldTarget=@{ProcessId=1234;Name='ExampleApp';StartTicks=987654;Applied=$false;Applying=$false;LastError=''}
$script:DiskShieldSession=@{StartedAt='2026-11-30T00:00:00Z';Targets=@($script:DiskShieldTarget);ShieldApplied=$false;ApplyAttempted=$false}
function Set-Status([string]$Message) {$script:DiskShieldTestStatus=$Message}
function Apply-DiskShieldTargets {$script:DiskShieldApplyCalls++;$script:DiskShieldSession.Targets[0].Applied=$true;return [pscustomobject]@{Applied=1;Issues=@()}}
function Restore-DiskShieldTargets($Session) {$script:DiskShieldRestoreCalls++;$script:DiskShieldSession.Targets[0].Applied=$false;return @()}
function Show-Notice([string]$Message,[string]$Title,[string]$Icon) {$script:DiskShieldNotice=$Message}

$sampleHigh=[pscustomobject]@{Available=$true;PercentBusy=88.0;QueueLength=3.0;LatencyMs=8.0;Error=''}
Update-DiskShieldPressure $sampleHigh
Update-DiskShieldPressure $sampleHigh
if($script:DiskShieldApplyCalls -ne 0){throw 'Disk Shield applied before the required three sustained high samples.'}
Update-DiskShieldPressure $sampleHigh
if($script:DiskShieldApplyCalls -ne 1 -or -not $script:DiskShieldSession.ShieldApplied -or -not $script:DiskShieldTarget.Applied){throw 'Disk Shield did not apply the selected app after the third high sample.'}
if($script:DiskShieldMetricLabel.Text -notmatch '88%|88\.0%'){throw 'Disk activity metrics were not shown.'}
if($script:DiskShieldStatusLabel.Text -notmatch 'CPU, memory, and I/O priority'){throw 'The status message omitted the full effect of Windows background processing mode.'}
Write-Output 'PASS: the shield waits for three high disk samples and reports CPU, memory, and I/O effects.'

$sampleLow=[pscustomobject]@{Available=$true;PercentBusy=42.0;QueueLength=0.2;LatencyMs=1.0;Error=''}
for($i=0;$i -lt 3;$i++){Update-DiskShieldPressure $sampleLow}
if($script:DiskShieldRestoreCalls -ne 0){throw 'Disk Shield restored before the required four sustained low samples.'}
Update-DiskShieldPressure $sampleLow
if($script:DiskShieldRestoreCalls -ne 1 -or $script:DiskShieldSession.ShieldApplied -or $script:DiskShieldTarget.Applied){throw 'Disk Shield did not restore the selected app after the fourth low sample.'}
Write-Output 'PASS: the shield restores the selected app after four low disk samples.'

# Exercise the real JSON write path, then the real restore-record loop with only the process API mocked.
$script:DiskShieldSession=@{StartedAt='2026-11-30T00:00:00Z';Targets=@(@{ProcessId=1234;Name='ExampleApp';StartTicks=987654;Applied=$true;Applying=$false;LastError=''});ShieldApplied=$true;ApplyAttempted=$true}
Save-DiskShieldState
$saved=Get-Content -LiteralPath $script:DiskShieldStateFile -Raw | ConvertFrom-Json
if(-not $saved.Targets[0].Applied){throw 'The saved recovery record omitted an applied process.'}
function Test-DiskShieldProcessIdentity($Record) {return ([int]$Record.ProcessId -eq 1234 -and [long]$Record.StartTicks -eq 987654)}
$script:DiskShieldSetCalls=0
function Set-DiskShieldProcessBackground($Record,[switch]$Enable) {$script:DiskShieldSetCalls++;if($Enable){throw 'Restore must end background mode, not begin it.'};return [pscustomobject]@{Applied=$true;Gone=$false;Error=''}}
. ([scriptblock]::Create((Get-TestFunction 'Restore-DiskShieldTargets')))
$restoreIssues=Restore-DiskShieldTargets $saved
if($script:DiskShieldSetCalls -ne 1 -or $restoreIssues.Count -or $saved.Targets[0].Applied){throw ('A persisted background-mode record did not restore cleanly. Calls={0}; Issues={1}; Applied={2}' -f $script:DiskShieldSetCalls,$restoreIssues.Count,$saved.Targets[0].Applied)}
Write-Output 'PASS: the recovery record persists and requests background-mode end without touching a real process.'

$script:DiskShieldSession=@{StartedAt='2026-11-30T00:00:00Z';Targets=@(@{ProcessId=1234;Name='ExampleApp';StartTicks=987654;Applied=$true;Applying=$false;LastError=''});ShieldApplied=$true;ApplyAttempted=$true}
Save-DiskShieldState
$script:DiskShieldSession=$null;$script:DiskShieldStartButton=[pscustomobject]@{Enabled=$true};$script:DiskShieldStopButton=[pscustomobject]@{Enabled=$false}
Restore-PendingDiskShieldSession
if((Test-Path -LiteralPath $script:DiskShieldStateFile) -or $script:DiskShieldSetCalls -ne 2 -or $script:DiskShieldSession){throw 'Startup recovery did not restore and clear a saved Disk Shield session.'}
Write-Output 'PASS: saved process modes are restored on next app launch.'

Set-Content -LiteralPath $script:DiskShieldStateFile -Value '{not valid json' -Encoding UTF8
$script:DiskShieldSession=$null;$script:DiskShieldTimer=$null;$script:BackgroundJobs=@{}
$stopResult=Stop-DiskShieldSession -Quiet
if($stopResult -or -not (Test-Path -LiteralPath $script:DiskShieldStateFile)){throw 'An unreadable recovery record was silently removed.'}
Write-Output 'PASS: an unreadable recovery record is preserved for review instead of being deleted.'

Remove-Item -LiteralPath $script:StateDir -Recurse -Force -ErrorAction SilentlyContinue
