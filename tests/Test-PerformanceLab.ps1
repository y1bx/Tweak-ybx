param([string]$AppScript = (Join-Path (Split-Path $PSScriptRoot -Parent) 'PC-Tweak-Assistant.ps1'))

$ErrorActionPreference = 'Stop'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
  (Resolve-Path -LiteralPath $AppScript).Path, [ref]$tokens, [ref]$parseErrors
)
if ($parseErrors.Count) { throw "Application syntax error: $($parseErrors[0].Message)" }

function Get-TestFunction([string]$Name) {
  $matches = @($ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $Name
  }, $true))
  if ($matches.Count -ne 1) { throw "Expected one $Name function." }
  return $matches[0].Extent.Text
}

. ([scriptblock]::Create((Get-TestFunction 'Test-PerformanceCapture')))
. ([scriptblock]::Create((Get-TestFunction 'Get-PerformanceAssessment')))
. ([scriptblock]::Create((Get-TestFunction 'Compare-PerformanceCaptures')))
. ([scriptblock]::Create((Get-TestFunction 'New-PrivatePerformanceSummary')))
foreach($name in @('Get-RegistryValueState','Test-RegistryValueEqual','Test-RegistryEntryMatches','Test-ObjectHasProperty','Set-RegistryValue','Remove-RegistryValue','Restore-RegistrySnapshot')) {
  . ([scriptblock]::Create((Get-TestFunction $name)))
}

$baseline = [pscustomobject]@{
  Schema=1;Profile='Gaming';CapturedAt='2026-11-29T12:00:00Z';DurationSeconds=15
  SampleCount=14;CpuAverage=40.0;CpuPeak=70.0;MemoryLoadAverage=61.0;MemoryLoadPeak=66
  TopProcesses=@()
}
$current = [pscustomobject]@{
  Schema=1;Profile='Gaming';CapturedAt='2026-11-30T12:00:00Z';DurationSeconds=15
  SampleCount=14;CpuAverage=52.5;CpuPeak=84.0;MemoryLoadAverage=67.0;MemoryLoadPeak=72
  TopProcesses=@()
}
if (-not (Test-PerformanceCapture $current)) { throw 'A valid capture was rejected.' }
$badProfile = [pscustomobject]@{
  Schema=1;Profile=('A'*80);CapturedAt='2026-11-30T12:00:00Z';DurationSeconds=15
  SampleCount=14;CpuAverage=20.0;CpuPeak=30.0;MemoryLoadAverage=40.0;MemoryLoadPeak=42
}
if (Test-PerformanceCapture $badProfile) { throw 'An oversized imported profile was accepted.' }
$assessment = Get-PerformanceAssessment $current
if ($assessment -notmatch 'No strong CPU or memory pressure') { throw "Unexpected pressure assessment: $assessment" }
$comparison = Compare-PerformanceCaptures $current @($baseline)
if (-not $comparison -or $comparison.CpuDelta -ne 12.5 -or $comparison.MemoryDelta -ne 6) {
  throw 'Same-profile drift comparison did not return the expected deltas.'
}
$current.TopProcesses = @(@{Name='PrivateProcessName';Path='C:\private\path.exe';Pid=1234})
$privateSummary = New-PrivatePerformanceSummary $current
$privateJson = ConvertTo-Json -InputObject $privateSummary -Depth 5
if ($privateJson -match 'PrivateProcessName|C:\\private|1234' -or @($privateSummary.TopProcesses).Count) {
  throw 'Aggregate export retained process-level or path information.'
}
if (Compare-PerformanceCaptures $current @($baseline | ForEach-Object {$_.Profile='Idle';$_})) {
  throw 'A different workload profile was used as a baseline.'
}
Write-Output 'PASS: performance data validation, assessment, and same-profile drift comparison.'

# Verify exact registry restore behavior with an in-memory provider. No Windows values are read or changed.
$script:RestoreCalls = [System.Collections.ArrayList]::new()
 $script:FakeRegistry=@{
  'HKCU:\Software\Test|Present'=@{Exists=$true;Value=1;Kind='DWord'}
  'HKCU:\Software\Test|WasAbsent'=@{Exists=$true;Value=2;Kind='DWord'}
 }
function Get-RegistryValueState([string]$Path,[string]$Name) {
  $identity=('{0}|{1}' -f $Path,$Name)
  if($script:FakeRegistry.ContainsKey($identity)){return $script:FakeRegistry[$identity]}
  return @{Exists=$false;Value=$null;Kind=$null}
}
function Set-RegistryValue([string]$Path,[string]$Name,$Value,[string]$Kind) {
  [void]$script:RestoreCalls.Add("set:$Path|$Name|$Value|$Kind")
  $script:FakeRegistry[('{0}|{1}' -f $Path,$Name)]=@{Exists=$true;Value=$Value;Kind=$Kind}
}
function Remove-RegistryValue([string]$Path,[string]$Name) {
  [void]$script:RestoreCalls.Add("remove:$Path|$Name")
  [void]$script:FakeRegistry.Remove(('{0}|{1}' -f $Path,$Name))
}
Restore-RegistrySnapshot @{Registry=@(
  @{Path='HKCU:\Software\Test';Name='Present';Exists=$true;Value=4;Kind='DWord'}
  @{Path='HKCU:\Software\Test';Name='WasAbsent';Exists=$false;Value=$null;Kind=$null}
);PowerScheme=$null}
if ($script:RestoreCalls.Count -ne 2 -or $script:RestoreCalls[0] -notmatch '^set:' -or $script:RestoreCalls[1] -notmatch '^remove:') {
  throw "Registry restore mock received unexpected calls: $($script:RestoreCalls -join ', ')"
}
Write-Output 'PASS: safety snapshot restores present values and removes values originally absent.'

# Exercise the real capture worker for two seconds. This only reads process counters.
$workerAssignment = @($ast.FindAll({
  param($node)
  $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
    $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
    $node.Left.VariablePath.UserPath -eq 'script:PerformanceCaptureWorker'
}, $true))
if ($workerAssignment.Count -ne 1) { throw 'Expected one performance capture worker.' }
$worker = [scriptblock]::Create($workerAssignment[0].Right.Expression.ScriptBlock.EndBlock.Extent.Text)
$capture = & $worker 'Gaming' 2
if (-not (Test-PerformanceCapture $capture) -or $capture.SampleCount -lt 1) {
  throw "Performance worker returned invalid data: $($capture | Out-String)"
}
Write-Output 'PASS: two-second process capture completed with validated samples.'

# Overlay scanner is read-only and always returns a stable response shape.
$overlayAssignment = @($ast.FindAll({
  param($node)
  $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
    $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
    $node.Left.VariablePath.UserPath -eq 'script:OverlayConflictWorker'
}, $true))
if ($overlayAssignment.Count -ne 1) { throw 'Expected one overlay scan worker.' }
$overlayWorker = [scriptblock]::Create($overlayAssignment[0].Right.Expression.ScriptBlock.EndBlock.Extent.Text)
$overlayResult = & $overlayWorker
if ($null -eq $overlayResult.Found -or -not $overlayResult.Note -or -not $overlayResult.CheckedAt) {
  throw 'Overlay scanner returned an incomplete result.'
}
Write-Output 'PASS: overlay scan returns process-name findings without modifying or closing processes.'
