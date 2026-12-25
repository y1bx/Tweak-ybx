param([string]$AppRoot = (Split-Path $PSScriptRoot -Parent))

$ErrorActionPreference='Stop'
$source=[IO.File]::ReadAllText((Join-Path (Resolve-Path -LiteralPath $AppRoot).Path 'PC-Tweak-Assistant.ps1'))
$tokens=$null;$parseErrors=$null
[System.Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$parseErrors) | Out-Null
if($parseErrors.Count){throw ('Application syntax error: '+$parseErrors[0].Message)}

foreach($removed in @("`$aiTab=New-Tab 'Windows AI'",'Update-WindowsAiLayout','Update-WindowsAiInventory','$script:AiFlow','$script:AiAppSelect')) {
  if($source.IndexOf($removed,[StringComparison]::Ordinal) -ge 0){throw ('Removed Windows AI page code remains: '+$removed)}
}
foreach($retained in @("'Microsoft AI'",'function Get-CopilotBrandImage','function Apply-BraveCleanup','function Restore-BraveCleanup','function Apply-Tweaks','function Restore-GamingSetup','$gamingSetupButton.Add_Click({Apply-Tweaks $script:GamingSetupKeys})')) {
  if($source.IndexOf($retained,[StringComparison]::Ordinal) -lt 0){throw ('Expected feature was removed unexpectedly: '+$retained)}
}

$readme=[IO.File]::ReadAllText((Join-Path (Resolve-Path -LiteralPath $AppRoot).Path 'README.md'))
if($readme -match '(?m)^### Windows AI\s*$'){throw 'The README still describes a separate Windows AI page.'}
$catalogJson=[IO.File]::ReadAllText((Join-Path (Resolve-Path -LiteralPath $AppRoot).Path 'app-catalog.json'))
foreach($expectedKey in @('mscopilot','ms365copilot')) {if($catalogJson -notmatch ('"Key"\s*:\s*"'+[regex]::Escape($expectedKey)+'"')){throw ('Missing Microsoft AI catalog entry: '+$expectedKey)}}
if($catalogJson -notmatch '"Category"\s*:\s*"Microsoft AI"'){throw 'The app catalog has no Microsoft AI category.'}
if($source -notmatch '(?m)^\$script:CatalogCategories=.*''Microsoft AI'''){throw 'The Install page does not include the Microsoft AI catalog category.'}

Write-Output 'PASS: Windows AI page removed; Install AI catalog entries and gaming/privacy and Brave controls retained.'
