param([string]$ApplyOnStart, [switch]$RestoreOnStart, [switch]$RestoreGamingSetupOnStart, [switch]$CreatePointOnStart, [string]$ApplyMpo, [switch]$EnableUltimatePlan, [switch]$RemoveUltimatePlan, [switch]$AdminApproved)

$ErrorActionPreference = 'Stop'
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
$isAdministrator=([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if(-not $AdminApproved) {
  try {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    $permissionText='Tweak ybx needs administrator permission to manage Windows-wide settings and run selected maintenance tasks.'+[Environment]::NewLine+[Environment]::NewLine+'Do you want to continue? Windows may show a separate UAC prompt if this process is not already elevated.'
    $permissionAnswer=[System.Windows.Forms.MessageBox]::Show($permissionText,'Tweak ybx - Administrator access',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if($permissionAnswer -ne [System.Windows.Forms.DialogResult]::Yes) {
      Write-Host 'Tweak ybx was not started because administrator access was declined.' -ForegroundColor Yellow
      return
    }
  } catch {
    Write-Host ('Tweak ybx could not show the administrator permission prompt: ' + $_.Exception.Message) -ForegroundColor Red
    return
  }
}
if(-not $isAdministrator) {
  try {
    $adminArguments=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $PSCommandPath))
    if($PSBoundParameters.ContainsKey('ApplyOnStart')) { $adminArguments+=@('-ApplyOnStart',('"{0}"' -f $ApplyOnStart.Replace('"','\"'))) }
    if($PSBoundParameters.ContainsKey('ApplyMpo')) { $adminArguments+=@('-ApplyMpo',$ApplyMpo) }
    if($RestoreOnStart) { $adminArguments+='-RestoreOnStart' }
    if($RestoreGamingSetupOnStart) { $adminArguments+='-RestoreGamingSetupOnStart' }
    if($CreatePointOnStart) { $adminArguments+='-CreatePointOnStart' }
    if($EnableUltimatePlan) { $adminArguments+='-EnableUltimatePlan' }
    if($RemoveUltimatePlan) { $adminArguments+='-RemoveUltimatePlan' }
    $adminArguments+='-AdminApproved'
    Write-Host 'Tweak ybx is requesting administrator permission. Approve the Windows UAC prompt to continue.' -ForegroundColor Cyan
    Start-Process -FilePath 'powershell.exe' -ArgumentList $adminArguments -Verb RunAs | Out-Null
  } catch {
    Write-Host ('Tweak ybx did not start with administrator rights: {0}' -f $_.Exception.Message) -ForegroundColor Yellow
  }
  return
}
$script:StateDir = Join-Path $env:LOCALAPPDATA 'Tweak-ybx'
$script:BackupFile = Join-Path $script:StateDir 'settings-backup.json'
$script:StartupBackupFile = Join-Path $script:StateDir 'disabled-startup.json'
$script:FavoriteAppsFile = Join-Path $script:StateDir 'favorite-apps.json'
$script:ChangeHistoryFile = Join-Path $script:StateDir 'change-history.json'
$script:Items = @(
  @{Key='Transparency'; Name='Disable transparency'; Description='Turns off transparent surfaces in Windows. Small visual change with little impact.'},
  @{Key='Animations'; Name='Disable window animations'; Description='Turns off window minimize and maximize animation. The interface feels more immediate.'},
  @{Key='Suggestions'; Name='Turn off tips and suggestions'; Description='Hides Windows app tips and suggested content. Does not turn off security alerts.'},
  @{Key='WindowedGameOptimizations'; Name='Enable optimizations for windowed games'; Description='Enables the Windows graphics optimization for compatible DirectX 10 and 11 windowed or borderless games. Restart affected games; results vary by game and display.'},
  @{Key='DeliveryOptimization'; Name='Turn off peer-to-peer update sharing'; Description='Stops Windows from sharing update downloads with other PCs. Windows Update remains available; downloads may use more of your internet connection.'},
  @{Key='GameCapture'; Name='Turn off background game capture'; Description='Turns off Game Bar background capture. Game clips and recordings will not be available until restored.'},
  @{Key='GameMode'; Name='Enable Game Mode'; Description='Asks Windows to prioritize games while they run. Results vary by PC and game.'},
  @{Key='SystemAIModels'; Name='Block Windows text and image generation access'; Description='Blocks Windows apps from using Windows text and image generation features. This controls permission; it does not mean AI is otherwise running continuously in the background. Availability depends on Windows version.'},
  @{Key='VisualEffects'; Name='Reduce visual effects'; Description='Uses Windows visual-effects best performance setting. Some animations and visual polish may be reduced.'},
  @{Key='Widgets'; Name='Hide Widgets taskbar button'; Description='Hides the Widgets button on Windows 11. This is a layout change and may not improve performance.'},
  @{Key='PowerPlan'; Name='High-performance power plan'; Description='Selects Windows High performance mode when available. This can increase power use and heat.'},
  @{Key='ConsumerFeatures'; Name='Turn off suggested consumer apps'; Description='Stops Windows from automatically suggesting some consumer apps for this account. Existing apps are not removed.'},
  @{Key='EndTask'; Name='Add End task to taskbar menu'; Description='Adds an End task command to supported Windows 11 taskbar menus. It can close apps without saving.'},
  @{Key='DarkTheme'; Name='Use dark Windows app and system theme'; Description='Switches Windows and supported apps to dark mode for this account. Sign out may be needed.'},
  @{Key='FileExtensions'; Name='Show file name extensions'; Description='Shows endings such as .txt and .jpg in File Explorer; renaming them can affect file types.'},
  @{Key='HiddenFiles'; Name='Show hidden files'; Description='Shows hidden files in File Explorer. Avoid changing hidden Windows or app files.'},
  @{Key='MouseAcceleration'; Name='Turn off mouse acceleration'; Description='Uses a more consistent pointer distance for a given mouse movement; pointer feel may change.'},
  @{Key='CenterTaskbar'; Name='Center taskbar icons (Windows 11)'; Description='Centers taskbar icons. This is a layout preference and applies on supported Windows 11 versions.'},
  @{Key='LongPaths'; Name='Enable long file paths'; Description='Allows supporting apps to use longer paths. Older apps may still keep the traditional limit.'},
  @{Key='BsodVerbose'; Name='Show detailed blue-screen information'; Description='Shows extra information on a blue-screen crash. It does not prevent crashes and may expose technical details on screen.'},
  @{Key='DisableLockScreen'; Name='Skip the lock screen'; Description='Attempts to skip the lock screen before sign-in. Account sign-in security remains controlled by Windows Hello and account settings.'},
  @{Key='LogonAcrylic'; Name='Use acrylic sign-in background'; Description='Allows the translucent acrylic effect on the sign-in screen where supported. This is visual only.'},
  @{Key='VerboseLogon'; Name='Show detailed sign-in messages'; Description='Shows status messages while Windows signs in or shuts down. It does not make sign-in faster.'},
  @{Key='NewOutlook'; Name='Use the new Outlook experience'; Description='Selects the new Outlook experience for supported Office installations. Availability depends on the Outlook version and account.'},
  @{Key='NumLockStartup'; Name='Turn Num Lock on at sign-in'; Description='Requests Num Lock on at the sign-in screen and for this account. Firmware or keyboard settings may override it.'},
  @{Key='S0Network'; Name='Keep network available during Modern Standby'; Description='Allows network connectivity during supported S0 Modern Standby sleep. This can use more battery and may be ignored by the device.'},
  @{Key='S3Sleep'; Name='Request S3 sleep mode'; Description='Requests legacy S3 sleep instead of Modern Standby. Many newer PCs do not support S3; this can affect sleep and wake behavior.'},
  @{Key='AlwaysShowScrollbars'; Name='Always show scroll bars'; Description='Keeps scroll bars visible in supported Windows interfaces. This is an accessibility and appearance preference.'},
  @{Key='SettingsHome'; Name='Show the Settings home page'; Description='Removes a policy that hides the Windows Settings home page. Organization-managed policy may override this setting.'},
  @{Key='StartBingSearch'; Name='Include Bing in Start search'; Description='Allows online Bing results in Start search where supported. Search behavior and online content may change.'},
  @{Key='StartRecommendations'; Name='Show Start menu recommendations'; Description='Allows the recommended section in Start. Windows Spotlight on the lock screen may also be affected on some versions.'},
  @{Key='StickyKeys'; Name='Enable the Sticky Keys shortcut'; Description='Restores the standard Sticky Keys accessibility shortcut configuration. Pressing Shift five times may prompt to turn it on.'},
  @{Key='TaskbarSearch'; Name='Show Search on the taskbar'; Description='Shows the Search control on the taskbar. This changes taskbar layout only.'},
  @{Key='TaskView'; Name='Show Task View on the taskbar'; Description='Shows the Task View button on the taskbar for switching desktops and windows.'},
  @{Key='BatteryPercentage'; Name='Show battery percentage'; Description='Shows the battery percentage in the system tray on supported Windows versions and devices.'},
  @{Key='WindowSnapping'; Name='Enable window snapping'; Description='Allows Windows to arrange windows when they are dragged to screen edges. This changes window behavior, not performance.'}
)
$script:PresetKeys = @{
  'Light'=@('Transparency')
  'Medium'=@('Transparency','Animations','Suggestions','GameCapture')
  'High'=@('Transparency','Animations','Suggestions','GameCapture','VisualEffects','GameMode','Widgets','PowerPlan','ConsumerFeatures','DeliveryOptimization','EndTask')
  'Minimal'=@('Transparency')
  'Standard'=@('Transparency','Animations','Suggestions','ConsumerFeatures','EndTask')
}
$script:GamingSetupKeys=@('WindowedGameOptimizations','DeliveryOptimization','GameCapture','GameMode','SystemAIModels')
$script:GamingSetupBackupFile=Join-Path $script:StateDir 'gaming-privacy-setup-backup.json'
$script:PresetDescriptions = @{
  'Light'='1 tweak: turns off transparency.'
  'Medium'='4 tweaks: adds window animations, turns off Windows tips, and disables background game capture.'
  'High'='11 tweaks: adds reduced visual effects, Game Mode, hides the Widgets button, selects the high-performance power plan, turns off suggested consumer apps and update peer sharing, and adds End task to the taskbar menu.'
  'Minimal'='1 tweak: turns off transparency.'
  'Standard'='5 tweaks: turns off transparency, animations and tips, turns off suggested consumer apps, and adds End task to the taskbar menu.'
}
$script:RegistryTweaks = @{
  'Transparency'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize';Name='EnableTransparency';Value=0;Kind='DWord'})
  'Animations'=@(@{Path='HKCU:\Control Panel\Desktop\WindowMetrics';Name='MinAnimate';Value='0';Kind='String'})
  'Suggestions'=@(
    @{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager';Name='SubscribedContent-338389Enabled';Value=0;Kind='DWord'},
    @{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager';Name='SubscribedContent-353694Enabled';Value=0;Kind='DWord'},
    @{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager';Name='SubscribedContent-338388Enabled';Value=0;Kind='DWord'},
    @{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager';Name='SoftLandingEnabled';Value=0;Kind='DWord'}
  )
  'WindowedGameOptimizations'=@(@{Path='HKCU:\Software\Microsoft\DirectX\GraphicsSettings';Name='SwapEffectUpgradeEnable';Value=1;Kind='DWord'})
  'DeliveryOptimization'=@(@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization';Name='DODownloadMode';Value=0;Kind='DWord'})
  'GameCapture'=@(
    @{Path='HKCU:\System\GameConfigStore';Name='GameDVR_Enabled';Value=0;Kind='DWord'},
    @{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR';Name='AppCaptureEnabled';Value=0;Kind='DWord'}
  )
  'SystemAIModels'=@(
    @{Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\systemAIModels';Name='Value';Value='Deny';Kind='String'},
    @{Path='HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\systemAIModels';Name='Value';Value='Deny';Kind='String'}
  )
  'VisualEffects'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects';Name='VisualFXSetting';Value=2;Kind='DWord'})
  'GameMode'=@(
    @{Path='HKCU:\Software\Microsoft\GameBar';Name='AllowAutoGameMode';Value=1;Kind='DWord'},
    @{Path='HKCU:\Software\Microsoft\GameBar';Name='AutoGameModeEnabled';Value=1;Kind='DWord'}
  )
  'Widgets'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='TaskbarDa';Value=0;Kind='DWord'})
  'ConsumerFeatures'=@(@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent';Name='DisableWindowsConsumerFeatures';Value=1;Kind='DWord'})
  'EndTask'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='TaskbarEndTask';Value=1;Kind='DWord'})
  'DarkTheme'=@(
    @{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize';Name='AppsUseLightTheme';Value=0;Kind='DWord'},
    @{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize';Name='SystemUsesLightTheme';Value=0;Kind='DWord'}
  )
  'FileExtensions'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='HideFileExt';Value=0;Kind='DWord'})
  'HiddenFiles'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='Hidden';Value=1;Kind='DWord'})
  'MouseAcceleration'=@(
    @{Path='HKCU:\Control Panel\Mouse';Name='MouseSpeed';Value='0';Kind='String'},
    @{Path='HKCU:\Control Panel\Mouse';Name='MouseThreshold1';Value='0';Kind='String'},
    @{Path='HKCU:\Control Panel\Mouse';Name='MouseThreshold2';Value='0';Kind='String'}
  )
  'CenterTaskbar'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='TaskbarAl';Value=1;Kind='DWord'})
'LongPaths'=@(@{Path='HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem';Name='LongPathsEnabled';Value=1;Kind='DWord'})
  'BsodVerbose'=@(
    @{Path='HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl';Name='DisplayParameters';Value=1;Kind='DWord'},
    @{Path='HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl';Name='DisableEmoticon';Value=1;Kind='DWord'}
  )
  'DisableLockScreen'=@(@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization';Name='NoLockScreen';Value=1;Kind='DWord'})
  'LogonAcrylic'=@(@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\System';Name='DisableAcrylicBackgroundOnLogon';Value=0;Kind='DWord'})
  'VerboseLogon'=@(@{Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System';Name='VerboseStatus';Value=1;Kind='DWord'})
  'NewOutlook'=@(
    @{Path='HKCU:\SOFTWARE\Microsoft\Office\16.0\Outlook\Preferences';Name='UseNewOutlook';Value=1;Kind='DWord'},
    @{Path='HKCU:\Software\Microsoft\Office\16.0\Outlook\Options\General';Name='HideNewOutlookToggle';Value=0;Kind='DWord'},
    @{Path='HKCU:\Software\Policies\Microsoft\Office\16.0\Outlook\Options\General';Name='DoNewOutlookAutoMigration';Value=0;Kind='DWord'},
    @{Path='HKCU:\Software\Policies\Microsoft\Office\16.0\Outlook\Preferences';Name='NewOutlookMigrationUserSetting';Value=0;Kind='DWord'}
  )
  'NumLockStartup'=@(
    @{Path='Registry::HKEY_USERS\.DEFAULT\Control Panel\Keyboard';Name='InitialKeyboardIndicators';Value='2';Kind='String'},
    @{Path='HKCU:\Control Panel\Keyboard';Name='InitialKeyboardIndicators';Value='2';Kind='String'}
  )
  'S0Network'=@(@{Path='HKCU:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\f15576e8-98b7-4186-b944-eafa664402d9';Name='ACSettingIndex';Value=1;Kind='DWord'})
  'S3Sleep'=@(@{Path='HKLM:\SYSTEM\CurrentControlSet\Control\Power';Name='PlatformAoAcOverride';Value=0;Kind='DWord'})
  'AlwaysShowScrollbars'=@(@{Path='HKCU:\Control Panel\Accessibility';Name='DynamicScrollbars';Value=0;Kind='DWord'})
  'SettingsHome'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer';Name='SettingsPageVisibility';Value='show:home';Kind='String'})
  'StartBingSearch'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Search';Name='BingSearchEnabled';Value=1;Kind='DWord'})
  'StartRecommendations'=@(
    @{Path='HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Start';Name='HideRecommendedSection';Value=0;Kind='DWord'},
    @{Path='HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Education';Name='IsEducationEnvironment';Value=0;Kind='DWord'},
    @{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer';Name='HideRecommendedSection';Value=0;Kind='DWord'}
  )
  'StickyKeys'=@(@{Path='HKCU:\Control Panel\Accessibility\StickyKeys';Name='Flags';Value='506';Kind='DWord'})
  'TaskbarSearch'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Search';Name='SearchboxTaskbarMode';Value=1;Kind='DWord'})
  'TaskView'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='ShowTaskViewButton';Value=1;Kind='DWord'})
  'BatteryPercentage'=@(@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='IsBatteryPercentageEnabled';Value=1;Kind='DWord'})
  'WindowSnapping'=@(@{Path='HKCU:\Control Panel\Desktop';Name='WindowArrangementActive';Value='1';Kind='String'})
  'MPO'=@(
    @{Path='HKLM:\SOFTWARE\Microsoft\Windows\Dwm';Name='OverlayTestMode';Value=0;Kind='DWord'},
    @{Path='HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers';Name='DisableOverlays';Value=0;Kind='DWord'}
  )
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function New-Label([string]$Text,[int]$X,[int]$Y,[int]$Width,[int]$Height=40,[int]$Size=10) {
  $control=New-Object System.Windows.Forms.Label
  $control.Text=$Text;$control.Location=New-Object System.Drawing.Point($X,$Y);$control.Size=New-Object System.Drawing.Size($Width,$Height)
  $control.ForeColor=[System.Drawing.Color]::FromArgb(215,222,232);$control.Font=New-Object System.Drawing.Font('Segoe UI',$Size);$control.AutoEllipsis=$true
  return $control
}
function New-Button([string]$Text,[int]$X,[int]$Y,[int]$Width=190) {
  $control=New-Object System.Windows.Forms.Button
  $control.Text=$Text;$control.Location=New-Object System.Drawing.Point($X,$Y);$control.Size=New-Object System.Drawing.Size($Width,38)
  $control.FlatStyle='Flat';$control.FlatAppearance.BorderColor=[System.Drawing.Color]::FromArgb(72,88,110)
  $control.BackColor=[System.Drawing.Color]::FromArgb(45,57,74);$control.ForeColor=[System.Drawing.Color]::White
  $control.Font=New-Object System.Drawing.Font('Segoe UI Semibold',9)
  return $control
}

function Show-Notice([string]$Message,[string]$Title='Tweak ybx',[System.Windows.Forms.MessageBoxIcon]$Icon='Information') {
  [void][System.Windows.Forms.MessageBox]::Show($Message,$Title,[System.Windows.Forms.MessageBoxButtons]::OK,$Icon)
}
function Open-SettingsAfterConfirm([string]$Title,[string]$Description,[string]$Uri,[string]$Status) {
  if(-not (Confirm-Action $Title $Description)) { Set-Status 'Canceled. No settings page was opened.'; return }
  Start-Process $Uri
  Set-Status $Status
}
function Confirm-Action([string]$Title,[string]$Description,[string]$Undo='No automatic rollback is available unless the details above describe a saved backup or restore option.') {
  $preview=New-Object System.Windows.Forms.Form
  $preview.Text='Review before continuing';$preview.StartPosition='CenterParent';$preview.FormBorderStyle='FixedDialog';$preview.MaximizeBox=$false;$preview.MinimizeBox=$false;$preview.ShowInTaskbar=$false;$preview.ClientSize=New-Object System.Drawing.Size(560,390);$preview.BackColor=[System.Drawing.Color]::FromArgb(23,28,37);$preview.ForeColor=[System.Drawing.Color]::White
  $titleLabel=New-Label $Title 18 16 520 32 14;$titleLabel.ForeColor=[System.Drawing.Color]::FromArgb(108,178,255);$preview.Controls.Add($titleLabel)
  $scopeLabel=New-Label 'Review the expected change and its scope:' 18 54 520 24 9;$preview.Controls.Add($scopeLabel)
  $details=New-Object System.Windows.Forms.TextBox;$details.Location=New-Object System.Drawing.Point(18,82);$details.Size=New-Object System.Drawing.Size(524,220);$details.Multiline=$true;$details.ReadOnly=$true;$details.ScrollBars='Vertical';$details.WordWrap=$true;$details.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$details.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242);$details.BorderStyle='FixedSingle';$details.Font=New-Object System.Drawing.Font('Segoe UI',9);$details.Text=$Description;$preview.Controls.Add($details)
  $undoLabel=New-Label ('Reversal: '+$Undo) 18 312 524 42 9;$undoLabel.ForeColor=[System.Drawing.Color]::FromArgb(188,199,214);$preview.Controls.Add($undoLabel)
  $continue=New-Button 'Continue' 334 350 100;$continue.DialogResult=[System.Windows.Forms.DialogResult]::Yes;$cancel=New-Button 'Cancel' 442 350 100;$cancel.DialogResult=[System.Windows.Forms.DialogResult]::No
  $preview.Controls.AddRange([System.Windows.Forms.Control[]]@($continue,$cancel));$preview.AcceptButton=$continue;$preview.CancelButton=$cancel
  $owner=$null;if($script:Form -and -not $script:Form.IsDisposed){$owner=$script:Form}
  try {if($owner){return ($preview.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::Yes)};return ($preview.ShowDialog() -eq [System.Windows.Forms.DialogResult]::Yes)} finally {$preview.Dispose()}
}
function Set-Status([string]$Message) {
  if($script:StatusLabel) { $script:StatusLabel.Text=$Message }
}
function Add-ChangeHistory([string]$Name,[string]$Result,[bool]$RestartRequired,[string]$Details) {
  try {
    New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
    $records=@();if(Test-Path -LiteralPath $script:ChangeHistoryFile){try{$records=@(Get-Content -LiteralPath $script:ChangeHistoryFile -Raw | ConvertFrom-Json -ErrorAction Stop)}catch{$records=@()}}
    $records=@(@{Name=$Name;Time=(Get-Date).ToString('yyyy-MM-dd HH:mm:ss');Result=$Result;RestartRequired=$RestartRequired;Details=$Details})+@($records | Select-Object -First 99)
    ConvertTo-Json -InputObject @($records) -Depth 5 | Set-Content -LiteralPath $script:ChangeHistoryFile -Encoding UTF8
    if($script:HistoryList -and -not $script:HistoryList.IsDisposed){Refresh-ChangeHistory}
  } catch {Set-Status ('Could not save the local change history: '+$_.Exception.Message)}
}
function Refresh-ChangeHistory {
  if(-not $script:HistoryList -or $script:HistoryList.IsDisposed){return}
  $script:HistoryList.BeginUpdate();$script:HistoryList.Items.Clear()
  if(Test-Path -LiteralPath $script:ChangeHistoryFile){try{$records=@(Get-Content -LiteralPath $script:ChangeHistoryFile -Raw | ConvertFrom-Json -ErrorAction Stop)}catch{$records=@()}}else{$records=@()}
  foreach($record in $records){$row=New-Object System.Windows.Forms.ListViewItem([string]$record.Name);[void]$row.SubItems.Add([string]$record.Time);[void]$row.SubItems.Add([string]$record.Result);[void]$row.SubItems.Add($(if([bool]$record.RestartRequired){'Restart or sign out'}else{'No'}));$row.ToolTipText=[string]$record.Details;[void]$script:HistoryList.Items.Add($row)}
  $script:HistoryList.EndUpdate()
  if($script:HistoryCountLabel){$script:HistoryCountLabel.Text=('{0} recent entries. Stored on this PC only.' -f $records.Count)}
}
function Format-ByteCount([long]$Bytes) {
  if($Bytes -ge 1GB){return ('{0:N2} GB' -f ($Bytes/1GB))};if($Bytes -ge 1MB){return ('{0:N1} MB' -f ($Bytes/1MB))};if($Bytes -ge 1KB){return ('{0:N1} KB' -f ($Bytes/1KB))};return ('{0} bytes' -f $Bytes)
}
function Test-CatalogAppInstalled([string]$Name) {
  $needle=($Name -replace '[^A-Za-z0-9]','').ToLowerInvariant();if(-not $needle){return $false}
  if($script:CatalogInstalledNames.ContainsKey($needle)){return $true}
  if($needle.Length -lt 4){return $false}
  foreach($installedName in $script:CatalogInstalledNames.Keys){$candidate=[string]$installedName;if($candidate.Length -ge 4 -and ($candidate.Contains($needle) -or $needle.Contains($candidate))){return $true}}
  return $false
}
function Get-ActivityName([string]$Name) {
  switch($Name){
    'apps'{'installed app inventory'}'startup'{'startup inventory'}'dashboard'{'device overview'}'drivers'{'NVIDIA driver scan'}'temp-scan'{'temporary-file scan'}'temp-clean'{'temporary-file cleanup'}'shader-clean'{'shader-cache cleanup'}'restore-point'{'restore-point creation'}'tweak-restore-point'{'tweak safety checkpoint'}'driver-prepare'{'driver safety checkpoint'}'driver-remove'{'NVIDIA driver cleanup'}'mpo-restore-point'{'display safety checkpoint'}'ultimate-restore-point'{'power-plan safety checkpoint'}'uninstall'{'app removal'}'catalog-updates'{'WinGet update scan'}'package-install'{'package installation'}'package-upgrade'{'package update'}'package-uninstall'{'package removal'}'package-upgradeall'{'all-package update'}default{$Name -replace '-',' '}
  }
}
function Set-ExecutionActivity([string]$Name,[switch]$Complete,[string]$Result='Completed') {
  if(-not $script:ActivityStarted){$script:ActivityStarted=@{}}
  if($Complete){
    $started=Get-Date;if($script:ActivityStarted.ContainsKey($Name)){$started=$script:ActivityStarted[$Name];$script:ActivityStarted.Remove($Name)}
    $elapsed=[Math]::Max(0,[int]((Get-Date)-$started).TotalSeconds);$script:LastActivityText=('{0} {1} - {2}s' -f $Result,(Get-ActivityName $Name),$elapsed)
  } elseif(-not $script:ActivityStarted.ContainsKey($Name)){$script:ActivityStarted[$Name]=Get-Date}
  Update-ExecutionActivityDisplay
}
function Update-ExecutionActivityDisplay {
  if(-not $script:ExecutionLabel){return}
  if($script:BackgroundJobs.Count -gt 0){
    $names=@($script:BackgroundJobs.Keys | ForEach-Object {$_});$longest=0
    foreach($name in $names){if($script:ActivityStarted.ContainsKey($name)){$longest=[Math]::Max($longest,[int]((Get-Date)-$script:ActivityStarted[$name]).TotalSeconds)}}
    $friendlyNames=@($names | ForEach-Object {Get-ActivityName $_});$script:ExecutionLabel.Text=('Working: {0} - {1}s' -f ($friendlyNames -join ', '),$longest);if($script:ExecutionProgress){$script:ExecutionProgress.Visible=$true}
  } else {$script:ExecutionLabel.Text=[string]$script:LastActivityText;if($script:ExecutionProgress){$script:ExecutionProgress.Visible=$false}}
}
function Is-Admin {
  $id=[Security.Principal.WindowsIdentity]::GetCurrent()
  return ([Security.Principal.WindowsPrincipal]::new($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Relaunch-Admin([string]$Arguments) {
  try {
    $argList=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $PSCommandPath))
    if($Arguments) { $argList += $Arguments }
    Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs | Out-Null
    exit
  } catch {
    Show-Notice "Could not open the administrator window. $($_.Exception.Message)" 'Administrator permission required' 'Error'
  }
}
function New-RestorePoint {
  try {
    Checkpoint-Computer -Description 'Tweak ybx - Before changes' -RestorePointType MODIFY_SETTINGS
    return $true
  } catch {
    return $false
  }
}
function Get-CurrentPowerScheme {
  $out=& powercfg.exe /getactivescheme 2>$null
  if(($out -join ' ') -match '([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})') { return $Matches[1] }
  return $null
}
function Get-RegistrySnapshot([string[]]$Keys) {
  $includePowerScheme=$false
  if(-not $Keys -or $Keys.Count -eq 0) { $Keys=@($script:RegistryTweaks.Keys);$includePowerScheme=$true }
  $paths=@();$seen=@{}
  foreach($keyName in $Keys) {
    if(-not $script:RegistryTweaks.ContainsKey($keyName)) { continue }
    foreach($entry in $script:RegistryTweaks[$keyName]) {
      $identity=('{0}|{1}' -f $entry.Path,$entry.Name)
      if(-not $seen.ContainsKey($identity)) { $seen[$identity]=$true;$paths+=@{Path=$entry.Path;Name=$entry.Name} }
    }
  }
  $items=@()
  foreach($entry in $paths) {
    $exists=$false;$value=$null;$kind=$null
    if(Test-Path -LiteralPath $entry.Path) {
      $key=Get-Item -LiteralPath $entry.Path
      if($key.GetValueNames() -contains $entry.Name) {
        $exists=$true
        $value=$key.GetValue($entry.Name,$null,'DoNotExpandEnvironmentNames')
        $kind=$key.GetValueKind($entry.Name).ToString()
      }
    }
    $items+=@{Path=$entry.Path;Name=$entry.Name;Exists=$exists;Value=$value;Kind=$kind}
  }
  $powerScheme=$null;if($includePowerScheme) { $powerScheme=Get-CurrentPowerScheme }
  return @{Registry=$items;PowerScheme=$powerScheme;SavedAt=(Get-Date).ToString('o')}
}
function Save-Backup {
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  $current=Get-RegistrySnapshot
  if(Test-Path -LiteralPath $script:BackupFile) {
    $snapshot=Get-Content -LiteralPath $script:BackupFile -Raw | ConvertFrom-Json
    $saved=@($snapshot.Registry)
    foreach($entry in $current.Registry) {
      if(-not (@($saved | Where-Object {$_.Path -eq $entry.Path -and $_.Name -eq $entry.Name}).Count)) { $saved+=@($entry) }
    }
    $snapshot.Registry=$saved
    if(-not $snapshot.PowerScheme) { $snapshot.PowerScheme=$current.PowerScheme }
  } else { $snapshot=$current }
  ConvertTo-Json -InputObject $snapshot -Depth 8 | Set-Content -LiteralPath $script:BackupFile -Encoding UTF8
}
function Save-GamingSetupBackup {
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  if(Test-Path -LiteralPath $script:GamingSetupBackupFile) {
    try {
      $existing=Get-Content -LiteralPath $script:GamingSetupBackupFile -Raw | ConvertFrom-Json -ErrorAction Stop
      if(@($existing.Registry).Count -gt 0) { return }
    } catch { throw 'The existing gaming and privacy backup could not be read. No setting was changed.' }
  }
  $snapshot=Get-RegistrySnapshot -Keys $script:GamingSetupKeys
  ConvertTo-Json -InputObject $snapshot -Depth 8 | Set-Content -LiteralPath $script:GamingSetupBackupFile -Encoding UTF8
}
function Restore-GamingSetup {
  if(-not (Test-Path -LiteralPath $script:GamingSetupBackupFile)) { Show-Notice 'No previous gaming and privacy setup values were saved yet.';return }
  if(-not $RestoreGamingSetupOnStart -and -not (Confirm-Action 'Restore gaming and privacy setup' 'Restores the five gaming and privacy settings to the values saved before this setup was first applied.')) { return }
  if(-not (Is-Admin)) { Relaunch-Admin '-RestoreGamingSetupOnStart';return }
  try {
    $data=Get-Content -LiteralPath $script:GamingSetupBackupFile -Raw | ConvertFrom-Json -ErrorAction Stop
    foreach($entry in @($data.Registry)) {
      if($entry.Exists) {
        New-Item -Path $entry.Path -Force | Out-Null
        $kind=[Microsoft.Win32.RegistryValueKind]$entry.Kind
        Set-ItemProperty -Path $entry.Path -Name $entry.Name -Value $entry.Value -Type $kind
      } elseif(Test-Path -LiteralPath $entry.Path) {
        Remove-ItemProperty -Path $entry.Path -Name $entry.Name -ErrorAction SilentlyContinue
      }
    }
    Remove-Item -LiteralPath $script:GamingSetupBackupFile -Force
    Set-Status 'Gaming and privacy settings restored to their saved values.'
    Add-ChangeHistory 'Restore gaming and privacy setup' 'Completed' $true 'Restored the five saved gaming and privacy values. Sign out, restart, or restart affected games if Windows asks.'
    Show-Notice 'The five gaming and privacy settings were restored to their saved values.'
  } catch {
    Set-Status 'Could not restore every gaming and privacy setting.'
    Add-ChangeHistory 'Restore gaming and privacy setup' 'Failed' $false $_.Exception.Message
    Show-Notice $_.Exception.Message 'Restore error' 'Error'
  }
}
function Apply-Tweaks([string[]]$Keys) {
  if(-not $Keys -or $Keys.Count -eq 0) { Show-Notice 'Select one or more tweaks first.'; return }
  $labels=@($script:Items | Where-Object {$Keys -contains $_.Key} | ForEach-Object {"- $($_.Name): $($_.Description)"})
  $newline=[Environment]::NewLine
  $confirmation='This applies '+$Keys.Count+' selected tweak(s):'+$newline+$newline+($labels -join $newline)+$newline+$newline+'Your changeable settings and power plan will be backed up. A Windows restore point is attempted first.'
  if(-not $ApplyOnStart -and -not (Confirm-Action 'Apply selected tweaks' $confirmation 'Use Recovery > Restore saved settings to restore backed-up registry values and the previous power plan. Some changes may need sign-out or restart.')) { return }
  if(-not (Is-Admin)) { Relaunch-Admin ('-ApplyOnStart "{0}"' -f ($Keys -join ',')); return }
  if(-not $ApplyOnStart) {
    $script:PendingTweaks=@($Keys)
    $worker={try{Checkpoint-Computer -Description 'Tweak ybx - Before changes' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop;[pscustomobject]@{Created=$true}}catch{[pscustomobject]@{Created=$false}}}
    Start-UiBackgroundTask -Name 'tweak-restore-point' -ScriptBlock $worker
    Set-Status 'Creating a restore point in the background before applying tweaks...'
    return
  }
  if(-not (New-RestorePoint)) {
    $message='Windows could not create a restore point. System Protection may be off or space may be unavailable.'+$newline+$newline+'Continue without a restore point?'
    $answer=[System.Windows.Forms.MessageBox]::Show($message,'Restore point unavailable',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if($answer -ne [System.Windows.Forms.DialogResult]::Yes) { Set-Status 'Canceled. No tweaks were applied.'; return }
  }
  Complete-ApplyTweaks $Keys
}
function Complete-ApplyTweaks([string[]]$Keys) {
  try {
    if(@($Keys | Where-Object {$script:GamingSetupKeys -contains $_}).Count -gt 0) { Save-GamingSetupBackup }
    Save-Backup
    foreach($keyName in $Keys) {
      if(-not $script:RegistryTweaks.ContainsKey($keyName)) { continue }
      foreach($entry in $script:RegistryTweaks[$keyName]) {
        New-Item -Path $entry.Path -Force | Out-Null
        Set-ItemProperty -Path $entry.Path -Name $entry.Name -Type $entry.Kind -Value $entry.Value
      }
    }
    if($Keys -contains 'PowerPlan') { & powercfg.exe /setactive SCHEME_MIN 2>$null | Out-Null }
    Set-Status 'Selected tweaks applied.'
    $names=@($script:Items | Where-Object {$Keys -contains $_.Key} | ForEach-Object {$_.Name})
    $restartRequired=[bool](@($Keys | Where-Object {$_ -in @('WindowedGameOptimizations','DeliveryOptimization','GameCapture','GameMode','SystemAIModels','VisualEffects','Widgets','PowerPlan','DarkTheme','FileExtensions','HiddenFiles','CenterTaskbar','LongPaths','DisableLockScreen','LogonAcrylic','VerboseLogon','S3Sleep','StartRecommendations','TaskbarSearch','TaskView','MPO')}).Count -gt 0)
    Add-ChangeHistory 'Apply selected tweaks' 'Completed' $restartRequired ($names -join '; ')
    Show-Notice 'The selected tweaks were applied. Some visual changes may need sign-out or restart to fully appear.'
  } catch {
    Set-Status 'An error occurred while applying tweaks.'
    Add-ChangeHistory 'Apply selected tweaks' 'Failed' $false $_.Exception.Message
    Show-Notice $_.Exception.Message 'Tweak error' 'Error'
  }
}
function Apply-MpoSetting([string]$Mode,[switch]$SkipPreparation) {
  if($Mode -notin @('Enabled','Compatibility','FullyDisabled')) { Show-Notice 'Choose one of the listed MPO modes first.'; return }
  $description=switch($Mode) {
    'Enabled' {'Restores the default Windows multiplane overlay behavior. This can help if overlays were previously disabled, but may bring back graphics flicker on affected PCs.'}
    'Compatibility' {'Sets the Windows overlay compatibility workaround. This can affect display composition and may change behavior after a graphics driver update.'}
    'FullyDisabled' {'Disables multiplane overlays. This may work around some graphics flicker, but can increase GPU work or power use. Use only when troubleshooting.'}
  }
  if(-not $ApplyMpo -and -not $SkipPreparation -and -not (Confirm-Action 'Change MPO display mode' ($description+' A restore point and registry backup are attempted first. A restart or sign-out may be needed.'))) { return }
  if(-not (Is-Admin)) { Relaunch-Admin ('-ApplyMpo {0}' -f $Mode); return }
  if(-not $SkipPreparation) {
    if(-not $ApplyMpo) { $script:PendingMpoMode=$Mode;$worker={try{Checkpoint-Computer -Description 'Tweak ybx - Before display change' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop;[pscustomobject]@{Created=$true}}catch{[pscustomobject]@{Created=$false}}};Start-UiBackgroundTask -Name 'mpo-restore-point' -ScriptBlock $worker;Set-Status 'Creating a restore point before the display change...';return }
    if(-not (New-RestorePoint)) {$answer=[System.Windows.Forms.MessageBox]::Show('Windows could not create a restore point. Continue with the saved registry backup only?','Restore point unavailable',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2);if($answer -ne [System.Windows.Forms.DialogResult]::Yes){return}}
  }
  try {
    Save-Backup
    $dw='HKLM:\SOFTWARE\Microsoft\Windows\Dwm';$gd='HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
    if($Mode -eq 'Enabled') {
      Remove-ItemProperty -Path $dw -Name OverlayTestMode -ErrorAction SilentlyContinue
      Remove-ItemProperty -Path $gd -Name DisableOverlays -ErrorAction SilentlyContinue
    } elseif($Mode -eq 'Compatibility') {
      New-Item -Path $dw -Force | Out-Null
      Set-ItemProperty -Path $dw -Name OverlayTestMode -Type DWord -Value 5
      Remove-ItemProperty -Path $gd -Name DisableOverlays -ErrorAction SilentlyContinue
    } else {
      New-Item -Path $dw -Force | Out-Null;New-Item -Path $gd -Force | Out-Null
      Set-ItemProperty -Path $dw -Name OverlayTestMode -Type DWord -Value 5
      Set-ItemProperty -Path $gd -Name DisableOverlays -Type DWord -Value 1
    }
    Set-Status ('MPO mode set to '+$Mode+'. Restart Windows to complete the change.')
    Add-ChangeHistory ('MPO display mode: '+$Mode) 'Completed' $true 'Changed Windows display composition settings. Restart Windows to complete the change.'
    Show-Notice 'MPO mode updated. Restart Windows to complete the display change.'
  } catch { Add-ChangeHistory ('MPO display mode: '+$Mode) 'Failed' $false $_.Exception.Message;Show-Notice $_.Exception.Message 'MPO setting error' 'Error' }
}
function Get-UltimatePlanFile { Join-Path $script:StateDir 'ultimate-performance-guid.txt' }
function Enable-UltimatePlan([switch]$SkipPreparation) {
  $message='Creates and activates the Windows Ultimate Performance power plan. This is intended for plugged-in desktop PCs; it can increase electricity use, heat, and fan noise, and can drain a laptop battery faster. A registry backup saves your current active plan.'
  if(-not $EnableUltimatePlan -and -not $SkipPreparation -and -not (Confirm-Action 'Enable Ultimate Performance' $message)) { return }
  if(-not (Is-Admin)) { Relaunch-Admin '-EnableUltimatePlan'; return }
  if(-not $SkipPreparation) {
    if(-not $EnableUltimatePlan) {$worker={try{Checkpoint-Computer -Description 'Tweak ybx - Before power plan change' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop;[pscustomobject]@{Created=$true}}catch{[pscustomobject]@{Created=$false}}};Start-UiBackgroundTask -Name 'ultimate-restore-point' -ScriptBlock $worker;Set-Status 'Creating a restore point before the power plan change...';return}
    if(-not (New-RestorePoint)) {$answer=[System.Windows.Forms.MessageBox]::Show('Windows could not create a restore point. Continue with the saved power-plan backup only?','Restore point unavailable',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2);if($answer -ne [System.Windows.Forms.DialogResult]::Yes){return}}
  }
  try {
    Save-Backup
    $id=$null;$planFile=Get-UltimatePlanFile
    if(Test-Path -LiteralPath $planFile) { $candidate=(Get-Content -LiteralPath $planFile -Raw).Trim();$plans=& powercfg.exe /list 2>$null; if(($plans -join "`n") -match [regex]::Escape($candidate)) {$id=$candidate} }
    if(-not $id) {
      $output=& powercfg.exe /duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1
      if(($output -join ' ') -match '([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})') {$id=$Matches[1]} else { throw ('Could not create the power plan. '+($output -join ' ')) }
      New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
      Set-Content -LiteralPath $planFile -Value $id -Encoding ASCII
    }
    & powercfg.exe /setactive $id
    if($LASTEXITCODE -ne 0) { throw 'Windows could not activate the Ultimate Performance plan.' }
    Set-Status 'Ultimate Performance plan enabled.'
    Add-ChangeHistory 'Enable Ultimate Performance plan' 'Completed' $false 'Created or activated the Tweak ybx power plan. Increased power use, heat, and fan noise are possible.'
    Show-Notice 'Ultimate Performance is active. Expect increased power use and heat; switch back or remove it from this tab.'
  } catch { Add-ChangeHistory 'Enable Ultimate Performance plan' 'Failed' $false $_.Exception.Message;Show-Notice $_.Exception.Message 'Power plan error' 'Error' }
}
function Remove-UltimatePlan {
  $planFile=Get-UltimatePlanFile
  if(-not (Test-Path -LiteralPath $planFile)) { Show-Notice 'Tweak ybx has no recorded Ultimate Performance plan to remove.';return }
  $id=(Get-Content -LiteralPath $planFile -Raw).Trim()
  if($id -notmatch '^[0-9a-fA-F-]{36}$') { Show-Notice 'The saved plan ID is invalid; no plan was removed.' 'Power plan error' 'Error';return }
  if(-not $RemoveUltimatePlan -and -not (Confirm-Action 'Remove Ultimate Performance plan' 'Removes only the Ultimate Performance plan created and recorded by Tweak ybx. If it is active, Windows first switches to the power plan saved before the change, or Balanced.')) { return }
  if(-not (Is-Admin)) { Relaunch-Admin '-RemoveUltimatePlan'; return }
  try {
    $plans=& powercfg.exe /list 2>$null
    if(($plans -join "`n") -notmatch [regex]::Escape($id)) { Remove-Item -LiteralPath $planFile -Force;Show-Notice 'The recorded plan was already absent.';return }
    $active=Get-CurrentPowerScheme
    if($active -eq $id) {
      $fallback=$null
      if(Test-Path -LiteralPath $script:BackupFile) { $backup=Get-Content -LiteralPath $script:BackupFile -Raw | ConvertFrom-Json;$fallback=$backup.PowerScheme }
      if(-not $fallback -or $fallback -eq $id) {$fallback='381b4222-f694-41f0-9685-ff5bb260df2e'}
      & powercfg.exe /setactive $fallback
      if($LASTEXITCODE -ne 0) { throw 'Could not switch away from the plan; it was not deleted.' }
    }
    & powercfg.exe /delete $id
    if($LASTEXITCODE -ne 0) { throw 'Windows could not remove the recorded Ultimate Performance plan.' }
    Remove-Item -LiteralPath $planFile -Force
    Set-Status 'Ultimate Performance plan removed.'
    Add-ChangeHistory 'Remove Ultimate Performance plan' 'Completed' $false 'Removed only the recorded Tweak ybx plan and switched to the saved plan or Balanced first if it was active.'
    Show-Notice 'The Ultimate Performance plan created by Tweak ybx was removed.'
  } catch { Add-ChangeHistory 'Remove Ultimate Performance plan' 'Failed' $false $_.Exception.Message;Show-Notice $_.Exception.Message 'Power plan error' 'Error' }
}
function Restore-SavedSettings {
  if(-not (Test-Path -LiteralPath $script:BackupFile)) { Show-Notice 'No saved settings backup was found.'; return }
  if(-not $RestoreOnStart -and -not (Confirm-Action 'Restore saved settings' 'Restores the registry values and power plan saved before the first tweak. It does not restore removed apps or deleted temporary files.')) { return }
  if(-not (Is-Admin)) { Relaunch-Admin '-RestoreOnStart'; return }
  $data=Get-Content -LiteralPath $script:BackupFile -Raw | ConvertFrom-Json
  try {
    foreach($entry in $data.Registry) {
      if($entry.Exists) {
        New-Item -Path $entry.Path -Force | Out-Null
        $kind=[Microsoft.Win32.RegistryValueKind]$entry.Kind
        Set-ItemProperty -Path $entry.Path -Name $entry.Name -Value $entry.Value -Type $kind
      } elseif(Test-Path -LiteralPath $entry.Path) {
        Remove-ItemProperty -Path $entry.Path -Name $entry.Name -ErrorAction SilentlyContinue
      }
    }
    if($data.PowerScheme) { & powercfg.exe /setactive $data.PowerScheme | Out-Null }
    Remove-Item -LiteralPath $script:BackupFile -Force
    Set-Status 'Saved settings restored.'
    Add-ChangeHistory 'Restore saved settings' 'Completed' $true 'Restored the registry values and power plan saved by Tweak ybx.'
    Show-Notice 'The saved settings were restored.'
  } catch {
    Set-Status 'Could not restore every saved setting.'
    Add-ChangeHistory 'Restore saved settings' 'Failed' $false $_.Exception.Message
    Show-Notice $_.Exception.Message 'Restore error' 'Error'
  }
}
function Scan-TempFolders {
  $folders=@($env:TEMP,(Join-Path $env:WINDIR 'Temp')) | Select-Object -Unique
  $worker={param([string]$FoldersJson)$results=@();$totalFiles=0L;$totalBytes=0L;foreach($folder in @($FoldersJson|ConvertFrom-Json)){if(-not (Test-Path -LiteralPath $folder)){continue};$fileCount=0L;$bytes=0L;Get-ChildItem -LiteralPath $folder -File -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {$fileCount++;$bytes+=[long]$_.Length};$totalFiles+=$fileCount;$totalBytes+=$bytes;$results+=@([pscustomobject]@{Path=[string]$folder;Files=[long]$fileCount;Bytes=$bytes})};[pscustomobject]@{Folders=@($results);TotalFiles=$totalFiles;TotalBytes=$totalBytes;ScannedAt=(Get-Date).ToString('yyyy-MM-dd HH:mm:ss')}}
  $foldersJson=ConvertTo-Json -InputObject @($folders) -Compress
  $script:TempPreview=$null
  if($script:TempScanButton){$script:TempScanButton.Enabled=$false}
  Start-UiBackgroundTask -Name 'temp-scan' -ScriptBlock $worker -Arguments @($foldersJson)
  Set-Status 'Estimating temporary-file counts and sizes in the background...'
}
function Clean-Temp {
  if(-not $script:TempPreview){Show-Notice 'Run Scan temporary files first so you can review the estimated counts and sizes.' 'Scan required' 'Warning';return}
  $folders=@($script:TempPreview.Folders | ForEach-Object {$_.Path})
  $summary='Estimated files: {0}; estimated size: {1}; scan time: {2}.' -f $script:TempPreview.TotalFiles,(Format-ByteCount ([long]$script:TempPreview.TotalBytes)),$script:TempPreview.ScannedAt
  $preview=$summary+[Environment]::NewLine+[Environment]::NewLine+'Folders checked:'+[Environment]::NewLine+(@($script:TempPreview.Folders | ForEach-Object {'{0} - {1} files, {2}' -f $_.Path,$_.Files,(Format-ByteCount ([long]$_.Bytes))}) -join [Environment]::NewLine)+[Environment]::NewLine+[Environment]::NewLine+'This deletes temporary items that are still present in the current user Temp and Windows Temp folders. Files in use or protected by Windows are skipped. Deleted data cannot be restored.'
  if(-not (Confirm-Action 'Review temporary-file cleanup' $preview 'Deleted temporary files cannot be restored. Run another scan afterward to check the remaining size.')){return}
  $worker={param([string]$FoldersJson)$folders=@($FoldersJson|ConvertFrom-Json);$removed=0;foreach($folder in $folders){if(Test-Path -LiteralPath $folder){foreach($item in (Get-ChildItem -LiteralPath $folder -Force -ErrorAction SilentlyContinue)){try{Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop;$removed++}catch{}}}};[pscustomobject]@{Removed=$removed}}
  $foldersJson=ConvertTo-Json -InputObject @($folders) -Compress
  $script:TempPreview=$null
  Start-UiBackgroundTask -Name 'temp-clean' -ScriptBlock $worker -Arguments @($foldersJson)
  Set-Status 'Cleaning the reviewed temporary folders in the background...'
}
function Clear-ShaderCache {
  $cachePath=Join-Path $env:LOCALAPPDATA 'D3DSCache'
  if(-not (Test-Path -LiteralPath $cachePath)) { Show-Notice 'No DirectX shader cache folder was found for this account.'; return }
  $description='Deletes the DirectX shader cache for this account. Windows and games rebuild it; the first game launch afterward may stutter temporarily.'
  if(-not (Confirm-Action 'Clear DirectX shader cache' $description)) { return }
  $worker={param([string]$Path)$files=@(Get-ChildItem -LiteralPath $Path -File -Recurse -Force -ErrorAction SilentlyContinue);$bytes=($files|Measure-Object -Property Length -Sum).Sum;if(-not $bytes){$bytes=0};$removed=0;foreach($item in (Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue)){try{Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop;$removed++}catch{}};[pscustomobject]@{Removed=$removed;FreedMb=[math]::Round($bytes/1MB,1)}}
  Start-UiBackgroundTask -Name 'shader-clean' -ScriptBlock $worker -Arguments @($cachePath)
  Set-Status 'Clearing the DirectX shader cache in the background...'
}

function Get-OldDisplayDrivers {
  $drivers=@(Get-WindowsDriver -Online -All -ErrorAction Stop | Where-Object {$_.ClassName -eq 'Display' -and $_.ProviderName -match '(?i)NVIDIA' -and $_.Driver -match '^oem\d+\.inf$'})
  $active=@(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue | Where-Object {$_.DeviceClass -eq 'DISPLAY'} | ForEach-Object {$_.InfName})
  $groups=@($drivers | Group-Object ProviderName)
  $latest=@{}
  foreach($group in $groups) {
    $versions=@($group.Group | ForEach-Object {try {[version]$_.Version} catch {[version]'0.0'}} | Sort-Object -Descending)
    if($versions.Count){$latest[$group.Name]=[string]$versions[0]}
  }
  $result=@()
  foreach($driver in $drivers) {
    $version='0.0';try {$version=[string]([version]$driver.Version)} catch {}
    $isActive=$active -contains $driver.Driver
    $isOld=($latest.ContainsKey($driver.ProviderName) -and ([version]$version -lt [version]$latest[$driver.ProviderName]))
    if($isOld -and -not $isActive) {
      $path=[string]$driver.OriginalFileName
      $result+=@{PublishedName=[string]$driver.Driver;Provider=[string]$driver.ProviderName;Version=$version;Date=[string]$driver.Date;Path=$path;Folder=$(if($path){Split-Path -Parent $path}else{''})}
    }
  }
  return @($result | Sort-Object Provider,Version -Descending)
}
function Refresh-DriverList {
  Set-Status 'Scanning NVIDIA driver packages in the background...'
  Start-UiBackgroundTask -Name 'drivers' -ScriptBlock $script:DriverInventoryWorker
}
function Apply-DriverInventory($Payload) {
  $script:DriverCandidates=@($Payload.Drivers)
  $script:DriverList.Items.Clear()
  foreach($driver in $script:DriverCandidates) {
    $row=New-Object System.Windows.Forms.ListViewItem($driver.PublishedName)
    [void]$row.SubItems.Add($driver.Provider);[void]$row.SubItems.Add($driver.Version);[void]$row.SubItems.Add($driver.Path)
    $row.Tag=$driver;[void]$script:DriverList.Items.Add($row)
  }
  $script:DriverStatus.Text=('Review candidates: {0}. The currently bound display driver and newest version per provider are excluded.' -f $script:DriverCandidates.Count)
  Set-Status 'Display driver scan finished. Review each path before removal.'
}
function Remove-SelectedDisplayDrivers {
  $selected=@($script:DriverList.CheckedItems | ForEach-Object {$_.Tag})
  if(-not $selected.Count){Show-Notice 'Select one or more reviewed older display driver packages first.';return}
  $details=@($selected | ForEach-Object {'{0} | {1} | version {2} | {3}' -f $_.PublishedName,$_.Provider,$_.Version,$_.Path})
  if(-not (Confirm-Action 'Remove selected display drivers' ('PnPUtil will remove only these packages without the force option. This can remove rollback drivers or affect a GPU. Verify the paths and keep a current installer first.'+[Environment]::NewLine+[Environment]::NewLine+($details -join [Environment]::NewLine)))){return}
  if(-not (Is-Admin)){Show-Notice 'Close this window and reopen Tweak ybx as Administrator, then scan and select the packages again.' 'Administrator permission required' 'Warning';return}
  $script:PendingDriverRemovalJson=ConvertTo-Json -InputObject @($selected) -Depth 5 -Compress
  $prepare={try{Checkpoint-Computer -Description 'Tweak ybx - Before driver cleanup' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop;[pscustomobject]@{Created=$true}}catch{[pscustomobject]@{Created=$false}}}
  Start-UiBackgroundTask -Name 'driver-prepare' -ScriptBlock $prepare
  Set-Status 'Creating a restore point before driver cleanup in the background...'
}
function Open-SelectedDriverLocation {
  $selected=@($script:DriverList.SelectedItems | ForEach-Object {$_.Tag})
  if(-not $selected.Count){Show-Notice 'Select a driver row first.';return}
  $path=[string]$selected[0].Path
  if(-not (Test-Path -LiteralPath $path)){Show-Notice ('Windows did not return a browsable INF path for this package. Published name: '+$selected[0].PublishedName);return}
  if(Confirm-Action 'Open driver files' ('Opens File Explorer at the reported INF file so you can inspect its folder. No files are changed.'+[Environment]::NewLine+$path)){Start-Process explorer.exe -ArgumentList ('/select,"{0}"' -f $path)}
}

function Get-DisabledStartupRecords {
  if(-not (Test-Path -LiteralPath $script:StartupBackupFile)) { return @() }
  try { return @(Get-Content -LiteralPath $script:StartupBackupFile -Raw | ConvertFrom-Json) } catch { return @() }
}
function Save-DisabledStartupRecords($Records) {
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  if(@($Records).Count -eq 0) { Remove-Item -LiteralPath $script:StartupBackupFile -Force -ErrorAction SilentlyContinue; return }
  ConvertTo-Json -InputObject @($Records) -Depth 8 | Set-Content -LiteralPath $script:StartupBackupFile -Encoding UTF8
}
function Get-StartupEntries {
  $entries=@()
  $runPath='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  if(Test-Path -LiteralPath $runPath) {
    $key=Get-Item -LiteralPath $runPath
    foreach($name in $key.GetValueNames()) {
      if([string]::IsNullOrWhiteSpace($name)) { continue }
      $entries+=@{Name=$name;Location='Current user Run';Command=[string]$key.GetValue($name,$null,'DoNotExpandEnvironmentNames');Kind='Registry';RegistryPath=$runPath;Value=$key.GetValue($name,$null,'DoNotExpandEnvironmentNames');ValueKind=$key.GetValueKind($name).ToString();FilePath='';Enabled=$true;Identity=('Registry|{0}|{1}' -f $runPath,$name)}
    }
  }
  $startupFolder=Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
  if(Test-Path -LiteralPath $startupFolder) {
    foreach($file in (Get-ChildItem -LiteralPath $startupFolder -File -ErrorAction SilentlyContinue)) {
      $entries+=@{Name=$file.BaseName;Location='Current user Startup folder';Command=$file.Name;Kind='File';RegistryPath='';Value='';ValueKind='';FilePath=$file.FullName;Enabled=$true;Identity=('File|{0}' -f $file.FullName)}
    }
  }
  foreach($record in (Get-DisabledStartupRecords)) {
    $entries+=@{Name=[string]$record.Name;Location=[string]$record.Location;Command=[string]$record.Command;Kind=[string]$record.Kind;RegistryPath=[string]$record.RegistryPath;Value=$record.Value;ValueKind=[string]$record.ValueKind;FilePath=[string]$record.FilePath;DisabledPath=[string]$record.DisabledPath;Enabled=$false;Identity=[string]$record.Identity}
  }
  return @($entries | Sort-Object @{Expression='Enabled';Descending=$true},Name)
}
function Render-StartupList {
  $filter=$script:StartupSearch.Text.Trim()
  $script:StartupList.BeginUpdate();$script:StartupList.Items.Clear()
  foreach($entry in $script:StartupEntries) {
    if($filter -and $entry.Name -notlike "*$filter*" -and $entry.Command -notlike "*$filter*") { continue }
    $row=New-Object System.Windows.Forms.ListViewItem($entry.Name)
    [void]$row.SubItems.Add($(if($entry.Enabled){'Enabled'}else{'Disabled'}))
    [void]$row.SubItems.Add($entry.Location)
    [void]$row.SubItems.Add($entry.Command)
    $row.Tag=$entry
    if(-not $entry.Enabled) { $row.ForeColor=[System.Drawing.Color]::FromArgb(150,160,174) }
    [void]$script:StartupList.Items.Add($row)
  }
  $script:StartupList.EndUpdate()
  $enabled=@($script:StartupEntries | Where-Object {$_.Enabled}).Count
  $disabled=@($script:StartupEntries | Where-Object {-not $_.Enabled}).Count
  $script:StartupCountLabel.Text=('Enabled: {0} | Disabled by Tweak ybx: {1}' -f $enabled,$disabled)
}
function New-StartupInventoryWorker {
  return {
    param([string]$BackupPath)
    $entries=@();$runPath='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    if(Test-Path -LiteralPath $runPath) {
      $key=Get-Item -LiteralPath $runPath
      foreach($name in $key.GetValueNames()) {
        if([string]::IsNullOrWhiteSpace($name)){continue}
        $value=$key.GetValue($name,$null,'DoNotExpandEnvironmentNames')
        $entries+=@{Name=$name;Location='Current user Run';Command=[string]$value;Kind='Registry';RegistryPath=$runPath;Value=$value;ValueKind=$key.GetValueKind($name).ToString();FilePath='';Enabled=$true;Identity=('Registry|{0}|{1}' -f $runPath,$name)}
      }
    }
    $folder=Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
    if(Test-Path -LiteralPath $folder){foreach($file in (Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue)){$entries+=@{Name=$file.BaseName;Location='Current user Startup folder';Command=$file.Name;Kind='File';RegistryPath='';Value='';ValueKind='';FilePath=$file.FullName;Enabled=$true;Identity=('File|{0}' -f $file.FullName)}}}
    if(Test-Path -LiteralPath $BackupPath){try{foreach($record in @(Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json)){$entries+=@{Name=[string]$record.Name;Location=[string]$record.Location;Command=[string]$record.Command;Kind=[string]$record.Kind;RegistryPath=[string]$record.RegistryPath;Value=$record.Value;ValueKind=[string]$record.ValueKind;FilePath=[string]$record.FilePath;DisabledPath=[string]$record.DisabledPath;Enabled=$false;Identity=[string]$record.Identity}}}catch{}}
    [pscustomobject]@{Entries=@($entries | Sort-Object @{Expression='Enabled';Descending=$true},Name)}
  }
}
function Refresh-StartupList {
  Set-Status 'Refreshing startup inventory in the background...'
  Start-UiBackgroundTask -Name 'startup' -ScriptBlock $script:StartupInventoryWorker -Arguments @($script:StartupBackupFile)
}
function Apply-StartupInventory($Payload) {
  $script:StartupEntries=@($Payload.Entries)
  Render-StartupList
  if(-not $script:StartupComparisonReady) {
    $enabled=@($script:StartupEntries | Where-Object {$_.Enabled}).Count
    $script:StartupBefore.Text=('Before: {0} enabled at sign-in' -f $enabled)
    $script:StartupAfter.Text='After: use Disable or Restore to compare.'
    $script:StartupComparisonReady=$true
  }
  Update-DashboardCounts
  Set-Status 'Startup inventory refreshed.'
}
function Disable-SelectedStartup {
  $selected=@($script:StartupList.CheckedItems | ForEach-Object {$_.Tag} | Where-Object {$_.Enabled})
  if($selected.Count -eq 0) { Show-Notice 'Check one or more enabled startup entries first.'; return }
  if(-not (Confirm-Action 'Disable startup items' ('Disables '+$selected.Count+' selected items for this Windows account. Their saved copies can be restored from this tab.'))) { return }
  $before=@($script:StartupEntries | Where-Object {$_.Enabled}).Count
  $records=@(Get-DisabledStartupRecords);$done=0
  foreach($entry in $selected) {
    try {
      $record=@{Name=$entry.Name;Location=$entry.Location;Command=$entry.Command;Kind=$entry.Kind;RegistryPath=$entry.RegistryPath;Value=$entry.Value;ValueKind=$entry.ValueKind;FilePath=$entry.FilePath;DisabledPath='';Identity=$entry.Identity}
      if($entry.Kind -eq 'Registry') { Remove-ItemProperty -LiteralPath $entry.RegistryPath -Name $entry.Name -ErrorAction Stop }
      else {
        $disabledFolder=Join-Path $script:StateDir 'StartupDisabled'
        New-Item -ItemType Directory -Path $disabledFolder -Force | Out-Null
        $target=Join-Path $disabledFolder (([guid]::NewGuid().ToString())+'_'+[IO.Path]::GetFileName($entry.FilePath))
        Move-Item -LiteralPath $entry.FilePath -Destination $target -ErrorAction Stop
        $record.DisabledPath=$target
      }
      $records+=@($record);$done++
    } catch { }
  }
  Save-DisabledStartupRecords $records
  Refresh-StartupList
  Update-Dashboard
  $after=[Math]::Max(0,$before-$done)
  $script:StartupBefore.Text=('Before: {0} enabled at sign-in' -f $before)
  $script:StartupAfter.Text=('After:  {0} enabled | {1} disabled' -f $after,$done)
  Set-Status ('Startup changes complete. Disabled: {0}.' -f $done)
  Add-ChangeHistory 'Disable startup items' 'Completed' $false ('Disabled {0} selected startup item(s) for this Windows account.' -f $done)
}
function Restore-SelectedStartup {
  $selected=@($script:StartupList.CheckedItems | ForEach-Object {$_.Tag} | Where-Object {-not $_.Enabled})
  if($selected.Count -eq 0) { Show-Notice 'Check one or more disabled entries first.'; return }
  if(-not (Confirm-Action 'Restore startup items' ('Re-enables '+$selected.Count+' selected items so they start automatically for this Windows account.'))) { return }
  $before=@($script:StartupEntries | Where-Object {$_.Enabled}).Count
  $records=@(Get-DisabledStartupRecords);$restored=0
  foreach($entry in $selected) {
    try {
      if($entry.Kind -eq 'Registry') {
        if(-not (Test-Path -LiteralPath $entry.RegistryPath)) { New-Item -Path $entry.RegistryPath -Force | Out-Null }
        $key=Get-Item -LiteralPath $entry.RegistryPath
        if($key.GetValueNames() -contains $entry.Name) { continue }
        New-ItemProperty -LiteralPath $entry.RegistryPath -Name $entry.Name -Value $entry.Value -PropertyType $entry.ValueKind -Force | Out-Null
      } else {
        if(Test-Path -LiteralPath $entry.FilePath) { continue }
        Move-Item -LiteralPath $entry.DisabledPath -Destination $entry.FilePath -ErrorAction Stop
      }
      $records=@($records | Where-Object {$_.Identity -ne $entry.Identity});$restored++
    } catch { }
  }
  Save-DisabledStartupRecords $records
  Refresh-StartupList
  Update-Dashboard
  $after=$before+$restored
  $script:StartupBefore.Text=('Before: {0} enabled at sign-in' -f $before)
  $script:StartupAfter.Text=('After:  {0} enabled | {1} restored' -f $after,$restored)
  Set-Status ('Startup restore complete. Restored: {0}.' -f $restored)
  Add-ChangeHistory 'Restore startup items' 'Completed' $false ('Restored {0} startup item(s) for this Windows account.' -f $restored)
}

function Get-InstalledApps {
  $results=@()
  $seen=@{}
  $registryPaths=@(
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
  )
  foreach($registryPath in $registryPaths) {
    foreach($app in (Get-ItemProperty -Path $registryPath -ErrorAction SilentlyContinue)) {
      if([string]::IsNullOrWhiteSpace([string]$app.DisplayName) -or $app.SystemComponent -eq 1 -or $app.ReleaseType) { continue }
      $name=[string]$app.DisplayName
      $identity=('{0}|{1}|{2}' -f $name,$app.Publisher,$app.DisplayVersion).ToLowerInvariant()
      if($seen.ContainsKey($identity)) { continue }
      $seen[$identity]=$true
      $protected=($name -match '^(Microsoft Edge|Microsoft Edge Update|Microsoft Edge WebView2 Runtime|Microsoft .NET Runtime|Microsoft .NET Desktop Runtime|Microsoft Visual C\+\+|Windows Security|Microsoft Store|App Installer)$')
      $results+=@{Name=$name;Publisher=[string]$app.Publisher;Version=[string]$app.DisplayVersion;Type='Desktop';UninstallString=[string]$app.UninstallString;PackageFullName='';Protected=$protected;CanRemove=(-not $protected -and -not [string]::IsNullOrWhiteSpace([string]$app.UninstallString))}
    }
  }
  try {
    foreach($app in (Get-AppxPackage -ErrorAction SilentlyContinue)) {
      if($app.IsFramework -or $app.IsResourcePackage -or $app.NonRemovable) { continue }
      $name=[string]$app.Name
      $protected=($name -match '^(Microsoft\.WindowsStore|Microsoft\.DesktopAppInstaller|Microsoft\.SecHealthUI|Microsoft\.Windows\.StartMenuExperienceHost|Microsoft\.Windows\.ShellExperienceHost|Microsoft\.AAD\.BrokerPlugin|Microsoft\.VCLibs|Microsoft\.NET\.Native|Microsoft\.MicrosoftEdge|Microsoft\.EdgeWebView)$')
      $displayName=$name
      if($app.PackageFullName -match '^(Microsoft\.MicrosoftEdge|Microsoft\.EdgeWebView)') { $protected=$true }
      $identity=('store|{0}' -f $app.PackageFullName).ToLowerInvariant()
      if($seen.ContainsKey($identity)) { continue }
      $seen[$identity]=$true
      $results+=@{Name=$displayName;Publisher=[string]$app.Publisher;Version=[string]$app.Version;Type='Store app';UninstallString='';PackageFullName=[string]$app.PackageFullName;Protected=$protected;CanRemove=(-not $protected)}
    }
  } catch { }
  return @($results | Sort-Object Name,Type)
}
function New-AppPlaceholder([string]$Name,[int]$Size=24) {
  $Size=[Math]::Max(16,$Size)
  $image=New-Object System.Drawing.Bitmap($Size,$Size);$graphics=[System.Drawing.Graphics]::FromImage($image)
  try {
    $graphics.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $seed=$Name.GetHashCode() -band 0x7fffffff;$color=[System.Drawing.Color]::FromArgb(255,(55+($seed -band 63)),(100+(($seed -shr 3) -band 63)),(165+(($seed -shr 7) -band 63)))
    $backgroundBrush=New-Object System.Drawing.SolidBrush($color);$graphics.FillEllipse($backgroundBrush,0,0,($Size-1),($Size-1));$backgroundBrush.Dispose()
    $letters=($Name -replace '[^A-Za-z0-9]','').ToUpperInvariant();if($letters.Length -gt 2){$letters=$letters.Substring(0,2)};if(-not $letters){$letters='APP'}
    $fontSize=[Math]::Max(6,[Math]::Round($Size*0.29,1));$font=New-Object System.Drawing.Font('Segoe UI Semibold',$fontSize,[System.Drawing.FontStyle]::Bold);$brush=New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $graphics.DrawString($letters,$font,$brush,(New-Object System.Drawing.RectangleF(1,($Size*0.16),($Size-2),($Size*0.68))))
    $font.Dispose();$brush.Dispose()
  } finally { $graphics.Dispose() }
  return $image
}
function Request-AppIcon($App,$Tile) {
  $appKey=[string]$App.Key
  if($script:LoadedIcons.ContainsKey($appKey) -or $script:RequestedIcons.ContainsKey($appKey)){return}
  $iconSize=[Math]::Max(16,[int][Math]::Round(24*$script:CatalogZoom*$script:AppZoom/10000.0))
  $cacheDir=Join-Path $script:StateDir 'AppIcons'
  try { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null } catch { return }
  $md5=[Security.Cryptography.MD5]::Create();$hash=[BitConverter]::ToString($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes([string]$App.Key))).Replace('-','');$md5.Dispose()
  $cacheFile=Join-Path $cacheDir ($hash+'.bin')
  if(Test-Path -LiteralPath $cacheFile) {
    try { $stream=[IO.File]::OpenRead($cacheFile);$source=[Drawing.Image]::FromStream($stream);$copy=New-Object Drawing.Bitmap($source,$iconSize,$iconSize);$source.Dispose();$stream.Dispose();if(-not $Tile.IsDisposed){$old=$Tile.Image;$Tile.Image=$copy;if($old){$old.Dispose()};$script:LoadedIcons[$appKey]=$true};return } catch { }
  }
  $script:RequestedIcons[$appKey]=$true
  try {
    if(-not $App.Website){return};$site=[Uri]$App.Website;if($site.Scheme -ne 'https' -or -not $site.Host){return};$uri=[Uri]::new(('https://www.google.com/s2/favicons?domain={0}&sz=64' -f [Uri]::EscapeDataString($site.Host)))
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    $client=New-Object System.Net.WebClient;$cacheRef=$cacheFile;$keyRef=[string]$App.Key
    $handler={
      param($sender,$eventArgs)
      try {
        if($eventArgs.Error -or $eventArgs.Cancelled -or -not $eventArgs.Result -or $eventArgs.Result.Length -lt 16){return}
        [IO.File]::WriteAllBytes($cacheRef,$eventArgs.Result)
        $mem=[IO.MemoryStream]::new($eventArgs.Result);$source=[Drawing.Image]::FromStream($mem);$size=[Math]::Max(16,[int][Math]::Round(24*$script:CatalogZoom*$script:AppZoom/10000.0));$copy=New-Object Drawing.Bitmap($source,$size,$size);$source.Dispose();$mem.Dispose()
        if($script:CatalogContent -and -not $script:CatalogContent.IsDisposed){$invoke={if($script:CatalogContent -and -not $script:CatalogContent.IsDisposed){foreach($candidate in $script:CatalogContent.Controls){if($candidate.Tag -and [string]$candidate.Tag.Key -eq $keyRef){$old=$candidate.Image;$candidate.Image=$copy;if($old){$old.Dispose()};$script:LoadedIcons[$keyRef]=$true;break}}}}.GetNewClosure();$null=$script:CatalogContent.BeginInvoke([Action]$invoke)}
      } catch { } finally { $sender.Dispose() }
    }.GetNewClosure()
    $client.add_DownloadDataCompleted($handler);$client.DownloadDataAsync($uri)
  } catch { }
}
function Refresh-CatalogSelectionCount {
  if($script:CatalogSelectionLabel){$script:CatalogSelectionLabel.Text=('Selected apps: {0}' -f $script:CatalogSelected.Count)}
}
function Test-CatalogSearchMatch([string]$Value,[string]$Query) {
  if([string]::IsNullOrWhiteSpace($Query)){return $true}
  $pattern='*'+[System.Management.Automation.WildcardPattern]::Escape($Query)+'*'
  return ($Value -like $pattern)
}
function Load-VisibleCatalogIcons {
  if(-not $script:CatalogGrid -or -not $script:Form.Visible -or $tabs.SelectedTab -ne $installTab){return}
  $viewport=New-Object System.Drawing.Rectangle(0,0,$script:CatalogViewport.ClientSize.Width,$script:CatalogViewport.ClientSize.Height)
  foreach($tile in $script:CatalogContent.Controls){if($tile.Tag -and $tile.Bounds.IntersectsWith($viewport)){Request-AppIcon $tile.Tag $tile}}
}
function Set-CatalogZoom([int]$Delta) {
  $newZoom=[Math]::Max(70,[Math]::Min(150,$script:CatalogZoom+$Delta))
  if($newZoom -eq $script:CatalogZoom){return}
  $oldScrollX=0;$oldScrollY=0;if($script:CatalogHScroll){$oldScrollX=$script:CatalogHScroll.Value};if($script:CatalogVScroll){$oldScrollY=$script:CatalogVScroll.Value}
  $script:CatalogZoom=$newZoom
  if($script:CatalogZoomLabel){$script:CatalogZoomLabel.Text=('{0}%' -f $newZoom)}
  Render-AppCatalog
  Set-CatalogGridScroll $oldScrollX $oldScrollY
}
function Invoke-CatalogWheel($Sender,$EventArgs) {
  if(([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Control) -ne 0) {
    if($EventArgs.Delta -gt 0){Set-AppZoom 10}else{Set-AppZoom -10}
    return
  }
  if(-not $script:CatalogVScroll){return}
  if(([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Shift) -ne 0){Set-CatalogGridScroll ($script:CatalogHScroll.Value-[int]($EventArgs.Delta/120)*$script:CatalogHScroll.SmallChange) $script:CatalogVScroll.Value;return}
  $current=$script:CatalogVScroll.Value
  $maximum=$script:CatalogVScroll.Maximum-$script:CatalogVScroll.LargeChange+1
  $step=[Math]::Max(36,[int][Math]::Round(54*$script:CatalogZoom*$script:AppZoom/10000.0))
  $target=[Math]::Max(0,[Math]::Min($maximum,$current-[int]($EventArgs.Delta/120)*$step))
  Set-CatalogGridScroll $script:CatalogHScroll.Value $target
}
function Set-CatalogGridScroll([int]$X,[int]$Y) {
  if(-not $script:CatalogHScroll -or -not $script:CatalogVScroll){return}
  $maxX=[Math]::Max(0,$script:CatalogHScroll.Maximum-$script:CatalogHScroll.LargeChange+1)
  $maxY=[Math]::Max(0,$script:CatalogVScroll.Maximum-$script:CatalogVScroll.LargeChange+1)
  $script:CatalogHScroll.Value=[Math]::Max(0,[Math]::Min($maxX,$X))
  $script:CatalogVScroll.Value=[Math]::Max(0,[Math]::Min($maxY,$Y))
  Apply-CatalogGridScroll
  Load-VisibleCatalogIcons
}
function Apply-CatalogGridScroll {
  if(-not $script:CatalogGrid -or -not $script:CatalogContent){return}
  $script:CatalogContent.SuspendLayout()
  foreach($tile in $script:CatalogContent.Controls){
    if(-not $tile.Tag){continue}
    $position=$script:CatalogTilePositions[[string]$tile.Tag.Key]
    if($position){$tile.Location=New-Object System.Drawing.Point(($position.X-$script:CatalogHScroll.Value),($position.Y-$script:CatalogVScroll.Value))}
  }
  $script:CatalogContent.ResumeLayout($false)
}
function Set-CatalogGridLayout {
  if(-not $script:CatalogGrid -or -not $script:CatalogContent){return}
  $scrollX=0;$scrollY=0;if($script:CatalogHScroll){$scrollX=$script:CatalogHScroll.Value};if($script:CatalogVScroll){$scrollY=$script:CatalogVScroll.Value}
  $barWidth=[System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth;$barHeight=[System.Windows.Forms.SystemInformation]::HorizontalScrollBarHeight
  $viewportWidth=[Math]::Max(120,$script:CatalogGrid.ClientSize.Width-$barWidth)
  $viewportHeight=[Math]::Max(120,$script:CatalogGrid.ClientSize.Height)
  $script:CatalogViewport.Location=New-Object System.Drawing.Point(0,0);$script:CatalogViewport.Size=New-Object System.Drawing.Size($viewportWidth,$viewportHeight)
  $script:CatalogVScroll.Location=New-Object System.Drawing.Point($viewportWidth,0);$script:CatalogVScroll.Size=New-Object System.Drawing.Size($barWidth,$viewportHeight)
  $script:CatalogHScroll.Location=New-Object System.Drawing.Point($script:CatalogGrid.Left,($script:CatalogGrid.Top+$viewportHeight));$script:CatalogHScroll.Size=New-Object System.Drawing.Size($viewportWidth,[Math]::Max(22,$barHeight))
  if($script:CatalogHScrollTrack){$script:CatalogHScrollTrack.Location=$script:CatalogHScroll.Location;$script:CatalogHScrollTrack.Size=$script:CatalogHScroll.Size;$script:CatalogHScrollTrack.BringToFront();$script:CatalogHScrollTrack.Invalidate()}
  $script:CatalogVScroll.Anchor='Top,Bottom,Right';$script:CatalogHScroll.Anchor='Bottom,Left,Right'
  $availableWidth=[Math]::Max(120,$viewportWidth-12)
  $scale=$script:CatalogZoom*$script:AppZoom/10000.0
  $tileHeight=[Math]::Max(34,[int][Math]::Round(48*$scale))
  $desiredWidth=[Math]::Max(96,[int][Math]::Round(160*$scale))
  $cellWidth=$desiredWidth+12;$visibleColumns=[Math]::Max(1,[int][Math]::Floor($availableWidth/[double]$cellWidth))
  $tileWidth=[Math]::Min($desiredWidth,[Math]::Max(80,[int][Math]::Floor($availableWidth/[double]$visibleColumns)-12))
  $cellWidth=$tileWidth+12;$columns=$visibleColumns;$rowHeight=$tileHeight+8;$tileIndex=0
  $script:CatalogContent.SuspendLayout()
  $script:CatalogTilePositions=@{}
  foreach($tile in $script:CatalogContent.Controls) {
    if(-not $tile.Tag){continue}
    $tile.Size=New-Object System.Drawing.Size($tileWidth,$tileHeight)
    $column=$tileIndex%$columns;$row=[int][Math]::Floor($tileIndex/[double]$columns)
    $position=New-Object System.Drawing.Point((6+$column*$cellWidth),(6+$row*$rowHeight))
    $script:CatalogTilePositions[[string]$tile.Tag.Key]=$position
    $tile.Location=$position
    $tileIndex++
  }
  $rows=[Math]::Max(1,[int][Math]::Ceiling($tileIndex/[double]$columns))
  $contentWidth=6+($columns*$cellWidth)-6;$contentHeight=6+($rows*$rowHeight)-8
  $script:CatalogContent.Location=New-Object System.Drawing.Point(0,0);$script:CatalogContent.Size=New-Object System.Drawing.Size($contentWidth,$contentHeight)
  $script:CatalogHScroll.Minimum=0;$script:CatalogHScroll.SmallChange=[Math]::Max(1,$cellWidth);$script:CatalogHScroll.LargeChange=[Math]::Max(1,$viewportWidth);$script:CatalogHScroll.Maximum=[Math]::Max(0,$contentWidth-1)
  $script:CatalogVScroll.Minimum=0;$script:CatalogVScroll.SmallChange=[Math]::Max(1,$rowHeight);$script:CatalogVScroll.LargeChange=[Math]::Max(1,$viewportHeight);$script:CatalogVScroll.Maximum=[Math]::Max(0,$contentHeight-1)
  $maxX=[Math]::Max(0,$script:CatalogHScroll.Maximum-$script:CatalogHScroll.LargeChange+1);$maxY=[Math]::Max(0,$script:CatalogVScroll.Maximum-$script:CatalogVScroll.LargeChange+1)
  $script:CatalogHScroll.Enabled=($maxX -gt 0);$script:CatalogVScroll.Enabled=($maxY -gt 0)
  if($script:CatalogHScrollTrack){$script:CatalogHScrollTrack.Visible=$true;$script:CatalogHScrollTrack.Enabled=($maxX -gt 0);if($maxX -gt 0){$script:CatalogHScrollTrack.Cursor=[System.Windows.Forms.Cursors]::Hand}else{$script:CatalogHScrollTrack.Cursor=[System.Windows.Forms.Cursors]::Default}}
  $script:CatalogVScroll.BringToFront();if($script:CatalogHScrollTrack){$script:CatalogHScrollTrack.BringToFront()}
  $script:CatalogContent.ResumeLayout($true)
  Set-CatalogGridScroll $scrollX $scrollY
}
function Render-AppCatalog {
  if(-not $script:CatalogGrid -or -not $script:Catalog){return}
  $script:CatalogGrid.SuspendLayout()
  foreach($control in @($script:CatalogContent.Controls)){if($control.Image){$control.Image.Dispose()};$control.Dispose()}
  $script:LoadedIcons=@{}
  $query=$script:CatalogSearch.Text.Trim()
  $visible=@($script:Catalog | Where-Object {
    $categoryProperty=$_.PSObject.Properties['Category']
    $installed=Test-CatalogAppInstalled ([string]$_.Name);$favorite=$script:FavoriteKeys.ContainsKey([string]$_.Key);$hasUpdate=$script:CatalogUpdateIds.ContainsKey([string]$_.Winget)
    ($script:CatalogCategory -eq 'All' -or ($categoryProperty -and $categoryProperty.Value -eq $script:CatalogCategory)) -and
    (-not $query -or (Test-CatalogSearchMatch -Value ([string]$_.Name) -Query $query) -or (Test-CatalogSearchMatch -Value ([string]$_.Description) -Query $query) -or (Test-CatalogSearchMatch -Value ([string]$_.Winget) -Query $query)) -and
    (-not $script:CatalogInstalledOnly -or $installed) -and (-not $script:CatalogFavoritesOnly -or $favorite) -and (-not $script:CatalogUpdatesOnly -or $hasUpdate)
  })
  if($script:CatalogHScroll){$script:CatalogHScroll.Value=0};if($script:CatalogVScroll){$script:CatalogVScroll.Value=0}
  $scale=$script:CatalogZoom*$script:AppZoom/10000.0
  $tileHeight=[Math]::Max(34,[int][Math]::Round(48*$scale))
  $iconSize=[Math]::Max(16,[int][Math]::Round(24*$scale))
  $tileFontSize=[Math]::Max(7,[Math]::Round(9*$scale,1))
  foreach($app in $visible) {
    $displayName=[string]$app.Name;if($script:FavoriteKeys.ContainsKey([string]$app.Key)){$displayName='* '+$displayName}
    $tile=New-Button $displayName 0 0 136
    $tile.Size=New-Object System.Drawing.Size(136,$tileHeight);$tile.Font=New-Object System.Drawing.Font('Segoe UI',[single]$tileFontSize);$tile.AutoEllipsis=$true;$tile.TextImageRelation=[System.Windows.Forms.TextImageRelation]::ImageBeforeText;$tile.ImageAlign=[System.Drawing.ContentAlignment]::MiddleLeft;$tile.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft;$tile.Padding=New-Object System.Windows.Forms.Padding(6,2,3,2);$tile.Tag=$app;$tile.Image=New-AppPlaceholder $app.Name $iconSize
    $tile.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
    if($script:CatalogSelected.ContainsKey($app.Key)){$tile.BackColor=[Drawing.Color]::FromArgb(44,91,150)}
  $tooltip=[string]$app.Description;if($tooltip.Length -gt 180){$tooltip=$tooltip.Substring(0,177)+'...'};if($app.Foss){$tooltip+=' (Free and open source software.)'}
    if($tooltip){$script:CatalogTips.SetToolTip($tile,$tooltip)}
    $menu=New-Object System.Windows.Forms.ContextMenuStrip;$favoriteMenuItem=New-Object System.Windows.Forms.ToolStripMenuItem
    if($script:FavoriteKeys.ContainsKey([string]$app.Key)){$favoriteMenuItem.Text='Remove from favorites'}else{$favoriteMenuItem.Text='Add to favorites'}
    $favoriteMenuItem.Tag=$app
    $favoriteMenuItem.Add_Click({param($sender,$eventArgs)$favoriteApp=$sender.Tag;$key=[string]$favoriteApp.Key;if($script:FavoriteKeys.ContainsKey($key)){$script:FavoriteKeys.Remove($key)}else{$script:FavoriteKeys[$key]=$true};try{New-Item -ItemType Directory -Path $script:StateDir -Force|Out-Null;ConvertTo-Json -InputObject @($script:FavoriteKeys.Keys) -Depth 3|Set-Content -LiteralPath $script:FavoriteAppsFile -Encoding UTF8}catch{Set-Status ('Could not save favorites: '+$_.Exception.Message)};Render-AppCatalog})
    [void]$menu.Items.Add($favoriteMenuItem);$tile.ContextMenuStrip=$menu
    $tile.Add_Click({
      param($sender,$eventArgs)
      $selectedApp=$sender.Tag
      if($script:CatalogSelected.ContainsKey($selectedApp.Key)){$script:CatalogSelected.Remove($selectedApp.Key)|Out-Null;$sender.BackColor=[Drawing.Color]::FromArgb(45,57,74)}
      else{$script:CatalogSelected[$selectedApp.Key]=$selectedApp;$sender.BackColor=[Drawing.Color]::FromArgb(44,91,150)}
      if($script:CatalogDetailsLabel){$description=[string]$selectedApp.Description;if(-not $description){$description='No description is available for this app.'};$script:CatalogDetailsLabel.Text=([string]$selectedApp.Name+': '+$description)}
      Refresh-CatalogSelectionCount
    })
    [void]$script:CatalogContent.Controls.Add($tile)
  }
  Set-CatalogGridLayout
  $script:CatalogGrid.ResumeLayout()
  Load-VisibleCatalogIcons
  if($script:CatalogResultsLabel){$suffix='';if($script:CatalogUpdatesScanned){$suffix=' | WinGet updates: '+$script:CatalogUpdateIds.Count};$script:CatalogResultsLabel.Text=('{0} applications shown | {1} in catalog{2}' -f $visible.Count,$script:Catalog.Count,$suffix)}
  Refresh-CatalogSelectionCount
}
function Get-CatalogPackageId($App,[string]$Manager) {
  if($Manager -eq 'WinGet'){$id=[string]$App.Winget}else{$id=[string]$App.Chocolatey}
  if($id -eq 'na' -or $id -notmatch '^[A-Za-z0-9._:+-]+$'){return $null}
  return $id
}
function Start-CatalogPackageJob([string]$Action,[object[]]$Apps,[string]$Manager) {
  if($Action -ne 'UpgradeAll' -and (-not $Apps -or $Apps.Count -eq 0)){Show-Notice 'Select one or more app cards first.';return}
  $command=if($Manager -eq 'WinGet'){'winget.exe'}else{'choco.exe'}
  if(-not (Get-Command $command -ErrorAction SilentlyContinue)){Show-Notice ($command+' is not installed or is unavailable. Install the package manager first, then try again.') 'Package manager unavailable' 'Warning';return}
  $supported=@();$unsupported=0
  if($Action -ne 'UpgradeAll') {foreach($app in $Apps){$id=Get-CatalogPackageId $app $Manager;if($id -and $Action -eq 'Uninstall' -and ($id -match '^(Microsoft\.Edge|Microsoft\.EdgeWebView2Runtime|Microsoft\.WindowsStore|Microsoft\.DesktopAppInstaller|Microsoft\.VCLibs|Microsoft\.DotNet|Microsoft\.WindowsAppRuntime)' -or $id -match '^(vcredist|dotnet)')){$unsupported++;continue};if($id){$supported+=@{Name=[string]$app.Name;Id=$id}}else{$unsupported++}}}
  if($Action -ne 'UpgradeAll' -and $supported.Count -eq 0){Show-Notice ('None of the selected applications have a '+$Manager+' package ID. Switch package manager or use the publisher website.');return}
  $actionName=switch($Action){'Install'{'Install or upgrade selected apps'}'Upgrade'{'Upgrade selected apps'}'Uninstall'{'Uninstall selected apps'}'UpgradeAll'{'Upgrade all packages'}}
  $details=switch($Action){'Install'{'Installs selected applications, or upgrades them if already installed.'}'Upgrade'{'Checks and installs available updates for the selected packages.'}'Uninstall'{'Removes selected packages. App data may be removed, and this cannot be undone with System Restore.'}'UpgradeAll'{'Upgrades every package the selected package manager detects, including apps not listed in this catalog.'}}
  $labels=@($supported | Select-Object -First 16 | ForEach-Object {"$($_.Name) [$($_.Id)]"});if($supported.Count -gt $labels.Count){$labels+=('...and {0} more' -f ($supported.Count-$labels.Count))}
  $message=$details+[Environment]::NewLine+[Environment]::NewLine+'Package manager: '+$Manager
  if($Action -ne 'UpgradeAll'){$message+=[Environment]::NewLine+[Environment]::NewLine+($labels -join [Environment]::NewLine)}
  if($unsupported){$message+=[Environment]::NewLine+[Environment]::NewLine+("$unsupported selected app(s) have no package ID for $Manager and will be skipped.")}
  $undo='Package changes are not covered by System Restore. Reinstall or remove the package separately if needed.'
  if(-not (Confirm-Action $actionName $message $undo)){return}
  $packagesJson=ConvertTo-Json -InputObject @($supported) -Depth 4 -Compress
  $worker={
    param([string]$PackageManager,[string]$PackageAction,[string]$PackagesJson)
    $ErrorActionPreference='Continue';$items=@($PackagesJson|ConvertFrom-Json);$succeeded=0;$failed=0;$restart=$false;$total=0
    if($PackageAction -eq 'UpgradeAll'){$total=1;$output=@();if($PackageManager -eq 'WinGet'){$output=& winget.exe upgrade --all --accept-source-agreements --accept-package-agreements --disable-interactivity 2>&1}else{$output=& choco.exe upgrade all -y --no-progress 2>&1};$code=$LASTEXITCODE;if($code -eq 0){$succeeded=1}else{$failed=1};if($code -eq 3010){$restart=$true}}
    else {
      $total=$items.Count
      foreach($item in $items){$id=[string]$item.Id;$source='winget';if($id.StartsWith('msstore:')){$source='msstore';$id=$id.Substring(8)};$output=@()
        if($PackageManager -eq 'WinGet'){$verb=switch($PackageAction){'Install'{'install'}'Upgrade'{'upgrade'}'Uninstall'{'uninstall'}};$output=& winget.exe $verb --id $id --exact --source $source --accept-source-agreements --accept-package-agreements --disable-interactivity 2>&1}
        else{$verb=switch($PackageAction){'Install'{'install'}'Upgrade'{'upgrade'}'Uninstall'{'uninstall'}};$output=& choco.exe $verb $id -y --no-progress 2>&1}
        $code=$LASTEXITCODE;if($code -eq 0 -or $code -eq 3010){$succeeded++}else{$failed++};if($code -eq 3010){$restart=$true}
      }
    }
    [pscustomobject]@{Action=$PackageAction;Manager=$PackageManager;Total=$total;Succeeded=$succeeded;Failed=$failed;RestartRequired=$restart}
  }
  Start-UiBackgroundTask -Name ('package-'+$Action.ToLowerInvariant()) -ScriptBlock $worker -Arguments @($Manager,$Action,$packagesJson)
  if($unsupported){Set-Status ('Starting {0}; {1} unsupported catalog item(s) will be skipped.' -f $actionName,$unsupported)}else{Set-Status ('Starting {0} in the background...' -f $actionName)}
}

function Get-SystemSummary {
  $count=@($script:AppEntries).Count
  $free=[string]$script:DashboardFree
  if([string]::IsNullOrWhiteSpace($free)) { $free='Loading...' }
  return @{Count=$count;Free=$free}
}
function Update-AppComparison([hashtable]$Before,[hashtable]$After) {
  $script:CompareBefore.Text=('Before: {0} apps | {1} free on Windows drive' -f $Before.Count,$Before.Free)
  $script:CompareAfter.Text=('After:  {0} apps | {1} free on Windows drive' -f $After.Count,$After.Free)
}
function Render-AppList {
  $filter=$script:AppSearch.Text.Trim()
  $script:AppList.BeginUpdate();$script:AppList.Items.Clear()
  foreach($app in $script:AppEntries) {
    if($filter -and $app.Name -notlike "*$filter*" -and $app.Publisher -notlike "*$filter*") { continue }
    $shownName=$app.Name
    if($app.Protected) { $shownName+='  [Protected]' }
    $row=New-Object System.Windows.Forms.ListViewItem($shownName)
    [void]$row.SubItems.Add($app.Publisher);[void]$row.SubItems.Add($app.Version);[void]$row.SubItems.Add($app.Type)
    $row.Tag=$app
    if($app.Protected -or -not $app.CanRemove) { $row.ForeColor=[System.Drawing.Color]::FromArgb(135,145,158) }
    [void]$script:AppList.Items.Add($row)
  }
  $script:AppList.EndUpdate()
  $script:AppCountLabel.Text=('Detected: {0} apps | Removable: {1}' -f $script:AppEntries.Count,(@($script:AppEntries | Where-Object {$_.CanRemove}).Count))
  if(-not $script:PendingAppComparison) {
    $summary=Get-SystemSummary
    $script:CompareBefore.Text=('Before: {0} apps | {1} free on Windows drive' -f $summary.Count,$summary.Free)
    $script:CompareAfter.Text='After: Refresh after removing apps to compare.'
  }
}
function Refresh-AppList {
  if($script:AppInventoryReady) { Set-Status 'Refreshing installed app inventory in the background...' }
  else { Set-Status 'Loading installed app inventory...' }
  Start-UiBackgroundTask -Name 'apps' -ScriptBlock $script:AppInventoryWorker
}
function Apply-AppInventory($Payload) {
  $script:AppEntries=@($Payload.Apps)
  $script:CatalogInstalledNames=@{}
  foreach($installedApp in $script:AppEntries){if($installedApp.Name){$normalizedName=([string]$installedApp.Name -replace '[^A-Za-z0-9]','').ToLowerInvariant();if($normalizedName){$script:CatalogInstalledNames[$normalizedName]=$true}}}
  $script:DashboardFree=[string]$Payload.Free
  $script:AppInventoryReady=$true
  Render-AppList
  if($script:CatalogInstalledOnly){Render-AppCatalog}
  Update-DashboardCounts
  if($script:PendingAppComparison -and $script:PendingAppComparison.ContainsKey('Removed') -and $script:PendingAppComparison.ContainsKey('Failed')) {
    $pending=$script:PendingAppComparison
    $after=Get-SystemSummary
    Update-AppComparison $pending.Before $after
    $script:CompareAfter.Text=('After: {0} apps | {1} free on Windows drive | {2} removed | {3} failed' -f $after.Count,$after.Free,$pending.Removed,$pending.Failed)
    $script:PendingAppComparison=$null
    Update-Dashboard
  }
  Set-Status 'Installed app inventory refreshed.'
}
function New-InstalledAppsWorker {
  $definition=(Get-Command Get-InstalledApps -CommandType Function).Definition
  $source="function Get-InstalledApps {`n$definition`n}`n`$apps=@(Get-InstalledApps);`$free='Unknown';try {`$drive=Get-PSDrive -Name `$env:SystemDrive.Substring(0,1);`$free=('{0:N1} GB' -f (`$drive.Free/1GB))} catch {};[pscustomobject]@{Apps=`$apps;Free=`$free}"
  return [scriptblock]::Create($source)
}
function Invoke-DesktopUninstaller([object]$App) {
  $command=[Environment]::ExpandEnvironmentVariables($App.UninstallString).Trim()
  if($command -match '(?i)msiexec(?:\.exe)?\s+/[iIxX]\s*\{([0-9a-fA-F-]{36})\}') {
    $arguments='/x {'+$Matches[1]+'}'
    return (Start-Process -FilePath 'msiexec.exe' -ArgumentList $arguments -Wait -PassThru)
  }
  if($command -match '^\s*"([^"]+\.exe)"\s*(.*)$') { $exe=$Matches[1];$arguments=$Matches[2] }
  elseif($command -match '^\s*(.+?\.exe)\s*(.*)$') { $exe=$Matches[1].Trim();$arguments=$Matches[2] }
  else { throw 'This app has no supported registered uninstaller.' }
  if(-not (Test-Path -LiteralPath $exe)) { throw 'The registered uninstaller could not be found.' }
  return (Start-Process -FilePath $exe -ArgumentList $arguments -Wait -PassThru)
}
function Uninstall-SelectedApps {
  $selected=@($script:AppList.CheckedItems | ForEach-Object {$_.Tag})
  if($selected.Count -eq 0) { Show-Notice 'Check one or more removable apps first.'; return }
  $protected=@($selected | Where-Object {$_.Protected -or -not $_.CanRemove})
  $removable=@($selected | Where-Object {$_.CanRemove -and -not $_.Protected})
  if($removable.Count -eq 0) { Show-Notice 'The selected items are protected Windows components or have no supported uninstaller.'; return }
  $names=@($removable | Select-Object -First 10 | ForEach-Object {$_.Name})
  $extra=''
  if($removable.Count -gt $names.Count) { $extra=(' and {0} more' -f ($removable.Count-$names.Count)) }
  $message='The selected apps will be uninstalled one by one using their registered uninstallers. Store apps are removed from the current account. This can remove app data and cannot be undone with System Restore.'+[Environment]::NewLine+[Environment]::NewLine+($names -join [Environment]::NewLine)+$extra
  if($protected.Count -gt 0) { $message+=[Environment]::NewLine+[Environment]::NewLine+('{0} protected item(s), including Edge or Windows components, will be skipped.' -f $protected.Count) }
  if(-not (Confirm-Action 'Confirm app removal' $message 'App removal cannot be undone with System Restore. Reinstall the app with its publisher or package manager.')) { return }
  $before=Get-SystemSummary
  $uninstallerDefinition=(Get-Command Invoke-DesktopUninstaller -CommandType Function).Definition
$workerSource="param([string]`$Json)`nfunction Invoke-DesktopUninstaller([object]`$App) {`n$uninstallerDefinition`n}`n`$apps=@(`$Json | ConvertFrom-Json);`$removed=0;`$failed=0;`$restart=`$false;foreach(`$app in `$apps){try{if(`$app.Type -eq 'Store app'){Remove-AppxPackage -Package `$app.PackageFullName -ErrorAction Stop;`$removed++}else{`$process=Invoke-DesktopUninstaller `$app;if(`$process.ExitCode -eq 0 -or `$process.ExitCode -eq 3010){`$removed++;if(`$process.ExitCode -eq 3010){`$restart=`$true}}else{`$failed++}}}catch{`$failed++}};[pscustomobject]@{Removed=`$removed;Failed=`$failed;RestartRequired=`$restart}"
  $worker=[scriptblock]::Create($workerSource)
  $script:PendingAppComparison=@{Before=$before;Protected=$protected.Count}
  $json=ConvertTo-Json -InputObject @($removable) -Depth 6 -Compress
  Start-UiBackgroundTask -Name 'uninstall' -ScriptBlock $worker -Arguments @($json)
  Set-Status ('Removing {0} selected apps in the background...' -f $removable.Count)
}

$script:Form=New-Object System.Windows.Forms.Form
$script:Form.Text='Tweak ybx'
$script:Form.StartPosition='CenterScreen'
$workingArea=[System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position).WorkingArea
$initialWidth=[Math]::Min(1500,[Math]::Max(820,($workingArea.Width-24)))
$initialHeight=[Math]::Min(1000,[Math]::Max(620,($workingArea.Height-24)))
$script:Form.Size=New-Object System.Drawing.Size($initialWidth,$initialHeight)
$script:Form.MinimumSize=New-Object System.Drawing.Size([Math]::Min(1000,$initialWidth),[Math]::Min(700,$initialHeight))
$script:Form.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:Form.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
$script:Form.Font=New-Object System.Drawing.Font('Segoe UI',9)
$script:Form.AutoScaleMode='Dpi'
$script:Form.FormBorderStyle=[System.Windows.Forms.FormBorderStyle]::Sizable

$header=New-Object System.Windows.Forms.Panel
$header.Dock='Top';$header.Height=118
$header.BackColor=[System.Drawing.Color]::FromArgb(29,35,46)
$script:Form.Controls.Add($header)
$title=New-Object System.Windows.Forms.Label
$title.Text='Tweak ybx';$title.Font=New-Object System.Drawing.Font('Segoe UI Semibold',24,[System.Drawing.FontStyle]::Bold)
$title.ForeColor=[System.Drawing.Color]::FromArgb(108,178,255);$title.Location=New-Object System.Drawing.Point(104,12);$title.AutoSize=$true
$header.Controls.Add($title)
$logoPath=Join-Path $PSScriptRoot 'assets\ybx-logo.png'
if(-not (Test-Path -LiteralPath $logoPath)) { $logoPath=Join-Path $env:TEMP 'Tweak-ybx-logo.png' }
$iconPath=Join-Path $PSScriptRoot 'assets\ybx.ico'
if(-not (Test-Path -LiteralPath $iconPath)) { $iconPath=Join-Path $env:TEMP 'Tweak-ybx.ico' }
if(Test-Path -LiteralPath $iconPath) { try { $script:Form.Icon=New-Object System.Drawing.Icon($iconPath) } catch {} }
if(Test-Path -LiteralPath $logoPath) {
  $logoImage=New-Object System.Windows.Forms.PictureBox
  $logoImage.Location=New-Object System.Drawing.Point(24,20);$logoImage.Size=New-Object System.Drawing.Size(64,64)
  $logoImage.SizeMode=[System.Windows.Forms.PictureBoxSizeMode]::Zoom;$logoImage.BackColor=[System.Drawing.Color]::Transparent
  $logoStream=[System.IO.File]::OpenRead($logoPath)
  try { $sourceImage=[System.Drawing.Image]::FromStream($logoStream);$logoImage.Image=New-Object System.Drawing.Bitmap($sourceImage);$sourceImage.Dispose() }
  finally { $logoStream.Dispose() }
  $header.Controls.Add($logoImage)
}
$subtitle=New-Object System.Windows.Forms.Label
$subtitle.Text='Tune Windows your way. Review changes, control startup, and compare before and after.'
$subtitle.ForeColor=[System.Drawing.Color]::FromArgb(174,184,198);$subtitle.Location=New-Object System.Drawing.Point(107,60);$subtitle.AutoSize=$true
$header.Controls.Add($subtitle)
$script:PrivilegeBadge=New-Label $(if($isAdministrator){'Running as Administrator'}else{'Limited privileges'}) 107 84 250 22 9
if($isAdministrator){$script:PrivilegeBadge.ForeColor=[System.Drawing.Color]::FromArgb(117,207,153)}else{$script:PrivilegeBadge.ForeColor=[System.Drawing.Color]::FromArgb(255,190,105)}
$header.Controls.Add($script:PrivilegeBadge)
$tabs=New-Object System.Windows.Forms.TabControl
$tabs.Location=New-Object System.Drawing.Point(18,130);$tabs.Size=New-Object System.Drawing.Size(1128,602);$tabs.Anchor='Top,Bottom,Left,Right'
$tabs.Font=New-Object System.Drawing.Font('Segoe UI',9)
$tabs.DrawMode=[System.Windows.Forms.TabDrawMode]::OwnerDrawFixed;$tabs.SizeMode=[System.Windows.Forms.TabSizeMode]::Fixed;$tabs.ItemSize=New-Object System.Drawing.Size(78,27)
$script:TabFont=New-Object System.Drawing.Font('Segoe UI',8.5)
$script:TabSelectedFont=New-Object System.Drawing.Font('Segoe UI Semibold',8.5,[System.Drawing.FontStyle]::Bold)
$script:BaseTabFont=$script:TabFont;$script:BaseTabSelectedFont=$script:TabSelectedFont
$tabs.Add_DrawItem({
  param($sender,$eventArgs)
  $page=$sender.TabPages[$eventArgs.Index];$rect=$eventArgs.Bounds
  $selected=($sender.SelectedIndex -eq $eventArgs.Index)
  $color=[Drawing.Color]::FromArgb(45,57,74);if($selected){$color=[Drawing.Color]::FromArgb(37,99,170)}
  $brush=New-Object Drawing.SolidBrush($color);$eventArgs.Graphics.FillRectangle($brush,$rect);$brush.Dispose()
  $font=$script:TabFont;if($selected){$font=$script:TabSelectedFont}
  $flags=[System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::SingleLine -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis
  [System.Windows.Forms.TextRenderer]::DrawText($eventArgs.Graphics,[string]$page.Text,$font,$rect,[Drawing.Color]::FromArgb(240,244,250),$flags)
})
$script:Form.Controls.Add($tabs)
function New-Tab([string]$Name) {
  $page=New-Object System.Windows.Forms.TabPage
  $page.Text=$Name;$page.BackColor=[System.Drawing.Color]::FromArgb(22,26,34);$page.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
  [void]$tabs.TabPages.Add($page)
  return $page
}
function Save-AppZoomMetrics($Parent) {
  foreach($control in $Parent.Controls) {
    if($control -eq $script:CatalogHScroll -or $control -eq $script:CatalogVScroll -or $control -eq $script:CatalogHScrollTrack){continue}
    $columns=@();if($control -is [System.Windows.Forms.ListView]){foreach($column in $control.Columns){$columns+=@([int]$column.Width)}}
    [void]$script:AppZoomMetrics.Add(@{Control=$control;Bounds=$control.Bounds;Font=$control.Font;Padding=$control.Padding;Margin=$control.Margin;Columns=$columns})
    if($control -ne $script:CatalogGrid){Save-AppZoomMetrics $control}
  }
}
function Set-AppZoom([int]$Delta) {
  $newZoom=[Math]::Max(80,[Math]::Min(130,$script:AppZoom+$Delta));if($newZoom -eq $script:AppZoom){return}
  $factor=$newZoom/100.0;$script:AppZoom=$newZoom
  foreach($metric in $script:AppZoomMetrics) {
    $control=$metric.Control;if($control.IsDisposed){continue}
    if($control.Dock -eq [System.Windows.Forms.DockStyle]::None) {
      $b=$metric.Bounds
      $control.Bounds=New-Object System.Drawing.Rectangle([int][Math]::Round($b.X*$factor),[int][Math]::Round($b.Y*$factor),[Math]::Max(16,[int][Math]::Round($b.Width*$factor)),[Math]::Max(16,[int][Math]::Round($b.Height*$factor)))
    }
    $baseFont=$metric.Font
    if($baseFont -and $control.Font.Size -ne [single]($baseFont.Size*$factor)){$control.Font=New-Object System.Drawing.Font($baseFont.FontFamily,[single]($baseFont.Size*$factor),$baseFont.Style,$baseFont.Unit)}
    if($control -is [System.Windows.Forms.ListView] -and $metric.Columns.Count -eq $control.Columns.Count){for($i=0;$i -lt $control.Columns.Count;$i++){$control.Columns[$i].Width=[Math]::Max(24,[int][Math]::Round($metric.Columns[$i]*$factor))}}
  }
  if($script:BaseTabFont){$script:TabFont=New-Object System.Drawing.Font($script:BaseTabFont.FontFamily,[single]($script:BaseTabFont.Size*$factor),$script:BaseTabFont.Style,$script:BaseTabFont.Unit)}
  if($script:BaseTabSelectedFont){$script:TabSelectedFont=New-Object System.Drawing.Font($script:BaseTabSelectedFont.FontFamily,[single]($script:BaseTabSelectedFont.Size*$factor),$script:BaseTabSelectedFont.Style,$script:BaseTabSelectedFont.Unit)}
  if($tabs){$tabs.ItemSize=New-Object System.Drawing.Size([Math]::Max(58,[int][Math]::Round(78*$factor)),[Math]::Max(22,[int][Math]::Round(27*$factor)));$tabs.Invalidate()}
  if($script:UIZoomLabel){$script:UIZoomLabel.Text=('{0}%' -f $newZoom)}
  if($script:CatalogGrid){Set-CatalogGridResponsiveWidth;Render-AppCatalog;Set-CatalogGridLayout}
}
$script:UIZoomOut=New-Button '-' 0 0 32;$script:UIZoomOut.Size=New-Object System.Drawing.Size(32,28);$script:UIZoomOut.Anchor='Top,Right'
$script:UIZoomLabel=New-Label '100%' 0 0 44 28 9;$script:UIZoomLabel.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter;$script:UIZoomLabel.Anchor='Top,Right'
$script:UIZoomIn=New-Button '+' 0 0 32;$script:UIZoomIn.Size=New-Object System.Drawing.Size(32,28);$script:UIZoomIn.Anchor='Top,Right'
$header.Controls.AddRange([System.Windows.Forms.Control[]]@($script:UIZoomOut,$script:UIZoomLabel,$script:UIZoomIn))
function Set-AppZoomControlLayout {
  $x=$header.ClientSize.Width-118
  $script:UIZoomOut.Location=New-Object System.Drawing.Point($x,18);$script:UIZoomLabel.Location=New-Object System.Drawing.Point(($x+36),18);$script:UIZoomIn.Location=New-Object System.Drawing.Point(($x+84),18)
}
$header.Add_SizeChanged({Set-AppZoomControlLayout})
Set-AppZoomControlLayout
$script:UIZoomOut.Add_Click({Set-AppZoom -10})
$script:UIZoomIn.Add_Click({Set-AppZoom 10})
$overviewTab=New-Tab 'Overview'
$overviewTab.Controls.Add((New-Label 'Your Windows dashboard' 24 20 800 34 16))
$overviewTab.Controls.Add((New-Label 'Review basic device information before applying changes.' 24 55 900 32 10))
$script:DashboardLabels=@{}
function New-InfoCard([string]$Caption,[string]$Key,[int]$X,[int]$Y,[int]$Width=320) {
  $panel=New-Object System.Windows.Forms.Panel
  $panel.Location=New-Object System.Drawing.Point($X,$Y);$panel.Size=New-Object System.Drawing.Size($Width,112)
  $panel.BackColor=[System.Drawing.Color]::FromArgb(31,39,52)
  $cap=New-Label $Caption 16 13 ($Width-32) 24 9
  $cap.ForeColor=[System.Drawing.Color]::FromArgb(144,164,190)
  $value=New-Label 'Loading...' 16 42 ($Width-32) 52 13
  $value.Font=New-Object System.Drawing.Font('Segoe UI Semibold',13,[System.Drawing.FontStyle]::Bold)
  $value.ForeColor=[System.Drawing.Color]::White
  $panel.Controls.Add($cap);$panel.Controls.Add($value)
  $script:DashboardLabels[$Key]=$value
  $overviewTab.Controls.Add($panel)
}
[void](New-InfoCard 'Windows' 'Windows' 24 105 330)
[void](New-InfoCard 'Processor' 'CPU' 370 105 330)
[void](New-InfoCard 'Installed memory' 'Memory' 716 105 330)
[void](New-InfoCard 'Free space on Windows drive' 'Disk' 24 235 330)
[void](New-InfoCard 'Installed apps' 'Apps' 370 235 330)
[void](New-InfoCard 'Current-user startup items' 'Startup' 716 235 330)
[void](New-InfoCard 'Graphics card' 'GPU' 24 365 330)
$refreshDashboard=New-Button 'Refresh dashboard' 24 484 190
$overviewTab.Controls.Add($refreshDashboard)
$overviewTab.Controls.Add((New-Label -Text 'The dashboard reads local Windows information only. It does not send a report. Thanks for using Tweak ybx.' -X 24 -Y 530 -Width 1000 -Height 40 -Size 9))
function Update-DashboardCounts {
  if($script:DashboardLabels.Apps){$script:DashboardLabels.Apps.Text=[string]@($script:AppEntries).Count}
  if($script:DashboardLabels.Startup){$script:DashboardLabels.Startup.Text=[string]@($script:StartupEntries | Where-Object {$_.Enabled}).Count}
}
function Update-Dashboard {
  Update-DashboardCounts
  Set-Status 'Refreshing device details in the background...'
  Start-UiBackgroundTask -Name 'dashboard' -ScriptBlock $script:DashboardWorker
}
$refreshDashboard.Add_Click({if(Confirm-Action 'Refresh dashboard' 'Reads Windows version, CPU, graphics card, memory, installed app count, startup count, and free space. It does not change settings.') {Update-Dashboard;Set-Status 'Dashboard refreshed.'}})

$installTab=New-Tab 'Install'
$installTab.Controls.Add((New-Label 'Browse the app catalog. Select cards for package actions. Publisher icons load as cards appear; initials are used if unavailable.' 18 10 1030 28 10))
$script:CatalogPath=Join-Path $PSScriptRoot 'app-catalog.json'
if(-not (Test-Path -LiteralPath $script:CatalogPath)){$script:CatalogPath=Join-Path $env:TEMP 'Tweak-ybx-app-catalog.json'}
$script:Catalog=@()
try {
  if(Test-Path -LiteralPath $script:CatalogPath) {
    $catalogData=Get-Content -LiteralPath $script:CatalogPath -Raw | ConvertFrom-Json
    $pendingCatalog=New-Object System.Collections.Queue
    foreach($entry in @($catalogData)){$pendingCatalog.Enqueue($entry)}
    $flatCatalog=New-Object System.Collections.ArrayList
    while($pendingCatalog.Count -gt 0) {
      $entry=$pendingCatalog.Dequeue()
      if($entry -is [System.Array]) { foreach($nestedEntry in $entry){$pendingCatalog.Enqueue($nestedEntry)};continue }
      if(-not $entry -or -not $entry.PSObject.Properties['Name']){continue}
      $nameProperty=$entry.PSObject.Properties['Name'];$categoryProperty=$entry.PSObject.Properties['Category']
      $catalogKey=[string]$entry.Key;if(-not $catalogKey){$catalogKey=[string]$nameProperty.Value}
      $descriptionProperty=$entry.PSObject.Properties['Description'];$websiteProperty=$entry.PSObject.Properties['Website'];$wingetProperty=$entry.PSObject.Properties['Winget'];$chocoProperty=$entry.PSObject.Properties['Chocolatey'];$fossProperty=$entry.PSObject.Properties['Foss']
      $normalized=[pscustomobject]@{Key=$catalogKey;Name=[string]$nameProperty.Value;Category=[string]$categoryProperty.Value;Description=[string]$descriptionProperty.Value;Website=[string]$websiteProperty.Value;Winget=[string]$wingetProperty.Value;Chocolatey=[string]$chocoProperty.Value;Foss=[bool]$fossProperty.Value}
      [void]$flatCatalog.Add($normalized)
    }
    $script:Catalog=@($flatCatalog.ToArray())
  }
} catch {$script:Catalog=@()}
if(-not $script:Catalog.Count){$installTab.Controls.Add((New-Label 'The app catalog is missing. Download the project ZIP or use the GitHub one-line launcher while online.' 20 46 1000 30 10))}
$script:CatalogSelected=@{};$script:CatalogCategory='All';$script:CatalogInstalledOnly=$false;$script:CatalogFavoritesOnly=$false;$script:CatalogUpdatesOnly=$false;$script:CatalogUpdatesScanned=$false;$script:CatalogUpdateIds=@{};$script:CatalogInstalledNames=@{};$script:FavoriteKeys=@{};$script:RequestedIcons=@{};$script:LoadedIcons=@{};$script:CatalogZoom=100;$script:AppZoom=100
if(Test-Path -LiteralPath $script:FavoriteAppsFile){try{foreach($favorite in @(Get-Content -LiteralPath $script:FavoriteAppsFile -Raw | ConvertFrom-Json -ErrorAction Stop)){$script:FavoriteKeys[[string]$favorite]=$true}}catch{$script:FavoriteKeys=@{}}}
$script:CatalogSearch=New-Object System.Windows.Forms.TextBox
$script:CatalogSearch.Location=New-Object System.Drawing.Point(20,45);$script:CatalogSearch.Size=New-Object System.Drawing.Size(360,28)
$script:CatalogSearch.BackColor=[Drawing.Color]::FromArgb(35,42,54);$script:CatalogSearch.ForeColor=[Drawing.Color]::White
$installTab.Controls.Add($script:CatalogSearch)
$script:CatalogResultsLabel=New-Label 'Loading catalog...' 394 49 500 24 9
$installTab.Controls.Add($script:CatalogResultsLabel)
$script:CatalogZoomOutButton=New-Button '-' 0 42 34
$script:CatalogZoomOutButton.Size=New-Object System.Drawing.Size(26,26);$script:CatalogZoomOutButton.Text='-'
$script:CatalogZoomLabel=New-Label '100%' 0 48 40 20 8
$script:CatalogZoomInButton=New-Button '+' 0 42 26;$script:CatalogZoomInButton.Size=New-Object System.Drawing.Size(26,26)
foreach($zoomControl in @($script:CatalogZoomOutButton,$script:CatalogZoomLabel,$script:CatalogZoomInButton)){$zoomControl.Anchor='Top,Left';$installTab.Controls.Add($zoomControl)}
function Set-CatalogZoomControlLayout {
  if(-not $script:CatalogZoomOutButton){return}
  $zoomX=[Math]::Max(0,$installTab.ClientSize.Width-104)
  $script:CatalogZoomOutButton.Location=New-Object System.Drawing.Point($zoomX,43)
  $script:CatalogZoomLabel.Location=New-Object System.Drawing.Point(($zoomX+30),47)
  $script:CatalogZoomInButton.Location=New-Object System.Drawing.Point(($zoomX+74),43)
  $script:CatalogResultsLabel.Width=[Math]::Max(120,($zoomX-404))
}
$script:CatalogZoomOutButton.Add_Click({Set-CatalogZoom -10})
$script:CatalogZoomInButton.Add_Click({Set-CatalogZoom 10})
$categoryFlow=New-Object System.Windows.Forms.FlowLayoutPanel
$categoryFlow.Location=New-Object System.Drawing.Point(20,79);$categoryFlow.Size=New-Object System.Drawing.Size(1050,53);$categoryFlow.Anchor='Top,Left';$categoryFlow.WrapContents=$false;$categoryFlow.AutoScroll=$true;$categoryFlow.FlowDirection='LeftToRight'
$installTab.Controls.Add($categoryFlow)
function Set-CatalogCategoryLayout {
  if($categoryFlow){$categoryFlow.Width=[Math]::Max(240,[Math]::Min(1050,$installTab.ClientSize.Width-40))}
}
function Set-CatalogGridResponsiveWidth {
  if(-not $script:CatalogGrid -or -not $installTab){return}
  $targetWidth=[Math]::Max(240,$installTab.ClientSize.Width-$script:CatalogGrid.Left-20)
  if($script:CatalogGrid.Width -ne $targetWidth){$script:CatalogGrid.Width=$targetWidth}
}
$installTab.Add_SizeChanged({Set-CatalogZoomControlLayout;Set-CatalogCategoryLayout;Set-CatalogGridResponsiveWidth})
$script:Form.Add_SizeChanged({Set-CatalogZoomControlLayout;Set-CatalogCategoryLayout;Set-CatalogGridResponsiveWidth})
$script:Form.Add_Shown({
  Set-CatalogZoomControlLayout;Set-CatalogCategoryLayout;Set-CatalogGridResponsiveWidth
  $null=$script:Form.BeginInvoke([Action]{Set-CatalogGridResponsiveWidth;Set-CatalogGridLayout;Load-VisibleCatalogIcons})
})
$script:CatalogCategoryButtons=@{}
$script:CatalogCategories=@('All','Browsers','Communications','Development','Document','Games','Microsoft Tools','Multimedia Tools','Pro Tools','Selfhosted Tools','Utilities')
foreach($category in $script:CatalogCategories) {
  $categoryLabel=$category
  switch($category){'Communications'{$categoryLabel='Comms'};'Document'{$categoryLabel='Documents'};'Microsoft Tools'{$categoryLabel='MS Tools'};'Multimedia Tools'{$categoryLabel='Multimedia'};'Selfhosted Tools'{$categoryLabel='Selfhosted'}}
  $catButton=New-Button $categoryLabel 0 0 ([Math]::Max(74,[Math]::Min(100,($categoryLabel.Length*6+20))))
  $catButton.Height=30;$catButton.Font=New-Object System.Drawing.Font('Segoe UI',8);$catButton.AutoEllipsis=$true;$catButton.Margin=New-Object System.Windows.Forms.Padding(2,3,2,3);$catButton.Tag=$category
  $catButton.Add_Click({
    param($sender,$eventArgs)
    $script:CatalogCategory=[string]$sender.Tag
    foreach($btn in $script:CatalogCategoryButtons.Values){$btn.BackColor=[Drawing.Color]::FromArgb(45,57,74)}
    $sender.BackColor=[Drawing.Color]::FromArgb(37,99,170)
    Render-AppCatalog
  })
  if($category -eq 'All'){$catButton.BackColor=[Drawing.Color]::FromArgb(37,99,170)}
  $script:CatalogCategoryButtons[$category]=$catButton
  [void]$categoryFlow.Controls.Add($catButton)
}
$actionPanel=New-Object System.Windows.Forms.Panel
$actionPanel.Location=New-Object System.Drawing.Point(20,132);$actionPanel.Size=New-Object System.Drawing.Size(165,595);$actionPanel.Anchor='Top,Bottom,Left'
$actionPanel.BackColor=[Drawing.Color]::FromArgb(29,35,46);$installTab.Controls.Add($actionPanel)
$actionPanel.Controls.Add((New-Label 'Actions' 10 8 140 24 11))
$installSelectedButton=New-Button 'Install selected' 8 37 148
$updateSelectedButton=New-Button 'Update selected' 8 80 148
$uninstallSelectedButton=New-Button 'Uninstall selected' 8 123 148;$uninstallSelectedButton.BackColor=[Drawing.Color]::FromArgb(147,56,56)
$upgradeAllButton=New-Button 'Update all apps' 8 166 148
$actionPanel.Controls.AddRange([System.Windows.Forms.Control[]]@($installSelectedButton,$updateSelectedButton,$uninstallSelectedButton,$upgradeAllButton))
$actionPanel.Controls.Add((New-Label 'Package manager' 10 218 145 24 10))
$wingetRadio=New-Object System.Windows.Forms.RadioButton;$wingetRadio.Text='WinGet';$wingetRadio.Location=New-Object System.Drawing.Point(12,244);$wingetRadio.AutoSize=$true;$wingetRadio.Checked=$true;$wingetRadio.ForeColor=[Drawing.Color]::White
$chocoRadio=New-Object System.Windows.Forms.RadioButton;$chocoRadio.Text='Chocolatey';$chocoRadio.Location=New-Object System.Drawing.Point(12,270);$chocoRadio.AutoSize=$true;$chocoRadio.ForeColor=[Drawing.Color]::White
$actionPanel.Controls.AddRange([System.Windows.Forms.Control[]]@($wingetRadio,$chocoRadio))
$script:CatalogSelectionLabel=New-Label 'Selected apps: 0' 10 301 145 24 9
$actionPanel.Controls.Add($script:CatalogSelectionLabel)
$script:CatalogDetailsLabel=New-Label 'Select an app card to see its description here.' 10 326 145 44 8
$clearCatalogButton=New-Button 'Clear selection' 8 378 148
$installedCatalogButton=New-Button 'Show installed apps' 8 421 148
$favoriteCatalogButton=New-Button 'Favorites only' 8 464 148
$scanUpdatesButton=New-Button 'Check for updates' 8 507 148
$updatesOnlyButton=New-Button 'Updates only' 8 550 148;$updatesOnlyButton.Enabled=$false
$actionPanel.Controls.AddRange([System.Windows.Forms.Control[]]@($clearCatalogButton,$installedCatalogButton,$favoriteCatalogButton,$scanUpdatesButton,$updatesOnlyButton,$script:CatalogDetailsLabel))
$script:CatalogGrid=New-Object System.Windows.Forms.Panel
$script:CatalogGrid.Location=New-Object System.Drawing.Point(195,132);$script:CatalogGrid.Size=New-Object System.Drawing.Size(875,430);$script:CatalogGrid.Anchor='Top,Bottom,Left,Right'
$script:CatalogGrid.AutoScroll=$false;$script:CatalogGrid.BackColor=[Drawing.Color]::FromArgb(23,28,37)
$installTab.Controls.Add($script:CatalogGrid)
Set-CatalogGridResponsiveWidth
$script:CatalogViewport=New-Object System.Windows.Forms.Panel
$script:CatalogViewport.Location=New-Object System.Drawing.Point(0,0);$script:CatalogViewport.Size=$script:CatalogGrid.ClientSize;$script:CatalogViewport.Anchor='Top,Bottom,Left,Right';$script:CatalogViewport.BackColor=[Drawing.Color]::FromArgb(23,28,37)
$script:CatalogGrid.Controls.Add($script:CatalogViewport)
$script:CatalogContent=New-Object System.Windows.Forms.Panel
$script:CatalogContent.Location=New-Object System.Drawing.Point(0,0);$script:CatalogContent.BackColor=[Drawing.Color]::FromArgb(23,28,37)
$script:CatalogViewport.Controls.Add($script:CatalogContent)
$script:CatalogHScroll=New-Object System.Windows.Forms.HScrollBar
$script:CatalogHScroll.Visible=$false;$script:CatalogHScroll.BackColor=[Drawing.Color]::FromArgb(45,57,74);$installTab.Controls.Add($script:CatalogHScroll)
$script:CatalogHScrollTrack=New-Object System.Windows.Forms.Panel
$script:CatalogHScrollTrack.Visible=$false;$script:CatalogHScrollTrack.BackColor=[Drawing.Color]::FromArgb(38,47,61);$script:CatalogHScrollTrack.Cursor=[System.Windows.Forms.Cursors]::Hand;$installTab.Controls.Add($script:CatalogHScrollTrack)
$script:CatalogScrollDrag=$false;$script:CatalogScrollDragStart=0;$script:CatalogScrollValueStart=0
$script:CatalogHScrollTrack.Add_Paint({
  param($sender,$eventArgs)
  $width=$sender.ClientSize.Width;$height=$sender.ClientSize.Height;if($width -lt 1 -or $height -lt 1){return}
  $eventArgs.Graphics.Clear([Drawing.Color]::FromArgb(38,47,61))
  $innerWidth=[Math]::Max(1,$width-8);$trackY=[Math]::Max(2,[int](($height-8)/2));$trackHeight=[Math]::Max(5,[int]($height/2))
  $trackBrush=New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(65,78,96));$eventArgs.Graphics.FillRectangle($trackBrush,4,$trackY,$innerWidth,$trackHeight);$trackBrush.Dispose()
  $range=[Math]::Max(1,$script:CatalogHScroll.Maximum+1);$thumbWidth=[Math]::Max(32,[int][Math]::Round($innerWidth*[Math]::Min(1.0,($script:CatalogHScroll.LargeChange/[double]$range))))
  $maxValue=[Math]::Max(0,$script:CatalogHScroll.Maximum-$script:CatalogHScroll.LargeChange+1);$travel=[Math]::Max(0,$innerWidth-$thumbWidth);$thumbX=4
  if($maxValue -gt 0){$thumbX+=[int][Math]::Round($travel*($script:CatalogHScroll.Value/[double]$maxValue))}
  $thumbColor=[Drawing.Color]::FromArgb(91,153,229);if($script:CatalogScrollDrag){$thumbColor=[Drawing.Color]::FromArgb(125,179,244)}
  $thumbBrush=New-Object Drawing.SolidBrush($thumbColor);$eventArgs.Graphics.FillRectangle($thumbBrush,$thumbX,$trackY,$thumbWidth,$trackHeight);$thumbBrush.Dispose()
})
$script:CatalogHScrollTrack.Add_MouseDown({
  param($sender,$eventArgs)
  $innerWidth=[Math]::Max(1,$sender.ClientSize.Width-8);$thumbWidth=[Math]::Max(32,[int][Math]::Round($innerWidth*[Math]::Min(1.0,($script:CatalogHScroll.LargeChange/[double][Math]::Max(1,$script:CatalogHScroll.Maximum+1)))));$maxValue=[Math]::Max(0,$script:CatalogHScroll.Maximum-$script:CatalogHScroll.LargeChange+1);$travel=[Math]::Max(1,$innerWidth-$thumbWidth);$thumbX=4+[int][Math]::Round(($innerWidth-$thumbWidth)*($script:CatalogHScroll.Value/[double][Math]::Max(1,$maxValue)))
  if($eventArgs.X -ge $thumbX -and $eventArgs.X -le ($thumbX+$thumbWidth)){$script:CatalogScrollDrag=$true;$script:CatalogScrollDragStart=$eventArgs.X;$script:CatalogScrollValueStart=$script:CatalogHScroll.Value;$sender.Capture=$true;$sender.Invalidate()}
  elseif($eventArgs.X -lt $thumbX){Set-CatalogGridScroll ($script:CatalogHScroll.Value-$script:CatalogHScroll.LargeChange) $script:CatalogVScroll.Value}
  else{Set-CatalogGridScroll ($script:CatalogHScroll.Value+$script:CatalogHScroll.LargeChange) $script:CatalogVScroll.Value}
})
$script:CatalogHScrollTrack.Add_MouseMove({
  param($sender,$eventArgs)
  if(-not $script:CatalogScrollDrag){return}
  $innerWidth=[Math]::Max(1,$sender.ClientSize.Width-8);$thumbWidth=[Math]::Max(32,[int][Math]::Round($innerWidth*[Math]::Min(1.0,($script:CatalogHScroll.LargeChange/[double][Math]::Max(1,$script:CatalogHScroll.Maximum+1)))));$travel=[Math]::Max(1,$innerWidth-$thumbWidth);$maxValue=[Math]::Max(0,$script:CatalogHScroll.Maximum-$script:CatalogHScroll.LargeChange+1);$delta=$eventArgs.X-$script:CatalogScrollDragStart;$value=$script:CatalogScrollValueStart+[int][Math]::Round($delta*($maxValue/[double]$travel));Set-CatalogGridScroll $value $script:CatalogVScroll.Value
})
$script:CatalogHScrollTrack.Add_MouseUp({$script:CatalogScrollDrag=$false;$script:CatalogHScrollTrack.Capture=$false;$script:CatalogHScrollTrack.Invalidate()})
$script:CatalogVScroll=New-Object System.Windows.Forms.VScrollBar
$script:CatalogVScroll.Visible=$true;$script:CatalogVScroll.BackColor=[Drawing.Color]::FromArgb(45,57,74);$script:CatalogGrid.Controls.Add($script:CatalogVScroll)
$script:CatalogHScroll.Add_ValueChanged({Apply-CatalogGridScroll;Load-VisibleCatalogIcons;if($script:CatalogHScrollTrack){$script:CatalogHScrollTrack.Invalidate()}})
$script:CatalogVScroll.Add_ValueChanged({Apply-CatalogGridScroll;Load-VisibleCatalogIcons})
$script:CatalogHScroll.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogVScroll.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogViewport.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogContent.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogGrid.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogGrid.Add_SizeChanged({Set-CatalogGridLayout;Load-VisibleCatalogIcons})
$script:CatalogTips=New-Object System.Windows.Forms.ToolTip
$script:CatalogTips.AutoPopDelay=12000;$script:CatalogTips.InitialDelay=450;$script:CatalogTips.ReshowDelay=100
$script:CatalogSearch.Add_TextChanged({$script:CatalogRenderTimer.Stop();$script:CatalogRenderTimer.Start()})
$script:Form.KeyPreview=$true
$script:Form.Add_KeyDown({param($sender,$eventArgs)if(-not $eventArgs.Control){return};if($eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::Add -or $eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::Oemplus){Set-AppZoom 10;$eventArgs.Handled=$true}elseif($eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::Subtract -or $eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::OemMinus){Set-AppZoom -10;$eventArgs.Handled=$true}})
$wingetRadio.Add_CheckedChanged({if($wingetRadio.Checked){$script:CatalogManager='WinGet'}})
$chocoRadio.Add_CheckedChanged({if($chocoRadio.Checked){$script:CatalogManager='Chocolatey'}})
$script:CatalogManager='WinGet'
$clearCatalogButton.Add_Click({if(Confirm-Action 'Clear app selection' 'Unselects catalog cards only. It does not change installed apps.'){$script:CatalogSelected.Clear();Render-AppCatalog}})
$installedCatalogButton.Add_Click({
  $nextInstalledOnly=-not $script:CatalogInstalledOnly
  $script:CatalogInstalledOnly=$nextInstalledOnly
  if($script:CatalogInstalledOnly -and -not $script:AppInventoryReady){Refresh-AppList;$script:CatalogResultsLabel.Text='Installed app inventory is loading...'}
  if($script:CatalogInstalledOnly){$installedCatalogButton.Text='All installed apps'}else{$installedCatalogButton.Text='Show installed apps'}
  Render-AppCatalog
})
$favoriteCatalogButton.Add_Click({$script:CatalogFavoritesOnly=-not $script:CatalogFavoritesOnly;if($script:CatalogFavoritesOnly){$favoriteCatalogButton.Text='All favorites'}else{$favoriteCatalogButton.Text='Favorites only'};Render-AppCatalog})
$scanUpdatesButton.Add_Click({
  if(-not (Get-Command winget.exe -ErrorAction SilentlyContinue)){Show-Notice 'WinGet is not installed or is unavailable. Update detection uses the Windows Package Manager.' 'WinGet unavailable' 'Warning';return}
  $ids=@($script:Catalog | Where-Object {$_.Winget -and $_.Winget -ne 'na'} | ForEach-Object {[string]$_.Winget} | Select-Object -Unique)
  $idsJson=ConvertTo-Json -InputObject @($ids) -Compress
  $worker={param([string]$IdsJson)$ids=@($IdsJson|ConvertFrom-Json);$text='';$errorText='';try{$lines=& winget.exe list --upgrade-available --details --accept-source-agreements --disable-interactivity 2>&1;$exitCode=$LASTEXITCODE;$text=($lines -join [Environment]::NewLine);if($exitCode -ne 0){$errorText='WinGet returned exit code '+$exitCode}}catch{$errorText=$_.Exception.Message};$matches=@();foreach($id in $ids){$pattern='(?i)(?<![A-Za-z0-9._+-])'+[regex]::Escape([string]$id)+'(?![A-Za-z0-9._+-])';if($text -match $pattern){$matches+=@([string]$id)}};[pscustomobject]@{Ids=@($matches);Error=$errorText;Text=$text}}
  $script:CatalogUpdatesScanned=$false;$updatesOnlyButton.Enabled=$false
  Start-UiBackgroundTask -Name 'catalog-updates' -ScriptBlock $worker -Arguments @($idsJson)
  Set-Status 'Checking installed catalog apps for available WinGet updates...'
})
$updatesOnlyButton.Add_Click({if(-not $script:CatalogUpdatesScanned){Show-Notice 'Check for updates first.';return};$script:CatalogUpdatesOnly=-not $script:CatalogUpdatesOnly;if($script:CatalogUpdatesOnly){$updatesOnlyButton.Text='Show all apps'}else{$updatesOnlyButton.Text=('Updates only ({0})' -f $script:CatalogUpdateIds.Count)};Render-AppCatalog})
$installSelectedButton.Add_Click({Start-CatalogPackageJob 'Install' @($script:CatalogSelected.Values) $script:CatalogManager})
$updateSelectedButton.Add_Click({Start-CatalogPackageJob 'Upgrade' @($script:CatalogSelected.Values) $script:CatalogManager})
$uninstallSelectedButton.Add_Click({Start-CatalogPackageJob 'Uninstall' @($script:CatalogSelected.Values) $script:CatalogManager})
$upgradeAllButton.Add_Click({Start-CatalogPackageJob 'UpgradeAll' @() $script:CatalogManager})
Render-AppCatalog
$tabs.Add_SelectedIndexChanged({if($tabs.SelectedTab -eq $installTab){Load-VisibleCatalogIcons}})
$tweaksTab=New-Tab 'Tweaks'
$tweaksTab.AutoScroll=$true
$tweaksTab.Controls.Add((New-Label 'Preset level' 22 20 150 26 11))
$preset=New-Object System.Windows.Forms.ComboBox
$preset.DropDownStyle='DropDownList';$preset.Items.AddRange([object[]]@('Light','Medium','High','Minimal','Standard'));$preset.SelectedIndex=0
$preset.Location=New-Object System.Drawing.Point(22,50);$preset.Size=New-Object System.Drawing.Size(180,32)
$preset.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$preset.ForeColor=[System.Drawing.Color]::White
$tweaksTab.Controls.Add($preset)
$script:PresetSummary=New-Label 'Light: 1 tweak. Selecting a level updates the checklist immediately.' 220 49 740 36 10
$script:PresetSummary.ForeColor=[System.Drawing.Color]::FromArgb(108,178,255)
$tweaksTab.Controls.Add($script:PresetSummary)
$list=New-Object System.Windows.Forms.ListView
$list.Location=New-Object System.Drawing.Point(22,103);$list.Size=New-Object System.Drawing.Size(1060,325);$list.Anchor='Top,Left,Right'
$list.View='Details';$list.CheckBoxes=$true;$list.FullRowSelect=$true;$list.GridLines=$true
$list.Groups.Clear()
$essentialGroup=New-Object System.Windows.Forms.ListViewGroup('Essential tweaks',[System.Windows.Forms.HorizontalAlignment]::Left)
  $gamingSetupGroup=New-Object System.Windows.Forms.ListViewGroup('Gaming and privacy setup',[System.Windows.Forms.HorizontalAlignment]::Left)
$advancedGroup=New-Object System.Windows.Forms.ListViewGroup('Optional preferences',[System.Windows.Forms.HorizontalAlignment]::Left)
  [void]$list.Groups.Add($essentialGroup);[void]$list.Groups.Add($gamingSetupGroup);[void]$list.Groups.Add($advancedGroup)
$list.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$list.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$list.Columns.Add('Tweak',250);[void]$list.Columns.Add('What happens',770)
foreach($item in $script:Items) {
  $row=New-Object System.Windows.Forms.ListViewItem($item.Name)
  [void]$row.SubItems.Add($item.Description);$row.Tag=$item.Key
    if($item.Key -in $script:GamingSetupKeys) {$row.Group=$gamingSetupGroup}
    elseif($item.Key -in @('DarkTheme','FileExtensions','HiddenFiles','MouseAcceleration','CenterTaskbar','LongPaths','BsodVerbose','DisableLockScreen','LogonAcrylic','VerboseLogon','NewOutlook','NumLockStartup','S0Network','S3Sleep','AlwaysShowScrollbars','SettingsHome','StartBingSearch','StartRecommendations','StickyKeys','TaskbarSearch','TaskView','BatteryPercentage','WindowSnapping')) {$row.Group=$advancedGroup}else{$row.Group=$essentialGroup}
  [void]$list.Items.Add($row)
}
$tweaksTab.Controls.Add($list)
$script:TweakDetailLabel=New-Label 'Select a tweak to review its description before applying it.' 22 430 1020 28 9
$tweaksTab.Controls.Add($script:TweakDetailLabel)
$applyButton=New-Button 'Apply selected tweaks' 22 462 205
$applyButton.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)
$tweaksTab.Controls.Add($applyButton)
$tweaksTab.Controls.Add((New-Label 'Selecting a preset changes this checklist only. Apply asks for confirmation before changing Windows.' 22 478 1000 30 9))
  $tweaksTab.Controls.Add((New-Label 'Gaming and privacy setup' 22 512 240 24 11))
  $gamingSetupButton=New-Button 'Apply gaming and privacy setup' 22 544 245
  $restoreGamingSetupButton=New-Button 'Restore previous values' 280 544 205
  $gamingSetupButton.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)
  $tweaksTab.Controls.AddRange([System.Windows.Forms.Control[]]@($gamingSetupButton,$restoreGamingSetupButton))
  $tweaksTab.Controls.Add((New-Label 'Applies all five settings together. Restore returns them to the values saved before the first application.' 22 588 1020 34 9))
  $tweaksTab.Controls.Add((New-Label 'Special settings' 22 630 160 24 11))
  $tweaksTab.Controls.Add((New-Label 'MPO display mode' 22 662 120 28 9))
$mpoMode=New-Object System.Windows.Forms.ComboBox
$mpoMode.DropDownStyle='DropDownList';[void]$mpoMode.Items.AddRange([object[]]@('Enabled (Windows default)','Disabled (Compatibility)','Fully Disabled'));$mpoMode.SelectedIndex=-1
$mpoMode.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$mpoMode.ForeColor=[System.Drawing.Color]::White
  $mpoMode.Location=New-Object System.Drawing.Point(145,658);$mpoMode.Size=New-Object System.Drawing.Size(235,30);$tweaksTab.Controls.Add($mpoMode)
  $mpoButton=New-Button 'Apply MPO mode' 392 654 160;$tweaksTab.Controls.Add($mpoButton)
  $ultimateEnable=New-Button 'Enable Ultimate Performance' 570 654 220;$ultimateDisable=New-Button 'Remove Tweak ybx plan' 805 654 205
$tweaksTab.Controls.AddRange([System.Windows.Forms.Control[]]@($ultimateEnable,$ultimateDisable))
  $tweaksTab.Controls.Add((New-Label 'MPO can affect display behavior; restart may be needed. Ultimate Performance is intended for plugged-in desktops and can increase power use and heat.' 22 696 1030 34 9))
  $gamingSetupButton.Add_Click({Apply-Tweaks $script:GamingSetupKeys})
  $restoreGamingSetupButton.Add_Click({Restore-GamingSetup})
$mpoButton.Add_Click({
  if($mpoMode.SelectedIndex -lt 0) {Show-Notice 'Choose an MPO mode first.';return}
  $mode=@('Enabled','Compatibility','FullyDisabled')[$mpoMode.SelectedIndex]
  Apply-MpoSetting $mode
})
$ultimateEnable.Add_Click({Enable-UltimatePlan})
$ultimateDisable.Add_Click({Remove-UltimatePlan})
$script:SelectedPreset='Light'
$script:PresetChanging=$false
$preset.Add_SelectedIndexChanged({
  if(-not $script:PresetSelectionReady -or $script:PresetChanging) { return }
  $level=[string]$preset.SelectedItem
  $description=$script:PresetDescriptions[$level]
  if(-not (Confirm-Action ('Select '+$level+' preset') ($description+' This updates the checked list only; Windows is not changed yet.'))) {
    $script:PresetChanging=$true
    $preset.SelectedItem=$script:SelectedPreset
    $script:PresetChanging=$false
    return
  }
  $keys=$script:PresetKeys[$level]
  foreach($row in $list.Items) { $row.Checked=($keys -contains [string]$row.Tag) }
  $script:SelectedPreset=$level
  $script:PresetSummary.Text=('{0}: {1}' -f $level,$script:PresetDescriptions[$level])
  Set-Status (('{0} preset selected. {1} tweaks are checked.' -f $level,$keys.Count))
})
$script:PresetSelectionReady=$true
$initialKeys=$script:PresetKeys['Light']
foreach($row in $list.Items) { $row.Checked=($initialKeys -contains [string]$row.Tag) }
$list.Add_ItemChecked({$script:PresetSummary.Text=('Custom selection: {0} tweaks checked.' -f $list.CheckedItems.Count)})
$list.Add_SelectedIndexChanged({if($list.SelectedItems.Count -gt 0){$selectedKey=[string]$list.SelectedItems[0].Tag;$selectedTweak=@($script:Items | Where-Object {$_.Key -eq $selectedKey} | Select-Object -First 1);if($selectedTweak.Count){$script:TweakDetailLabel.Text=($selectedTweak[0].Name+': '+$selectedTweak[0].Description)}}})
$applyButton.Add_Click({
  $keys=@($list.CheckedItems | ForEach-Object {[string]$_.Tag})
  Apply-Tweaks $keys
})

$appsTab=New-Tab 'Apps'
$appsTab.Controls.Add((New-Label 'Search, check multiple apps, then remove them in one batch. Protected Windows components are skipped.' 20 14 950 30 10))
$script:AppSearch=New-Object System.Windows.Forms.TextBox
$script:AppSearch.Location=New-Object System.Drawing.Point(20,52);$script:AppSearch.Size=New-Object System.Drawing.Size(430,28)
$script:AppSearch.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$script:AppSearch.ForeColor=[System.Drawing.Color]::White
$appsTab.Controls.Add($script:AppSearch)
$refreshApps=New-Button 'Refresh list' 464 48 120
$appsTab.Controls.Add($refreshApps)
$script:AppCountLabel=New-Label 'Detecting apps...' 600 52 370 28 9
$appsTab.Controls.Add($script:AppCountLabel)
$script:AppList=New-Object System.Windows.Forms.ListView
$script:AppList.Location=New-Object System.Drawing.Point(20,91);$script:AppList.Size=New-Object System.Drawing.Size(700,385);$script:AppList.Anchor='Top,Bottom,Left'
$script:AppList.View='Details';$script:AppList.CheckBoxes=$true;$script:AppList.FullRowSelect=$true;$script:AppList.GridLines=$true
$script:AppList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:AppList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:AppList.Columns.Add('Application',260);[void]$script:AppList.Columns.Add('Publisher',170);[void]$script:AppList.Columns.Add('Version',100);[void]$script:AppList.Columns.Add('Type',110)
$appsTab.Controls.Add($script:AppList)
$appSide=New-Object System.Windows.Forms.GroupBox
$appSide.Text='Selection and comparison';$appSide.Location=New-Object System.Drawing.Point(738,91);$appSide.Size=New-Object System.Drawing.Size(250,385);$appSide.ForeColor=[System.Drawing.Color]::White
$appsTab.Controls.Add($appSide)
$script:CompareBefore=New-Label 'Before: waiting for list' 12 28 224 42 9
$script:CompareAfter=New-Label 'After: refresh after removal' 12 75 224 42 9
$appSide.Controls.Add($script:CompareBefore);$appSide.Controls.Add($script:CompareAfter)
$allAppsButton=New-Button 'Select visible apps' 12 135 220
$clearAppsButton=New-Button 'Clear selection' 12 180 220
$uninstallAppsButton=New-Button 'Uninstall selected' 12 240 220
$uninstallAppsButton.BackColor=[System.Drawing.Color]::FromArgb(147,56,56)
$appSide.Controls.AddRange([System.Windows.Forms.Control[]]@($allAppsButton,$clearAppsButton,$uninstallAppsButton))
$appSide.Controls.Add((New-Label 'Edge and core Windows components are marked Protected and skipped.' 12 295 224 65 9))
$appsTab.Controls.Add((New-Label 'App removal cannot be undone with a restore point. Desktop uninstallers may ask for their own confirmation.' 20 493 950 42 9))
$script:AppList.Add_ItemCheck({
  param($sender,$eventArgs)
  $row=$sender.Items[$eventArgs.Index]
  if(($row.Tag.Protected -or -not $row.Tag.CanRemove) -and $eventArgs.NewValue -eq [System.Windows.Forms.CheckState]::Checked) {
    $eventArgs.NewValue=[System.Windows.Forms.CheckState]::Unchecked
    if($row.Tag.Name -match 'Edge') { Show-Notice 'Microsoft identifies Edge as a core Windows component. Removing it can break widgets and web apps, so this tool protects it from bulk removal. Use Default browser in the System tab to choose another browser.' 'Microsoft Edge is protected' 'Warning' }
  }
})
$script:AppEntries=@();$script:StartupEntries=@();$script:AppInventoryReady=$false;$script:DashboardFree=''
$script:PendingAppComparison=$null;$script:StartupComparisonReady=$false;$script:BackgroundJobs=@{}
$script:AppInventoryWorker=New-InstalledAppsWorker
$script:StartupInventoryWorker=New-StartupInventoryWorker
$driverDefinition=(Get-Command Get-OldDisplayDrivers -CommandType Function).Definition
$script:DriverInventoryWorker=[scriptblock]::Create("function Get-OldDisplayDrivers {`n$driverDefinition`n}`n[pscustomobject]@{Drivers=@(Get-OldDisplayDrivers)}")
$script:DashboardWorker={
  $os=$null;$cpu=$null;$gpu=$null;$drive=$null
  try{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop}catch{}
  try{$cpu=Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1}catch{}
  try{$gpu=Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Select-Object -First 1}catch{}
  try{$drive=Get-PSDrive -Name $env:SystemDrive.Substring(0,1) -ErrorAction Stop}catch{}
  $memory='Unknown';if($os){$memory='{0:N1} GB' -f ($os.TotalVisibleMemorySize/1MB)}
  $free='Unknown';$disk='Unknown';if($drive){$free='{0:N1} GB' -f ($drive.Free/1GB);$disk=$free+' free'}
  [pscustomobject]@{Windows=$(if($os){'{0} ({1})' -f $os.Caption,$os.Version}else{'Not available'});CPU=$(if($cpu){[string]$cpu.Name}else{'Not available'});Memory=$memory;Disk=$disk;Free=$free;GPU=$(if($gpu){[string]$gpu.Name}else{'Not detected'})}
}
$script:DriverRemoveWorker={param([string]$Json)$drivers=@($Json|ConvertFrom-Json);$removed=0;$failed=0;foreach($driver in $drivers){$null=& pnputil.exe /delete-driver ([string]$driver.PublishedName) 2>&1;if($LASTEXITCODE -eq 0){$removed++}else{$failed++}};[pscustomobject]@{Removed=$removed;Failed=$failed}}
function Start-UiBackgroundTask {
  param([string]$Name,[scriptblock]$ScriptBlock,[object[]]$Arguments=@())
  if($script:BackgroundJobs.ContainsKey($Name)) {
    $old=$script:BackgroundJobs[$Name]
    if($old.State -eq 'Running'){Stop-Job -Job $old -ErrorAction SilentlyContinue}
    Remove-Job -Job $old -Force -ErrorAction SilentlyContinue
    [void]$script:BackgroundJobs.Remove($Name)
  }
  try {
    if($Arguments.Count){$job=Start-Job -ScriptBlock $ScriptBlock -ArgumentList $Arguments -ErrorAction Stop}
    else{$job=Start-Job -ScriptBlock $ScriptBlock -ErrorAction Stop}
    $script:BackgroundJobs[$Name]=$job
    Set-ExecutionActivity $Name
    if($script:BackgroundPollTimer -and -not $script:BackgroundPollTimer.Enabled){$script:BackgroundPollTimer.Start()}
  } catch { Set-Status ('Could not start background task: {0}' -f $_.Exception.Message) }
}
$script:BackgroundPollTimer=New-Object System.Windows.Forms.Timer
$script:BackgroundPollTimer.Interval=250
$script:CatalogRenderTimer=New-Object System.Windows.Forms.Timer
$script:CatalogRenderTimer.Interval=250
$script:CatalogRenderTimer.Add_Tick({$script:CatalogRenderTimer.Stop();Render-AppCatalog})
$script:AppSearchTimer=New-Object System.Windows.Forms.Timer
$script:AppSearchTimer.Interval=180
$script:AppSearchTimer.Add_Tick({$script:AppSearchTimer.Stop();Render-AppList})
$script:StartupSearchTimer=New-Object System.Windows.Forms.Timer
$script:StartupSearchTimer.Interval=180
$script:StartupSearchTimer.Add_Tick({$script:StartupSearchTimer.Stop();Render-StartupList})
$script:BackgroundPollTimer.Add_Tick({
  Update-ExecutionActivityDisplay
  foreach($name in @($script:BackgroundJobs.Keys)) {
    $job=$script:BackgroundJobs[$name]
    if([string]$job.State -notin @('Completed','Failed','Stopped')){continue}
    $output=@();$failure=''
    try {$output=@(Receive-Job -Job $job -ErrorAction SilentlyContinue)}catch{$failure=$_.Exception.Message}
    if($job.State -ne 'Completed' -and -not $failure){$failure=[string]$job.ChildJobs[0].JobStateInfo.Reason}
    Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
    [void]$script:BackgroundJobs.Remove($name)
    if($failure -or -not $output.Count) {
      Set-ExecutionActivity $name -Complete -Result 'Failed:'
      if($name -eq 'temp-scan' -and $script:TempScanButton){$script:TempScanButton.Enabled=$true}
      if($name -eq 'apps'){$script:AppCountLabel.Text='App inventory could not be loaded.'}
      if($name -like 'package-*'){Add-ChangeHistory 'Package operation' 'Failed' $false $failure}
      elseif($name -in @('temp-clean','shader-clean','driver-remove','uninstall')){$actionLabel=switch($name){'temp-clean'{'Clean temporary files'}'shader-clean'{'Clear DirectX shader cache'}'driver-remove'{'Remove NVIDIA driver packages'}'uninstall'{'Uninstall selected apps'}};Add-ChangeHistory $actionLabel 'Failed' $false $failure}
      Set-Status ("Background task '$name' failed. " + $failure)
      continue
    }
    Set-ExecutionActivity $name -Complete -Result 'Completed:'
    $payload=$output[-1]
    switch($name) {
      'apps' { Apply-AppInventory $payload }
      'startup' { Apply-StartupInventory $payload }
      'drivers' { Apply-DriverInventory $payload }
      'temp-scan' {$script:TempPreview=$payload;$script:TempScanButton.Enabled=$true;$cleanButton.Enabled=([long]$payload.TotalFiles -gt 0);$script:TempPreviewList.Items.Clear();foreach($folder in @($payload.Folders)){$row=New-Object System.Windows.Forms.ListViewItem([string]$folder.Path);[void]$row.SubItems.Add(([string]$folder.Files));[void]$row.SubItems.Add((Format-ByteCount ([long]$folder.Bytes)));[void]$script:TempPreviewList.Items.Add($row)};$script:TempScanSummary.Text=('Estimated total: {0} files | {1} | scanned {2}' -f $payload.TotalFiles,(Format-ByteCount ([long]$payload.TotalBytes)),$payload.ScannedAt);Set-Status 'Temporary-file scan finished. Review the estimate before cleanup.'}
      'temp-clean' {Set-Status ('Temporary cleanup finished. Items removed: {0}; files in use or protected were skipped.' -f $payload.Removed);Add-ChangeHistory 'Clean temporary files' 'Completed' $false ('Removed {0} top-level items. Items can include folders; in-use or protected items were skipped.' -f $payload.Removed);Show-Notice ('Temporary file cleanup finished. Items removed: {0}. Files in use were skipped.' -f $payload.Removed)}
      'shader-clean' {$script:ShaderResult.Text=('Last cleanup: {0} cache items removed | about {1:N1} MB' -f $payload.Removed,$payload.FreedMb);Set-Status 'DirectX shader cache cleanup finished.';Add-ChangeHistory 'Clear DirectX shader cache' 'Completed' $false ('Removed {0} top-level cache items; approximate prior size {1:N1} MB.' -f $payload.Removed,$payload.FreedMb);Show-Notice ('Shader cache cleanup finished. Windows and games will rebuild it. Approximate cache size before cleanup: {0:N1} MB.' -f $payload.FreedMb)}
      'restore-point' {if($payload.Created){Set-Status 'Restore point created.';Show-Notice 'Windows created a restore point.'}else{Set-Status 'Windows could not create a restore point.';Show-Notice ('Windows could not create a restore point. '+$payload.Error) 'Restore point unavailable' 'Warning'}}
      'tweak-restore-point' {
        $continue=$true
        if(-not $payload.Created){$answer=[System.Windows.Forms.MessageBox]::Show('Windows could not create a restore point. Continue with the saved registry backup only?','Restore point unavailable',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2);$continue=($answer -eq [System.Windows.Forms.DialogResult]::Yes)}
        if($continue){Complete-ApplyTweaks @($script:PendingTweaks)}else{Set-Status 'Canceled. No tweaks were applied.'}
        $script:PendingTweaks=@()
      }
      'driver-prepare' {
        $continue=[bool]$payload.Created
        if(-not $continue){$answer=[System.Windows.Forms.MessageBox]::Show('Windows could not create a restore point. Continue with NVIDIA driver package removal anyway? Keep a current NVIDIA installer available.','Restore point unavailable',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2);$continue=($answer -eq [System.Windows.Forms.DialogResult]::Yes)}
        if($continue){Start-UiBackgroundTask -Name 'driver-remove' -ScriptBlock $script:DriverRemoveWorker -Arguments @($script:PendingDriverRemovalJson);Set-Status 'Removing selected NVIDIA packages in the background...'}else{Set-Status 'Driver removal canceled because a restore point was unavailable.';$script:PendingDriverRemovalJson=$null}
      }
      'driver-remove' {Refresh-DriverList;$result='Completed';if([int]$payload.Failed -gt 0){$result='Completed with failures'};Add-ChangeHistory 'Remove NVIDIA driver packages' $result $false ('Removed {0}; Windows refused or could not remove {1}. The active display package is excluded.' -f $payload.Removed,$payload.Failed);Set-Status ('NVIDIA driver cleanup finished. Removed: {0}; failed: {1}.' -f $payload.Removed,$payload.Failed);Show-Notice ('Removal finished. Removed: {0}; not removed: {1}. Windows can refuse packages it still needs.' -f $payload.Removed,$payload.Failed);$script:PendingDriverRemovalJson=$null}
      'mpo-restore-point' {$continue=[bool]$payload.Created;if(-not $continue){$answer=[System.Windows.Forms.MessageBox]::Show('Windows could not create a restore point. Continue with the saved registry backup only?','Restore point unavailable',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2);$continue=($answer -eq [System.Windows.Forms.DialogResult]::Yes)};if($continue){$mode=$script:PendingMpoMode;$script:PendingMpoMode=$null;Apply-MpoSetting $mode -SkipPreparation}else{Set-Status 'Display change canceled because a restore point was unavailable.';$script:PendingMpoMode=$null}}
      'ultimate-restore-point' {$continue=[bool]$payload.Created;if(-not $continue){$answer=[System.Windows.Forms.MessageBox]::Show('Windows could not create a restore point. Continue with the saved power-plan backup only?','Restore point unavailable',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2);$continue=($answer -eq [System.Windows.Forms.DialogResult]::Yes)};if($continue){Enable-UltimatePlan -SkipPreparation}else{Set-Status 'Power plan change canceled because a restore point was unavailable.'}}
      'dashboard' {
        $script:DashboardLabels.Windows.Text=[string]$payload.Windows
        $script:DashboardLabels.CPU.Text=[string]$payload.CPU
        $script:DashboardLabels.Memory.Text=[string]$payload.Memory
        $script:DashboardLabels.Disk.Text=[string]$payload.Disk
        $script:DashboardLabels.GPU.Text=[string]$payload.GPU
        $script:DashboardFree=[string]$payload.Free
        Update-DashboardCounts
        Set-Status 'Dashboard refreshed.'
      }
      'uninstall' {
        if($script:PendingAppComparison){$script:PendingAppComparison.Removed=[int]$payload.Removed;$script:PendingAppComparison.Failed=([int]$payload.Failed+$script:PendingAppComparison.Protected)}
        $result='Completed';if([int]$payload.Failed -gt 0){$result='Completed with failures'};Add-ChangeHistory 'Uninstall selected apps' $result ([bool]$payload.RestartRequired) ('Removed {0}; failed or protected {1}.' -f $payload.Removed,([int]$payload.Failed+$script:PendingAppComparison.Protected))
        Set-Status ('Batch uninstall finished. Removed: {0}; failed or protected: {1}.' -f $payload.Removed,([int]$payload.Failed+$script:PendingAppComparison.Protected))
        Refresh-AppList
      }
      'catalog-updates' {
        if($payload.Error){$script:CatalogUpdatesScanned=$false;$updatesOnlyButton.Enabled=$false;Set-Status ('WinGet update scan failed: '+$payload.Error)}else{$script:CatalogUpdateIds=@{};foreach($id in @($payload.Ids)){$script:CatalogUpdateIds[[string]$id]=$true};$script:CatalogUpdatesScanned=$true;$updatesOnlyButton.Enabled=$true;$updatesOnlyButton.Text=('Updates only ({0})' -f $script:CatalogUpdateIds.Count);$script:CatalogUpdatesOnly=$true;Render-AppCatalog;Set-Status ('WinGet update scan finished. Available updates found for {0} catalog app(s).' -f $script:CatalogUpdateIds.Count)}
      }
    }
    if($name -like 'package-*'){
      $result='Completed';if([int]$payload.Failed -gt 0){$result='Completed with failures'}
      $actionLabel=switch([string]$payload.Action){'Install'{'Install selected apps'}'Upgrade'{'Update selected apps'}'Uninstall'{'Uninstall selected apps'}'UpgradeAll'{'Update all packages'}default{'Package operation'}}
      $details=('Manager: {0}; succeeded: {1}; failed: {2}; selected or command count: {3}.' -f $payload.Manager,$payload.Succeeded,$payload.Failed,$payload.Total)
      Add-ChangeHistory $actionLabel $result ([bool]$payload.RestartRequired) $details
      Set-Status ('{0} finished. Succeeded: {1}; failed: {2}{3}.' -f $actionLabel,$payload.Succeeded,$payload.Failed,$(if($payload.RestartRequired){'; restart may be needed'}else{''}))
      Show-Notice ($script:StatusLabel.Text) 'Package operation finished' $(if([int]$payload.Failed -gt 0){'Warning'}else{'Information'})
    }
  }
  if($script:BackgroundJobs.Count -eq 0){$script:BackgroundPollTimer.Stop()}
})
$script:Form.Add_FormClosed({
  if($script:BackgroundPollTimer){$script:BackgroundPollTimer.Stop();$script:BackgroundPollTimer.Dispose()}
  if($script:CatalogRenderTimer){$script:CatalogRenderTimer.Stop();$script:CatalogRenderTimer.Dispose()}
  if($script:AppSearchTimer){$script:AppSearchTimer.Stop();$script:AppSearchTimer.Dispose()}
  if($script:StartupSearchTimer){$script:StartupSearchTimer.Stop();$script:StartupSearchTimer.Dispose()}
  foreach($job in @($script:BackgroundJobs.Values)){if($job.State -eq 'Running'){Stop-Job -Job $job -ErrorAction SilentlyContinue};Remove-Job -Job $job -Force -ErrorAction SilentlyContinue}
})
$script:AppSearch.Add_TextChanged({$script:AppSearchTimer.Stop();$script:AppSearchTimer.Start()})
$refreshApps.Add_Click({if(Confirm-Action 'Refresh app list' 'Reads installed app names and publishers again. It does not remove apps.') {Refresh-AppList}})
$allAppsButton.Add_Click({if(Confirm-Action 'Select visible apps' 'Checks removable apps currently visible in the list. This only changes selection; nothing is uninstalled.') {foreach($row in $script:AppList.Items){$row.Checked=($row.Tag.CanRemove -and -not $row.Tag.Protected)};Set-Status 'All visible removable apps selected. Review before uninstalling.'}})
$clearAppsButton.Add_Click({if(Confirm-Action 'Clear app selection' 'Unchecks the selected app rows. It does not change installed apps.') {foreach($row in $script:AppList.Items){$row.Checked=$false};Set-Status 'Selection cleared.'}})
$uninstallAppsButton.Add_Click({Uninstall-SelectedApps})

$startupTab=New-Tab 'Startup'
$startupTab.Controls.Add((New-Label 'Choose items that do not need to launch when you sign in. Changes apply to this Windows account and can be restored here.' 20 14 980 38 10))
$script:StartupSearch=New-Object System.Windows.Forms.TextBox
$script:StartupSearch.Location=New-Object System.Drawing.Point(20,55);$script:StartupSearch.Size=New-Object System.Drawing.Size(430,28)
$script:StartupSearch.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$script:StartupSearch.ForeColor=[System.Drawing.Color]::White
$startupTab.Controls.Add($script:StartupSearch)
$refreshStartup=New-Button 'Refresh list' 464 51 120
$startupTab.Controls.Add($refreshStartup)
$script:StartupCountLabel=New-Label 'Detecting startup items...' 600 55 370 28 9
$startupTab.Controls.Add($script:StartupCountLabel)
$script:StartupList=New-Object System.Windows.Forms.ListView
$script:StartupList.Location=New-Object System.Drawing.Point(20,94);$script:StartupList.Size=New-Object System.Drawing.Size(700,382);$script:StartupList.Anchor='Top,Bottom,Left'
$script:StartupList.View='Details';$script:StartupList.CheckBoxes=$true;$script:StartupList.FullRowSelect=$true;$script:StartupList.GridLines=$true
$script:StartupList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:StartupList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:StartupList.Columns.Add('Startup item',205);[void]$script:StartupList.Columns.Add('Status',85);[void]$script:StartupList.Columns.Add('Location',170);[void]$script:StartupList.Columns.Add('Command or file',230)
$startupTab.Controls.Add($script:StartupList)
$startupSide=New-Object System.Windows.Forms.GroupBox
$startupSide.Text='Before / after';$startupSide.Location=New-Object System.Drawing.Point(738,94);$startupSide.Size=New-Object System.Drawing.Size(250,382);$startupSide.ForeColor=[System.Drawing.Color]::White
$startupTab.Controls.Add($startupSide)
$script:StartupBefore=New-Label 'Before: waiting for list' 12 29 224 44 9
$script:StartupAfter=New-Label 'After: choose a change' 12 78 224 44 9
$startupSide.Controls.Add($script:StartupBefore);$startupSide.Controls.Add($script:StartupAfter)
$selectStartupButton=New-Button 'Select enabled' 12 140 220
$disableStartupButton=New-Button 'Disable selected' 12 186 220
$restoreStartupButton=New-Button 'Restore selected' 12 232 220
$clearStartupButton=New-Button 'Clear selection' 12 278 220
$startupSide.Controls.AddRange([System.Windows.Forms.Control[]]@($selectStartupButton,$disableStartupButton,$restoreStartupButton,$clearStartupButton))
$startupSide.Controls.Add((New-Label 'Only current-user Run entries and Startup-folder shortcuts are managed.' 12 326 224 42 9))
$startupTab.Controls.Add((New-Label 'Disabling an item removes its auto-start entry; the saved copy can be restored from this tab.' 20 493 950 34 9))
$script:StartupSearch.Add_TextChanged({$script:StartupSearchTimer.Stop();$script:StartupSearchTimer.Start()})
$refreshStartup.Add_Click({if(Confirm-Action 'Refresh startup list' 'Reads this account current startup entries again. It does not enable or disable anything.') {Refresh-StartupList}})
$selectStartupButton.Add_Click({if(Confirm-Action 'Select enabled startup items' 'Checks startup items currently enabled for this account. It does not disable them.') {foreach($row in $script:StartupList.Items){$row.Checked=[bool]$row.Tag.Enabled};Set-Status 'Enabled startup items selected.'}})
$disableStartupButton.Add_Click({Disable-SelectedStartup})
$restoreStartupButton.Add_Click({Restore-SelectedStartup})
$clearStartupButton.Add_Click({if(Confirm-Action 'Clear startup selection' 'Unchecks selected startup rows. It does not change Windows startup settings.') {foreach($row in $script:StartupList.Items){$row.Checked=$false};Set-Status 'Startup selection cleared.'}})

$systemTab=New-Tab 'System'
$systemTab.Controls.Add((New-Label 'Open common Windows controls. Review changes in Windows Settings before applying them.' 24 25 920 44 11))
$startupButton=New-Button 'Startup apps' 24 90 190
$updateButton=New-Button 'Windows Update' 230 90 190
$powerButton=New-Button 'Power settings' 436 90 190
$displayButton=New-Button 'Display settings' 642 90 190
$browserButton=New-Button 'Default browser' 848 90 150
$appearanceButton=New-Button 'Performance options' 24 150 220
$bitlockerButton=New-Button 'BitLocker settings' 24 210 220
$servicesButton=New-Button 'Windows Services' 266 210 220
$networkButton=New-Button 'Network adapters' 508 210 220
$systemTab.Controls.AddRange([System.Windows.Forms.Control[]]@($startupButton,$updateButton,$powerButton,$displayButton,$browserButton,$appearanceButton,$bitlockerButton,$servicesButton,$networkButton))
$startupButton.Add_Click({Open-SettingsAfterConfirm 'Open Startup apps' 'Opens the Windows page where you can review which apps start with Windows. No startup item is changed here.' 'ms-settings:startupapps' 'Opened Startup apps settings.'})
$updateButton.Add_Click({Open-SettingsAfterConfirm 'Open Windows Update' 'Opens the Windows Update page. No update is installed by opening this page.' 'ms-settings:windowsupdate' 'Opened Windows Update settings.'})
$powerButton.Add_Click({Open-SettingsAfterConfirm 'Open Power settings' 'Opens Windows power and sleep options. No power setting is changed by opening this page.' 'ms-settings:powersleep' 'Opened Power settings.'})
$displayButton.Add_Click({Open-SettingsAfterConfirm 'Open Display settings' 'Opens Windows display options. No display setting is changed by opening this page.' 'ms-settings:display' 'Opened Display settings.'})
$browserButton.Add_Click({Open-SettingsAfterConfirm 'Open Default apps' 'Opens Windows default app settings so you can choose your preferred browser.' 'ms-settings:defaultapps' 'Opened default app settings.'})
$appearanceButton.Add_Click({if(Confirm-Action 'Adjust visual performance' 'Opens Windows Performance Options, where you can adjust animations, shadows, and other visual effects yourself. This button does not change them.') {Start-Process 'SystemPropertiesPerformance.exe';Set-Status 'Opened Windows Performance Options.'}})
$bitlockerButton.Add_Click({if(Confirm-Action 'Review BitLocker settings' 'Opens the Windows drive-encryption management page. Tweak ybx will not decrypt drives or remove recovery protectors. Decryption can expose your files if the device is lost.') {Start-Process 'control.exe' -ArgumentList '/name Microsoft.BitLockerDriveEncryption';Set-Status 'Opened BitLocker management.'}})
$servicesButton.Add_Click({if(Confirm-Action 'Review Windows services' 'Opens the Services console for review. Changing Windows services can disable updates, networking, audio, printing, or sign-in. Tweak ybx does not change any service here.') {Start-Process 'services.msc';Set-Status 'Opened Windows Services.'}})
$networkButton.Add_Click({if(Confirm-Action 'Review network adapters' 'Opens Network Connections. Disabling IPv6 or changing adapter properties can disrupt internet access, VPNs, or local network features. Tweak ybx does not change adapter settings here.') {Start-Process 'ncpa.cpl';Set-Status 'Opened Network Connections.'}})

$toolsTab=New-Tab 'Tools'
$toolsTab.Controls.Add((New-Label 'Optional utilities from their publishers. Tweak ybx opens the official download page; you choose whether to download or install.' 24 24 1000 52 11))
$toolsTab.Controls.Add((New-Label 'Bulk Crap Uninstaller (BCU)' 24 104 460 32 15))
$toolsTab.Controls.Add((New-Label 'Finds installed and portable programs, helps remove several apps, and can look for leftover files. Review every removal because its advanced cleanup can delete app data.' 24 142 980 60 10))
$bcuButton=New-Button 'Open official BCU site' 24 214 220
$toolsTab.Controls.Add($bcuButton)
$bcuButton.Add_Click({Open-SettingsAfterConfirm 'Open Bulk Crap Uninstaller site' 'Opens the publisher website. Download and installation are optional and are not performed by Tweak ybx.' 'https://www.bcuninstaller.com/' 'Opened the official BCU website.'})
$toolsTab.Controls.Add((New-Label 'WizTree' 24 286 460 32 15))
$toolsTab.Controls.Add((New-Label 'Scans storage and shows which folders and files use the most disk space. Use the results to decide what you recognize and can safely remove; large Windows folders should not be deleted casually.' 24 324 980 60 10))
$wizTreeButton=New-Button 'Open official WizTree download' 24 396 250
$toolsTab.Controls.Add($wizTreeButton)
$wizTreeButton.Add_Click({Open-SettingsAfterConfirm 'Open WizTree download page' 'Opens the official WizTree download page. Tweak ybx does not download or install it.' 'https://www.diskanalyzer.com/download' 'Opened the official WizTree download page.'})

$driversTab=New-Tab 'GPU Drivers'
$driversTab.Controls.Add((New-Label 'NVIDIA only: review older third-party display driver packages. Removing unused old versions may free some storage and reduce rollback options; it does not promise a speed increase.' 20 14 1030 54 10))
$script:DriverList=New-Object System.Windows.Forms.ListView
$script:DriverList.Location=New-Object System.Drawing.Point(20,76);$script:DriverList.Size=New-Object System.Drawing.Size(1050,310);$script:DriverList.Anchor='Top,Left,Right'
$script:DriverList.View='Details';$script:DriverList.CheckBoxes=$true;$script:DriverList.FullRowSelect=$true;$script:DriverList.GridLines=$true
$script:DriverList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:DriverList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:DriverList.Columns.Add('Published INF',110);[void]$script:DriverList.Columns.Add('Provider',180);[void]$script:DriverList.Columns.Add('Version',120);[void]$script:DriverList.Columns.Add('Reported INF path',610)
$driversTab.Controls.Add($script:DriverList)
$scanDriversButton=New-Button 'Scan older drivers' 20 408 200
$openDriverPathButton=New-Button 'Open selected file location' 236 408 235
$removeDriversButton=New-Button 'Remove selected packages' 487 408 240
$removeDriversButton.BackColor=[System.Drawing.Color]::FromArgb(147,56,56)
$driversTab.Controls.AddRange([System.Windows.Forms.Control[]]@($scanDriversButton,$openDriverPathButton,$removeDriversButton))
$scanDriversButton.BringToFront();$openDriverPathButton.BringToFront();$removeDriversButton.BringToFront()
$script:DriverStatus=New-Label 'Scan to show NVIDIA candidate packages and their paths. Active display driver packages are excluded.' 20 462 1040 46 9
$driversTab.Controls.Add($script:DriverStatus)
$scanDriversButton.Add_Click({if(Confirm-Action 'Scan display drivers' 'Reads the installed display driver package inventory. It does not remove or change any driver.') {Refresh-DriverList}})
$openDriverPathButton.Add_Click({Open-SelectedDriverLocation})
$removeDriversButton.Add_Click({Remove-SelectedDisplayDrivers})

$maintenanceTab=New-Tab 'Maintenance'
$maintenanceTab.Controls.Add((New-Label 'Clean user %TEMP% and Windows Temp folders. This frees storage; speed gains vary by PC.' 24 26 980 48 11))
$script:TempScanButton=New-Button 'Scan temporary files' 24 84 220
$cleanButton=New-Button 'Clean reviewed files' 260 84 220
$cleanButton.Enabled=$false
$maintenanceTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:TempScanButton,$cleanButton))
$script:TempScanSummary=New-Label 'Scan to estimate file count and size before cleanup.' 24 132 990 28 10
$maintenanceTab.Controls.Add($script:TempScanSummary)
$script:TempPreviewList=New-Object System.Windows.Forms.ListView
$script:TempPreviewList.Location=New-Object System.Drawing.Point(24,166);$script:TempPreviewList.Size=New-Object System.Drawing.Size(850,182);$script:TempPreviewList.Anchor='Top,Left,Right';$script:TempPreviewList.View='Details';$script:TempPreviewList.FullRowSelect=$true;$script:TempPreviewList.GridLines=$true
$script:TempPreviewList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:TempPreviewList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:TempPreviewList.Columns.Add('Folder',560);[void]$script:TempPreviewList.Columns.Add('Files',100);[void]$script:TempPreviewList.Columns.Add('Estimated size',150);$maintenanceTab.Controls.Add($script:TempPreviewList)
$maintenanceTab.Controls.Add((New-Label 'Estimates can change while Windows and apps are running. Files in use or protected by Windows may be skipped.' 24 356 1000 38 9))
$script:TempScanButton.Add_Click({Scan-TempFolders})
$cleanButton.Add_Click({Clean-Temp})
$diskCleanupButton=New-Button 'Open Windows Disk Cleanup' 24 410 235
$maintenanceTab.Controls.Add($diskCleanupButton)
$diskCleanupButton.Add_Click({if(Confirm-Action 'Open Windows Disk Cleanup' 'Opens Windows Disk Cleanup so you can review categories and choose what to remove. Nothing is deleted by opening the tool.') {Start-Process cleanmgr.exe;Set-Status 'Opened Windows Disk Cleanup.'}})
$shaderButton=New-Button 'Clear DirectX shader cache' 24 468 260
$maintenanceTab.Controls.Add($shaderButton)
$maintenanceTab.Controls.Add((New-Label 'Windows and games rebuild this cache. The first game launch afterward may stutter temporarily.' 24 512 950 38 9))
$script:ShaderResult=New-Label 'No shader cache cleanup yet.' 24 552 950 32 10
$maintenanceTab.Controls.Add($script:ShaderResult)
$shaderButton.Add_Click({Clear-ShaderCache})

$recoveryTab=New-Tab 'Recovery'
$recoveryTab.Controls.Add((New-Label 'Create a Windows restore point, or restore the settings backed up by this tool.' 24 26 920 42 11))
$pointButton=New-Button 'Create restore point' 24 90 220
$restoreButton=New-Button 'Restore saved settings' 260 90 220
$recoveryTab.Controls.AddRange([System.Windows.Forms.Control[]]@($pointButton,$restoreButton))
$recoveryTab.Controls.Add((New-Label 'System Restore availability depends on Windows System Protection and free disk space.' 24 150 910 36 9))
$recoveryTab.Controls.Add((New-Label 'The saved settings backup does not restore uninstalled apps or deleted temporary files.' 24 188 910 36 9))
$pointButton.Add_Click({
  if(-not (Confirm-Action 'Create a restore point' 'Asks Windows to save a restore point now. This requires System Protection and available disk space.')) { return }
  if(-not (Is-Admin)) { Relaunch-Admin '-CreatePointOnStart'; return }
  $worker={try{Checkpoint-Computer -Description 'Tweak ybx - Before changes' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop;[pscustomobject]@{Created=$true;Error=''}}catch{[pscustomobject]@{Created=$false;Error=$_.Exception.Message}}}
  Start-UiBackgroundTask -Name 'restore-point' -ScriptBlock $worker
  Set-Status 'Creating a restore point in the background...'
})
$restoreButton.Add_Click({Restore-SavedSettings})

$historyTab=New-Tab 'History'
$historyTab.Controls.Add((New-Label 'Recent changes confirmed in Tweak ybx, their result, and whether a restart or sign-out may be needed.' 24 22 1020 34 10))
$script:HistoryCountLabel=New-Label 'Loading local history...' 24 58 900 26 9;$historyTab.Controls.Add($script:HistoryCountLabel)
$script:HistoryList=New-Object System.Windows.Forms.ListView
$script:HistoryList.Location=New-Object System.Drawing.Point(24,92);$script:HistoryList.Size=New-Object System.Drawing.Size(1080,390);$script:HistoryList.Anchor='Top,Bottom,Left,Right';$script:HistoryList.View='Details';$script:HistoryList.FullRowSelect=$true;$script:HistoryList.GridLines=$true
$script:HistoryList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:HistoryList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:HistoryList.Columns.Add('Change',250);[void]$script:HistoryList.Columns.Add('Time',165);[void]$script:HistoryList.Columns.Add('Result',145);[void]$script:HistoryList.Columns.Add('Restart required',170);$historyTab.Controls.Add($script:HistoryList)
$refreshHistoryButton=New-Button 'Refresh history' 24 498 180;$historyTab.Controls.Add($refreshHistoryButton);$refreshHistoryButton.Add_Click({Refresh-ChangeHistory})
Refresh-ChangeHistory

$footer=New-Object System.Windows.Forms.Panel
$footer.Dock='Bottom';$footer.Height=54;$footer.BackColor=[System.Drawing.Color]::FromArgb(29,35,46)
$script:Form.Controls.Add($footer)
$script:StatusLabel=New-Label 'Ready. Select a category to begin.' 20 5 980 21 9
$footer.Controls.Add($script:StatusLabel)
$script:ExecutionLabel=New-Label 'No operation running.' 20 28 790 20 8
$script:ExecutionLabel.ForeColor=[System.Drawing.Color]::FromArgb(147,177,210);$footer.Controls.Add($script:ExecutionLabel)
$script:ExecutionProgress=New-Object System.Windows.Forms.ProgressBar;$script:ExecutionProgress.Location=New-Object System.Drawing.Point(830,29);$script:ExecutionProgress.Size=New-Object System.Drawing.Size(190,15);$script:ExecutionProgress.Style='Marquee';$script:ExecutionProgress.MarqueeAnimationSpeed=28;$script:ExecutionProgress.Visible=$false;$script:ExecutionProgress.Anchor='Top,Right';$footer.Controls.Add($script:ExecutionProgress)
$footer.Add_SizeChanged({$script:ExecutionProgress.Location=New-Object System.Drawing.Point([Math]::Max(200,$footer.ClientSize.Width-215),29);$script:ExecutionLabel.Width=[Math]::Max(150,$footer.ClientSize.Width-260)})
$script:ActivityStarted=@{};$script:LastActivityText='No operation running.'

$tabs.Location=New-Object System.Drawing.Point(18,130)
$tabs.Size=New-Object System.Drawing.Size([Math]::Max(720,$script:Form.ClientSize.Width-36),[Math]::Max(450,$script:Form.ClientSize.Height-130-$footer.Height-12))
$script:AppZoomMetrics=New-Object System.Collections.ArrayList
foreach($page in $tabs.TabPages){$page.AutoScroll=$true;if($page -eq $installTab){$page.AutoScrollPosition=New-Object System.Drawing.Point(0,0);$page.HorizontalScroll.Enabled=$false};Save-AppZoomMetrics $page}

if($ApplyOnStart) { Apply-Tweaks @($ApplyOnStart -split ','); exit }
if($ApplyMpo) { Apply-MpoSetting $ApplyMpo; exit }
if($EnableUltimatePlan) { Enable-UltimatePlan; exit }
if($RemoveUltimatePlan) { Remove-UltimatePlan; exit }
if($RestoreOnStart) { Restore-SavedSettings; exit }
if($RestoreGamingSetupOnStart) { Restore-GamingSetup; exit }
if($CreatePointOnStart) {
  if(New-RestorePoint) { Show-Notice 'Windows created a restore point.' }
  else { Show-Notice 'Windows could not create a restore point. Check System Protection and available space.' 'Restore point unavailable' 'Warning' }
  exit
}

Set-Status 'Loading device and app information in the background...'
Refresh-AppList
Refresh-StartupList
Update-Dashboard
[void]$script:Form.ShowDialog()
