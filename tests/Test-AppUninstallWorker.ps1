param(
  [string]$AppScript = (Join-Path (Split-Path $PSScriptRoot -Parent) 'PC-Tweak-Assistant.ps1'),
  [version]$JobPSVersion
)

$ErrorActionPreference = 'Stop'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
  (Resolve-Path -LiteralPath $AppScript).Path, [ref]$tokens, [ref]$parseErrors
)
if ($parseErrors.Count) { throw "Application syntax error: $($parseErrors[0].Message)" }

$factory = @($ast.FindAll({
  param($node)
  $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
    $node.Name -eq 'New-AppUninstallWorker'
}, $true))
if ($factory.Count -ne 1) { throw 'Expected one uninstall worker factory.' }

# This replacement only returns test values. No uninstaller is started.
function Invoke-DesktopUninstaller([object]$App) {
  if ($App.TestThrow) { throw 'Simulated failure' }
  [pscustomobject]@{ ExitCode = [int]$App.TestExitCode }
}
. ([scriptblock]::Create($factory[0].Extent.Text))
$worker = New-AppUninstallWorker
if (-not $worker.ToString().Contains('TestExitCode') -or $worker.ToString().Contains('Start-Process')) {
  throw 'The test worker does not contain the expected mock.'
}

$samples = @(
  @{ Type = 'Desktop'; TestExitCode = 0 }
  @{ Type = 'Desktop'; TestExitCode = 3010 }
  @{ Type = 'Desktop'; TestExitCode = 1 }
  @{ Type = 'Desktop'; TestThrow = $true }
)
$json = ConvertTo-Json -InputObject $samples -Depth 4 -Compress
$jobOptions = @{}
if ($JobPSVersion) { $jobOptions.PSVersion = $JobPSVersion }
$job = Start-Job -ScriptBlock $worker -ArgumentList @($json) @jobOptions
try {
  if (-not (Wait-Job -Job $job -Timeout 45)) { throw 'Test worker timed out.' }
  $result = Receive-Job -Job $job -ErrorAction Stop
  if ($job.State -ne 'Completed' -or $result.Removed -ne 2 -or
      $result.Failed -ne 2 -or -not $result.RestartRequired) {
    throw "Unexpected worker result: $($result | Out-String)"
  }
  Write-Output 'PASS: syntax, mock success, restart, failure, and exception handling.'
} finally {
  Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
}

# Exercise the Store branch with a local replacement, never the Windows cmdlet.
function Remove-AppxPackage {
  [CmdletBinding()]
  param([string]$Package)
  if ($Package -ne 'Test.Package') { throw 'Simulated package failure' }
}
if ((Get-Command Remove-AppxPackage).CommandType -ne 'Function') {
  throw 'The Store test requires the local mock.'
}
$storeSamples = @(
  @{ Type = 'Store app'; PackageFullName = 'Test.Package' }
  @{ Type = 'Store app'; PackageFullName = 'Test.Failure' }
)
$storeJson = ConvertTo-Json -InputObject $storeSamples -Compress
$storeResult = & $worker $storeJson
if ($storeResult.Removed -ne 1 -or $storeResult.Failed -ne 1) {
  throw 'Unexpected result from the mocked Store branch.'
}
$emptyResult = & $worker '[]'
if ($emptyResult.Removed -ne 0 -or $emptyResult.Failed -ne 0) {
  throw 'Unexpected result for an empty list.'
}
Write-Output 'PASS: mocked Store results and empty list.'
