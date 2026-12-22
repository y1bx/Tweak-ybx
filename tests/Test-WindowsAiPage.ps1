param(
  [string]$AppRoot = (Split-Path $PSScriptRoot -Parent)
)

$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
$testRoot=(Resolve-Path -LiteralPath $AppRoot).Path
$source=[IO.File]::ReadAllText((Join-Path $testRoot 'PC-Tweak-Assistant.ps1'))
$tokens=$null
$parseErrors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$parseErrors)
if($parseErrors.Count){throw ('Application syntax error: '+$parseErrors[0].Message)}

# Load only the UI helpers. The application entry point is never run.
function Get-UiButtonGlyph([string]$Text) {return $null}
function Get-UiGlyphImage([string]$Name,[int]$Size) {
  return (New-Object System.Drawing.Bitmap($Size,$Size))
}
foreach($name in @('New-Label','New-Button','New-Tab','Get-CopilotBrandImage','Update-WindowsAiInventory')) {
  $definitions=@($ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
  },$true))
  if($definitions.Count -ne 1){throw ('Expected one function named '+$name)}
  $definition=$definitions[0].Extent.Text.Replace('$PSScriptRoot','$testRoot')
  . ([scriptblock]::Create($definition))
}

$start=$source.IndexOf('$aiTab=New-Tab ''Windows AI''',[StringComparison]::Ordinal)
$end=$source.IndexOf('$footer=New-Object System.Windows.Forms.Panel',$start,[StringComparison]::Ordinal)
if($start -lt 0 -or $end -le $start){throw 'Windows AI page block not found.'}
$form=New-Object System.Windows.Forms.Form
$tabs=New-Object System.Windows.Forms.TabControl
$tabs.Dock='Fill'
$form.Controls.Add($tabs)
$script:AppZoom=100
$script:AppInventoryReady=$true
$script:AppEntries=@(
  [pscustomobject]@{Name='Microsoft.Copilot';Publisher='Microsoft';Type='Store app';CanRemove=$true;Protected=$false}
  [pscustomobject]@{Name='Other Copilot';Publisher='Other';Type='Desktop';CanRemove=$true;Protected=$false}
)
try {
  . ([scriptblock]::Create($source.Substring($start,$end-$start)))
  Update-WindowsAiInventory
  if($script:AiAppMatches.Count -ne 1 -or -not $script:AiRemoveButton.Enabled) {
    throw 'Installed Copilot matching or selection failed.'
  }
  if(-not $script:AiLogo.Image){throw 'Copilot image did not load.'}
  $script:AppEntries=@(
    [pscustomobject]@{Name='Microsoft.Copilot';Publisher='Microsoft';Type='Store app';CanRemove=$false;Protected=$true}
  )
  Update-WindowsAiInventory
  if($script:AiRemoveButton.Enabled){throw 'Protected apps must not be removable.'}
  $script:AppEntries=@()
  Update-WindowsAiInventory
  if($script:AiRemoveButton.Enabled -or $script:AiAppSelect.Items.Count){throw 'Empty inventory was not cleared.'}

  foreach($width in @(800,1200)) {
    foreach($zoom in @(70,100,130)) {
      $form.ClientSize=New-Object System.Drawing.Size($width,680)
      $tabs.SelectedTab=$aiTab
      $form.PerformLayout();$tabs.PerformLayout();$aiTab.PerformLayout()
      $script:AppZoom=$zoom
      Update-WindowsAiLayout
      $script:AiFlow.PerformLayout()
      foreach($card in $script:AiCards) {
        if($card.Panel.Right -gt $script:AiFlow.ClientSize.Width) {
          throw ("Card clipped at width {0}, zoom {1}." -f $width,$zoom)
        }
      }
    }
  }
  Write-Output 'PASS: Windows AI page, icon, app matching, protection, and responsive card widths.'
} finally {
  if($script:AiLogo -and $script:AiLogo.Image){$script:AiLogo.Image.Dispose()}
  $form.Dispose()
}
