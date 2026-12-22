param([string]$AppRoot = (Split-Path $PSScriptRoot -Parent))

$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
$source=[IO.File]::ReadAllText((Join-Path (Resolve-Path -LiteralPath $AppRoot).Path 'PC-Tweak-Assistant.ps1'))
$tokens=$null;$parseErrors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$parseErrors)
if($parseErrors.Count){throw ('Application syntax error: '+$parseErrors[0].Message)}

foreach($name in @('Test-StartupVendorMatch','Render-StartupList','Select-StartupVendor','Test-BraveFeatureSnapshot')) {
  $definitions=@($ast.FindAll({param($node)$node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name},$true))
  if($definitions.Count -ne 1){throw ('Expected one function named '+$name)}
  . ([scriptblock]::Create($definitions[0].Extent.Text))
}
function Set-Status([string]$Message) {$script:TestStatus=$Message}
$script:BraveFeatureValues=@(
  @{Path='HKCU:\Software\Policies\BraveSoftware\Brave';Name='BraveAIChatEnabled';Value=0;Kind='DWord'},
  @{Path='HKCU:\Software\Policies\BraveSoftware\Brave';Name='BraveNewsDisabled';Value=1;Kind='DWord'}
)

$adobe=[pscustomobject]@{Name='Adobe Creative Cloud';Command='"C:\Program Files\Adobe\Adobe Desktop Service.exe"';Enabled=$true;Location='Current user Run'}
$acrobat=[pscustomobject]@{Name='Acrobat Collaboration Synchronizer';Command='Acrobat.exe';Enabled=$true;Location='Current user Run'}
$logitech=[pscustomobject]@{Name='LogiLDA';Command='C:\Program Files\Logitech\LogiLDA.dll';Enabled=$true;Location='Current user Run'}
$unrelated=[pscustomobject]@{Name='Logi Options+';Command='logioptionsplus.exe';Enabled=$true;Location='Current user Run'}
if(-not (Test-StartupVendorMatch $adobe 'Adobe')){throw 'Adobe startup matching failed.'}
if(-not (Test-StartupVendorMatch $acrobat 'Adobe')){throw 'Acrobat startup matching failed.'}
if(-not (Test-StartupVendorMatch $logitech 'Logitech')){throw 'Logitech Download Assistant matching failed.'}
if(Test-StartupVendorMatch $unrelated 'Logitech'){throw 'A non-LogiLDA Logitech app was selected unexpectedly.'}

$script:StartupList=New-Object System.Windows.Forms.ListView
$script:StartupList.CheckBoxes=$true
$script:StartupEntries=@($adobe,$logitech,$unrelated)
$script:StartupSearch=New-Object System.Windows.Forms.TextBox
$script:StartupSearch.Text='not a vendor'
$script:StartupSearchTimer=New-Object System.Windows.Forms.Timer
$script:StartupSearchTimer.Interval=180
$script:StartupSearch.Add_TextChanged({$script:StartupSearchTimer.Stop();$script:StartupSearchTimer.Start()})
$script:StartupSearchTimer.Start()
$script:StartupCountLabel=New-Object System.Windows.Forms.Label
Select-StartupVendor 'Adobe'
if($script:StartupSearchTimer.Enabled -or $script:StartupList.Items.Count -ne 3 -or -not $script:StartupList.Items[0].Checked -or $script:StartupList.Items[1].Checked -or $script:StartupList.Items[2].Checked){throw 'Adobe quick selection did not reset search, stop its pending filter timer, and select only its matching startup entry.'}
Select-StartupVendor 'Logitech'
if($script:StartupList.Items[0].Checked -or -not $script:StartupList.Items[1].Checked -or $script:StartupList.Items[2].Checked){throw 'Logitech quick selection did not select only its matching startup entry.'}

foreach($required in @("Name='BraveAIChatEnabled';Value=0;Kind='DWord'","Name='BraveNewsDisabled';Value=1;Kind='DWord'",'function Apply-BraveCleanup','function Restore-BraveCleanup','Get-ItemPropertyValue','Menu > Exit','brave://policy','$braveCleanupButton.Add_Click({Apply-BraveCleanup})','$restoreBraveButton.Add_Click({Restore-BraveCleanup})','Brave cleanup','Restore Brave settings')) {
  if($source.IndexOf($required,[StringComparison]::Ordinal) -lt 0){throw ('Missing Brave cleanup behavior: '+$required)}
}
$validSnapshot=[pscustomobject]@{Registry=@(
  [pscustomobject]@{Path='HKCU:\Software\Policies\BraveSoftware\Brave';Name='BraveAIChatEnabled';Exists=$false;Value=$null;Kind=$null},
  [pscustomobject]@{Path='HKCU:\Software\Policies\BraveSoftware\Brave';Name='BraveNewsDisabled';Exists=$true;Value=0;Kind='DWord'}
)}
if(-not (Test-BraveFeatureSnapshot $validSnapshot)){throw 'A valid Brave backup snapshot was rejected.'}
$tamperedSnapshot=[pscustomobject]@{Registry=@(
  [pscustomobject]@{Path='HKLM:\Software\Policies\BraveSoftware\Brave';Name='BraveAIChatEnabled';Exists=$true;Value=1;Kind='DWord'},
  [pscustomobject]@{Path='HKCU:\Software\Policies\BraveSoftware\Brave';Name='BraveNewsDisabled';Exists=$true;Value=1;Kind='DWord'}
)}
if(Test-BraveFeatureSnapshot $tamperedSnapshot){throw 'A backup with an unexpected registry path was accepted.'}
if($source.IndexOf('Adobe URL blocking',[StringComparison]::Ordinal) -ge 0){throw 'Unexpected Adobe network-blocking behavior was found.'}

$script:StartupList.Dispose()
$script:StartupSearchTimer.Dispose()
Write-Output 'PASS: Brave combined cleanup controls, saved restore path, Adobe and Logitech startup selection, and syntax.'
