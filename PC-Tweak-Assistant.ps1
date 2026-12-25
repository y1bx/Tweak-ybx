param([string]$ApplyOnStart, [switch]$RestoreOnStart, [switch]$RestoreGamingSetupOnStart, [switch]$CreatePointOnStart, [string]$ApplyMpo, [switch]$EnableUltimatePlan, [switch]$RemoveUltimatePlan, [switch]$AdminApproved, [switch]$MonitorGameSession)

$ErrorActionPreference = 'Stop'
# Update these values for each published app release.
$script:AppVersion = '1.0.61'
$script:ReleaseHighlights = @(
  'YBX Disk Queue Shield: temporarily lowers selected apps during sustained disk pressure',
  'Disk Shield restores selected process modes when disk pressure eases or the session ends',
  'Saved Disk Shield state is restored when Tweak ybx is opened again',
  'Tweaks continue after an individual setting is blocked by Windows',
  'Failed partial changes are rolled back without retrying unchanged protected values',
  'Clear partial-success messages show which selected tweak was skipped',
  'MPO, Brave, and saved-setting restores report access failures and keep retryable backups',
  'Crash Detective reports game exits and nearby Windows events',
  'Local game-session CPU and memory pressure summaries',
  'Game Governor with per-game reversible resource profiles',
  'Per-process CPU caps, EcoQoS, and memory-priority controls',
  'Automatic recovery when a managed game closes or the app restarts',
  'Per-game GPU and temporary power-plan preferences',
  'Clearer Performance page with responsive sections',
  'Custom dark scrollbars match the app colors',
  'Release notes fit the screen and scroll to show every item',
  'Fixed startup in Windows PowerShell 5.1',
  'Performance Lab with measured CPU and memory sessions',
  'Same-profile comparisons and background-process checks',
  'RAM growth observation and overlay process scan',
  'Timed safety fuse for testing selected tweaks',
  'Private benchmark export and comparison',
  'One-button gaming and privacy setup',
  'Brave AI and News controls with restore',
  'Startup controls for Adobe and Logitech'
)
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
    if($MonitorGameSession) { $adminArguments+='-MonitorGameSession' }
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
$script:PerformanceHistoryFile = Join-Path $script:StateDir 'performance-sessions.json'
$script:GameProfilesFile = Join-Path $script:StateDir 'game-profiles.json'
$script:GameSessionFile = Join-Path $script:StateDir 'active-game-session.json'
$script:DiskShieldStateFile = Join-Path $script:StateDir 'disk-shield-session.json'
$script:GameDiagnosticsFile = Join-Path $script:StateDir 'game-diagnostics.json'
$script:SafetyFuseFile = Join-Path $script:StateDir 'pending-tweak-trial.json'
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
$script:BraveFeatureBackupFile=Join-Path $script:StateDir 'brave-features-backup.json'
$script:BraveFeatureValues=@(
  @{Path='HKCU:\Software\Policies\BraveSoftware\Brave';Name='BraveAIChatEnabled';Value=0;Kind='DWord'},
  @{Path='HKCU:\Software\Policies\BraveSoftware\Brave';Name='BraveNewsDisabled';Value=1;Kind='DWord'}
)

function Save-GameSessionState($State) {
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  $temporaryPath=$script:GameSessionFile+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
  try {ConvertTo-Json -InputObject $State -Depth 10 | Set-Content -LiteralPath $temporaryPath -Encoding UTF8;Move-Item -LiteralPath $temporaryPath -Destination $script:GameSessionFile -Force -ErrorAction Stop}
  finally {if(Test-Path -LiteralPath $temporaryPath){Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue}}
}
function Get-GameDiagnosticReports {
  if(-not (Test-Path -LiteralPath $script:GameDiagnosticsFile)){return @()}
  try {$parsed=Get-Content -LiteralPath $script:GameDiagnosticsFile -Raw | ConvertFrom-Json -ErrorAction Stop;if($parsed -is [array]){foreach($report in $parsed){Write-Output $report};return};if($null -ne $parsed){return $parsed};return @()} catch {return @()}
}
function Initialize-GameDiagnosticState($State) {
  if(-not $State){return $null}
  if(-not $State.PSObject.Properties['SessionId']){$State | Add-Member -NotePropertyName SessionId -NotePropertyValue ([guid]::NewGuid().ToString('N')) -Force}
  if(-not $State.PSObject.Properties['ExitCodeAvailable']){$State | Add-Member -NotePropertyName ExitCodeAvailable -NotePropertyValue $false -Force}
  if(-not $State.PSObject.Properties['ExitCode']){$State | Add-Member -NotePropertyName ExitCode -NotePropertyValue $null -Force}
  if(-not $State.PSObject.Properties['EndedAt']){$State | Add-Member -NotePropertyName EndedAt -NotePropertyValue '' -Force}
  if(-not $State.PSObject.Properties['PeakSystemCpuPercent']){$State | Add-Member -NotePropertyName PeakSystemCpuPercent -NotePropertyValue -1.0 -Force}
  if(-not $State.PSObject.Properties['PeakMemoryLoadPercent']){$State | Add-Member -NotePropertyName PeakMemoryLoadPercent -NotePropertyValue -1 -Force}
  if(-not $State.PSObject.Properties['DiagnosticSampleCount']){$State | Add-Member -NotePropertyName DiagnosticSampleCount -NotePropertyValue 0 -Force}
  return $State
}
function Add-GameDiagnosticSample($State,[double]$CpuPercent,[int]$MemoryLoadPercent) {
  if(-not $State){return}
  [void](Initialize-GameDiagnosticState $State)
  if($CpuPercent -ge 0){$State.PeakSystemCpuPercent=[Math]::Max([double]$State.PeakSystemCpuPercent,$CpuPercent)}
  if($MemoryLoadPercent -ge 0){$State.PeakMemoryLoadPercent=[Math]::Max([int]$State.PeakMemoryLoadPercent,$MemoryLoadPercent)}
  if($CpuPercent -ge 0 -or $MemoryLoadPercent -ge 0){$State.DiagnosticSampleCount=[int]$State.DiagnosticSampleCount+1}
}
function Get-GameDiagnosticEventSummary([string]$GamePath,[datetime]$StartedAt,[datetime]$EndedAt) {
  $appErrors=@();$driverResets=@();$memoryWarnings=@();$gameExe=[IO.Path]::GetFileName($GamePath);$gameName=[IO.Path]::GetFileNameWithoutExtension($GamePath)
  if($StartedAt -eq [datetime]::MinValue){$StartedAt=$EndedAt.AddHours(-2)}
  $queryEnd=$EndedAt.AddMinutes(2);if($queryEnd -gt (Get-Date).AddMinutes(1)){$queryEnd=(Get-Date).AddMinutes(1)}
  try {
    $applicationEvents=@(Get-WinEvent -FilterHashtable @{LogName='Application';Id=@(1000,1001);StartTime=$StartedAt;EndTime=$queryEnd} -MaxEvents 200 -ErrorAction Stop)
    foreach($event in $applicationEvents) {
      $message=[string]$event.Message
      if(($gameExe -and $message.IndexOf($gameExe,[System.StringComparison]::OrdinalIgnoreCase) -ge 0) -or ($gameName -and $message.IndexOf($gameName,[System.StringComparison]::OrdinalIgnoreCase) -ge 0)){$appErrors+=@([pscustomobject]@{Id=[int]$event.Id;TimeCreated=$event.TimeCreated.ToString('o')})}
    }
  } catch {}
  try {
    $systemEvents=@(Get-WinEvent -FilterHashtable @{LogName='System';Id=@(4101,2004);StartTime=$StartedAt;EndTime=$queryEnd} -MaxEvents 200 -ErrorAction Stop)
    foreach($event in $systemEvents) {
      if([int]$event.Id -eq 4101){$driverResets+=@([pscustomobject]@{Id=4101;TimeCreated=$event.TimeCreated.ToString('o')})}
      elseif([int]$event.Id -eq 2004){$memoryWarnings+=@([pscustomobject]@{Id=2004;TimeCreated=$event.TimeCreated.ToString('o')})}
    }
  } catch {}
  return [pscustomobject]@{ApplicationErrors=@($appErrors);DisplayDriverResets=@($driverResets);MemoryPressureEvents=@($memoryWarnings)}
}
function Save-GameDiagnosticReport($State) {
  if(-not $State){return $null}
  [void](Initialize-GameDiagnosticState $State)
  $sessionId=[string]$State.SessionId;if(-not $sessionId){$sessionId=[guid]::NewGuid().ToString('N');$State.SessionId=$sessionId}
  $existing=@(Get-GameDiagnosticReports | Where-Object {[string]$_.SessionId -eq $sessionId} | Select-Object -First 1)
  if($existing.Count){return $existing[0]}
  $endedAt=Get-Date;if($State.EndedAt){try{$endedAt=[datetime]$State.EndedAt}catch{}}
  $startedAt=[datetime]::MinValue;if($State.CreatedAt){try{$startedAt=[datetime]$State.CreatedAt}catch{}}
  $events=Get-GameDiagnosticEventSummary ([string]$State.GamePath) $startedAt $endedAt
  $findings=@();$summary='Game session ended; no matching Windows crash event was found.'
  if([bool]$State.ExitCodeAvailable) {
    $exitCode=[int]$State.ExitCode;$exitHex=([BitConverter]::ToUInt32([BitConverter]::GetBytes($exitCode),0)).ToString('X8')
    if($exitCode -eq 0){$findings+=@('The game process returned exit code 0. This does not rule out a game-specific kick or an error that was not written to Windows logs.')}
    else{$findings+=@(('The game process returned exit code {0} (0x{1}). A nonzero code is a clue, not a diagnosis by itself.' -f $exitCode,$exitHex));$summary='The game returned a nonzero process exit code.'}
  } else {$findings+=@('The game exit code was unavailable when the session ended.')}
  if($events.ApplicationErrors.Count){$ids=@($events.ApplicationErrors | ForEach-Object {[string]$_.Id} | Select-Object -Unique);$findings+=@(('Windows recorded a matching application error/report (event {0}) near this session.' -f ($ids -join ', ')));$summary='Windows logged an application error for this game near the session.'}
  if($events.DisplayDriverResets.Count){$findings+=@('Windows recorded a display driver recovery (System event 4101) near the session. This can point to a graphics driver or GPU stability issue, but does not prove the cause.');if($summary -like 'Game session ended*'){$summary='A display driver recovery was logged near this session.'}}
  if($events.MemoryPressureEvents.Count){$findings+=@('Windows recorded a resource exhaustion warning (System event 2004) near the session. Review memory pressure and the processes named in Event Viewer.');if($summary -like 'Game session ended*'){$summary='Windows logged a resource exhaustion warning near this session.'}}
  if(-not $events.ApplicationErrors.Count -and -not $events.DisplayDriverResets.Count -and -not $events.MemoryPressureEvents.Count){$findings+=@('No matching application crash, display driver recovery, or resource exhaustion events were found in the searched Windows logs. This cannot rule out a game kick or an issue recorded only by the game.')}
  if([double]$State.PeakSystemCpuPercent -ge 0){$findings+=@(('Peak system CPU load observed: {0:N0}%.' -f [double]$State.PeakSystemCpuPercent))}else{$findings+=@('System CPU load was unavailable for this session.')}
  if([int]$State.PeakMemoryLoadPercent -ge 0){$findings+=@(('Peak system memory load observed: {0}%.' -f [int]$State.PeakMemoryLoadPercent))}else{$findings+=@('System memory load was unavailable for this session.')}
  if(@($State.RestoreIssues).Count){$findings+=@(('Some session settings need manual restore review: {0}' -f (@($State.RestoreIssues) -join '; ')))}
  $report=[pscustomobject]@{Schema=1;SessionId=$sessionId;GameName=[IO.Path]::GetFileNameWithoutExtension([string]$State.GamePath);StartedAt=$(if($startedAt -eq [datetime]::MinValue){''}else{$startedAt.ToString('o')});EndedAt=$endedAt.ToString('o');ExitCodeAvailable=[bool]$State.ExitCodeAvailable;ExitCode=$(if([bool]$State.ExitCodeAvailable){[int]$State.ExitCode}else{$null});PeakSystemCpuPercent=$(if([double]$State.PeakSystemCpuPercent -ge 0){[Math]::Round([double]$State.PeakSystemCpuPercent,0)}else{$null});PeakMemoryLoadPercent=$(if([int]$State.PeakMemoryLoadPercent -ge 0){[int]$State.PeakMemoryLoadPercent}else{$null});EventIds=@(@($events.ApplicationErrors)+@($events.DisplayDriverResets)+@($events.MemoryPressureEvents) | ForEach-Object {[int]$_.Id} | Select-Object -Unique);Summary=$summary;Findings=@($findings)}
  $reports=@($report)+(Get-GameDiagnosticReports | Where-Object {[string]$_.SessionId -ne $sessionId});$reports=@($reports | Sort-Object {[datetime]$_.EndedAt} -Descending | Select-Object -First 50)
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null;$temporaryPath=$script:GameDiagnosticsFile+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
  try {ConvertTo-Json -InputObject @($reports) -Depth 8 | Set-Content -LiteralPath $temporaryPath -Encoding UTF8;Move-Item -LiteralPath $temporaryPath -Destination $script:GameDiagnosticsFile -Force -ErrorAction Stop} finally {if(Test-Path -LiteralPath $temporaryPath){Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue}}
  return $report
}
function Get-GamePowerPlans {
  $plans=@();$output=& powercfg.exe /list 2>$null
  foreach($line in @($output)) {
    if([string]$line -match '(?i)([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\s+\(([^\)]+)\)'){$plans+=@([pscustomobject]@{Guid=$matches[1];Name=$matches[2].Trim()})}
  }
  return @($plans)
}
function Get-ActiveGamePowerGuid {
  $output=& powercfg.exe /getactivescheme 2>$null
  foreach($line in @($output)){if([string]$line -match '(?i)([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})'){return $matches[1]}}
  return ''
}
function Set-GamePowerGuid([string]$Guid) {
  if(-not $Guid -or $Guid -notmatch '^[0-9a-fA-F-]{36}$'){return $false}
  $process=Start-Process -FilePath 'powercfg.exe' -ArgumentList @('/setactive',$Guid) -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
  return ($process.ExitCode -eq 0)
}
function Get-GameProcessIdentity([int]$ProcessId) {
  try {$process=Get-Process -Id $ProcessId -ErrorAction Stop;$ticks=[long]$process.StartTime.ToUniversalTime().Ticks;return [pscustomobject]@{Process=$process;ProcessId=$ProcessId;Name=[string]$process.ProcessName;StartTicks=$ticks}} catch {return $null}
}
function Test-GameProcessIdentity($Identity) {
  if(-not $Identity -or [int]$Identity.ProcessId -le 0){return $false}
  $current=Get-GameProcessIdentity ([int]$Identity.ProcessId)
  return ($current -and [long]$current.StartTicks -eq [long]$Identity.StartTicks)
}
function New-GameProcessSnapshot($Identity,[string]$Role) {
  if(-not (Test-GameProcessIdentity $Identity)){return $null}
  $access=[TweakYbx.NativeGame]::PROCESS_QUERY_LIMITED_INFORMATION -bor [TweakYbx.NativeGame]::PROCESS_SET_INFORMATION -bor [TweakYbx.NativeGame]::PROCESS_SET_QUOTA
  $handle=[TweakYbx.NativeGame]::OpenProcess($access,$false,[uint32]$Identity.ProcessId)
  if($handle -eq [IntPtr]::Zero){return $null}
  try {
    $priority=[uint32][TweakYbx.NativeGame]::GetPriorityClass($handle)
    if($priority -eq 0){return $null}
    $power=New-Object TweakYbx.ProcessPowerThrottle;$power.Version=1;$powerOk=[TweakYbx.NativeGame]::GetProcessInformation($handle,[TweakYbx.NativeGame]::PROCESS_POWER_THROTTLING,[ref]$power,[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.ProcessPowerThrottle]))
    $memory=New-Object TweakYbx.MemoryPriority;$memory.Value=5;$memoryOk=[TweakYbx.NativeGame]::GetProcessInformation($handle,[TweakYbx.NativeGame]::PROCESS_MEMORY_PRIORITY,[ref]$memory,[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.MemoryPriority]))
    return [pscustomobject]@{ProcessId=[int]$Identity.ProcessId;Name=[string]$Identity.Name;StartTicks=[long]$Identity.StartTicks;Role=$Role;PriorityClass=$priority;PowerAvailable=[bool]$powerOk;PowerVersion=[uint32]$power.Version;PowerControlMask=[uint32]$power.ControlMask;PowerStateMask=[uint32]$power.StateMask;MemoryAvailable=[bool]$memoryOk;MemoryPriority=[uint32]$memory.Value;JobName='';JobPercent=0}
  } finally {[void][TweakYbx.NativeGame]::CloseHandle($handle)}
}
function Set-GameProcessProfile($Record,[switch]$Game,[bool]$LowerPriority,[bool]$EcoQoS,[bool]$ProtectMemory,[int]$CpuLimitPercent) {
  $result=@{Applied=@();Issues=@()}
  if(-not (Test-GameProcessIdentity $Record)){return $result}
  $access=[TweakYbx.NativeGame]::PROCESS_QUERY_LIMITED_INFORMATION -bor [TweakYbx.NativeGame]::PROCESS_SET_INFORMATION -bor [TweakYbx.NativeGame]::PROCESS_SET_QUOTA
  if($CpuLimitPercent -gt 0){$access=$access -bor [TweakYbx.NativeGame]::PROCESS_TERMINATE}
  $handle=[TweakYbx.NativeGame]::OpenProcess($access,$false,[uint32]$Record.ProcessId)
  if($handle -eq [IntPtr]::Zero){$result.Issues+=@($Record.Name+': Windows did not allow access');return $result}
  try {
    if($Game -or $LowerPriority) {
      $targetPriority=[uint32]0x8000;if(-not $Game){$targetPriority=[uint32]0x4000}
      if([TweakYbx.NativeGame]::SetPriorityClass($handle,$targetPriority)){$result.Applied+=@('priority')}else{$result.Issues+=@($Record.Name+': priority unchanged')}
    }
    if($EcoQoS -and $Record.PowerAvailable) {
      $power=New-Object TweakYbx.ProcessPowerThrottle;$power.Version=1;$power.ControlMask=([uint32]$Record.PowerControlMask -bor [uint32]1);$power.StateMask=([uint32]$Record.PowerStateMask -bor [uint32]1)
      if([TweakYbx.NativeGame]::SetProcessInformation($handle,[TweakYbx.NativeGame]::PROCESS_POWER_THROTTLING,[ref]$power,[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.ProcessPowerThrottle]))){$result.Applied+=@('EcoQoS')}else{$result.Issues+=@($Record.Name+': EcoQoS is unavailable for this process')}
    }
    if($ProtectMemory -and $Record.MemoryAvailable) {
      $memory=New-Object TweakYbx.MemoryPriority;$memory.Value=2
      if([TweakYbx.NativeGame]::SetProcessInformation($handle,[TweakYbx.NativeGame]::PROCESS_MEMORY_PRIORITY,[ref]$memory,[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.MemoryPriority]))){$result.Applied+=@('memory priority')}else{$result.Issues+=@($Record.Name+': memory priority unchanged')}
    }
    if($CpuLimitPercent -gt 0 -and $Record.JobName) {
      $jobAccess=[TweakYbx.NativeGame]::JOB_OBJECT_ASSIGN_PROCESS -bor [TweakYbx.NativeGame]::JOB_OBJECT_SET_ATTRIBUTES -bor [TweakYbx.NativeGame]::JOB_OBJECT_QUERY
      $job=[TweakYbx.NativeGame]::CreateJobObject([IntPtr]::Zero,[string]$Record.JobName)
      if($job -eq [IntPtr]::Zero){$result.Issues+=@($Record.Name+': CPU limiter could not create a job')}else{
        try {
          $rate=New-Object TweakYbx.JobCpuRate;$rate.ControlFlags=[TweakYbx.NativeGame]::CPU_RATE_ENABLE -bor [TweakYbx.NativeGame]::CPU_RATE_HARD_CAP;$rate.CpuRate=[uint32]($CpuLimitPercent*100)
          $size=[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.JobCpuRate])
          if(-not [TweakYbx.NativeGame]::SetInformationJobObject($job,[TweakYbx.NativeGame]::JOB_OBJECT_CPU_RATE_CONTROL,[ref]$rate,$size)){$result.Issues+=@($Record.Name+': CPU limiter setup was rejected')}
          elseif(-not [TweakYbx.NativeGame]::AssignProcessToJobObject($job,$handle)){$result.Issues+=@($Record.Name+': CPU limiter could not attach to this app')}
          else{$result.Applied+=@(('CPU cap {0}%' -f $CpuLimitPercent))}
        } finally {[void][TweakYbx.NativeGame]::CloseHandle($job)}
      }
    }
  } finally {[void][TweakYbx.NativeGame]::CloseHandle($handle)}
  return $result
}
function Restore-GameProcessRecord($Record) {
  $issues=@();if(-not (Test-GameProcessIdentity $Record)){return $issues}
  $access=[TweakYbx.NativeGame]::PROCESS_QUERY_LIMITED_INFORMATION -bor [TweakYbx.NativeGame]::PROCESS_SET_INFORMATION -bor [TweakYbx.NativeGame]::PROCESS_SET_QUOTA
  $handle=[TweakYbx.NativeGame]::OpenProcess($access,$false,[uint32]$Record.ProcessId)
  if($handle -eq [IntPtr]::Zero){return @($Record.Name+': could not restore process settings')}
  try {
    if([uint32]$Record.PriorityClass -gt 0 -and -not [TweakYbx.NativeGame]::SetPriorityClass($handle,[uint32]$Record.PriorityClass)){$issues+=@($Record.Name+': priority restore failed')}
    if([bool]$Record.PowerAvailable){$power=New-Object TweakYbx.ProcessPowerThrottle;$power.Version=[uint32]$Record.PowerVersion;$power.ControlMask=[uint32]$Record.PowerControlMask;$power.StateMask=[uint32]$Record.PowerStateMask;if(-not [TweakYbx.NativeGame]::SetProcessInformation($handle,[TweakYbx.NativeGame]::PROCESS_POWER_THROTTLING,[ref]$power,[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.ProcessPowerThrottle]))){$issues+=@($Record.Name+': efficiency mode restore failed')}}
    if([bool]$Record.MemoryAvailable){$memory=New-Object TweakYbx.MemoryPriority;$memory.Value=[uint32]$Record.MemoryPriority;if(-not [TweakYbx.NativeGame]::SetProcessInformation($handle,[TweakYbx.NativeGame]::PROCESS_MEMORY_PRIORITY,[ref]$memory,[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.MemoryPriority]))){$issues+=@($Record.Name+': memory priority restore failed')}}
  } finally {[void][TweakYbx.NativeGame]::CloseHandle($handle)}
  return $issues
}
function Clear-GameCpuJob($Record) {
  if(-not $Record.JobName -or -not (Test-GameProcessIdentity $Record)){return @()}
  $access=[TweakYbx.NativeGame]::JOB_OBJECT_SET_ATTRIBUTES -bor [TweakYbx.NativeGame]::JOB_OBJECT_QUERY
  $job=[TweakYbx.NativeGame]::OpenJobObject($access,$false,[string]$Record.JobName)
  if($job -eq [IntPtr]::Zero){return @()}
  try {$rate=New-Object TweakYbx.JobCpuRate;$rate.ControlFlags=[TweakYbx.NativeGame]::CPU_RATE_ENABLE -bor [TweakYbx.NativeGame]::CPU_RATE_HARD_CAP;$rate.CpuRate=10000;if(-not [TweakYbx.NativeGame]::SetInformationJobObject($job,[TweakYbx.NativeGame]::JOB_OBJECT_CPU_RATE_CONTROL,[ref]$rate,[uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][TweakYbx.JobCpuRate]))){return @($Record.Name+': CPU cap recovery needs attention')}} finally {[void][TweakYbx.NativeGame]::CloseHandle($job)}
  return @()
}
function Apply-GameGovernorBackground($State) {
  $issues=@()
  foreach($record in @($State.BackgroundRecords)) {
    if(-not $record){continue}
    $result=Set-GameProcessProfile $record -LowerPriority:([bool]$State.LowerBackgroundPriority) -EcoQoS:([bool]$State.EcoQoS) -ProtectMemory:([bool]$State.LowerMemoryPriority) -CpuLimitPercent:([int]$State.CpuLimitPercent)
    $issues+=@($result.Issues | Where-Object {$_})
  }
  return @($issues)
}
function Restore-GameGovernorBackground($State) {
  $issues=@()
  foreach($record in @($State.BackgroundRecords)) {if($record){$issues+=@(Clear-GameCpuJob $record);$issues+=@(Restore-GameProcessRecord $record)}}
  return @($issues)
}
function Test-DiskShieldProcessIdentity($Record) {
  if(-not $Record -or [int]$Record.ProcessId -le 0 -or [long]$Record.StartTicks -le 0) { return $false }
  $process=$null
  try {$process=Get-Process -Id ([int]$Record.ProcessId) -ErrorAction Stop;return ([long]$process.StartTime.ToUniversalTime().Ticks -eq [long]$Record.StartTicks)} catch {return $false} finally {if($process){try{$process.Dispose()}catch{}}}
}
function Set-DiskShieldProcessBackground($Record,[switch]$Enable) {
  if(-not (Test-DiskShieldProcessIdentity $Record)) { return [pscustomobject]@{Applied=$false;Gone=$true;Error='The selected process has already closed or restarted.'} }
  $access=[TweakYbx.NativeGame]::PROCESS_QUERY_LIMITED_INFORMATION -bor [TweakYbx.NativeGame]::PROCESS_SET_INFORMATION
  $handle=[TweakYbx.NativeGame]::OpenProcess($access,$false,[uint32]$Record.ProcessId)
  if($handle -eq [IntPtr]::Zero) { $win32=[Runtime.InteropServices.Marshal]::GetLastWin32Error();return [pscustomobject]@{Applied=$false;Gone=$false;Error=([System.ComponentModel.Win32Exception]::new($win32).Message)} }
  try {
    $mode=[TweakYbx.NativeGame]::PROCESS_MODE_BACKGROUND_END
    if($Enable) { $mode=[TweakYbx.NativeGame]::PROCESS_MODE_BACKGROUND_BEGIN }
    if(-not [TweakYbx.NativeGame]::SetPriorityClass($handle,[uint32]$mode)) {
      $win32=[Runtime.InteropServices.Marshal]::GetLastWin32Error()
      return [pscustomobject]@{Applied=$false;Gone=$false;Error=([System.ComponentModel.Win32Exception]::new($win32).Message)}
    }
  } finally { [void][TweakYbx.NativeGame]::CloseHandle($handle) }
  return [pscustomobject]@{Applied=$true;Gone=$false;Error=''}
}
function Save-DiskShieldState {
  if(-not $script:DiskShieldSession) { return }
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  $temporaryPath=$script:DiskShieldStateFile+'.tmp';$backupPath=$script:DiskShieldStateFile+'.replace-backup'
  try {
    $json=ConvertTo-Json -InputObject $script:DiskShieldSession -Depth 10
    Set-Content -LiteralPath $temporaryPath -Value $json -Encoding UTF8
    if(Test-Path -LiteralPath $script:DiskShieldStateFile){[System.IO.File]::Replace($temporaryPath,$script:DiskShieldStateFile,$backupPath)}else{[System.IO.File]::Move($temporaryPath,$script:DiskShieldStateFile)}
  } finally {if(Test-Path -LiteralPath $temporaryPath){Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue};if(Test-Path -LiteralPath $backupPath){Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue}}
}
function Restore-DiskShieldTargets($Session) {
  $issues=@()
  if(-not $Session) { return @() }
  foreach($record in @($Session.Targets)) {
    if(-not $record -or (-not [bool]$record.Applied -and -not [bool]$record.Applying)) { continue }
    if(-not (Test-DiskShieldProcessIdentity $record)) { $record.Applied=$false;$record.Applying=$false;continue }
    $result=Set-DiskShieldProcessBackground $record
    if($result.Applied -or $result.Gone) { $record.Applied=$false;$record.Applying=$false;$record.LastError='';continue }
    $record.LastError=[string]$result.Error
    $issues+=@('{0} (PID {1}): {2}' -f $record.Name,$record.ProcessId,$result.Error)
  }
  return @($issues)
}
function Restore-PendingDiskShieldSession {
  if(-not (Test-Path -LiteralPath $script:DiskShieldStateFile)) { return }
  try {
    $state=Get-Content -LiteralPath $script:DiskShieldStateFile -Raw | ConvertFrom-Json -ErrorAction Stop
    $issues=Restore-DiskShieldTargets $state
    if($issues.Count) {
      $script:DiskShieldSession=$state;$script:DiskShieldStartButton.Enabled=$false;$script:DiskShieldStopButton.Enabled=$true
      $script:DiskShieldRefreshButton.Enabled=$false;$script:DiskShieldProcessList.Enabled=$false
      $script:DiskShieldStatusLabel.Text='A previous Disk Shield session needs another restore attempt.'
      Show-Notice ('Some selected process modes could not be restored. The saved recovery record was kept so you can retry Stop & restore.'+[Environment]::NewLine+[Environment]::NewLine+($issues -join [Environment]::NewLine)) 'Disk Shield restore needs attention' 'Warning'
      return
    }
    Remove-Item -LiteralPath $script:DiskShieldStateFile -Force -ErrorAction SilentlyContinue
    $script:DiskShieldSession=$null;$script:DiskShieldStatusLabel.Text='Recovered and restored settings from the previous Disk Shield session.'
  } catch {
    $script:DiskShieldStatusLabel.Text='A saved Disk Shield recovery record could not be read. It was kept for review.'
    Set-Status ('Disk Shield recovery needs review: '+$_.Exception.Message)
  }
}
function Refresh-DiskShieldProcessList {
  if(-not $script:DiskShieldProcessList -or $script:DiskShieldProcessList.IsDisposed) { return }
  $blockedNames=@('System','Idle','csrss','wininit','winlogon','services','lsass','svchost','dwm','explorer','sihost','ctfmon','SearchHost','StartMenuExperienceHost','ShellExperienceHost','TextInputHost','audiodg','MsMpEng','SecurityHealthService','fontdrvhost','spoolsv')
  $currentSession=[System.Diagnostics.Process]::GetCurrentProcess().SessionId
  $script:DiskShieldProcessList.BeginUpdate();$script:DiskShieldProcessList.Items.Clear();$added=0
  foreach($process in @(Get-Process -ErrorAction SilentlyContinue | Sort-Object -Property WorkingSet64 -Descending)) {
    try {
      if([int]$process.Id -le 4 -or [int]$process.Id -eq $PID -or [int]$process.SessionId -ne $currentSession -or $blockedNames -contains [string]$process.ProcessName) { continue }
      $started=[long]$process.StartTime.ToUniversalTime().Ticks
      if($started -le 0) { continue }
      $row=New-Object System.Windows.Forms.ListViewItem([string]$process.ProcessName)
      [void]$row.SubItems.Add([string]$process.Id)
      [void]$row.SubItems.Add(('{0:N0} MB' -f ($process.WorkingSet64/1MB)))
      [void]$row.SubItems.Add([string]$process.MainWindowTitle)
      $row.Tag=@{ProcessId=[int]$process.Id;Name=[string]$process.ProcessName;StartTicks=$started;Applied=$false;Applying=$false;LastError=''}
      [void]$script:DiskShieldProcessList.Items.Add($row);$added++
    } catch {} finally {try{$process.Dispose()}catch{}}
  }
  $script:DiskShieldProcessList.EndUpdate()
  $script:DiskShieldProcessCountLabel.Text=('Eligible current-session apps: {0}. Select background apps to lower only while disk pressure stays high.' -f $added)
}
function Apply-DiskShieldTargets {
  $issues=@();$applied=0
  if(-not $script:DiskShieldSession) { return [pscustomobject]@{Applied=0;Issues=@('No active Disk Shield session.')} }
  foreach($record in @($script:DiskShieldSession.Targets)) {
    if(-not $record -or [bool]$record.Applied) { continue }
    if(-not (Test-DiskShieldProcessIdentity $record)) { continue }
    $record.Applying=$true
    try { Save-DiskShieldState } catch { $record.Applying=$false;$issues+=@('Could not save recovery state before applying process mode: '+$_.Exception.Message);continue }
    $result=Set-DiskShieldProcessBackground $record -Enable
    $record.Applying=$false
    if($result.Applied) { $record.Applied=$true;$record.LastError='';$applied++ } elseif(-not $result.Gone) { $record.LastError=[string]$result.Error;$issues+=@('{0} (PID {1}): {2}' -f $record.Name,$record.ProcessId,$result.Error) }
    try { Save-DiskShieldState } catch { $issues+=@('Could not update Disk Shield recovery state: '+$_.Exception.Message) }
  }
  return [pscustomobject]@{Applied=$applied;Issues=@($issues)}
}
function Stop-DiskShieldSession([switch]$Quiet) {
  if($script:DiskShieldTimer) { $script:DiskShieldTimer.Stop() }
  if($script:BackgroundJobs -and $script:BackgroundJobs.ContainsKey('disk-shield-sample')) {
    $job=$script:BackgroundJobs['disk-shield-sample'];if($job.State -eq 'Running'){Stop-Job -Job $job -ErrorAction SilentlyContinue};Remove-Job -Job $job -Force -ErrorAction SilentlyContinue;[void]$script:BackgroundJobs.Remove('disk-shield-sample')
  }
  $state=$script:DiskShieldSession
  if(-not $state -and (Test-Path -LiteralPath $script:DiskShieldStateFile)) {
    try {$state=Get-Content -LiteralPath $script:DiskShieldStateFile -Raw | ConvertFrom-Json -ErrorAction Stop}
    catch {$message='The saved Disk Shield recovery record could not be read. It was kept for review.';if($script:DiskShieldStatusLabel){$script:DiskShieldStatusLabel.Text=$message};Set-Status ($message+' '+$_.Exception.Message);if(-not $Quiet){Show-Notice ($message+[Environment]::NewLine+[Environment]::NewLine+$_.Exception.Message) 'Disk Shield recovery needs review' 'Warning'};return $false}
  }
  $issues=Restore-DiskShieldTargets $state
  if($issues.Count) {
    $script:DiskShieldSession=$state;try{Save-DiskShieldState}catch{}
    $message='Some selected processes remain in background mode. Their recovery record was kept so you can retry.'+[Environment]::NewLine+($issues -join [Environment]::NewLine)
    if($script:DiskShieldStatusLabel){$script:DiskShieldStatusLabel.Text='Restore needs attention. The recovery record is still saved.'}
    if($script:DiskShieldStopButton){$script:DiskShieldStopButton.Enabled=$true};if($script:DiskShieldStartButton){$script:DiskShieldStartButton.Enabled=$false};if($script:DiskShieldRefreshButton){$script:DiskShieldRefreshButton.Enabled=$false};if($script:DiskShieldProcessList){$script:DiskShieldProcessList.Enabled=$false}
    Set-Status 'Disk Shield restore needs attention.'
    if(-not $Quiet) { Show-Notice $message 'Disk Shield restore needs attention' 'Warning' }
    return $false
  }
  if(Test-Path -LiteralPath $script:DiskShieldStateFile) { Remove-Item -LiteralPath $script:DiskShieldStateFile -Force -ErrorAction SilentlyContinue }
  $script:DiskShieldSession=$null;$script:DiskShieldHighSamples=0;$script:DiskShieldLowSamples=0
  if($script:DiskShieldStatusLabel){$script:DiskShieldStatusLabel.Text='Shield stopped. Selected processes were restored to their previous processing mode.'}
  if($script:DiskShieldStartButton){$script:DiskShieldStartButton.Enabled=$true};if($script:DiskShieldStopButton){$script:DiskShieldStopButton.Enabled=$false};if($script:DiskShieldRefreshButton){$script:DiskShieldRefreshButton.Enabled=$true};if($script:DiskShieldProcessList){$script:DiskShieldProcessList.Enabled=$true}
  if(-not $Quiet) { Set-Status 'Disk Shield stopped and selected processes were restored.' }
  return $true
}
function Update-DiskShieldPressure($Sample) {
  if(-not $script:DiskShieldSession) { return }
  if(-not $Sample -or -not [bool]$Sample.Available) {
    $detail='Disk activity data is unavailable. No new process changes were made.'
    if($Sample.Error) { $detail+=' '+[string]$Sample.Error }
    [void](Stop-DiskShieldSession -Quiet)
    if($script:DiskShieldStatusLabel){$script:DiskShieldStatusLabel.Text=$detail}
    if($script:DiskShieldMetricLabel){$script:DiskShieldMetricLabel.Text='Disk activity could not be measured.'}
    Show-Notice $detail 'Disk Shield stopped' 'Warning'
    return
  }
  $busy=[double]$Sample.PercentBusy
  if($script:DiskShieldMetricLabel){$script:DiskShieldMetricLabel.Text=('Disk activity {0:N0}%  ·  Average queue {1:N2}  ·  Average response {2:N1} ms' -f $busy,[double]$Sample.QueueLength,[double]$Sample.LatencyMs)}
  $state=$script:DiskShieldSession
  if($busy -ge 80) {
    $script:DiskShieldHighSamples++;$script:DiskShieldLowSamples=0
    if(-not [bool]$state.ShieldApplied -and -not [bool]$state.ApplyAttempted -and $script:DiskShieldHighSamples -ge 3) {
      $state.ApplyAttempted=$true;$script:DiskShieldSession=$state
      $result=Apply-DiskShieldTargets
      $state=$script:DiskShieldSession;$state.ShieldApplied=([int]$result.Applied -gt 0);$script:DiskShieldSession=$state;$script:DiskShieldHighSamples=0
      try { Save-DiskShieldState } catch { $issues=@($result.Issues)+@('Could not save Disk Shield session: '+$_.Exception.Message);$result=[pscustomobject]@{Applied=[int]$result.Applied;Issues=$issues} }
      if($state.ShieldApplied) {
        $message='Disk activity stayed high. Selected apps entered Windows background processing mode; this lowers their CPU, memory, and I/O priority.'
        if($result.Issues.Count){$message+=' Some selected apps were skipped: '+($result.Issues -join ' | ')}
        $script:DiskShieldStatusLabel.Text=$message;Set-Status 'Disk Shield lowered selected background app priorities.'
      } else {
        $message='Disk activity stayed high, but Windows did not allow the selected app modes to change.'
        if($result.Issues.Count){$message+=' '+($result.Issues -join ' | ')}
        $script:DiskShieldStatusLabel.Text=$message;Set-Status 'Disk Shield could not change selected app modes.'
      }
    } elseif([bool]$state.ShieldApplied) {
      $script:DiskShieldStatusLabel.Text=('Disk activity is still high ({0:N0}%). Selected apps remain in background processing mode.' -f $busy)
    } else {
      $script:DiskShieldStatusLabel.Text=('Disk activity is high ({0:N0}%). Waiting for another sustained sample before changing selected apps.' -f $busy)
    }
  } elseif($busy -le 50) {
    $script:DiskShieldHighSamples=0
    if([bool]$state.ShieldApplied) {
      $script:DiskShieldLowSamples++
      if($script:DiskShieldLowSamples -ge 4) {
        $issues=Restore-DiskShieldTargets $state
        if($issues.Count -eq 0) {
          $state.ShieldApplied=$false;$state.ApplyAttempted=$false;$script:DiskShieldSession=$state
          try { Save-DiskShieldState } catch {}
          $script:DiskShieldStatusLabel.Text='Disk activity eased. Selected processes returned to their previous processing mode.'
          Set-Status 'Disk pressure eased; selected process modes restored.'
        } else {
          $state.ShieldApplied=$true;$script:DiskShieldSession=$state;try{Save-DiskShieldState}catch{}
          $script:DiskShieldStatusLabel.Text=('Disk activity eased, but restore needs attention: '+($issues -join ' | '))
        }
        $script:DiskShieldLowSamples=0
      } else {$script:DiskShieldStatusLabel.Text=('Disk activity eased ({0:N0}%). Confirming before restoring selected apps.' -f $busy)}
    } else {
      $script:DiskShieldLowSamples=0;$state.ApplyAttempted=$false;$script:DiskShieldSession=$state
      $script:DiskShieldStatusLabel.Text=('Monitoring disk activity ({0:N0}%). Selected apps remain unchanged.' -f $busy)
    }
  } else {
    $script:DiskShieldHighSamples=0;$script:DiskShieldLowSamples=0
    if([bool]$state.ShieldApplied){$script:DiskShieldStatusLabel.Text=('Disk activity is moderate ({0:N0}%). Selected apps remain in background mode until activity stays low.' -f $busy)}else{$script:DiskShieldStatusLabel.Text=('Monitoring disk activity ({0:N0}%). Selected apps remain unchanged.' -f $busy)}
  }
}
function Start-DiskShieldSession {
  if($script:DiskShieldSession -or (Test-Path -LiteralPath $script:DiskShieldStateFile)) { Show-Notice 'A Disk Shield session or recovery record already exists. Stop and restore it before starting another.' 'Disk Shield is already active' 'Warning';return }
  $selected=@($script:DiskShieldProcessList.Items | Where-Object {$_.Checked} | ForEach-Object {$_.Tag})
  if(-not $selected.Count) { Show-Notice 'Select at least one background app first.' 'Choose background apps' 'Warning';return }
  $targets=@();foreach($item in $selected){$targets+=@(@{ProcessId=[int]$item.ProcessId;Name=[string]$item.Name;StartTicks=[long]$item.StartTicks;Applied=$false;Applying=$false;LastError=''})}
  $script:DiskShieldSession=@{StartedAt=(Get-Date).ToString('o');Targets=$targets;ShieldApplied=$false;ApplyAttempted=$false}
  $script:DiskShieldHighSamples=0;$script:DiskShieldLowSamples=0
  try { Save-DiskShieldState } catch { $script:DiskShieldSession=$null;Show-Notice ('Disk Shield could not create its recovery record, so it was not started. '+$_.Exception.Message) 'Disk Shield could not start' 'Error';return }
  $script:DiskShieldStartButton.Enabled=$false;$script:DiskShieldStopButton.Enabled=$true;$script:DiskShieldRefreshButton.Enabled=$false;$script:DiskShieldProcessList.Enabled=$false;$script:DiskShieldStatusLabel.Text='Monitoring total disk activity. No selected process changes until high activity persists for three samples.'
  $script:DiskShieldMetricLabel.Text='Measuring physical-disk activity...';$script:DiskShieldTimer.Start();Set-Status 'Disk Queue Shield monitoring started.'
}
function Update-GameGovernorPressure([object]$State,[double]$Cpu=-2,[int]$Memory=-2) {
  if(-not $State -or -not [bool]$State.AdaptivePressureOnly){return}
  if($Cpu -eq -2 -and $Memory -eq -2){$Cpu=[TweakYbx.NativeGame]::GetSystemCpuPercent();$Memory=[TweakYbx.NativeGame]::GetMemoryLoadPercent()}
  $high=($Cpu -ge 70 -or $Memory -ge 85);$low=(($Cpu -ge 0 -and $Cpu -le 50) -and ($Memory -lt 0 -or $Memory -le 75))
  if($high){$script:GameGovernorHighSamples++;$script:GameGovernorLowSamples=0}elseif($low){$script:GameGovernorLowSamples++;$script:GameGovernorHighSamples=0}else{$script:GameGovernorHighSamples=0;$script:GameGovernorLowSamples=0}
  if(-not [bool]$State.BackgroundApplied -and $script:GameGovernorHighSamples -ge 3){$issues=Apply-GameGovernorBackground $State;$State.BackgroundApplied=$true;$State.PressureIssues=@($issues);try{Save-GameSessionState $State}catch{};$script:GameGovernorHighSamples=0;if($script:GameGovernorStatusLabel){$script:GameGovernorStatusLabel.Text='High CPU or memory load persisted. Selected background rules are active until load eases.'}}
  if([bool]$State.BackgroundApplied -and $script:GameGovernorLowSamples -ge 4){$issues=Restore-GameGovernorBackground $State;if($issues.Count -eq 0){$State.BackgroundApplied=$false;$State.PressureIssues=@();try{Save-GameSessionState $State}catch{};if($script:GameGovernorStatusLabel){$script:GameGovernorStatusLabel.Text='System load eased. Background app settings were restored; the game session is still active.'}};$script:GameGovernorLowSamples=0}
}
function Get-GameGpuSnapshot([string]$ExecutablePath) {
  $key=$null
  try {$key=[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Microsoft\DirectX\UserGpuPreferences',$false);if(-not $key){return [pscustomobject]@{Path=$ExecutablePath;Exists=$false;Value=''}};$value=$key.GetValue($ExecutablePath,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames);return [pscustomobject]@{Path=$ExecutablePath;Exists=($null -ne $value);Value=[string]$value}} finally {if($key){$key.Dispose()}}
}
function Set-GameGpuPreference([string]$ExecutablePath,[int]$Preference) {
  if(-not (Test-Path -LiteralPath $ExecutablePath -PathType Leaf)){throw 'The selected game executable no longer exists.'}
  $key=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\Microsoft\DirectX\UserGpuPreferences')
  try {$expected='GpuPreference={0};' -f $Preference;$key.SetValue($ExecutablePath,$expected,[Microsoft.Win32.RegistryValueKind]::String);$actual=[string]$key.GetValue($ExecutablePath,'');if($actual -ne $expected){throw 'Windows GPU preference did not verify after writing.'}} finally {$key.Dispose()}
}
function Restore-GameGpuPreference($Snapshot) {
  if(-not $Snapshot -or -not $Snapshot.Path){return @()}
  $key=$null
  try {
    $key=[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Microsoft\DirectX\UserGpuPreferences',$true)
    if(-not $key -and [bool]$Snapshot.Exists){$key=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\Microsoft\DirectX\UserGpuPreferences')}
    if(-not $key){return @()}
    if([bool]$Snapshot.Exists){$key.SetValue([string]$Snapshot.Path,[string]$Snapshot.Value,[Microsoft.Win32.RegistryValueKind]::String)}else{$key.DeleteValue([string]$Snapshot.Path,$false)}
  } catch {return @('GPU preference restore failed: '+$_.Exception.Message)} finally {if($key){$key.Dispose()}}
  return @()
}
function Restore-GameGovernorState($State,[switch]$Quiet) {
  if(-not $State){return $true}
  $issues=@()
  $issues+=@(Restore-GameGovernorBackground $State)
  if($State.GameRecord){$issues+=@(Restore-GameProcessRecord $State.GameRecord)}
  if($State.GpuSnapshot){$issues+=@(Restore-GameGpuPreference $State.GpuSnapshot)}
  if([bool]$State.PowerPlanApplied -and $State.OriginalPowerGuid){try{if(-not (Set-GamePowerGuid ([string]$State.OriginalPowerGuid))){$issues+=@('Previous power plan could not be restored.')}}catch{$issues+=@('Previous power plan restore failed: '+$_.Exception.Message)}}
  if($issues.Count -eq 0) {
    if(Test-Path -LiteralPath $script:GameSessionFile){Remove-Item -LiteralPath $script:GameSessionFile -Force -ErrorAction Stop}
    $script:ActiveGameGovernorSession=$null;$script:ActiveGameProcess=$null;$script:GameGovernorMonitorStarted=$false;$script:GameGovernorMonitorProcessId=0
    if($script:GameGovernorStatusLabel){$script:GameGovernorStatusLabel.Text='Session ended. Saved process, GPU, and power settings were restored.'}
    if($script:GameGovernorStartButton){$script:GameGovernorStartButton.Enabled=$true};if($script:GameGovernorRestoreButton){$script:GameGovernorRestoreButton.Enabled=$false}
    if(-not $Quiet){Set-Status 'Game session ended and previous settings were restored.'}
    return $true
  }
  $State.RestoreIssues=@($issues);try{Save-GameSessionState $State}catch{}
  if($script:GameGovernorStatusLabel){$script:GameGovernorStatusLabel.Text=('Restore needs attention: '+(@($issues) -join ' | '))}
  if($script:GameGovernorRestoreButton){$script:GameGovernorRestoreButton.Enabled=$true}
  if(-not $Quiet){Set-Status 'Some game-session settings need another restore attempt.';Show-Notice ((@($issues) -join [Environment]::NewLine)+'`nThe session record was kept so you can retry Restore.') 'Game session restore needs attention' 'Warning'}
  return $false
}
function Get-GameAcPowerOnline {
  try { return ([System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus -eq [System.Windows.Forms.PowerLineStatus]::Online) } catch { return $false }
}
function Start-GameGovernorMonitor {
  if(-not (Test-Path -LiteralPath $script:GameSessionFile)){return $false}
  $script:GameGovernorMonitorProcessId=0
  try {
    $monitorArguments='-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -MonitorGameSession -AdminApproved' -f $PSCommandPath
    $monitor=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $monitorArguments -WindowStyle Hidden -PassThru -ErrorAction Stop
    Start-Sleep -Milliseconds 250
    if($monitor.HasExited){$script:GameGovernorMonitorProcessId=0;return $false}
    $script:GameGovernorMonitorProcessId=[int]$monitor.Id
    return $true
  } catch { return $false }
}
function Test-GameGovernorMonitorRunning {
  if([int]$script:GameGovernorMonitorProcessId -le 0){return $false}
  try{$monitor=Get-Process -Id ([int]$script:GameGovernorMonitorProcessId) -ErrorAction Stop;return (-not $monitor.HasExited)}catch{return $false}
}
function Get-GameProfiles {
  if(-not (Test-Path -LiteralPath $script:GameProfilesFile)){return @()}
  try{return @(Get-Content -LiteralPath $script:GameProfilesFile -Raw | ConvertFrom-Json -ErrorAction Stop)}catch{return @()}
}
function Save-GameProfile($Profile) {
  $profiles=@(Get-GameProfiles | Where-Object {-not [string]::Equals([string]$_.Path,[string]$Profile.Path,[System.StringComparison]::OrdinalIgnoreCase)})
  $profiles=@($Profile)+$profiles;if($profiles.Count -gt 100){$profiles=@($profiles | Select-Object -First 100)}
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  ConvertTo-Json -InputObject @($profiles) -Depth 8 | Set-Content -LiteralPath $script:GameProfilesFile -Encoding UTF8
}
function Restore-PendingGameGovernorSession {
  if(-not (Test-Path -LiteralPath $script:GameSessionFile)){return}
  try {
    $state=Get-Content -LiteralPath $script:GameSessionFile -Raw | ConvertFrom-Json -ErrorAction Stop;[void](Initialize-GameDiagnosticState $state)
    if(-not $state.GameRecord -and -not $state.BackgroundRecords -and -not $state.GpuSnapshot -and -not $state.OriginalPowerGuid){Remove-Item -LiteralPath $script:GameSessionFile -Force;return}
    $script:ActiveGameGovernorSession=$state
    $gameStillRunning=$false;if($state.GameRecord){$gameStillRunning=Test-GameProcessIdentity $state.GameRecord}
    if(-not $gameStillRunning){if($state.GameRecord){$state.EndedAt=(Get-Date).ToString('o');$state.ExitCodeAvailable=$false;$state.ExitCode=$null};[void](Restore-GameGovernorState $state -Quiet);if($state.GameRecord){try{[void](Save-GameDiagnosticReport $state)}catch{}};if($script:GameDiagnosticList){Refresh-GameDiagnosticList};return}
    if($state.GameRecord){$identity=Get-GameProcessIdentity ([int]$state.GameRecord.ProcessId);if($identity -and [long]$identity.StartTicks -eq [long]$state.GameRecord.StartTicks){$script:ActiveGameProcess=$identity.Process}}
    if($script:GameGovernorStartButton){$script:GameGovernorStartButton.Enabled=$false};if($script:GameGovernorRestoreButton){$script:GameGovernorRestoreButton.Enabled=$true}
    if($script:GameGovernorStatusLabel){$script:GameGovernorStatusLabel.Text=('Recovered active session for {0}. A background monitor will restore it when the game closes.' -f [IO.Path]::GetFileNameWithoutExtension([string]$state.GamePath))}
    $script:GameGovernorMonitorStarted=Start-GameGovernorMonitor
  } catch {Set-Status ('A saved game session could not be read: '+$_.Exception.Message);if($script:GameGovernorStatusLabel){$script:GameGovernorStatusLabel.Text='A saved session needs review. Restore was not guessed.'}}
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
if(-not ('TweakYbx.NativeScroll' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace TweakYbx {
  public static class NativeScroll {
    [DllImport("user32.dll", CharSet=CharSet.Auto)]
    public static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam);
  }
}
'@ -ErrorAction Stop
}
if(-not ('TweakYbx.NativeGame' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace TweakYbx {
  [StructLayout(LayoutKind.Sequential)] public struct ProcessPowerThrottle { public uint Version; public uint ControlMask; public uint StateMask; }
  [StructLayout(LayoutKind.Sequential)] public struct MemoryPriority { public uint Value; }
  [StructLayout(LayoutKind.Sequential)] public struct JobCpuRate { public uint ControlFlags; public uint CpuRate; }
  [StructLayout(LayoutKind.Sequential)] public struct NativeFileTime { public uint Low; public uint High; }
  [StructLayout(LayoutKind.Sequential)] public struct NativeMemoryStatusEx { public uint Length; public uint Load; public ulong TotalPhysical; public ulong AvailablePhysical; public ulong TotalPageFile; public ulong AvailablePageFile; public ulong TotalVirtual; public ulong AvailableVirtual; public ulong AvailableExtendedVirtual; }
  public static class NativeGame {
    public const uint PROCESS_SET_INFORMATION=0x0200;
    public const uint PROCESS_SET_QUOTA=0x0100;
    public const uint PROCESS_TERMINATE=0x0001;
    public const uint PROCESS_QUERY_LIMITED_INFORMATION=0x1000;
    public const uint PROCESS_MODE_BACKGROUND_BEGIN=0x00100000;
    public const uint PROCESS_MODE_BACKGROUND_END=0x00200000;
    public const uint JOB_OBJECT_ASSIGN_PROCESS=0x0001;
    public const uint JOB_OBJECT_SET_ATTRIBUTES=0x0002;
    public const uint JOB_OBJECT_QUERY=0x0004;
    public const int PROCESS_MEMORY_PRIORITY=0;
    public const int PROCESS_POWER_THROTTLING=4;
    public const int JOB_OBJECT_CPU_RATE_CONTROL=15;
    public const uint CPU_RATE_ENABLE=0x1;
    public const uint CPU_RATE_HARD_CAP=0x4;
    private static bool hasCpuSample=false;
    private static ulong previousIdle=0,previousKernel=0,previousUser=0;
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] private static extern bool GetSystemTimes(out NativeFileTime idle,out NativeFileTime kernel,out NativeFileTime user);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] private static extern bool GlobalMemoryStatusEx(ref NativeMemoryStatusEx status);
    private static ulong FileTimeValue(NativeFileTime value) { return ((ulong)value.High<<32)|value.Low; }
    public static double GetSystemCpuPercent() {
      NativeFileTime idle,kernel,user;
      if(!GetSystemTimes(out idle,out kernel,out user)) return -1.0;
      ulong nowIdle=FileTimeValue(idle),nowKernel=FileTimeValue(kernel),nowUser=FileTimeValue(user);
      if(!hasCpuSample) { previousIdle=nowIdle;previousKernel=nowKernel;previousUser=nowUser;hasCpuSample=true;return -1.0; }
      ulong idleDelta=nowIdle-previousIdle,kernelDelta=nowKernel-previousKernel,userDelta=nowUser-previousUser;
      previousIdle=nowIdle;previousKernel=nowKernel;previousUser=nowUser;
      ulong total=kernelDelta+userDelta;if(total==0 || kernelDelta<idleDelta)return -1.0;
      double busy=(double)(kernelDelta-idleDelta+userDelta)/(double)total*100.0;
      return Math.Max(0.0,Math.Min(100.0,busy));
    }
    public static int GetMemoryLoadPercent() { NativeMemoryStatusEx status=new NativeMemoryStatusEx();status.Length=(uint)Marshal.SizeOf(typeof(NativeMemoryStatusEx));if(!GlobalMemoryStatusEx(ref status))return -1;return (int)Math.Min(100U,status.Load); }
    [DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr OpenProcess(uint access, bool inherit, uint processId);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern uint GetPriorityClass(IntPtr process);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool SetPriorityClass(IntPtr process,uint priorityClass);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool GetProcessInformation(IntPtr process,int informationClass,ref ProcessPowerThrottle information,uint size);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool SetProcessInformation(IntPtr process,int informationClass,ref ProcessPowerThrottle information,uint size);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool GetProcessInformation(IntPtr process,int informationClass,ref MemoryPriority information,uint size);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool SetProcessInformation(IntPtr process,int informationClass,ref MemoryPriority information,uint size);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern IntPtr CreateJobObject(IntPtr attributes,string name);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern IntPtr OpenJobObject(uint access,bool inherit,string name);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool AssignProcessToJobObject(IntPtr job,IntPtr process);
    [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool SetInformationJobObject(IntPtr job,int informationClass,ref JobCpuRate information,uint size);
  }
}
'@ -ErrorAction Stop
}
if($MonitorGameSession) {
  try {
    if(Test-Path -LiteralPath $script:GameSessionFile) {
      $monitorState=Get-Content -LiteralPath $script:GameSessionFile -Raw | ConvertFrom-Json -ErrorAction Stop;[void](Initialize-GameDiagnosticState $monitorState)
      if($monitorState.GameRecord) {
        $gameProcessHandle=$null
        try {$candidate=Get-Process -Id ([int]$monitorState.GameRecord.ProcessId) -ErrorAction Stop;if([long]$candidate.StartTime.ToUniversalTime().Ticks -eq [long]$monitorState.GameRecord.StartTicks){$gameProcessHandle=$candidate}else{$candidate.Dispose()}}catch{}
        $lastAc=$null;$highSamples=0;$lowSamples=0;$lastMetricSave=Get-Date
        while(Test-GameProcessIdentity $monitorState.GameRecord) {
          if(-not (Test-Path -LiteralPath $script:GameSessionFile)){break}
          $cpu=[TweakYbx.NativeGame]::GetSystemCpuPercent();$memory=[TweakYbx.NativeGame]::GetMemoryLoadPercent();Add-GameDiagnosticSample $monitorState $cpu $memory
          if([bool]$monitorState.PowerOnAcOnly) {
            $isAc=Get-GameAcPowerOnline
            if($null -eq $lastAc -or $isAc -ne $lastAc) {
              if($isAc -and $monitorState.SelectedPowerGuid -and -not [bool]$monitorState.PowerPlanApplied) {
                $monitorState.PowerPlanApplied=$true;try{Save-GameSessionState $monitorState}catch{}
                if(Set-GamePowerGuid ([string]$monitorState.SelectedPowerGuid)){$lastAc=$true}else{$monitorState.PowerPlanApplied=$false;$lastAc=$null;try{Save-GameSessionState $monitorState}catch{}}
              } elseif((-not $isAc) -and [bool]$monitorState.PowerPlanApplied) {
                if(Set-GamePowerGuid ([string]$monitorState.OriginalPowerGuid)){$monitorState.PowerPlanApplied=$false;$lastAc=$false;try{Save-GameSessionState $monitorState}catch{}}else{$lastAc=$null}
              } else {$lastAc=$isAc}
            }
          }
          if([bool]$monitorState.AdaptivePressureOnly) {
            $high=($cpu -ge 70 -or $memory -ge 85);$low=(($cpu -ge 0 -and $cpu -le 50) -and ($memory -lt 0 -or $memory -le 75))
            if($high){$highSamples++;$lowSamples=0}elseif($low){$lowSamples++;$highSamples=0}else{$highSamples=0;$lowSamples=0}
            if(-not [bool]$monitorState.BackgroundApplied -and $highSamples -ge 3){$pressureIssues=Apply-GameGovernorBackground $monitorState;$monitorState.BackgroundApplied=$true;$monitorState.PressureIssues=@($pressureIssues);try{Save-GameSessionState $monitorState}catch{};$highSamples=0}
            if([bool]$monitorState.BackgroundApplied -and $lowSamples -ge 4){$pressureIssues=Restore-GameGovernorBackground $monitorState;if($pressureIssues.Count -eq 0){$monitorState.BackgroundApplied=$false;$monitorState.PressureIssues=@();try{Save-GameSessionState $monitorState}catch{}};$lowSamples=0}
          }
          if(((Get-Date)-$lastMetricSave).TotalSeconds -ge 15){try{Save-GameSessionState $monitorState}catch{};$lastMetricSave=Get-Date}
          Start-Sleep -Seconds 2
          if(Test-Path -LiteralPath $script:GameSessionFile){try{$latestState=Get-Content -LiteralPath $script:GameSessionFile -Raw | ConvertFrom-Json -ErrorAction Stop;[void](Initialize-GameDiagnosticState $latestState);$latestState.PeakSystemCpuPercent=$monitorState.PeakSystemCpuPercent;$latestState.PeakMemoryLoadPercent=$monitorState.PeakMemoryLoadPercent;$latestState.DiagnosticSampleCount=$monitorState.DiagnosticSampleCount;$monitorState=$latestState}catch{}}
        }
        if(Test-Path -LiteralPath $script:GameSessionFile){
          $monitorState.EndedAt=(Get-Date).ToString('o');$monitorState.ExitCodeAvailable=$false;$monitorState.ExitCode=$null
          if($gameProcessHandle){try{if($gameProcessHandle.HasExited){$monitorState.ExitCodeAvailable=$true;$monitorState.ExitCode=[int]$gameProcessHandle.ExitCode}}catch{}}
          try{Save-GameSessionState $monitorState}catch{}
          [void](Restore-GameGovernorState $monitorState -Quiet)
          try{[void](Save-GameDiagnosticReport $monitorState)}catch{}
        }
        if($gameProcessHandle){try{$gameProcessHandle.Dispose()}catch{}}
      }
    }
  } catch {}
  exit
}
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:DarkScrollbarHosts=New-Object System.Collections.ArrayList
$script:DarkScrollbarBorderColor=[System.Drawing.Color]::FromArgb(61,76,96)
function Get-DarkScrollThumbBounds($ScrollHost,[int]$Height) {
  $maximum=[Math]::Max(0,[int]$ScrollHost.Maximum);$viewport=[Math]::Max(1,[int]$ScrollHost.Viewport)
  if($maximum -le 0 -or $Height -le 0){return (New-Object System.Drawing.Rectangle(0,0,0,0))}
  $thumbHeight=[Math]::Min($Height,[Math]::Max(26,[int][Math]::Round($Height*$viewport/[double]($maximum+$viewport))))
  $travel=[Math]::Max(0,$Height-$thumbHeight);$top=0
  if($maximum -gt 0 -and $travel -gt 0){$top=[int][Math]::Round($travel*[Math]::Max(0,[Math]::Min($maximum,[int]$ScrollHost.Value))/[double]$maximum)}
  return (New-Object System.Drawing.Rectangle(2,$top,([Math]::Max(1,[int]$ScrollHost.Bar.ClientSize.Width-4)),$thumbHeight))
}
function Set-DarkScrollHostValue($ScrollHost,[int]$Value) {
  if(-not $ScrollHost -or -not $ScrollHost.Target -or $ScrollHost.Target.IsDisposed){return}
  $Value=[Math]::Max(0,[Math]::Min([int]$ScrollHost.Maximum,$Value))
  if($ScrollHost.Kind -eq 'Panel') {
    if($ScrollHost.Target.AutoScrollPosition.Y -ne (-$Value)){$ScrollHost.Target.AutoScrollPosition=New-Object System.Drawing.Point(0,$Value)}
  } elseif($ScrollHost.Kind -eq 'ListView' -and $ScrollHost.Target.Items.Count -gt 0) {
    $current=0;try{if($ScrollHost.Target.TopItem){$current=[int]$ScrollHost.Target.TopItem.Index}}catch{}
    $rowHeight=[Math]::Max(1,$ScrollHost.Target.Font.Height+6);$delta=($Value-$current)*$rowHeight
    if($delta -ne 0){[void][TweakYbx.NativeScroll]::SendMessage($ScrollHost.Target.Handle,0x1014,[IntPtr]::Zero,[IntPtr]$delta)}
  } elseif($ScrollHost.Kind -eq 'TextBox') {
    $current=[int][TweakYbx.NativeScroll]::SendMessage($ScrollHost.Target.Handle,0xCE,[IntPtr]::Zero,[IntPtr]::Zero).ToInt32();$delta=$Value-$current
    if($delta -ne 0){[void][TweakYbx.NativeScroll]::SendMessage($ScrollHost.Target.Handle,0xB6,[IntPtr]::Zero,[IntPtr]$delta)}
  } elseif($ScrollHost.Kind -eq 'VScrollBar') {
    $maximum=[Math]::Max([int]$ScrollHost.Target.Minimum,[int]$ScrollHost.Target.Maximum-[int]$ScrollHost.Target.LargeChange+1)
    $ScrollHost.Target.Value=[Math]::Max([int]$ScrollHost.Target.Minimum,[Math]::Min($maximum,$Value))
  }
  $ScrollHost.Value=$Value
  if($ScrollHost.Bar -and -not $ScrollHost.Bar.IsDisposed){$ScrollHost.Bar.Invalidate()}
}
function Update-DarkScrollHost($ScrollHost) {
  if(-not $ScrollHost -or -not $ScrollHost.Target -or $ScrollHost.Target.IsDisposed -or -not $ScrollHost.Bar -or $ScrollHost.Bar.IsDisposed){return}
  $oldMaximum=[int]$ScrollHost.Maximum;$oldValue=[int]$ScrollHost.Value;$oldViewport=[int]$ScrollHost.Viewport;$oldBounds=$ScrollHost.Bar.Bounds;$oldVisible=[bool]$ScrollHost.Bar.Visible
  $target=$ScrollHost.Target
  if($ScrollHost.Kind -eq 'Panel') {
    $ScrollHost.Viewport=[Math]::Max(1,[int]$target.ClientSize.Height)
    $ScrollHost.Maximum=[Math]::Max(0,[int]$target.DisplayRectangle.Height-[int]$target.ClientSize.Height)
    $ScrollHost.Value=[Math]::Max(0,-[int]$target.AutoScrollPosition.Y)
  } elseif($ScrollHost.Kind -eq 'ListView') {
    $rowHeight=[Math]::Max(1,$target.Font.Height+6);$headerHeight=0
    if($target.View -eq [System.Windows.Forms.View]::Details){$headerHeight=$rowHeight+3}
    $ScrollHost.Viewport=[Math]::Max(1,[int][Math]::Floor(($target.ClientSize.Height-$headerHeight)/[double]$rowHeight))
    $ScrollHost.Maximum=[Math]::Max(0,[int]$target.Items.Count-[int]$ScrollHost.Viewport)
    $ScrollHost.Value=0;try{if($target.TopItem){$ScrollHost.Value=[int]$target.TopItem.Index}}catch{}
  } elseif($ScrollHost.Kind -eq 'TextBox') {
    $ScrollHost.Value=[int][TweakYbx.NativeScroll]::SendMessage($target.Handle,0xCE,[IntPtr]::Zero,[IntPtr]::Zero).ToInt32()
    $bottomChar=$target.GetCharIndexFromPosition((New-Object System.Drawing.Point(0,[Math]::Max(0,$target.ClientSize.Height-1))))
    $lastLine=[Math]::Max($ScrollHost.Value,[int]$target.GetLineFromCharIndex($bottomChar));$totalLines=[Math]::Max(1,[int]$target.GetLineFromCharIndex($target.TextLength)+1)
    $ScrollHost.Viewport=[Math]::Max(1,$lastLine-[int]$ScrollHost.Value+1);$ScrollHost.Maximum=[Math]::Max(0,$totalLines-[int]$ScrollHost.Viewport)
  } elseif($ScrollHost.Kind -eq 'VScrollBar') {
    $ScrollHost.Viewport=[Math]::Max(1,[int]$target.LargeChange);$ScrollHost.Maximum=[Math]::Max(0,[int]$target.Maximum-[int]$target.Minimum-[int]$target.LargeChange+1);$ScrollHost.Value=[int]$target.Value
  }
  $parent=$target.Parent
  if($parent) {
    $nativeWidth=[System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth;$barWidth=$nativeWidth
    if($ScrollHost.Kind -eq 'VScrollBar'){$x=[int]$target.Left}else{$x=[Math]::Max(0,[int]$target.Left+[int]$target.Width-$nativeWidth)}
    $ScrollHost.Bar.Location=New-Object System.Drawing.Point($x,[int]$target.Top)
    $ScrollHost.Bar.Size=New-Object System.Drawing.Size($barWidth,[Math]::Max(1,[int]$target.Height))
  }
  $ScrollHost.Bar.Visible=([bool]$target.Visible -and [int]$ScrollHost.Maximum -gt 0 -and [int]$ScrollHost.Bar.Height -gt 28)
  if($ScrollHost.Bar.Visible -and $ScrollHost.Bar.Parent -and $ScrollHost.Bar.Parent.Controls.GetChildIndex($ScrollHost.Bar) -ne 0){$ScrollHost.Bar.BringToFront()}
  if($oldMaximum -ne [int]$ScrollHost.Maximum -or $oldValue -ne [int]$ScrollHost.Value -or $oldViewport -ne [int]$ScrollHost.Viewport -or $oldBounds -ne $ScrollHost.Bar.Bounds -or $oldVisible -ne [bool]$ScrollHost.Bar.Visible){$ScrollHost.Bar.Invalidate()}
}
function Register-DarkScrollbarHost([System.Windows.Forms.Control]$Target,[string]$Kind) {
  if(-not $Target -or $Target.IsDisposed -or -not $Target.Parent -or -not $Target.IsHandleCreated){return}
  foreach($existing in $script:DarkScrollbarHosts){if($existing.Target -eq $Target){return}}
  $scrollHost=@{Target=$Target;Kind=$Kind;Bar=$null;Maximum=0;Value=0;Viewport=1;Dragging=$false;DragOffset=0;Hover=$false}
  $trackColor=$Target.BackColor;if($Kind -eq 'VScrollBar' -and $Target.Parent){$trackColor=$Target.Parent.BackColor};$thumbColor=[System.Drawing.Color]::FromArgb([Math]::Max(7,[int][Math]::Round($trackColor.R*0.55)),[Math]::Max(8,[int][Math]::Round($trackColor.G*0.55)),[Math]::Max(10,[int][Math]::Round($trackColor.B*0.55)))
  $scrollHost.TrackColor=$trackColor;$scrollHost.ThumbColor=$thumbColor
  $bar=New-Object System.Windows.Forms.Panel;$bar.Name='TweakYbxDarkScrollbar';$bar.Width=[System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth;$bar.BackColor=$trackColor;$bar.Tag=$scrollHost;$bar.Visible=$false
  $bar.Add_Paint({
    param($sender,$eventArgs)
    $state=$sender.Tag;$graphics=$eventArgs.Graphics
    $trackBrush=New-Object System.Drawing.SolidBrush($state.TrackColor)
    try{$graphics.FillRectangle($trackBrush,$sender.ClientRectangle)}finally{$trackBrush.Dispose()}
    $thumbRect=Get-DarkScrollThumbBounds $state $sender.ClientSize.Height;$state.ThumbBounds=$thumbRect
    if($thumbRect.Height -gt 0) {
      $thumbColor=$state.ThumbColor
      if($state.Hover){$thumbColor=[System.Drawing.Color]::FromArgb([Math]::Min(255,$thumbColor.R+5),[Math]::Min(255,$thumbColor.G+6),[Math]::Min(255,$thumbColor.B+8))}
      $thumbBrush=New-Object System.Drawing.SolidBrush($thumbColor);$edgePen=New-Object System.Drawing.Pen($script:DarkScrollbarBorderColor,1)
      try{$graphics.FillRectangle($thumbBrush,$thumbRect);$graphics.DrawRectangle($edgePen,$thumbRect.X,$thumbRect.Y,[Math]::Max(0,$thumbRect.Width-1),[Math]::Max(0,$thumbRect.Height-1))}finally{$thumbBrush.Dispose();$edgePen.Dispose()}
    }
  })
  $bar.Add_MouseDown({
    param($sender,$eventArgs)
    if($eventArgs.Button -ne [System.Windows.Forms.MouseButtons]::Left){return}
    $state=$sender.Tag;$thumbRect=Get-DarkScrollThumbBounds $state $sender.ClientSize.Height
    if($thumbRect.Contains($eventArgs.Location)){$state.Dragging=$true;$state.DragOffset=$eventArgs.Y-$thumbRect.Top;$sender.Capture=$true;return}
    $pageStep=[Math]::Max(1,[int]$state.Viewport);$next=[int]$state.Value
    if($eventArgs.Y -lt $thumbRect.Top){$next-=$pageStep}else{$next+=$pageStep}
    Set-DarkScrollHostValue $state $next
  })
  $bar.Add_MouseMove({
    param($sender,$eventArgs)
    $state=$sender.Tag
    if($state.Dragging) {
      $thumbRect=Get-DarkScrollThumbBounds $state $sender.ClientSize.Height;$travel=[Math]::Max(1,$sender.ClientSize.Height-$thumbRect.Height)
      $top=[Math]::Max(0,[Math]::Min($travel,$eventArgs.Y-[int]$state.DragOffset))
      $next=[int][Math]::Round($top*[int]$state.Maximum/[double]$travel);Set-DarkScrollHostValue $state $next
    } else {$state.Hover=$true;$sender.Invalidate()}
  })
  $bar.Add_MouseUp({param($sender,$eventArgs)$state=$sender.Tag;$state.Dragging=$false;$sender.Capture=$false})
  $bar.Add_MouseLeave({param($sender,$eventArgs)$state=$sender.Tag;$state.Hover=$false;$sender.Invalidate()})
  $scrollHost.Bar=$bar
  [void]$Target.Parent.Controls.Add($bar);[void]$script:DarkScrollbarHosts.Add($scrollHost)
  $bar.BringToFront();Update-DarkScrollHost $scrollHost
}
function Register-DarkScrollbarHosts([System.Windows.Forms.Control]$Root) {
  if(-not $Root -or $Root.IsDisposed){return}
  if($Root -is [System.Windows.Forms.ScrollableControl] -and $Root.AutoScroll){Register-DarkScrollbarHost $Root 'Panel'}
  if($Root -is [System.Windows.Forms.ListView]){Register-DarkScrollbarHost $Root 'ListView'}
  if($Root -is [System.Windows.Forms.TextBoxBase] -and $Root.Multiline){Register-DarkScrollbarHost $Root 'TextBox'}
  if($Root -is [System.Windows.Forms.VScrollBar]){Register-DarkScrollbarHost $Root 'VScrollBar'}
  foreach($child in @($Root.Controls)){Register-DarkScrollbarHosts $child}
}
function Sync-DarkScrollbars {
  for($index=$script:DarkScrollbarHosts.Count-1;$index -ge 0;$index--) {
    $scrollHost=$script:DarkScrollbarHosts[$index]
    if(-not $scrollHost.Target -or $scrollHost.Target.IsDisposed -or -not $scrollHost.Bar -or $scrollHost.Bar.IsDisposed){$script:DarkScrollbarHosts.RemoveAt($index);continue}
    Update-DarkScrollHost $scrollHost
  }
}

# Small, locally drawn icons used by the existing desktop interface.
$script:UiGlyphCache=@{}
function New-UiRoundedPath([single]$X,[single]$Y,[single]$Width,[single]$Height,[single]$Radius) {
  $path=New-Object System.Drawing.Drawing2D.GraphicsPath
  $d=[single][Math]::Min($Radius*2,[Math]::Min($Width,$Height))
  $path.AddArc($X,$Y,$d,$d,180,90)
  $path.AddArc(($X+$Width-$d),$Y,$d,$d,270,90)
  $path.AddArc(($X+$Width-$d),($Y+$Height-$d),$d,$d,0,90)
  $path.AddArc($X,($Y+$Height-$d),$d,$d,90,90)
  $path.CloseFigure()
  return $path
}
function Draw-UiSegment($Graphics,$Pen,[single]$X1,[single]$Y1,[single]$X2,[single]$Y2) {
  $Graphics.DrawLine($Pen,$X1,$Y1,$X2,$Y2)
}
function Draw-UiOutline($Graphics,$Pen,[single]$X,[single]$Y,[single]$Width,[single]$Height,[single]$Radius=2) {
  $path=New-UiRoundedPath $X $Y $Width $Height $Radius
  try {$Graphics.DrawPath($Pen,$path)} finally {$path.Dispose()}
}
function Get-UiGlyphImage([string]$Name,[int]$Size=32) {
  $cacheKey=$Name+':'+$Size
  if($script:UiGlyphCache.ContainsKey($cacheKey)){return $script:UiGlyphCache[$cacheKey]}
  $large=New-Object System.Drawing.Bitmap(96,96)
  $graphics=[System.Drawing.Graphics]::FromImage($large)
  $palette=switch($Name) {
    'CPU'       {@(48,43,72,199,170,255);break}
    'Memory'    {@(33,60,67,129,219,213);break}
    'Disk'      {@(60,53,44,244,199,125);break}
    'AppsCount' {@(48,45,73,193,176,255);break}
    'GPU'       {@(37,63,56,152,223,179);break}
    default     {@(38,55,77,145,197,255)}
  }
  $background=New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb($palette[0],$palette[1],$palette[2]))
  $edge=New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(65,91,122),0.7)
  $pen=New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb($palette[3],$palette[4],$palette[5]),1.65)
  $path=New-UiRoundedPath 0.5 0.5 23 23 5
  try {
    $graphics.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.ScaleTransform(4,4)
    $pen.StartCap='Round';$pen.EndCap='Round';$pen.LineJoin='Round'
    $graphics.FillPath($background,$path);$graphics.DrawPath($edge,$path)
    switch($Name) {
      'Overview' {
        Draw-UiOutline $graphics $pen 5 5 6 6 1.4;Draw-UiOutline $graphics $pen 13 5 6 6 1.4
        Draw-UiOutline $graphics $pen 5 13 6 6 1.4;Draw-UiOutline $graphics $pen 13 13 6 6 1.4
      }
      'Performance Lab' {
        Draw-UiOutline $graphics $pen 4 5 16 14 2
        Draw-UiSegment $graphics $pen 7 15 10 11;Draw-UiSegment $graphics $pen 10 11 12 13
        Draw-UiSegment $graphics $pen 12 13 17 8;Draw-UiSegment $graphics $pen 9 19 15 19
      }
      'Performance' {
        Draw-UiOutline $graphics $pen 4 5 16 14 2
        Draw-UiSegment $graphics $pen 7 15 10 11;Draw-UiSegment $graphics $pen 10 11 12 13
        Draw-UiSegment $graphics $pen 12 13 17 8;Draw-UiSegment $graphics $pen 9 19 15 19
      }
      'Game Governor' {
        Draw-UiOutline $graphics $pen 3.5 8 17 10 4
        Draw-UiSegment $graphics $pen 7 11 11 11;Draw-UiSegment $graphics $pen 9 9 9 13
        $graphics.FillEllipse($pen.Brush,14,10,1.5,1.5);$graphics.FillEllipse($pen.Brush,17,12,1.5,1.5)
      }
      'Install' {
        Draw-UiSegment $graphics $pen 12 5 12 14;Draw-UiSegment $graphics $pen 8 11 12 15
        Draw-UiSegment $graphics $pen 12 15 16 11;Draw-UiOutline $graphics $pen 5 16 14 4 1
      }
      'Tweaks' {
        Draw-UiSegment $graphics $pen 5 7 19 7;Draw-UiSegment $graphics $pen 5 12 19 12
        Draw-UiSegment $graphics $pen 5 17 19 17
        Draw-UiOutline $graphics $pen 8 5 3 4 1;Draw-UiOutline $graphics $pen 14 10 3 4 1
        Draw-UiOutline $graphics $pen 8 15 3 4 1
      }
      'Apps' {
        Draw-UiOutline $graphics $pen 5 5 6 6 1.2;Draw-UiOutline $graphics $pen 13 5 6 6 1.2
        Draw-UiOutline $graphics $pen 5 13 6 6 1.2;Draw-UiOutline $graphics $pen 13 13 6 6 1.2
        Draw-UiSegment $graphics $pen 15 16 17 16
      }
      'Startup' {
        $graphics.DrawArc($pen,[single]5,[single]6,[single]14,[single]14,[single] -55,[single]290)
        Draw-UiSegment $graphics $pen 12 4 12 12
      }
      'System' {
        Draw-UiOutline $graphics $pen 4 5 16 11 2
        Draw-UiSegment $graphics $pen 12 16 12 19;Draw-UiSegment $graphics $pen 8 19 16 19
      }
      'Tools' {
        Draw-UiSegment $graphics $pen 6 18 15 9
        $graphics.DrawArc($pen,[single]12,[single]4,[single]8,[single]8,[single]15,[single]245)
        Draw-UiSegment $graphics $pen 7 17 8 18
      }
      'GPU Drivers' {
        Draw-UiOutline $graphics $pen 6 6 12 12 2;Draw-UiOutline $graphics $pen 9 9 6 6 1
        foreach($n in @(8,12,16)){
          Draw-UiSegment $graphics $pen $n 4 $n 6;Draw-UiSegment $graphics $pen $n 18 $n 20
          Draw-UiSegment $graphics $pen 4 $n 6 $n;Draw-UiSegment $graphics $pen 18 $n 20 $n
        }
      }
      'Maintenance' {
        $graphics.DrawArc($pen,[single]5,[single]5,[single]14,[single]14,[single]30,[single]280)
        Draw-UiSegment $graphics $pen 16 4 19 5;Draw-UiSegment $graphics $pen 19 5 19 8
        Draw-UiSegment $graphics $pen 9 12 11 14;Draw-UiSegment $graphics $pen 11 14 15 10
      }
      'Recovery' {
        $graphics.DrawArc($pen,[single]5,[single]5,[single]14,[single]14,[single]210,[single]285)
        Draw-UiSegment $graphics $pen 5 7 5 11;Draw-UiSegment $graphics $pen 5 11 9 11
        Draw-UiSegment $graphics $pen 12 8 12 12;Draw-UiSegment $graphics $pen 12 12 15 14
      }
      'Browser' {
        $graphics.DrawEllipse($pen,[single]5,[single]5,[single]14,[single]14)
        $graphics.DrawEllipse($pen,[single]9,[single]5,[single]6,[single]14)
        Draw-UiSegment $graphics $pen 5 12 19 12
      }
      'Network' {
        Draw-UiOutline $graphics $pen 9 4 6 5 1
        Draw-UiOutline $graphics $pen 4 15 6 5 1;Draw-UiOutline $graphics $pen 14 15 6 5 1
        Draw-UiSegment $graphics $pen 12 9 12 12;Draw-UiSegment $graphics $pen 7 12 17 12
        Draw-UiSegment $graphics $pen 7 12 7 15;Draw-UiSegment $graphics $pen 17 12 17 15
      }
      'Lock' {
        Draw-UiOutline $graphics $pen 6 11 12 9 2
        $graphics.DrawArc($pen,[single]8,[single]4,[single]8,[single]10,[single]180,[single]180)
        Draw-UiSegment $graphics $pen 12 15 12 17
      }
      'History' {
        $graphics.DrawEllipse($pen,[single]5,[single]5,[single]14,[single]14)
        Draw-UiSegment $graphics $pen 12 8 12 12;Draw-UiSegment $graphics $pen 12 12 15 14
      }
      'Windows' {
        Draw-UiOutline $graphics $pen 5 5 6 6 1;Draw-UiOutline $graphics $pen 13 5 6 6 1
        Draw-UiOutline $graphics $pen 5 13 6 6 1;Draw-UiOutline $graphics $pen 13 13 6 6 1
      }
      'CPU' {
        Draw-UiOutline $graphics $pen 6 6 12 12 2;Draw-UiOutline $graphics $pen 9 9 6 6 1
        foreach($n in @(8,12,16)){
          Draw-UiSegment $graphics $pen $n 4 $n 6;Draw-UiSegment $graphics $pen $n 18 $n 20
          Draw-UiSegment $graphics $pen 4 $n 6 $n;Draw-UiSegment $graphics $pen 18 $n 20 $n
        }
      }
      'Memory' {
        Draw-UiOutline $graphics $pen 4 7 16 9 2
        Draw-UiOutline $graphics $pen 7 9 3 4 0.8;Draw-UiOutline $graphics $pen 14 9 3 4 0.8
        foreach($n in @(7,11,15,18)){Draw-UiSegment $graphics $pen $n 16 $n 19}
      }
      'Disk' {
        Draw-UiOutline $graphics $pen 5 5 14 14 2
        Draw-UiSegment $graphics $pen 5 14 19 14;Draw-UiSegment $graphics $pen 8 17 10 17
      }
      'AppsCount' {
        Draw-UiOutline $graphics $pen 5 5 10 10 2;Draw-UiOutline $graphics $pen 9 9 10 10 2
      }
      'GPU' {
        Draw-UiOutline $graphics $pen 4 6 16 12 2
        $graphics.DrawEllipse($pen,[single]8,[single]9,[single]6,[single]6)
        Draw-UiSegment $graphics $pen 20 10 21 10;Draw-UiSegment $graphics $pen 20 14 21 14
      }
      default {
        Draw-UiSegment $graphics $pen 7 12 17 12;Draw-UiSegment $graphics $pen 13 8 17 12
        Draw-UiSegment $graphics $pen 17 12 13 16
      }
    }
  } finally {$path.Dispose();$pen.Dispose();$edge.Dispose();$background.Dispose();$graphics.Dispose()}
  $small=New-Object System.Drawing.Bitmap($Size,$Size)
  $resize=[System.Drawing.Graphics]::FromImage($small)
  try {
    $resize.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $resize.PixelOffsetMode=[System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $resize.DrawImage($large,0,0,$Size,$Size)
  } finally {$resize.Dispose();$large.Dispose()}
  $script:UiGlyphCache[$cacheKey]=$small
  return $small
}
function Get-UiButtonGlyph([string]$Text) {
  switch -Wildcard ($Text) {
    '*uninstall*' {return 'Apps'}
    '*install*' {return 'Install'}
    '*refresh*' {return 'Maintenance'}
    '*restore*' {return 'Recovery'}
    '*startup*' {return 'Startup'}
    '*update*' {return 'Maintenance'}
    '*history*' {return 'History'}
    '*clean*' {return 'Tools'}
    '*apply*' {return 'Tweaks'}
  }
  return $null
}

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
  $glyphName=Get-UiButtonGlyph $Text
  if($glyphName -and $Width -ge 135) {
    $control.Image=Get-UiGlyphImage $glyphName 18
    $control.TextImageRelation=[System.Windows.Forms.TextImageRelation]::ImageBeforeText
    $control.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $control.ImageAlign=[System.Drawing.ContentAlignment]::MiddleCenter
  }
  return $control
}

function Show-Notice([string]$Message,[string]$Title='Tweak ybx',[System.Windows.Forms.MessageBoxIcon]$Icon='Information') {
  [void][System.Windows.Forms.MessageBox]::Show($Message,$Title,[System.Windows.Forms.MessageBoxButtons]::OK,$Icon)
}
function Show-ReleaseNotes {
  $screen=[System.Windows.Forms.Screen]::PrimaryScreen
  if($script:Form -and -not $script:Form.IsDisposed) { try {$screen=[System.Windows.Forms.Screen]::FromControl($script:Form)} catch {} }
  $workArea=$screen.WorkingArea
  $dialogWidth=[Math]::Min(780,[Math]::Max(520,[int]($workArea.Width*0.82)))
  $dialogHeight=[Math]::Min(760,[Math]::Max(420,[int]($workArea.Height*0.84)))
  $dialog=New-Object System.Windows.Forms.Form
  $dialog.Text='Tweak ybx updates';$dialog.StartPosition='CenterParent';$dialog.FormBorderStyle=[System.Windows.Forms.FormBorderStyle]::None;$dialog.ShowInTaskbar=$false;$dialog.ClientSize=New-Object System.Drawing.Size($dialogWidth,$dialogHeight);$dialog.BackColor=[System.Drawing.Color]::FromArgb(23,28,37);$dialog.ForeColor=[System.Drawing.Color]::White
  $topBar=New-Object System.Windows.Forms.Panel;$topBar.Location=New-Object System.Drawing.Point(0,0);$topBar.Size=New-Object System.Drawing.Size($dialogWidth,42);$topBar.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$dialog.Controls.Add($topBar)
  $windowTitle=New-Label 'Tweak ybx - Updates' 18 8 ($dialogWidth-82) 26 10;$windowTitle.ForeColor=[System.Drawing.Color]::FromArgb(215,222,232);$topBar.Controls.Add($windowTitle)
  $topClose=New-Object System.Windows.Forms.Button;$topClose.Text='X';$topClose.Location=New-Object System.Drawing.Point(($dialogWidth-44),0);$topClose.Size=New-Object System.Drawing.Size(44,42);$topClose.FlatStyle=[System.Windows.Forms.FlatStyle]::Flat;$topClose.FlatAppearance.BorderSize=0;$topClose.BackColor=$topBar.BackColor;$topClose.ForeColor=[System.Drawing.Color]::White;$topClose.Font=New-Object System.Drawing.Font('Segoe UI',11);$topClose.DialogResult=[System.Windows.Forms.DialogResult]::OK;$topBar.Controls.Add($topClose)
  $versionCaption=New-Label 'CURRENT VERSION' 28 58 ($dialogWidth-56) 20 8;$versionCaption.ForeColor=[System.Drawing.Color]::FromArgb(174,184,198);$dialog.Controls.Add($versionCaption)
  $versionLabel=New-Label ('v'+$script:AppVersion) 28 78 ($dialogWidth-56) 54 30;$versionLabel.Font=New-Object System.Drawing.Font('Segoe UI Semibold',30,[System.Drawing.FontStyle]::Bold);$versionLabel.ForeColor=[System.Drawing.Color]::FromArgb(108,178,255);$dialog.Controls.Add($versionLabel)
  $heading=New-Label 'What''s new?' 28 146 ($dialogWidth-56) 28 15;$heading.Font=New-Object System.Drawing.Font('Segoe UI Semibold',15,[System.Drawing.FontStyle]::Bold);$heading.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251);$dialog.Controls.Add($heading)
  $divider=New-Object System.Windows.Forms.Panel;$divider.Location=New-Object System.Drawing.Point(28,182);$divider.Size=New-Object System.Drawing.Size(($dialogWidth-56),1);$divider.BackColor=[System.Drawing.Color]::FromArgb(72,88,110);$dialog.Controls.Add($divider)
  $itemsPanel=New-Object System.Windows.Forms.Panel;$itemsPanel.Location=New-Object System.Drawing.Point(28,194);$itemsPanel.Size=New-Object System.Drawing.Size(($dialogWidth-56),($dialogHeight-248));$itemsPanel.BackColor=$dialog.BackColor;$itemsPanel.AutoScroll=$true;$itemsPanel.BorderStyle=[System.Windows.Forms.BorderStyle]::None;$dialog.Controls.Add($itemsPanel)
  $y=8
  foreach($highlight in $script:ReleaseHighlights) {
    $accent=New-Object System.Windows.Forms.Panel;$accent.Location=New-Object System.Drawing.Point(0,($y+6));$accent.Size=New-Object System.Drawing.Size(3,20);$accent.BackColor=[System.Drawing.Color]::FromArgb(68,151,235);$itemsPanel.Controls.Add($accent)
    $item=New-Label ([string]$highlight) 14 $y ($dialogWidth-100) 32 10;$item.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242);$itemsPanel.Controls.Add($item)
    $y+=46
  }
  $itemsPanel.AutoScrollMinSize=New-Object System.Drawing.Size(0,($y+4))
  $closeButton=New-Button 'Close' ($dialogWidth-140) ($dialogHeight-44) 112;$closeButton.Size=New-Object System.Drawing.Size(112,32);$closeButton.DialogResult=[System.Windows.Forms.DialogResult]::OK;$dialog.Controls.Add($closeButton);$dialog.AcceptButton=$closeButton;$dialog.CancelButton=$closeButton
  $dialog.Add_Shown({Register-DarkScrollbarHosts $dialog;Sync-DarkScrollbars})
  $owner=$null;if($script:Form -and -not $script:Form.IsDisposed){$owner=$script:Form}
  try {if($owner){[void]$dialog.ShowDialog($owner)}else{[void]$dialog.ShowDialog()}} finally {$dialog.Dispose()}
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
  $preview.Add_Shown({Register-DarkScrollbarHosts $preview;Sync-DarkScrollbars})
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
function Get-RegistrySnapshot([string[]]$Keys,[switch]$IncludePowerScheme) {
  $includePowerScheme=[bool]$IncludePowerScheme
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
    try {
      $state=Get-RegistryValueState ([string]$entry.Path) ([string]$entry.Name)
      $items+=@{Path=$entry.Path;Name=$entry.Name;Exists=[bool]$state.Exists;Value=$state.Value;Kind=$state.Kind;Captured=$true}
    } catch {
      $items+=@{Path=$entry.Path;Name=$entry.Name;Exists=$false;Value=$null;Kind=$null;Captured=$false;CaptureError=$_.Exception.Message}
    }
  }
  $powerScheme=$null;if($includePowerScheme) { $powerScheme=Get-CurrentPowerScheme }
  return @{Registry=$items;PowerScheme=$powerScheme;SavedAt=(Get-Date).ToString('o')}
}
function Get-RegistryValueState([string]$Path,[string]$Name) {
  if(-not (Test-Path -LiteralPath $Path -ErrorAction Stop)) { return @{Exists=$false;Value=$null;Kind=$null} }
  $key=Get-Item -LiteralPath $Path -ErrorAction Stop
  if($key.GetValueNames() -notcontains $Name) { return @{Exists=$false;Value=$null;Kind=$null} }
  return @{Exists=$true;Value=$key.GetValue($Name,$null,'DoNotExpandEnvironmentNames');Kind=$key.GetValueKind($Name).ToString()}
}
function Test-RegistryValueEqual($Left,$Right) {
  if($null -eq $Left -or $null -eq $Right) { return ($null -eq $Left -and $null -eq $Right) }
  if($Left -is [System.Array] -or $Right -is [System.Array]) {
    if($Left -isnot [System.Array] -or $Right -isnot [System.Array] -or $Left.Count -ne $Right.Count) { return $false }
    for($i=0;$i -lt $Left.Count;$i++) { if(-not (Test-RegistryValueEqual $Left[$i] $Right[$i])) { return $false } }
    return $true
  }
  if($Left -is [string] -or $Right -is [string]) { return ([string]$Left -ceq [string]$Right) }
  return [object]::Equals($Left,$Right)
}
function Test-RegistryEntryMatches($Entry) {
  $state=Get-RegistryValueState ([string]$Entry.Path) ([string]$Entry.Name)
  if(-not [bool]$Entry.Exists) { return (-not [bool]$state.Exists) }
  return ([bool]$state.Exists -and [string]$state.Kind -eq [string]$Entry.Kind -and (Test-RegistryValueEqual $state.Value $Entry.Value))
}
function Test-ObjectHasProperty($Object,[string]$Name) {
  if($null -eq $Object) { return $false }
  if($Object -is [System.Collections.IDictionary]) { return [bool]$Object.Contains($Name) }
  return (@($Object.PSObject.Properties.Name) -contains $Name)
}
function Set-RegistryValue([string]$Path,[string]$Name,$Value,[string]$Kind) {
  New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
  Set-ItemProperty -LiteralPath $Path -Name $Name -Type ([Microsoft.Win32.RegistryValueKind]$Kind) -Value $Value -ErrorAction Stop
}
function Remove-RegistryValue([string]$Path,[string]$Name) {
  Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
}
function Restore-RegistrySnapshot($Snapshot) {
  if(-not $Snapshot -or (@($Snapshot.Registry).Count -eq 0 -and -not $Snapshot.PowerScheme)) { throw 'The saved trial snapshot is empty or invalid.' }
  $restoreErrors=@()
  foreach($entry in @($Snapshot.Registry)) {
    if(-not $entry.Path -or -not $entry.Name) { $restoreErrors+='Snapshot contains an invalid registry entry.';continue }
    if((Test-ObjectHasProperty $entry 'Captured') -and -not [bool]$entry.Captured) { $restoreErrors+=('{0}\{1}: could not read the original value ({2})' -f $entry.Path,$entry.Name,$entry.CaptureError);continue }
    try {
      if(Test-RegistryEntryMatches $entry) { continue }
      if($entry.Exists) { Set-RegistryValue ([string]$entry.Path) ([string]$entry.Name) $entry.Value ([string]$entry.Kind) }
      else {
        $state=Get-RegistryValueState ([string]$entry.Path) ([string]$entry.Name)
        if($state.Exists) { Remove-RegistryValue ([string]$entry.Path) ([string]$entry.Name) }
      }
    } catch {
      $restoreErrors+=('{0}\{1}: {2}' -f $entry.Path,$entry.Name,$_.Exception.Message)
    }
  }
  if($Snapshot.PowerScheme) {
    try { & powercfg.exe /setactive ([string]$Snapshot.PowerScheme) | Out-Null;if($LASTEXITCODE -ne 0) { throw 'Windows could not restore the previous power plan.' } }
    catch { $restoreErrors+=('Power plan: '+$_.Exception.Message) }
  }
  if($restoreErrors.Count) { throw ('Could not restore every saved value: '+($restoreErrors -join ' | ')) }
}
function Stop-SafetyFuse([string]$Action) {
  if(-not $script:SafetyFuseSnapshot) { return }
  if($script:SafetyFuseTimer) { $script:SafetyFuseTimer.Stop() }
  $snapshot=$script:SafetyFuseSnapshot;$completed=$false
  try {
    if($Action -eq 'Undo') {
      Restore-RegistrySnapshot $snapshot
      Set-Status 'Trial tweaks were restored to their exact previous values.'
      Add-ChangeHistory 'Tweak safety fuse: undo trial' 'Completed' $true 'Restored the registry and power-plan values captured immediately before the trial.'
      if($script:SafetyFuseStateLabel) { $script:SafetyFuseStateLabel.Text='Trial reverted. The values from before the trial were restored.' }
      if($script:SafetyFuseCountdownLabel) { $script:SafetyFuseCountdownLabel.Text='Trial reverted' }
    } else {
      Set-Status 'Trial tweaks kept. The normal saved-settings backup remains available in Recovery.'
      Add-ChangeHistory 'Tweak safety fuse: keep trial' 'Completed' $false 'Kept the selected tweak values after the review period.'
      if($script:SafetyFuseStateLabel) { $script:SafetyFuseStateLabel.Text='Trial kept. Use Recovery > Restore saved settings if you want to revert it later.' }
      if($script:SafetyFuseCountdownLabel) { $script:SafetyFuseCountdownLabel.Text='Trial kept' }
    }
    if(Test-Path -LiteralPath $script:SafetyFuseFile) { Remove-Item -LiteralPath $script:SafetyFuseFile -Force -ErrorAction Stop }
    $completed=$true
  } catch {
    Set-Status ('Safety fuse could not complete: '+$_.Exception.Message)
    if($script:SafetyFuseStateLabel) { $script:SafetyFuseStateLabel.Text=('Rollback needs attention: '+$_.Exception.Message) }
    Add-ChangeHistory 'Tweak safety fuse' 'Failed' $false $_.Exception.Message
    if(-not $script:FormClosingNow) { Show-Notice ('The safety fuse could not restore every value. Use Recovery > Restore saved settings and review the error. '+$_.Exception.Message) 'Safety fuse error' 'Error' }
  } finally {
    if($script:SafetyFusePanel) { $script:SafetyFusePanel.Visible=$true }
    if($completed) {$script:SafetyFuseSnapshot=$null;if($script:SafetyFuseKeepButton){$script:SafetyFuseKeepButton.Enabled=$false};if($script:SafetyFuseUndoButton){$script:SafetyFuseUndoButton.Enabled=$false}}
    else {if($script:SafetyFuseStateLabel){$script:SafetyFuseStateLabel.Text='Rollback did not finish. Review the error and click Undo now to retry, or use Recovery.'};if($script:SafetyFuseKeepButton){$script:SafetyFuseKeepButton.Enabled=$false};if($script:SafetyFuseUndoButton){$script:SafetyFuseUndoButton.Enabled=$true}}
  }
}
function Recover-PendingSafetyFuse {
  if(-not (Test-Path -LiteralPath $script:SafetyFuseFile)) { return }
  try {
    $state=Get-Content -LiteralPath $script:SafetyFuseFile -Raw | ConvertFrom-Json -ErrorAction Stop
    $snapshot=$state.Snapshot
    $allowed=@{}
    foreach($keyName in @($state.Keys)) {
      if([string]$keyName -eq 'PowerPlan') { continue }
      if(-not $script:RegistryTweaks.ContainsKey([string]$keyName)) { throw 'The pending trial contains an unknown tweak key.' }
      foreach($definition in $script:RegistryTweaks[[string]$keyName]) { $allowed[('{0}|{1}' -f $definition.Path,$definition.Name)]=$true }
    }
    foreach($entry in @($snapshot.Registry)) {
      if(-not $allowed.ContainsKey(('{0}|{1}' -f $entry.Path,$entry.Name))) { throw 'The pending trial contains an unexpected registry path.' }
    }
    $answer=[System.Windows.Forms.MessageBox]::Show('Tweak ybx found a saved rollback from an unfinished tweak trial. Restore the values captured before that trial now? Choosing No keeps the current settings and clears this pending rollback.','Unfinished tweak trial',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button1)
    if($answer -eq [System.Windows.Forms.DialogResult]::Yes) { Restore-RegistrySnapshot $snapshot;Add-ChangeHistory 'Tweak safety fuse: recover unfinished trial' 'Completed' $true 'Restored the saved pre-trial values after finding an unfinished local trial.';Set-Status 'Recovered values from the unfinished tweak trial.' }
    Remove-Item -LiteralPath $script:SafetyFuseFile -Force
  } catch {
    Show-Notice ('A pending tweak-trial backup could not be recovered or validated. The file was kept for manual review. '+$_.Exception.Message) 'Pending rollback needs review' 'Warning'
  }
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
function Test-BraveFeatureSnapshot($Snapshot) {
  $records=@($Snapshot.Registry)
  if($records.Count -ne $script:BraveFeatureValues.Count) { return $false }
  foreach($definition in $script:BraveFeatureValues) {
    $matches=@($records | Where-Object {$_.Path -eq $definition.Path -and $_.Name -eq $definition.Name})
    if($matches.Count -ne 1) { return $false }
    if($matches[0].Exists -and ($matches[0].Kind -ne 'DWord' -or [int]$matches[0].Value -notin @(0,1))) { return $false }
  }
  return $true
}
function Save-BraveFeatureBackup {
  if(Test-Path -LiteralPath $script:BraveFeatureBackupFile) {
    try {
      $existing=Get-Content -LiteralPath $script:BraveFeatureBackupFile -Raw | ConvertFrom-Json -ErrorAction Stop
      if(Test-BraveFeatureSnapshot $existing) { return }
      throw 'The existing Brave backup is incomplete. No browser setting was changed.'
    } catch { throw ('The existing Brave backup could not be read. No browser setting was changed. '+$_.Exception.Message) }
  }
  $records=@()
  foreach($definition in $script:BraveFeatureValues) {
    $exists=$false;$value=$null;$kind=$null
    if(Test-Path -LiteralPath $definition.Path) {
      $key=Get-Item -LiteralPath $definition.Path
      if($key.GetValueNames() -contains $definition.Name) {
        $exists=$true;$value=$key.GetValue($definition.Name,$null,'DoNotExpandEnvironmentNames');$kind=$key.GetValueKind($definition.Name).ToString()
      }
    }
    $records+=@{Path=$definition.Path;Name=$definition.Name;Exists=$exists;Value=$value;Kind=$kind}
  }
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  ConvertTo-Json -InputObject @{Registry=@($records);SavedAt=(Get-Date).ToString('o')} -Depth 6 | Set-Content -LiteralPath $script:BraveFeatureBackupFile -Encoding UTF8
}
function Apply-BraveCleanup {
  $description='This applies both changes to the current Windows account:'+[Environment]::NewLine+[Environment]::NewLine+'• Disable Brave Leo AI Chat: removes the Leo chat entry from the sidebar and address-bar integration.'+[Environment]::NewLine+'• Disable Brave News: removes the news feed from Brave New Tab.'+[Environment]::NewLine+[Environment]::NewLine+'The current Brave window will not change immediately. After applying, choose Menu > Exit to close every Brave process, then open Brave again. You can confirm the policies at brave://policy. While these supported Brave policies are active, Brave may show “managed by your organization.” The saved values can be restored from this same page.'
  if(-not (Confirm-Action 'Apply Brave cleanup' $description 'Use Restore Brave settings here to return both options to their saved values.')) { Set-Status 'Canceled. Brave settings were not changed.';return }
  if(-not (Is-Admin)) { Show-Notice 'Reopen Tweak ybx as Administrator before applying the Brave settings.' 'Administrator permission required' 'Warning';return }
  $attemptSnapshot=$null
  try {
    Save-BraveFeatureBackup
    $attemptRegistry=@()
    foreach($definition in $script:BraveFeatureValues) {
      $state=Get-RegistryValueState ([string]$definition.Path) ([string]$definition.Name)
      $attemptRegistry+=@{Path=$definition.Path;Name=$definition.Name;Exists=[bool]$state.Exists;Value=$state.Value;Kind=$state.Kind}
    }
    $attemptSnapshot=@{Registry=$attemptRegistry;PowerScheme=$null;SavedAt=(Get-Date).ToString('o')}
    foreach($definition in $script:BraveFeatureValues) {
      Set-RegistryValue ([string]$definition.Path) ([string]$definition.Name) $definition.Value ([string]$definition.Kind)
      $writtenValue=Get-ItemPropertyValue -LiteralPath $definition.Path -Name $definition.Name -ErrorAction Stop
      if([int]$writtenValue -ne [int]$definition.Value) { throw ('Brave policy verification failed: '+$definition.Name) }
    }
    Set-Status 'Brave policies saved. Exit Brave completely, then reopen it to turn off Leo and Brave News.'
    Add-ChangeHistory 'Apply Brave cleanup' 'Completed' $true 'Saved and verified policies to disable Brave Leo AI Chat and the Brave News New Tab feed after fully exiting and reopening Brave.'
    Show-Notice 'The Brave policy values were saved and verified. The current window may still show Leo. Choose Menu > Exit to close every Brave process, then open Brave again. Confirm BraveAIChatEnabled = false and BraveNewsDisabled = true at brave://policy. Use Restore Brave settings to undo.' 'Brave policies saved'
  } catch {
    $failure=$_.Exception.Message
    if($attemptSnapshot) { try { Restore-RegistrySnapshot $attemptSnapshot } catch { $failure+=' Rollback also reported: '+$_.Exception.Message } }
    Set-Status 'Could not apply the Brave cleanup settings.'
    Add-ChangeHistory 'Apply Brave cleanup' 'Failed' $false $failure
    Show-Notice $failure 'Brave settings error' 'Error'
  }
}
function Restore-BraveCleanup {
  if(-not (Test-Path -LiteralPath $script:BraveFeatureBackupFile)) { Show-Notice 'There are no saved Brave values to restore.';return }
  if(-not (Confirm-Action 'Restore Brave settings' 'Returns Brave Leo AI Chat and Brave News to their values from before the first cleanup was applied. Restart Brave afterward.')) { Set-Status 'Canceled. Brave settings were not changed.';return }
  if(-not (Is-Admin)) { Show-Notice 'Reopen Tweak ybx as Administrator before restoring the Brave settings.' 'Administrator permission required' 'Warning';return }
  try {
    $snapshot=Get-Content -LiteralPath $script:BraveFeatureBackupFile -Raw | ConvertFrom-Json -ErrorAction Stop
    if(-not (Test-BraveFeatureSnapshot $snapshot)) { throw 'The saved Brave settings backup is incomplete or invalid; no values were restored.' }
    Restore-RegistrySnapshot $snapshot
    Remove-Item -LiteralPath $script:BraveFeatureBackupFile -Force -ErrorAction Stop
    Set-Status 'Brave settings restored. Restart Brave to apply.'
    Add-ChangeHistory 'Restore Brave settings' 'Completed' $true 'Restored the original Brave Leo and Brave News policy values for the current Windows account.'
    Show-Notice 'The original Brave settings were restored. Restart Brave to apply.' 'Brave settings restored'
  } catch {
    Set-Status 'Could not restore the saved Brave settings.'
    Add-ChangeHistory 'Restore Brave settings' 'Failed' $false $_.Exception.Message
    Show-Notice $_.Exception.Message 'Brave restore error' 'Error'
  }
}
function Restore-GamingSetup {
  if(-not (Test-Path -LiteralPath $script:GamingSetupBackupFile)) { Show-Notice 'No previous gaming and privacy setup values were saved yet.';return }
  if(-not $RestoreGamingSetupOnStart -and -not (Confirm-Action 'Restore gaming and privacy setup' 'Restores the five gaming and privacy settings to the values saved before this setup was first applied.')) { return }
  if($script:SafetyFuseSnapshot){Stop-SafetyFuse 'Keep'}
  if(-not (Is-Admin)) { Relaunch-Admin '-RestoreGamingSetupOnStart';return }
  try {
    $data=Get-Content -LiteralPath $script:GamingSetupBackupFile -Raw | ConvertFrom-Json -ErrorAction Stop
    Restore-RegistrySnapshot $data
    Remove-Item -LiteralPath $script:GamingSetupBackupFile -Force
    Set-Status 'Gaming and privacy settings restored to their saved values.'
    Add-ChangeHistory 'Restore gaming and privacy setup' 'Completed' $true 'Restored the five saved gaming and privacy values. Sign out, restart, or restart affected games if Windows asks.'
    Show-Notice 'The five gaming and privacy settings were restored to their saved values.'
  } catch {
    Set-Status 'Could not restore every gaming and privacy setting.'
    Add-ChangeHistory 'Restore gaming and privacy setup' 'Partial' $false $_.Exception.Message
    Show-Notice ('Some saved gaming and privacy values could not be restored. The backup was kept so you can retry. '+$_.Exception.Message) 'Restore needs review' 'Warning'
  }
}
function Apply-Tweaks([string[]]$Keys) {
  if(-not $Keys -or $Keys.Count -eq 0) { Show-Notice 'Select one or more tweaks first.'; return }
  if($script:SafetyFuseSnapshot) { Show-Notice 'A tweak trial is still active. Click Keep or Undo now in the Safety fuse panel before starting another batch.' 'Finish the active tweak trial' 'Warning';return }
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
  $trialSnapshot=$null;$appliedKeys=@();$failures=@();$rollbackFailures=@()
  try {
    if(-not $ApplyOnStart -and $script:SafetyFuseSnapshot) { throw 'Finish the active safety-fuse trial before applying another tweak.' }
    if(-not $ApplyOnStart) { $trialSnapshot=Get-RegistrySnapshot -Keys $Keys -IncludePowerScheme:($Keys -contains 'PowerPlan') }
    if(@($Keys | Where-Object {$script:GamingSetupKeys -contains $_}).Count -gt 0) { Save-GamingSetupBackup }
    Save-Backup
    if($trialSnapshot -and $script:SafetyFuseTimer) {New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null;ConvertTo-Json -InputObject @{Keys=@($Keys);Snapshot=$trialSnapshot;StartedAt=(Get-Date).ToString('o');Seconds=60} -Depth 10 | Set-Content -LiteralPath $script:SafetyFuseFile -Encoding UTF8}
  } catch {
    $failure=$_.Exception.Message
    Set-Status 'Could not prepare the tweak backup. No selected tweak was applied.'
    Add-ChangeHistory 'Apply selected tweaks' 'Failed' $false $failure
    Show-Notice $failure 'Tweak backup error' 'Error'
    return
  }
  foreach($keyName in @($Keys | Select-Object -Unique)) {
    if($keyName -eq 'PowerPlan') {
      $powerSnapshot=@{Registry=@();PowerScheme=(Get-CurrentPowerScheme);SavedAt=(Get-Date).ToString('o')}
      try {
        if(-not $powerSnapshot.PowerScheme) { throw 'Could not read the current power plan, so this change was skipped to keep it reversible.' }
        & powercfg.exe /setactive SCHEME_MIN 2>$null | Out-Null
        if($LASTEXITCODE -ne 0) { throw 'Windows could not activate the High performance power plan.' }
        $appliedKeys+=@($keyName)
      } catch {
        $powerError=$_.Exception.Message
        try { if($powerSnapshot.PowerScheme) { Restore-RegistrySnapshot $powerSnapshot } } catch { $rollbackFailures+=@{Key=$keyName;Message=$_.Exception.Message} }
        $failures+=@{Key=$keyName;Name='High-performance power plan';Message=$powerError}
      }
      continue
    }
    if(-not $script:RegistryTweaks.ContainsKey($keyName)) { continue }
    $keySnapshot=$null
    try {
      $keySnapshot=Get-RegistrySnapshot -Keys @($keyName)
      $uncaptured=@($keySnapshot.Registry | Where-Object {(Test-ObjectHasProperty $_ 'Captured') -and -not $_.Captured})
      if($uncaptured.Count) { throw ('Could not read original value(s): '+(@($uncaptured | ForEach-Object {('{0}\{1}: {2}' -f $_.Path,$_.Name,$_.CaptureError)}) -join '; ')) }
      foreach($entry in $script:RegistryTweaks[$keyName]) {
        $target=@{Path=$entry.Path;Name=$entry.Name;Exists=$true;Value=$entry.Value;Kind=$entry.Kind}
        if(Test-RegistryEntryMatches $target) { continue }
        Set-RegistryValue ([string]$entry.Path) ([string]$entry.Name) $entry.Value ([string]$entry.Kind)
      }
      $appliedKeys+=@($keyName)
    } catch {
      $errorMessage=$_.Exception.Message
      if($keySnapshot) {
        try { Restore-RegistrySnapshot $keySnapshot }
        catch { $rollbackFailures+=@{Key=$keyName;Message=$_.Exception.Message};$errorMessage+=' Rollback also reported: '+$_.Exception.Message }
      }
      $displayName=[string]$keyName
      $item=@($script:Items | Where-Object {$_.Key -eq $keyName} | Select-Object -First 1)
      if($item.Count) { $displayName=[string]$item[0].Name }
      $failures+=@{Key=$keyName;Name=$displayName;Message=$errorMessage}
    }
  }
  $successfulSnapshot=$null
  if($trialSnapshot) {
    $successfulIdentities=@{}
    foreach($keyName in @($appliedKeys)+@($rollbackFailures | ForEach-Object {$_.Key})) {
      if($script:RegistryTweaks.ContainsKey([string]$keyName)) { foreach($entry in $script:RegistryTweaks[[string]$keyName]) { $successfulIdentities[('{0}|{1}' -f $entry.Path,$entry.Name)]=$true } }
    }
    $successfulRegistry=@($trialSnapshot.Registry | Where-Object {$successfulIdentities.ContainsKey(('{0}|{1}' -f $_.Path,$_.Name))})
    $successfulPower=$null;if($appliedKeys -contains 'PowerPlan' -or @($rollbackFailures | Where-Object {$_.Key -eq 'PowerPlan'}).Count) { $successfulPower=$trialSnapshot.PowerScheme }
    $successfulSnapshot=@{Registry=$successfulRegistry;PowerScheme=$successfulPower;SavedAt=$trialSnapshot.SavedAt}
    if($script:SafetyFuseTimer) {
      if($successfulRegistry.Count -or $successfulPower) {
        $safetyKeys=@($appliedKeys)+@($rollbackFailures | ForEach-Object {$_.Key})
        try { ConvertTo-Json -InputObject @{Keys=$safetyKeys;Snapshot=$successfulSnapshot;StartedAt=(Get-Date).ToString('o');Seconds=60} -Depth 10 | Set-Content -LiteralPath $script:SafetyFuseFile -Encoding UTF8 }
        catch { $failures+=@{Key='SafetyFuse';Name='Automatic undo';Message=('Could not update the pending undo file: '+$_.Exception.Message)} }
        $script:SafetyFuseSnapshot=$successfulSnapshot;$script:SafetyFuseSeconds=60;$script:SafetyFuseCountdownLabel.Text='Auto-revert in 60 seconds unless you keep this trial.';$script:SafetyFuseStateLabel.Text='Review the change now. Keep it to save this trial, or undo to restore the exact prior values.';$script:SafetyFuseKeepButton.Enabled=$true;$script:SafetyFuseUndoButton.Enabled=$true;$script:SafetyFusePanel.Visible=$true;$script:SafetyFuseTimer.Start()
      } else {
        if(Test-Path -LiteralPath $script:SafetyFuseFile) { Remove-Item -LiteralPath $script:SafetyFuseFile -Force -ErrorAction SilentlyContinue }
        $script:SafetyFuseSnapshot=$null
      }
    }
  }
  $restartKeys=@('WindowedGameOptimizations','DeliveryOptimization','GameCapture','GameMode','SystemAIModels','VisualEffects','Widgets','PowerPlan','DarkTheme','FileExtensions','HiddenFiles','CenterTaskbar','LongPaths','DisableLockScreen','LogonAcrylic','VerboseLogon','S3Sleep','StartRecommendations','TaskbarSearch','TaskView','MPO')
  $restartRequired=[bool](@($appliedKeys | Where-Object {$_ -in $restartKeys}).Count -gt 0)
  if($failures.Count -eq 0) {
    Set-Status 'Selected tweaks applied.'
    $names=@($script:Items | Where-Object {$appliedKeys -contains $_.Key} | ForEach-Object {$_.Name})
    Add-ChangeHistory 'Apply selected tweaks' 'Completed' $restartRequired ($names -join '; ')
    Show-Notice 'The selected tweaks were applied. Some visual changes may need sign-out or restart to fully appear.'
  } else {
    $failureLines=@($failures | ForEach-Object {('{0}: {1}' -f $_.Name,$_.Message)})
    $failureDetails=$failureLines -join [Environment]::NewLine
    $rollbackDetails=@($rollbackFailures | ForEach-Object {('{0}: {1}' -f $_.Key,$_.Message)}) -join '; '
    if($rollbackDetails) { $failureDetails+=([Environment]::NewLine+'Rollback needs attention: '+$rollbackDetails) }
    if($appliedKeys.Count) {
      $status=('Applied {0} tweak(s); {1} could not be applied.' -f $appliedKeys.Count,$failures.Count)
      Set-Status $status
      $successNames=@($script:Items | Where-Object {$appliedKeys -contains $_.Key} | ForEach-Object {$_.Name})
      Add-ChangeHistory 'Apply selected tweaks' 'Partial' $restartRequired (($successNames -join '; ')+' | Skipped/failed: '+$failureDetails)
      Show-Notice ($status+[Environment]::NewLine+[Environment]::NewLine+$failureDetails) 'Some tweaks were skipped' 'Warning'
    } else {
      Set-Status 'No selected tweaks were applied. Review the options that were blocked.'
      Add-ChangeHistory 'Apply selected tweaks' 'Failed' $false $failureDetails
      Show-Notice ('No selected tweaks were applied.'+[Environment]::NewLine+[Environment]::NewLine+$failureDetails) 'Tweak error' 'Error'
    }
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
  $attemptSnapshot=$null
  try {
    Save-Backup
    $attemptSnapshot=Get-RegistrySnapshot -Keys @('MPO')
    $uncaptured=@($attemptSnapshot.Registry | Where-Object {(Test-ObjectHasProperty $_ 'Captured') -and -not $_.Captured})
    if($uncaptured.Count) { throw ('Could not read the previous MPO values: '+(@($uncaptured | ForEach-Object {('{0}\{1}: {2}' -f $_.Path,$_.Name,$_.CaptureError)}) -join '; ')) }
    if($Mode -eq 'Enabled') {
      foreach($entry in @($attemptSnapshot.Registry)) {
        $current=Get-RegistryValueState ([string]$entry.Path) ([string]$entry.Name)
        if($current.Exists) { Remove-RegistryValue ([string]$entry.Path) ([string]$entry.Name) }
      }
    } elseif($Mode -eq 'Compatibility') {
      Set-RegistryValue 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' 'OverlayTestMode' 5 'DWord'
      $current=Get-RegistryValueState 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'DisableOverlays'
      if($current.Exists) { Remove-RegistryValue 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'DisableOverlays' }
    } else {
      Set-RegistryValue 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' 'OverlayTestMode' 5 'DWord'
      Set-RegistryValue 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'DisableOverlays' 1 'DWord'
    }
    Set-Status ('MPO mode set to '+$Mode+'. Restart Windows to complete the change.')
    Add-ChangeHistory ('MPO display mode: '+$Mode) 'Completed' $true 'Changed Windows display composition settings. Restart Windows to complete the change.'
    Show-Notice 'MPO mode updated. Restart Windows to complete the display change.'
  } catch {
    $failure=$_.Exception.Message
    if($attemptSnapshot) { try { Restore-RegistrySnapshot $attemptSnapshot } catch { $failure+=' Rollback also reported: '+$_.Exception.Message } }
    Add-ChangeHistory ('MPO display mode: '+$Mode) 'Failed' $false $failure
    Show-Notice $failure 'MPO setting error' 'Error'
  }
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
  if($script:SafetyFuseSnapshot){Stop-SafetyFuse 'Keep'}
  if(-not (Is-Admin)) { Relaunch-Admin '-RestoreOnStart'; return }
  try {
    $data=Get-Content -LiteralPath $script:BackupFile -Raw | ConvertFrom-Json -ErrorAction Stop
    Restore-RegistrySnapshot $data
    Remove-Item -LiteralPath $script:BackupFile -Force -ErrorAction Stop
    Set-Status 'Saved settings restored.'
    Add-ChangeHistory 'Restore saved settings' 'Completed' $true 'Restored the registry values and power plan saved by Tweak ybx.'
    Show-Notice 'The saved settings were restored.'
  } catch {
    Set-Status 'Could not restore every saved setting. The backup was kept so you can retry.'
    Add-ChangeHistory 'Restore saved settings' 'Partial' $false $_.Exception.Message
    Show-Notice ('Some saved settings could not be restored. The backup was kept so you can retry. '+$_.Exception.Message) 'Restore needs review' 'Warning'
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
function Test-StartupVendorMatch($Entry,[string]$Vendor) {
  $text=('{0} {1}' -f [string]$Entry.Name,[string]$Entry.Command)
  switch($Vendor) {
    'Adobe' { return ($text -match '(?i)Adobe|Acrobat|Creative Cloud|CCXProcess|CoreSync') }
    'Logitech' { return ($text -match '(?i)Logitech Download Assistant|LogiLDA') }
    default { return $false }
  }
}
function Select-StartupVendor([string]$Vendor) {
  if(-not $script:StartupList -or $script:StartupList.IsDisposed) { return }
  if($script:StartupSearch) { $script:StartupSearch.Text='';if($script:StartupSearchTimer){$script:StartupSearchTimer.Stop()} }
  Render-StartupList
  foreach($row in $script:StartupList.Items) { $row.Checked=$false }
  $matches=0
  foreach($row in $script:StartupList.Items) {
    if($row.Tag.Enabled -and (Test-StartupVendorMatch $row.Tag $Vendor)) { $row.Checked=$true;$matches++ }
  }
  if($matches -eq 0) { Set-Status (('No enabled {0} startup items were found in this account.' -f $Vendor));return }
  Set-Status (('{0} enabled startup item(s) selected. Review the list, then choose Disable selected if you want to stop them.' -f $matches))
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
  if($appKey -in @('mscopilot','ms365copilot')) {return}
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
  if(-not $script:CatalogGrid -or -not $script:Form.Visible -or $script:SelectedTab -ne $script:InstallPage -or -not $script:CatalogViewport){return}
  if($script:CatalogLayoutBusy -or $script:UiZoomBusy){return}
  $x=0;$y=0
  if($script:CatalogHScroll){$x=$script:CatalogHScroll.Value}
  if($script:CatalogVScroll){$y=$script:CatalogVScroll.Value}
  $viewport=New-Object System.Drawing.Rectangle($x,$y,$script:CatalogViewport.ClientSize.Width,$script:CatalogViewport.ClientSize.Height)
  foreach($tile in $script:CatalogContent.Controls) {
    if($tile.Tag -and $tile.Bounds.IntersectsWith($viewport)){Request-AppIcon $tile.Tag $tile}
  }
}
function Set-CatalogZoom([int]$Delta) {
  $newZoom=[Math]::Max(70,[Math]::Min(150,$script:CatalogZoom+$Delta))
  if($newZoom -eq $script:CatalogZoom){return}
  $script:CatalogZoom=$newZoom
  if($script:CatalogZoomLabel){$script:CatalogZoomLabel.Text=('{0}%' -f $newZoom)}
  Set-CatalogGridLayout
}
function Invoke-CatalogWheel($Sender,$EventArgs) {
  if(([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Control) -ne 0) {
    if($EventArgs.Delta -gt 0){Set-AppZoom 10}else{Set-AppZoom -10}
    return
  }
  if(-not $script:CatalogVScroll -or -not $script:CatalogHScroll){return}
  $step=[Math]::Max(30,[int][Math]::Round(54*$script:CatalogZoom*$script:AppZoom/10000.0))
  $delta=[int]($EventArgs.Delta/120)*$step
  if(([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Shift) -ne 0) {
    Set-CatalogGridScroll ($script:CatalogHScroll.Value-$delta) $script:CatalogVScroll.Value
  } else {
    Set-CatalogGridScroll $script:CatalogHScroll.Value ($script:CatalogVScroll.Value-$delta)
  }
}
function Set-CatalogGridScroll([int]$X,[int]$Y) {
  if(-not $script:CatalogHScroll -or -not $script:CatalogVScroll){return}
  $maxX=[Math]::Max(0,$script:CatalogHScroll.Maximum-$script:CatalogHScroll.LargeChange+1)
  $maxY=[Math]::Max(0,$script:CatalogVScroll.Maximum-$script:CatalogVScroll.LargeChange+1)
  $script:CatalogScrollBusy=$true
  try {
    $script:CatalogHScroll.Value=[Math]::Max(0,[Math]::Min($maxX,$X))
    $script:CatalogVScroll.Value=[Math]::Max(0,[Math]::Min($maxY,$Y))
  } finally {$script:CatalogScrollBusy=$false}
  Apply-CatalogGridScroll
  Load-VisibleCatalogIcons
  if($script:CatalogHScrollTrack){$script:CatalogHScrollTrack.Invalidate()}
}
function Apply-CatalogGridScroll {
  if(-not $script:CatalogContent -or -not $script:CatalogHScroll -or -not $script:CatalogVScroll){return}
  $location=New-Object System.Drawing.Point((-$script:CatalogHScroll.Value),(-$script:CatalogVScroll.Value))
  if($script:CatalogContent.Location -ne $location){$script:CatalogContent.Location=$location}
}
function Set-CatalogGridLayout {
  if($script:UiZoomBusy -or $script:CatalogLayoutBusy -or -not $script:CatalogGrid -or -not $script:CatalogViewport -or -not $script:CatalogContent -or -not $script:CatalogHScroll -or -not $script:CatalogVScroll){return}
  if($script:CatalogGrid.ClientSize.Width -lt 2 -or $script:CatalogGrid.ClientSize.Height -lt 2){return}
  $scrollX=$script:CatalogHScroll.Value;$scrollY=$script:CatalogVScroll.Value
  $script:CatalogLayoutBusy=$true
  $script:CatalogContent.SuspendLayout()
  try {
    $barWidth=[System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth
    $viewWidth=[Math]::Max(1,($script:CatalogGrid.ClientSize.Width-$barWidth))
    $viewHeight=[Math]::Max(1,$script:CatalogGrid.ClientSize.Height)
    $script:CatalogViewport.Bounds=New-Object System.Drawing.Rectangle(0,0,$viewWidth,$viewHeight)
    $script:CatalogVScroll.Bounds=New-Object System.Drawing.Rectangle($viewWidth,0,$barWidth,$viewHeight)
    $scale=$script:CatalogZoom*$script:AppZoom/10000.0
    $gap=[Math]::Max(5,[int][Math]::Round(8*$scale))
    $tileHeight=[Math]::Max(34,[int][Math]::Round(48*$scale))
    $desiredWidth=[Math]::Max(96,[int][Math]::Round(160*$scale))
    $contentWidth=[Math]::Max($viewWidth,($desiredWidth+2*$gap))
    $columns=[Math]::Max(1,[int][Math]::Floor(($contentWidth-$gap)/[double]($desiredWidth+$gap)))
    $tileWidth=[Math]::Max(1,[int][Math]::Floor(($contentWidth-($columns+1)*$gap)/[double]$columns))
    $rowHeight=$tileHeight+$gap
    $count=$script:CatalogContent.Controls.Count
    $rows=[Math]::Max(1,[int][Math]::Ceiling($count/[double]$columns))
    $contentHeight=[Math]::Max($viewHeight,($gap+$rows*$rowHeight))
    $script:CatalogContent.Size=New-Object System.Drawing.Size($contentWidth,$contentHeight)
    $iconSize=[Math]::Max(16,[int][Math]::Round(24*$scale))
    $fontSize=[single][Math]::Max(7,[Math]::Round(9*$scale,1))
    if(-not $script:CatalogTileFonts){$script:CatalogTileFonts=@{}}
    $fontKey=[string]$fontSize
    if(-not $script:CatalogTileFonts.ContainsKey($fontKey)) {
      $script:CatalogTileFonts[$fontKey]=New-Object System.Drawing.Font('Segoe UI',$fontSize)
    }
    $tileFont=$script:CatalogTileFonts[$fontKey]
    $index=0
    foreach($tile in $script:CatalogContent.Controls) {
      if(-not $tile.Tag){continue}
      $column=$index % $columns;$row=[int][Math]::Floor($index/[double]$columns)
      $bounds=New-Object System.Drawing.Rectangle(($gap+$column*($tileWidth+$gap)),($gap+$row*$rowHeight),$tileWidth,$tileHeight)
      if($tile.Bounds -ne $bounds){$tile.Bounds=$bounds}
      if($tile.Font -ne $tileFont){$tile.Font=$tileFont}
      if($tile.Image -and ($tile.Image.Width -ne $iconSize -or $tile.Image.Height -ne $iconSize)) {
        $oldImage=$tile.Image
        $tile.Image=New-Object System.Drawing.Bitmap($oldImage,$iconSize,$iconSize)
        $oldImage.Dispose()
      }
      $index++
    }
    $script:CatalogHScroll.Minimum=0;$script:CatalogHScroll.Maximum=[Math]::Max(0,($contentWidth-1))
    $script:CatalogHScroll.LargeChange=[Math]::Max(1,$viewWidth);$script:CatalogHScroll.SmallChange=[Math]::Max(1,$tileWidth)
    $script:CatalogVScroll.Minimum=0;$script:CatalogVScroll.Maximum=[Math]::Max(0,($contentHeight-1))
    $script:CatalogVScroll.LargeChange=[Math]::Max(1,$viewHeight);$script:CatalogVScroll.SmallChange=[Math]::Max(1,$rowHeight)
    $script:CatalogHScroll.Enabled=($contentWidth -gt $viewWidth)
    $script:CatalogVScroll.Enabled=($contentHeight -gt $viewHeight)
    if($script:CatalogHScrollTrack) {
      $script:CatalogHScrollTrack.Visible=$true;$script:CatalogHScrollTrack.Enabled=($contentWidth -gt $viewWidth)
      if($script:CatalogHScrollTrack.Enabled){$script:CatalogHScrollTrack.Cursor=[System.Windows.Forms.Cursors]::Hand}
      else{$script:CatalogHScrollTrack.Cursor=[System.Windows.Forms.Cursors]::Default}
      $script:CatalogHScrollTrack.Invalidate()
    }
    $script:CatalogVScroll.BringToFront()
  } finally {$script:CatalogContent.ResumeLayout($false);$script:CatalogLayoutBusy=$false}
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
    if($app.Key -in @('mscopilot','ms365copilot')) {
      $brand=Get-CopilotBrandImage $iconSize
      if($brand) {$tile.Image.Dispose();$tile.Image=$brand}
    }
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
function New-AppUninstallWorker {
  $uninstallerDefinition=(Get-Command Invoke-DesktopUninstaller -CommandType Function).Definition
  $workerSource="param([string]`$Json)`nfunction Invoke-DesktopUninstaller {`n$uninstallerDefinition`n}`n`$apps=ConvertFrom-Json -InputObject `$Json;`$removed=0;`$failed=0;`$restart=`$false;foreach(`$app in `$apps){try{if(`$app.Type -eq 'Store app'){Remove-AppxPackage -Package `$app.PackageFullName -ErrorAction Stop;`$removed++}else{`$process=Invoke-DesktopUninstaller `$app;if(`$process.ExitCode -eq 0 -or `$process.ExitCode -eq 3010){`$removed++;if(`$process.ExitCode -eq 3010){`$restart=`$true}}else{`$failed++}}}catch{`$failed++}};[pscustomobject]@{Removed=`$removed;Failed=`$failed;RestartRequired=`$restart}"
  return [scriptblock]::Create($workerSource)
}

function Uninstall-SelectedApps([object[]]$Apps) {
  if($PSBoundParameters.ContainsKey('Apps')) {
    $selected=@($Apps)
  } else {
    $selected=@($script:AppList.CheckedItems | ForEach-Object {$_.Tag})
  }
  if($selected.Count -eq 0) { Show-Notice 'Check one or more removable apps first.'; return }
  $protected=@($selected | Where-Object {$_.Protected -or -not $_.CanRemove})
  $removable=@($selected | Where-Object {$_.CanRemove -and -not $_.Protected})
  if($removable.Count -eq 0) { Show-Notice 'The selected items are protected Windows components or have no supported uninstaller.'; return }
  $names=@($removable | Select-Object -First 10 | ForEach-Object {$_.Name})
  $extra=''
  if($removable.Count -gt $names.Count) { $extra=(' and {0} more' -f ($removable.Count-$names.Count)) }
  $message='The selected apps will be uninstalled one by one using their registered uninstallers. Store apps are removed from the current account. This can remove app data and cannot be undone with System Restore.'+[Environment]::NewLine+[Environment]::NewLine+($names -join [Environment]::NewLine)+$extra
  if(@($removable | Where-Object {$_.Name -in @('Microsoft 365 Copilot','Microsoft.365Copilot')}).Count) {
    $message+=[Environment]::NewLine+[Environment]::NewLine+'Microsoft 365 Copilot may also provide access to Office apps. Review this app carefully before removing it.'
  }
  if($protected.Count -gt 0) { $message+=[Environment]::NewLine+[Environment]::NewLine+('{0} protected item(s), including Edge or Windows components, will be skipped.' -f $protected.Count) }
  if(-not (Confirm-Action 'Confirm app removal' $message 'App removal cannot be undone with System Restore. Reinstall the app with its publisher or package manager.')) { return }
  $before=Get-SystemSummary
  $worker=New-AppUninstallWorker
  $script:PendingAppComparison=@{Before=$before;Protected=$protected.Count}
  $json=ConvertTo-Json -InputObject @($removable) -Depth 6 -Compress
  Start-UiBackgroundTask -Name 'uninstall' -ScriptBlock $worker -Arguments @($json)
  Set-Status ('Removing {0} selected apps in the background...' -f $removable.Count)
}

function Get-CopilotBrandImage([int]$Size=32) {
  $path=Join-Path $PSScriptRoot 'assets\copilot.png'
  if(-not (Test-Path -LiteralPath $path)) {$path=Join-Path $env:TEMP 'Tweak-ybx-copilot.png'}
  if(-not (Test-Path -LiteralPath $path)) {return $null}
  try {
    $source=[Drawing.Image]::FromFile($path)
    try {return (New-Object Drawing.Bitmap($source,$Size,$Size))} finally {$source.Dispose()}
  } catch {return $null}
}
function Open-WindowsFeaturePage($ControlInfo) {
  if(-not (Confirm-Action ('Open '+$ControlInfo.Title) $ControlInfo.Description 'Opening this page makes no changes. Review any changes in Windows or the app.')) {return}
  try {
    Start-Process -FilePath $ControlInfo.Destination -ErrorAction Stop
    Set-Status ('Opened '+$ControlInfo.Title+'.')
  } catch {
    Set-Status ('Could not open '+$ControlInfo.Title+'.')
    Show-Notice $_.Exception.Message 'Could not open settings' 'Warning'
  }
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
  $logoImage=New-Object System.Windows.Forms.Panel
  $logoImage.Location=New-Object System.Drawing.Point(24,18);$logoImage.Size=New-Object System.Drawing.Size(68,68)
  $logoImage.BackColor=[System.Drawing.Color]::Transparent
  $logoStream=[System.IO.File]::OpenRead($logoPath)
  try {
    $sourceImage=[System.Drawing.Image]::FromStream($logoStream)
    try {
      $sharpLogo=New-Object System.Drawing.Bitmap(192,192,[System.Drawing.Imaging.PixelFormat]::Format32bppPArgb)
      $logoGraphics=[System.Drawing.Graphics]::FromImage($sharpLogo)
      try {
        $logoGraphics.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $logoGraphics.PixelOffsetMode=[System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $logoGraphics.DrawImage($sourceImage,0,0,192,192)
      } finally {$logoGraphics.Dispose()}
      $logoImage.Tag=$sharpLogo
    } finally {$sourceImage.Dispose()}
  } finally {$logoStream.Dispose()}
  $logoImage.Add_Paint({
    param($sender,$eventArgs)
    if($sender.Tag -is [System.Drawing.Image]) {
      $eventArgs.Graphics.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $eventArgs.Graphics.PixelOffsetMode=[System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
      $eventArgs.Graphics.DrawImage($sender.Tag,$sender.ClientRectangle)
    }
  })
  $logoImage.Add_Disposed({param($sender,$eventArgs) if($sender.Tag -is [System.Drawing.Image]){$sender.Tag.Dispose();$sender.Tag=$null}})
  $header.Controls.Add($logoImage)
}
$subtitle=New-Object System.Windows.Forms.Label
$subtitle.Text='Tune Windows your way. Review changes, control startup, and compare before and after.'
$subtitle.ForeColor=[System.Drawing.Color]::FromArgb(174,184,198);$subtitle.Location=New-Object System.Drawing.Point(107,60);$subtitle.AutoSize=$true
$header.Controls.Add($subtitle)
$script:PrivilegeBadge=New-Label $(if($isAdministrator){'Running as Administrator'}else{'Limited privileges'}) 107 84 250 22 9
if($isAdministrator){$script:PrivilegeBadge.ForeColor=[System.Drawing.Color]::FromArgb(117,207,153)}else{$script:PrivilegeBadge.ForeColor=[System.Drawing.Color]::FromArgb(255,190,105)}
$header.Controls.Add($script:PrivilegeBadge)
$tabs=New-Object System.Windows.Forms.Panel
$tabs.Location=New-Object System.Drawing.Point(18,130);$tabs.Size=New-Object System.Drawing.Size(1128,602);$tabs.Anchor='Top,Bottom,Left,Right'
$tabs.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:TabPages=New-Object System.Collections.ArrayList
$script:TabButtons=New-Object System.Collections.ArrayList
$script:SelectedTab=$null
$script:TabHeaderPanel=New-Object System.Windows.Forms.Panel
$script:TabHeaderPanel.Location=New-Object System.Drawing.Point(0,0);$script:TabHeaderPanel.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:TabContentPanel=New-Object System.Windows.Forms.Panel
$script:TabContentPanel.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
[void]$tabs.Controls.Add($script:TabContentPanel);[void]$tabs.Controls.Add($script:TabHeaderPanel)
$script:TabFont=New-Object System.Drawing.Font('Segoe UI',8.5)
$script:TabSelectedFont=New-Object System.Drawing.Font('Segoe UI Semibold',8.5,[System.Drawing.FontStyle]::Bold)
$script:BaseTabFont=$script:TabFont;$script:BaseTabSelectedFont=$script:TabSelectedFont
function Set-TabHeaderLayout {
  if(-not $tabs -or $tabs.ClientSize.Width -lt 100 -or -not $script:TabHeaderPanel){return}
  $scale=1.0;if($script:AppZoom){$scale=$script:AppZoom/100.0}
  $count=[Math]::Max(1,$script:TabPages.Count)
  $usable=[Math]::Max(100,$tabs.ClientSize.Width)
  $minimum=[int][Math]::Round(112*$scale)
  $maximumPerRow=[Math]::Max(1,[int][Math]::Floor($usable/[double]$minimum))
  $rowCount=[Math]::Max(1,[int][Math]::Ceiling($count/[double]$maximumPerRow))
  $perRow=[Math]::Max(1,[int][Math]::Ceiling($count/[double]$rowCount))
  $width=[Math]::Max(50,[int][Math]::Floor($usable/[double]$perRow))
  $height=[Math]::Max(27,[int][Math]::Round(34*$scale))
  $headerHeight=$rowCount*$height
  $script:TabHeaderPanel.Location=New-Object System.Drawing.Point(0,0)
  $script:TabHeaderPanel.Size=New-Object System.Drawing.Size($usable,$headerHeight)
  $script:TabContentPanel.Location=New-Object System.Drawing.Point(0,$headerHeight)
  $script:TabContentPanel.Size=New-Object System.Drawing.Size($usable,[Math]::Max(0,($tabs.ClientSize.Height-$headerHeight)))
  for($i=0;$i -lt $script:TabButtons.Count;$i++) {
    $row=[int][Math]::Floor($i/[double]$perRow);$column=$i%$perRow
    $left=$column*$width;$buttonWidth=$width
    if($column -eq ($perRow-1)){$buttonWidth=[Math]::Max(50,($usable-$left))}
    $button=$script:TabButtons[$i]
    $button.Location=New-Object System.Drawing.Point($left,($row*$height))
    $button.Size=New-Object System.Drawing.Size($buttonWidth,($height-3))
    if($button.Tag -eq $script:SelectedTab){$button.Font=$script:TabSelectedFont;$button.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)}
    else{$button.Font=$script:TabFont;$button.BackColor=[System.Drawing.Color]::FromArgb(45,57,74)}
    $button.Image=Get-UiGlyphImage ([string]$button.Tag.Text) ([Math]::Max(14,[int][Math]::Round(18*$scale)))
  }
  foreach($page in $script:TabPages) {
    $page.Location=New-Object System.Drawing.Point(0,0)
    $page.Size=New-Object System.Drawing.Size($usable,[Math]::Max(0,($tabs.ClientSize.Height-$headerHeight)))
  }
}
$tabs.Add_SizeChanged({Set-TabHeaderLayout})
$script:Form.Controls.Add($tabs)
function Select-Tab($Page) {
  if(-not $Page){return}
  $script:SelectedTab=$Page
  foreach($candidate in $script:TabPages){$candidate.Visible=($candidate -eq $Page)}
  for($i=0;$i -lt $script:TabButtons.Count;$i++) {
    $button=$script:TabButtons[$i];$selected=($button.Tag -eq $Page)
    if($selected){$button.BackColor=[System.Drawing.Color]::FromArgb(37,99,170);$button.Font=$script:TabSelectedFont}
    else{$button.BackColor=[System.Drawing.Color]::FromArgb(45,57,74);$button.Font=$script:TabFont}
  }
  $Page.BringToFront()
  Register-DarkScrollbarHosts $Page
  Sync-DarkScrollbars
  if($Page -eq $script:InstallPage){Update-InstallPageLayout;Load-VisibleCatalogIcons}
  if($Page -eq $script:SystemPage){Update-SystemPageLayout}
}
function New-Tab([string]$Name) {
  $page=New-Object System.Windows.Forms.Panel
  $page.Text=$Name;$page.BackColor=[System.Drawing.Color]::FromArgb(22,26,34);$page.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242);$page.BorderStyle=[System.Windows.Forms.BorderStyle]::None;$page.Visible=$false
  [void]$script:TabPages.Add($page);[void]$script:TabContentPanel.Controls.Add($page)
  $button=New-Object System.Windows.Forms.Button
  $button.Text=$Name;$button.Tag=$page;$button.FlatStyle=[System.Windows.Forms.FlatStyle]::Flat;$button.FlatAppearance.BorderSize=1;$button.FlatAppearance.BorderColor=[System.Drawing.Color]::FromArgb(22,26,34)
  $button.FlatAppearance.MouseOverBackColor=[System.Drawing.Color]::FromArgb(55,70,90);$button.FlatAppearance.MouseDownBackColor=[System.Drawing.Color]::FromArgb(46,119,196)
  $button.BackColor=[System.Drawing.Color]::FromArgb(45,57,74);$button.ForeColor=[System.Drawing.Color]::FromArgb(240,244,250);$button.UseVisualStyleBackColor=$false
  $button.Font=$script:TabFont;$button.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft;$button.ImageAlign=[System.Drawing.ContentAlignment]::MiddleLeft
  $button.TextImageRelation=[System.Windows.Forms.TextImageRelation]::ImageBeforeText;$button.Padding=New-Object System.Windows.Forms.Padding(7,0,3,0)
  $button.Image=Get-UiGlyphImage $Name 18
  $button.Add_Click({param($sender,$eventArgs) Select-Tab $sender.Tag})
  [void]$script:TabButtons.Add($button);[void]$script:TabHeaderPanel.Controls.Add($button)
  if($Name -eq 'Install'){$script:InstallPage=$page}
  if($Name -eq 'System'){$script:SystemPage=$page}
  Set-TabHeaderLayout
  if(-not $script:SelectedTab){Select-Tab $page}
  return $page
}
function Save-AppZoomMetrics($Parent) {
  foreach($control in $Parent.Controls) {
    if($control -eq $script:CatalogGrid -or $control -eq $script:CatalogHScroll -or $control -eq $script:CatalogVScroll -or $control -eq $script:CatalogHScrollTrack){continue}
    $columns=@();if($control -is [System.Windows.Forms.ListView]){foreach($column in $control.Columns){$columns+=@([int]$column.Width)}}
    [void]$script:AppZoomMetrics.Add(@{Control=$control;Bounds=$control.Bounds;Font=$control.Font;Padding=$control.Padding;Margin=$control.Margin;Columns=$columns})
    if($control -ne $script:CatalogGrid){Save-AppZoomMetrics $control}
  }
}
function Set-AppZoom([int]$Delta) {
  $newZoom=[Math]::Max(70,[Math]::Min(130,$script:AppZoom+$Delta))
  if($newZoom -eq $script:AppZoom -or $script:UiZoomBusy){return}
  $factor=$newZoom/100.0;$script:AppZoom=$newZoom;$script:UiZoomBusy=$true
  foreach($page in $script:TabPages){$page.SuspendLayout()}
  $tabs.SuspendLayout()
  try {
    foreach($metric in $script:AppZoomMetrics) {
      $control=$metric.Control;if($control.IsDisposed){continue}
      if($control.Dock -eq [System.Windows.Forms.DockStyle]::None) {
        $b=$metric.Bounds
        $control.Bounds=New-Object System.Drawing.Rectangle([int][Math]::Round($b.X*$factor),[int][Math]::Round($b.Y*$factor),[Math]::Max(16,[int][Math]::Round($b.Width*$factor)),[Math]::Max(16,[int][Math]::Round($b.Height*$factor)))
      }
      $baseFont=$metric.Font
      if($baseFont -and $control.Font.Size -ne [single]($baseFont.Size*$factor)) {
        $control.Font=New-Object System.Drawing.Font($baseFont.FontFamily,[single]($baseFont.Size*$factor),$baseFont.Style,$baseFont.Unit)
      }
      if($control -is [System.Windows.Forms.ListView] -and $metric.Columns.Count -eq $control.Columns.Count) {
        for($i=0;$i -lt $control.Columns.Count;$i++) {
          $control.Columns[$i].Width=[Math]::Max(24,[int][Math]::Round($metric.Columns[$i]*$factor))
        }
      }
    }
    if($script:BaseTabFont){$script:TabFont=New-Object System.Drawing.Font($script:BaseTabFont.FontFamily,[single]($script:BaseTabFont.Size*$factor),$script:BaseTabFont.Style,$script:BaseTabFont.Unit)}
    if($script:BaseTabSelectedFont){$script:TabSelectedFont=New-Object System.Drawing.Font($script:BaseTabSelectedFont.FontFamily,[single]($script:BaseTabSelectedFont.Size*$factor),$script:BaseTabSelectedFont.Style,$script:BaseTabSelectedFont.Unit)}
  } finally {
    foreach($page in $script:TabPages){$page.ResumeLayout($false)}
    $tabs.ResumeLayout($true)
    $script:UiZoomBusy=$false
  }
  if($tabs){Set-TabHeaderLayout;$tabs.Invalidate()}
  if($script:UIZoomLabel){$script:UIZoomLabel.Text=('{0}%' -f $newZoom)}
  if($script:DashboardCards){Update-OverviewLayout}
  if($script:PerformanceCpuCard){Update-PerformanceLayout}
  if($script:SystemGroups){Update-SystemPageLayout}
  if($script:CatalogGrid){Update-InstallPageLayout}
}
$script:UIZoomOut=New-Button '-' 0 0 32;$script:UIZoomOut.Size=New-Object System.Drawing.Size(32,28);$script:UIZoomOut.Anchor='Top,Right'
$script:UIZoomLabel=New-Label '100%' 0 0 44 28 9;$script:UIZoomLabel.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter;$script:UIZoomLabel.Anchor='Top,Right'
$script:UIZoomIn=New-Button '+' 0 0 32;$script:UIZoomIn.Size=New-Object System.Drawing.Size(32,28);$script:UIZoomIn.Anchor='Top,Right'
$script:AppVersionLabel=New-Label ('v'+$script:AppVersion) 0 0 56 28 8;$script:AppVersionLabel.ForeColor=[System.Drawing.Color]::FromArgb(174,184,198);$script:AppVersionLabel.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter;$script:AppVersionLabel.Anchor='Top,Right'
$script:ReleaseNotesButton=New-Button 'What''s new' 0 0 92;$script:ReleaseNotesButton.Size=New-Object System.Drawing.Size(92,28);$script:ReleaseNotesButton.Anchor='Top,Right'
$header.Controls.AddRange([System.Windows.Forms.Control[]]@($script:AppVersionLabel,$script:ReleaseNotesButton,$script:UIZoomOut,$script:UIZoomLabel,$script:UIZoomIn))
function Set-AppZoomControlLayout {
  $x=$header.ClientSize.Width-118
  $script:AppVersionLabel.Location=New-Object System.Drawing.Point([Math]::Max(12,($header.ClientSize.Width-282)),18)
  $script:ReleaseNotesButton.Location=New-Object System.Drawing.Point([Math]::Max(72,($header.ClientSize.Width-216)),18)
  $script:UIZoomOut.Location=New-Object System.Drawing.Point($x,18);$script:UIZoomLabel.Location=New-Object System.Drawing.Point(($x+36),18);$script:UIZoomIn.Location=New-Object System.Drawing.Point(($x+84),18)
}
$header.Add_SizeChanged({Set-AppZoomControlLayout})
Set-AppZoomControlLayout
$script:UIZoomOut.Add_Click({Set-AppZoom -10})
$script:UIZoomIn.Add_Click({Set-AppZoom 10})
$script:ReleaseNotesButton.Add_Click({Show-ReleaseNotes})
$overviewTab=New-Tab 'Overview'
$script:DashboardHeading=New-Label 'Your Windows dashboard' 24 20 800 34 16
$script:DashboardHeading.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251)
$script:DashboardHeading.Font=New-Object System.Drawing.Font('Segoe UI Semibold',16,[System.Drawing.FontStyle]::Bold)
$overviewTab.Controls.Add($script:DashboardHeading)
$script:DashboardDescription=New-Label 'Review basic device information before applying changes.' 24 55 900 32 10
$script:DashboardDescription.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$overviewTab.Controls.Add($script:DashboardDescription)
$script:DashboardLabels=@{}
$script:DashboardCards=New-Object System.Collections.ArrayList
function New-InfoCard([string]$Caption,[string]$Key,[int]$X,[int]$Y,[int]$Width=320) {
  $panel=New-Object System.Windows.Forms.Panel
  $panel.Location=New-Object System.Drawing.Point($X,$Y);$panel.Size=New-Object System.Drawing.Size($Width,112)
  $panel.BackColor=[System.Drawing.Color]::FromArgb(31,39,52)
  $panel.Add_Paint({
    param($sender,$eventArgs)
    $border=New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(51,67,88),1)
    try {$eventArgs.Graphics.DrawRectangle($border,0,0,($sender.ClientSize.Width-1),($sender.ClientSize.Height-1))}
    finally {$border.Dispose()}
  })
  $picture=New-Object System.Windows.Forms.PictureBox
  $picture.Location=New-Object System.Drawing.Point(15,14);$picture.Size=New-Object System.Drawing.Size(36,36)
  $picture.SizeMode=[System.Windows.Forms.PictureBoxSizeMode]::Zoom;$picture.BackColor=$panel.BackColor
  $glyphKey=$Key;if($Key -eq 'Apps'){$glyphKey='AppsCount'};if($Key -eq 'Startup'){$glyphKey='Startup'}
  $picture.Image=Get-UiGlyphImage $glyphKey 36
  $cap=New-Label $Caption 62 18 ($Width-76) 25 10
  $cap.ForeColor=[System.Drawing.Color]::FromArgb(158,180,207)
  $value=New-Label 'Loading...' 16 58 ($Width-32) 46 13
  $value.Font=New-Object System.Drawing.Font('Segoe UI Semibold',13,[System.Drawing.FontStyle]::Bold)
  $value.ForeColor=[System.Drawing.Color]::White
  $panel.Controls.AddRange([System.Windows.Forms.Control[]]@($picture,$cap,$value))
  $script:DashboardLabels[$Key]=$value
  [void]$script:DashboardCards.Add(@{Panel=$panel;Picture=$picture;Caption=$cap;Value=$value;Glyph=$glyphKey})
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
$script:DashboardFootnote=New-Label -Text 'The dashboard reads local Windows information only. It does not send a report. Thanks for using Tweak ybx.' -X 24 -Y 530 -Width 1000 -Height 40 -Size 9
$script:DashboardFootnote.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$overviewTab.Controls.Add($script:DashboardFootnote)
function Update-OverviewLayout {
  if($script:UiZoomBusy -or $script:OverviewLayoutBusy -or -not $overviewTab -or -not $script:DashboardCards.Count){return}
  $scale=1.0;if($script:AppZoom){$scale=$script:AppZoom/100.0}
  $margin=[int](24*$scale);$gap=[int](12*$scale);$cardHeight=[int](112*$scale)
  $available=$overviewTab.ClientSize.Width-2*$margin-18
  if($available -lt 180){return}
  $columns=[Math]::Max(1,[Math]::Min(4,[int][Math]::Floor(($available+$gap)/(245*$scale+$gap))))
  $rows=[int][Math]::Ceiling($script:DashboardCards.Count/[double]$columns)
  $index=0
  $script:OverviewLayoutBusy=$true
  $overviewTab.SuspendLayout()
  try {
    for($row=0;$row -lt $rows;$row++) {
      $inRow=[int][Math]::Floor($script:DashboardCards.Count/[double]$rows)
      if($row -lt ($script:DashboardCards.Count % $rows)){$inRow++}
      $width=[int][Math]::Floor(($available-($inRow-1)*$gap)/[double]$inRow)
      for($col=0;$col -lt $inRow;$col++) {
        $card=$script:DashboardCards[$index];$index++
        $x=$margin+$col*($width+$gap);$y=[int](99*$scale)+$row*($cardHeight+$gap)
        $card.Panel.Bounds=New-Object System.Drawing.Rectangle($x,$y,$width,$cardHeight)
        $glyphSize=[Math]::Max(18,[int](36*$scale))
        $card.Picture.Image=Get-UiGlyphImage $card.Glyph $glyphSize
        $card.Picture.Bounds=New-Object System.Drawing.Rectangle([int](15*$scale),[int](14*$scale),$glyphSize,$glyphSize)
        $card.Caption.Bounds=New-Object System.Drawing.Rectangle([int](62*$scale),[int](17*$scale),[Math]::Max(20,($width-[int](76*$scale))),[int](28*$scale))
        $card.Value.Bounds=New-Object System.Drawing.Rectangle([int](16*$scale),[int](57*$scale),[Math]::Max(20,($width-[int](32*$scale))),[int](48*$scale))
      }
    }
    $bottom=[int](99*$scale)+$rows*($cardHeight+$gap)
    $refreshDashboard.Location=New-Object System.Drawing.Point($margin,($bottom+[int](4*$scale)))
    $script:DashboardFootnote.Location=New-Object System.Drawing.Point($margin,($bottom+[int](48*$scale)))
    $script:DashboardFootnote.Width=[Math]::Max(100,$available)
  } finally {$overviewTab.ResumeLayout($false);$script:OverviewLayoutBusy=$false}
}
$overviewTab.Add_SizeChanged({Update-OverviewLayout})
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

$gameGovernorTab=New-Tab 'Game Governor'
$script:GameGovernorTitle=New-Label 'YBX Game Governor' 22 15 760 34 18
$script:GameGovernorTitle.Font=New-Object System.Drawing.Font('Segoe UI Semibold',18,[System.Drawing.FontStyle]::Bold)
$script:GameGovernorTitle.ForeColor=[System.Drawing.Color]::FromArgb(108,178,255)
$script:GameGovernorIntro=New-Label 'Build a reversible profile for one game. Apply custom resource rules only to the apps you select.' 22 50 1050 32 10
$script:GameGovernorIntro.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$gameGovernorTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:GameGovernorTitle,$script:GameGovernorIntro))
$script:GameGovernorStatusCard=New-Object System.Windows.Forms.Panel
$script:GameGovernorStatusCard.BackColor=[System.Drawing.Color]::FromArgb(31,39,52);$script:GameGovernorStatusCard.Height=56
$script:GameGovernorStatusCard.Add_Paint({param($sender,$eventArgs)$pen=New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(51,67,88),1);try{$eventArgs.Graphics.DrawRectangle($pen,0,0,($sender.ClientSize.Width-1),($sender.ClientSize.Height-1))}finally{$pen.Dispose()}})
$script:GameGovernorStatusLabel=New-Label 'No managed game session is active.' 14 8 800 40 10
$script:GameGovernorStatusLabel.ForeColor=[System.Drawing.Color]::FromArgb(175,205,236)
$script:GameGovernorStatusCard.Controls.Add($script:GameGovernorStatusLabel);$gameGovernorTab.Controls.Add($script:GameGovernorStatusCard)
$script:GameGovernorGameGroup=New-Object System.Windows.Forms.GroupBox
$script:GameGovernorGameGroup.Text='1. Choose the game executable';$script:GameGovernorGameGroup.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251);$script:GameGovernorGameGroup.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:GameGovernorPathBox=New-Object System.Windows.Forms.TextBox;$script:GameGovernorPathBox.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$script:GameGovernorPathBox.ForeColor=[System.Drawing.Color]::White
$script:GameGovernorBrowseButton=New-Button 'Browse for game...' 0 0 160
$script:GameGovernorGameHint=New-Label 'Choose the actual game .exe when possible; a launcher may close before the game does.' 0 0 850 24 9
$script:GameGovernorGameHint.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:GameGovernorGameGroup.Controls.AddRange([System.Windows.Forms.Control[]]@($script:GameGovernorPathBox,$script:GameGovernorBrowseButton,$script:GameGovernorGameHint))
$script:GameGovernorOptionsGroup=New-Object System.Windows.Forms.GroupBox
$script:GameGovernorOptionsGroup.Text='2. Session settings';$script:GameGovernorOptionsGroup.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251);$script:GameGovernorOptionsGroup.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:GameGovernorGpuLabel=New-Label 'Graphics preference' 12 25 150 24 9
$script:GameGovernorGpuCombo=New-Object System.Windows.Forms.ComboBox;$script:GameGovernorGpuCombo.DropDownStyle='DropDownList';$script:GameGovernorGpuCombo.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$script:GameGovernorGpuCombo.ForeColor=[System.Drawing.Color]::White
[void]$script:GameGovernorGpuCombo.Items.AddRange([object[]]@('Keep current','Windows decides','Power saving','High performance'));$script:GameGovernorGpuCombo.SelectedIndex=0
$script:GameGovernorPowerLabel=New-Label 'Temporary power plan' 12 59 150 24 9
$script:GameGovernorPowerCombo=New-Object System.Windows.Forms.ComboBox;$script:GameGovernorPowerCombo.DropDownStyle='DropDownList';$script:GameGovernorPowerCombo.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$script:GameGovernorPowerCombo.ForeColor=[System.Drawing.Color]::White
[void]$script:GameGovernorPowerCombo.Items.Add('Keep current')
$script:GameGovernorPowerPlans=@(Get-GamePowerPlans)
foreach($plan in $script:GameGovernorPowerPlans){[void]$script:GameGovernorPowerCombo.Items.Add(('{0}  ({1})' -f $plan.Name,$plan.Guid))}
$script:GameGovernorPowerCombo.SelectedIndex=0
$script:GameGovernorAcOnlyCheck=New-Object System.Windows.Forms.CheckBox;$script:GameGovernorAcOnlyCheck.Text='Use plan only while plugged in';$script:GameGovernorAcOnlyCheck.AutoSize=$true;$script:GameGovernorAcOnlyCheck.ForeColor=[System.Drawing.Color]::FromArgb(210,220,234);$script:GameGovernorAcOnlyCheck.BackColor=$script:GameGovernorOptionsGroup.BackColor
$script:GameGovernorRaisePriorityCheck=New-Object System.Windows.Forms.CheckBox;$script:GameGovernorRaisePriorityCheck.Text='Optional: raise game priority one step';$script:GameGovernorRaisePriorityCheck.AutoSize=$true;$script:GameGovernorRaisePriorityCheck.Checked=$false;$script:GameGovernorRaisePriorityCheck.ForeColor=[System.Drawing.Color]::FromArgb(210,220,234);$script:GameGovernorRaisePriorityCheck.BackColor=$script:GameGovernorOptionsGroup.BackColor
$script:GameGovernorLowerPriorityCheck=New-Object System.Windows.Forms.CheckBox;$script:GameGovernorLowerPriorityCheck.Text='Lower selected app priority';$script:GameGovernorLowerPriorityCheck.AutoSize=$true;$script:GameGovernorLowerPriorityCheck.ForeColor=[System.Drawing.Color]::FromArgb(210,220,234);$script:GameGovernorLowerPriorityCheck.BackColor=$script:GameGovernorOptionsGroup.BackColor
$script:GameGovernorEcoCheck=New-Object System.Windows.Forms.CheckBox;$script:GameGovernorEcoCheck.Text='Enable efficiency mode (EcoQoS)';$script:GameGovernorEcoCheck.AutoSize=$true;$script:GameGovernorEcoCheck.ForeColor=[System.Drawing.Color]::FromArgb(210,220,234);$script:GameGovernorEcoCheck.BackColor=$script:GameGovernorOptionsGroup.BackColor
$script:GameGovernorMemoryCheck=New-Object System.Windows.Forms.CheckBox;$script:GameGovernorMemoryCheck.Text='Lower selected app memory priority';$script:GameGovernorMemoryCheck.AutoSize=$true;$script:GameGovernorMemoryCheck.ForeColor=[System.Drawing.Color]::FromArgb(210,220,234);$script:GameGovernorMemoryCheck.BackColor=$script:GameGovernorOptionsGroup.BackColor
$script:GameGovernorAdaptiveCheck=New-Object System.Windows.Forms.CheckBox;$script:GameGovernorAdaptiveCheck.Text='Wait for CPU >70% or RAM >85%';$script:GameGovernorAdaptiveCheck.AutoSize=$true;$script:GameGovernorAdaptiveCheck.Checked=$true;$script:GameGovernorAdaptiveCheck.ForeColor=[System.Drawing.Color]::FromArgb(210,220,234);$script:GameGovernorAdaptiveCheck.BackColor=$script:GameGovernorOptionsGroup.BackColor
$script:GameGovernorCpuLabel=New-Label 'Optional CPU cap per app' 12 129 220 24 9
$script:GameGovernorCpuCombo=New-Object System.Windows.Forms.ComboBox;$script:GameGovernorCpuCombo.DropDownStyle='DropDownList';$script:GameGovernorCpuCombo.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$script:GameGovernorCpuCombo.ForeColor=[System.Drawing.Color]::White
[void]$script:GameGovernorCpuCombo.Items.AddRange([object[]]@('No cap','80%','60%','40%'));$script:GameGovernorCpuCombo.SelectedIndex=0
$script:GameGovernorOptionsHint=New-Label 'Rules turn on after 3 high readings and restore after 4 low readings. A CPU cap can slow an app.' 330 129 700 30 8
$script:GameGovernorOptionsHint.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:GameGovernorOptionsGroup.Controls.AddRange([System.Windows.Forms.Control[]]@($script:GameGovernorGpuLabel,$script:GameGovernorGpuCombo,$script:GameGovernorPowerLabel,$script:GameGovernorPowerCombo,$script:GameGovernorAcOnlyCheck,$script:GameGovernorRaisePriorityCheck,$script:GameGovernorLowerPriorityCheck,$script:GameGovernorEcoCheck,$script:GameGovernorMemoryCheck,$script:GameGovernorAdaptiveCheck,$script:GameGovernorCpuLabel,$script:GameGovernorCpuCombo,$script:GameGovernorOptionsHint))
$script:GameGovernorBackgroundGroup=New-Object System.Windows.Forms.GroupBox
$script:GameGovernorBackgroundGroup.Text='3. Choose background apps to manage';$script:GameGovernorBackgroundGroup.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251);$script:GameGovernorBackgroundGroup.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:GameGovernorRefreshButton=New-Button 'Refresh app list' 0 0 145
$script:GameGovernorBackgroundList=New-Object System.Windows.Forms.ListView
$script:GameGovernorBackgroundList.View='Details';$script:GameGovernorBackgroundList.CheckBoxes=$true;$script:GameGovernorBackgroundList.FullRowSelect=$true;$script:GameGovernorBackgroundList.GridLines=$true
$script:GameGovernorBackgroundList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:GameGovernorBackgroundList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:GameGovernorBackgroundList.Columns.Add('Running app',330);[void]$script:GameGovernorBackgroundList.Columns.Add('PID',80);[void]$script:GameGovernorBackgroundList.Columns.Add('Location',500)
$script:GameGovernorBackgroundHint=New-Label 'Click Refresh to list eligible apps. Only checked user apps are changed; no apps are force-closed.' 0 0 850 22 9
$script:GameGovernorBackgroundHint.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:GameGovernorBackgroundGroup.Controls.AddRange([System.Windows.Forms.Control[]]@($script:GameGovernorRefreshButton,$script:GameGovernorBackgroundList,$script:GameGovernorBackgroundHint))
$script:GameGovernorSaveButton=New-Button 'Save game profile' 0 0 170
$script:GameGovernorStartButton=New-Button 'Launch with profile' 0 0 190;$script:GameGovernorStartButton.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)
$script:GameGovernorRestoreButton=New-Button 'Restore session now' 0 0 180;$script:GameGovernorRestoreButton.Enabled=$false
$script:GameDiagnosticGroup=New-Object System.Windows.Forms.GroupBox;$script:GameDiagnosticGroup.Text='Crash Detective · recent game sessions';$script:GameDiagnosticGroup.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251);$script:GameDiagnosticGroup.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:GameDiagnosticHint=New-Label 'Local reports compare game exit status with nearby Windows crash, driver, and memory events.' 0 0 900 22 9;$script:GameDiagnosticHint.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:GameDiagnosticList=New-Object System.Windows.Forms.ListView;$script:GameDiagnosticList.View='Details';$script:GameDiagnosticList.FullRowSelect=$true;$script:GameDiagnosticList.GridLines=$true;$script:GameDiagnosticList.HideSelection=$false;$script:GameDiagnosticList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:GameDiagnosticList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:GameDiagnosticList.Columns.Add('Ended',130);[void]$script:GameDiagnosticList.Columns.Add('Game',160);[void]$script:GameDiagnosticList.Columns.Add('Result',270);[void]$script:GameDiagnosticList.Columns.Add('Peak CPU',90);[void]$script:GameDiagnosticList.Columns.Add('Peak RAM',90)
$script:GameDiagnosticRefreshButton=New-Button 'Refresh reports' 0 0 140
$script:GameDiagnosticDetailsButton=New-Button 'View report details' 0 0 155;$script:GameDiagnosticDetailsButton.Enabled=$false
$script:GameDiagnosticExportButton=New-Button 'Export selected' 0 0 140;$script:GameDiagnosticExportButton.Enabled=$false
$script:GameDiagnosticGroup.Controls.AddRange([System.Windows.Forms.Control[]]@($script:GameDiagnosticHint,$script:GameDiagnosticList,$script:GameDiagnosticRefreshButton,$script:GameDiagnosticDetailsButton,$script:GameDiagnosticExportButton))
$gameGovernorTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:GameGovernorGameGroup,$script:GameGovernorOptionsGroup,$script:GameGovernorBackgroundGroup,$script:GameGovernorSaveButton,$script:GameGovernorStartButton,$script:GameGovernorRestoreButton,$script:GameDiagnosticGroup))
$script:GameGovernorMonitorStarted=$false;$script:GameGovernorMonitorProcessId=0;$script:ActiveGameGovernorSession=$null;$script:ActiveGameProcess=$null;$script:GameGovernorHighSamples=0;$script:GameGovernorLowSamples=0;$script:GameDiagnosticRefreshPending=$false;$script:GameDiagnosticRefreshSessionId='';$script:GameDiagnosticRefreshStartedAt=[datetime]::MinValue
function Refresh-GameDiagnosticList {
  if(-not $script:GameDiagnosticList -or $script:GameDiagnosticList.IsDisposed){return}
  $script:GameDiagnosticList.BeginUpdate();$script:GameDiagnosticList.Items.Clear()
  foreach($report in @(Get-GameDiagnosticReports | Sort-Object {[datetime]$_.EndedAt} -Descending)) {
    $ended='';try{$ended=([datetime]$report.EndedAt).ToString('yyyy-MM-dd HH:mm')}catch{$ended='Unknown time'}
    $row=New-Object System.Windows.Forms.ListViewItem($ended);[void]$row.SubItems.Add([string]$report.GameName);[void]$row.SubItems.Add([string]$report.Summary)
    [void]$row.SubItems.Add($(if($null -eq $report.PeakSystemCpuPercent){'—'}else{'{0:N0}%' -f [double]$report.PeakSystemCpuPercent}))
    [void]$row.SubItems.Add($(if($null -eq $report.PeakMemoryLoadPercent){'—'}else{'{0}%' -f [int]$report.PeakMemoryLoadPercent}))
    $row.Tag=$report;[void]$script:GameDiagnosticList.Items.Add($row)
  }
  $script:GameDiagnosticList.EndUpdate();$hasReports=($script:GameDiagnosticList.Items.Count -gt 0);$script:GameDiagnosticDetailsButton.Enabled=$hasReports;$script:GameDiagnosticExportButton.Enabled=$hasReports
  if(-not $hasReports){$script:GameDiagnosticHint.Text='No game-session reports yet. Reports are created when a monitored game session ends.'}
  else{$script:GameDiagnosticHint.Text=('Saved locally: {0} recent session report(s). Open a row for the observed clues.' -f $script:GameDiagnosticList.Items.Count)}
}
function Show-SelectedGameDiagnostic {
  if(-not $script:GameDiagnosticList.SelectedItems.Count){return}
  $report=$script:GameDiagnosticList.SelectedItems[0].Tag;$details=@([string]$report.Summary)+@($report.Findings | ForEach-Object { [string]$_ })
  Show-Notice (($details -join [Environment]::NewLine)+[Environment]::NewLine+[Environment]::NewLine+'These clues do not prove the cause. CPU and RAM peaks are system-wide readings.') 'Crash Detective report' 'Info'
}
function Export-SelectedGameDiagnostic {
  if(-not $script:GameDiagnosticList.SelectedItems.Count){return}
  $dialog=New-Object System.Windows.Forms.SaveFileDialog;$dialog.Filter='JSON report (*.json)|*.json';$dialog.FileName=('Tweak-ybx-game-report-{0}.json' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
  try{if($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK){ConvertTo-Json -InputObject $script:GameDiagnosticList.SelectedItems[0].Tag -Depth 8 | Set-Content -LiteralPath $dialog.FileName -Encoding UTF8;Set-Status 'Crash Detective report exported.'}}catch{Show-Notice ('The report could not be exported. '+$_.Exception.Message) 'Export failed' 'Error'}finally{$dialog.Dispose()}
}
Refresh-GameDiagnosticList
function Refresh-GameGovernorProcessList {
  $selected=@{};foreach($row in $script:GameGovernorBackgroundList.Items){if($row.Checked){$selected[[string]$row.Tag.Name]=$true}}
  $script:GameGovernorBackgroundList.BeginUpdate();$script:GameGovernorBackgroundList.Items.Clear()
  $excluded=@('Idle','System','Registry','Secure System','csrss','wininit','services','lsass','smss','svchost','winlogon','fontdrvhost','dwm','audiodg','conhost','powershell','pwsh','Tweak-ybx')
  foreach($process in @(Get-Process -ErrorAction SilentlyContinue | Sort-Object ProcessName,Id)) {
    if($process.Id -eq $PID -or $excluded -contains [string]$process.ProcessName){continue}
    $path='';try{$path=[string]$process.Path}catch{}
    if(-not $path -or $path.StartsWith($env:WINDIR,[System.StringComparison]::OrdinalIgnoreCase)){continue}
    $identity=Get-GameProcessIdentity ([int]$process.Id);if(-not $identity){continue}
    $row=New-Object System.Windows.Forms.ListViewItem([string]$process.ProcessName);[void]$row.SubItems.Add([string]$process.Id);[void]$row.SubItems.Add($path);$row.Tag=$identity;$row.Checked=[bool]$selected[[string]$process.ProcessName];[void]$script:GameGovernorBackgroundList.Items.Add($row)
  }
  $script:GameGovernorBackgroundList.EndUpdate()
}
function Get-GameGovernorProfileFromControls {
  $path=[Environment]::ExpandEnvironmentVariables($script:GameGovernorPathBox.Text.Trim())
  if(Test-Path -LiteralPath $path -PathType Leaf){try{$path=(Resolve-Path -LiteralPath $path -ErrorAction Stop).ProviderPath}catch{}}
  $selectedBackgrounds=@();foreach($row in $script:GameGovernorBackgroundList.Items){if($row.Checked){$selectedBackgrounds+=@([string]$row.Tag.Name)}}
  $powerGuid='';if($script:GameGovernorPowerCombo.SelectedIndex -gt 0){$powerGuid=[string]$script:GameGovernorPowerPlans[$script:GameGovernorPowerCombo.SelectedIndex-1].Guid}
  $cpuPercent=0;switch([string]$script:GameGovernorCpuCombo.SelectedItem){'80%'{$cpuPercent=80};'60%'{$cpuPercent=60};'40%'{$cpuPercent=40}}
  return [pscustomobject]@{Path=$path;GpuChoice=[string]$script:GameGovernorGpuCombo.SelectedItem;PowerGuid=$powerGuid;PowerOnAcOnly=[bool]$script:GameGovernorAcOnlyCheck.Checked;RaiseGamePriority=[bool]$script:GameGovernorRaisePriorityCheck.Checked;LowerBackgroundPriority=[bool]$script:GameGovernorLowerPriorityCheck.Checked;EcoQoS=[bool]$script:GameGovernorEcoCheck.Checked;LowerMemoryPriority=[bool]$script:GameGovernorMemoryCheck.Checked;AdaptivePressureOnly=[bool]$script:GameGovernorAdaptiveCheck.Checked;CpuLimitPercent=$cpuPercent;BackgroundNames=@($selectedBackgrounds);UpdatedAt=(Get-Date).ToString('o')}
}
function Save-CurrentGameGovernorProfile {
  $profile=Get-GameGovernorProfileFromControls
  if(-not (Test-Path -LiteralPath $profile.Path -PathType Leaf)){Show-Notice 'Choose an existing game executable before saving this profile.' 'Game path required' 'Warning';return $false}
  try{Save-GameProfile $profile;Set-Status 'Game profile saved locally.';return $true}catch{Show-Notice ('The game profile could not be saved. '+$_.Exception.Message) 'Profile save failed' 'Error';return $false}
}
function Reset-GameGovernorControls {
  $script:GameGovernorGpuCombo.SelectedIndex=0;$script:GameGovernorPowerCombo.SelectedIndex=0;$script:GameGovernorAcOnlyCheck.Checked=$false;$script:GameGovernorRaisePriorityCheck.Checked=$false;$script:GameGovernorLowerPriorityCheck.Checked=$false;$script:GameGovernorEcoCheck.Checked=$false;$script:GameGovernorMemoryCheck.Checked=$false;$script:GameGovernorAdaptiveCheck.Checked=$true;$script:GameGovernorCpuCombo.SelectedIndex=0
}
function Load-GameGovernorProfile([string]$Path) {
  Reset-GameGovernorControls
  $profile=@(Get-GameProfiles | Where-Object {[string]::Equals([string]$_.Path,$Path,[System.StringComparison]::OrdinalIgnoreCase)} | Select-Object -First 1)
  if(-not $profile.Count){Refresh-GameGovernorProcessList;return}
  $profile=$profile[0];$gpuOptions=@('Keep current','Windows decides','Power saving','High performance');$gpuIndex=[array]::IndexOf($gpuOptions,[string]$profile.GpuChoice);if($gpuIndex -lt 0){$gpuIndex=0};$script:GameGovernorGpuCombo.SelectedIndex=$gpuIndex
  $powerIndex=0;for($index=0;$index -lt $script:GameGovernorPowerPlans.Count;$index++){if([string]::Equals([string]$script:GameGovernorPowerPlans[$index].Guid,[string]$profile.PowerGuid,[System.StringComparison]::OrdinalIgnoreCase)){$powerIndex=$index+1;break}};$script:GameGovernorPowerCombo.SelectedIndex=$powerIndex
  $script:GameGovernorAcOnlyCheck.Checked=[bool]$profile.PowerOnAcOnly;$script:GameGovernorRaisePriorityCheck.Checked=[bool]$profile.RaiseGamePriority;$script:GameGovernorLowerPriorityCheck.Checked=[bool]$profile.LowerBackgroundPriority;$script:GameGovernorEcoCheck.Checked=[bool]$profile.EcoQoS;$script:GameGovernorMemoryCheck.Checked=[bool]$profile.LowerMemoryPriority;$script:GameGovernorAdaptiveCheck.Checked=([bool]$profile.AdaptivePressureOnly)
  switch([int]$profile.CpuLimitPercent){80{$script:GameGovernorCpuCombo.SelectedIndex=1};60{$script:GameGovernorCpuCombo.SelectedIndex=2};40{$script:GameGovernorCpuCombo.SelectedIndex=3}}
  Refresh-GameGovernorProcessList;foreach($row in $script:GameGovernorBackgroundList.Items){$row.Checked=(@($profile.BackgroundNames) -contains [string]$row.Tag.Name)}
}
function Start-GameGovernorSession {
  if($script:ActiveGameGovernorSession){Show-Notice 'A managed game session is already active. Restore it before starting another.' 'Session already active' 'Warning';return}
  $profile=Get-GameGovernorProfileFromControls
  if(-not (Test-Path -LiteralPath $profile.Path -PathType Leaf)){Show-Notice 'Choose an existing game executable first.' 'Game path required' 'Warning';return}
  if(-not (Confirm-Action 'Launch game with this profile' 'The selected game preference and power plan may change temporarily. Checked background apps may receive lower priority, efficiency mode, lower memory priority, or a CPU cap. Saved values will be restored when the game exits.')){return}
  $originalPower=Get-ActiveGamePowerGuid;$gpuPreference=-1
  switch($profile.GpuChoice){'Windows decides'{$gpuPreference=0};'Power saving'{$gpuPreference=1};'High performance'{$gpuPreference=2}}
  $gpuSnapshot=$null;if($gpuPreference -ge 0){$gpuSnapshot=Get-GameGpuSnapshot $profile.Path}
  $backgroundRecords=@();$backgroundCaptureIssues=@()
  foreach($row in $script:GameGovernorBackgroundList.Items) {
    if(-not $row.Checked){continue}
    $record=New-GameProcessSnapshot $row.Tag 'background'
    if($record) {
      if($profile.CpuLimitPercent -gt 0){$record.JobName='Local\TweakYbx.GameGovernor.'+[guid]::NewGuid().ToString('N');$record.JobPercent=[int]$profile.CpuLimitPercent}
      $backgroundRecords+=@($record)
    } else {$backgroundCaptureIssues+=@($row.Text+': Process closed or access was denied before its settings could be saved.')}
  }
  $state=[pscustomobject]@{Schema=1;SessionId=[guid]::NewGuid().ToString('N');GamePath=$profile.Path;GameRecord=$null;BackgroundRecords=@($backgroundRecords);GpuSnapshot=$gpuSnapshot;OriginalPowerGuid=$originalPower;SelectedPowerGuid=$profile.PowerGuid;PowerPlanApplied=$false;PowerOnAcOnly=[bool]$profile.PowerOnAcOnly;RaiseGamePriority=[bool]$profile.RaiseGamePriority;LowerBackgroundPriority=[bool]$profile.LowerBackgroundPriority;EcoQoS=[bool]$profile.EcoQoS;LowerMemoryPriority=[bool]$profile.LowerMemoryPriority;AdaptivePressureOnly=[bool]$profile.AdaptivePressureOnly;CpuLimitPercent=[int]$profile.CpuLimitPercent;BackgroundApplied=$false;PressureIssues=@();CreatedAt=(Get-Date).ToString('o');EndedAt='';ExitCodeAvailable=$false;ExitCode=$null;PeakSystemCpuPercent=-1.0;PeakMemoryLoadPercent=-1;DiagnosticSampleCount=0;RestoreIssues=@()}
  try {
    Save-GameProfile $profile
    Save-GameSessionState $state
    if($gpuPreference -ge 0){Set-GameGpuPreference $profile.Path $gpuPreference}
    $applyPower=($profile.PowerGuid -and -not [string]::Equals($profile.PowerGuid,$originalPower,[System.StringComparison]::OrdinalIgnoreCase))
    if($applyPower -and (-not $profile.PowerOnAcOnly -or (Get-GameAcPowerOnline))){$state.PowerPlanApplied=$true;Save-GameSessionState $state;if(-not (Set-GamePowerGuid $profile.PowerGuid)){throw 'Windows did not accept the selected power plan.'}}
    $gameProcess=Start-Process -FilePath $profile.Path -PassThru -ErrorAction Stop
    $script:ActiveGameProcess=$gameProcess
    Start-Sleep -Milliseconds 300
    $gameIdentity=Get-GameProcessIdentity ([int]$gameProcess.Id)
    if(-not $gameIdentity){throw 'The game process ended before its session could be registered. Choose the actual game executable rather than a short-lived launcher.'}
    $state.GameRecord=New-GameProcessSnapshot $gameIdentity 'game'
    if(-not $state.GameRecord){throw 'The game started, but its original process settings could not be read; no process priorities were changed.'}
    Save-GameSessionState $state
    $results=@();$issues=@($backgroundCaptureIssues)
    if($profile.RaiseGamePriority){$gameResult=Set-GameProcessProfile $state.GameRecord -Game -LowerPriority:$false -EcoQoS:$false -ProtectMemory:$false -CpuLimitPercent:0;if($gameResult.Applied.Count){$results+=@('Game priority raised one step')};$issues+=@($gameResult.Issues)}
    if(-not $profile.AdaptivePressureOnly){$issues+=@(Apply-GameGovernorBackground $state);$state.BackgroundApplied=($state.BackgroundRecords.Count -gt 0)}
    Save-GameSessionState $state;$script:ActiveGameGovernorSession=$state;$script:GameGovernorStartButton.Enabled=$false;$script:GameGovernorRestoreButton.Enabled=$true
    $script:GameGovernorMonitorStarted=Start-GameGovernorMonitor
    if($script:GameGovernorMonitorStarted){$monitorText='A background monitor will restore this session when the game closes, even if Tweak ybx exits.'}else{$monitorText='The background monitor did not start. Keep Tweak ybx open so it can watch for the game to close.'}
    $script:GameGovernorStatusLabel.Text=('Running {0}. {1}' -f [IO.Path]::GetFileNameWithoutExtension($profile.Path),$monitorText)
    if($profile.AdaptivePressureOnly){$script:GameGovernorHighSamples=0;$script:GameGovernorLowSamples=0;$script:GameGovernorStatusLabel.Text=('Running {0}. Background rules wait for CPU above 70% or RAM load above 85%.' -f [IO.Path]::GetFileNameWithoutExtension($profile.Path))}
    Set-Status ('Game session started: '+[IO.Path]::GetFileNameWithoutExtension($profile.Path))
    if($issues.Count){Show-Notice ((@($results)+@($issues | Where-Object {$_})) -join [Environment]::NewLine) 'Game session started with limitations' 'Warning'}
  } catch {
    $reason=$_.Exception.Message;try{[void](Restore-GameGovernorState $state -Quiet)}catch{}
    $script:ActiveGameGovernorSession=$null;$script:GameGovernorStartButton.Enabled=$true;$script:GameGovernorRestoreButton.Enabled=$false
    Show-Notice ('The game profile could not be fully started. Previous settings were restored where possible.'+[Environment]::NewLine+$reason) 'Game profile could not start' 'Error'
  }
}
function Update-GameGovernorLayout {
  if(-not $gameGovernorTab -or $gameGovernorTab.ClientSize.Width -lt 280){return}
  $scale=1.0;if($script:AppZoom){$scale=$script:AppZoom/100.0};$margin=[int](22*$scale);$gap=[int](12*$scale);$available=[Math]::Max(230,$gameGovernorTab.ClientSize.Width-2*$margin-18);$narrow=$available -lt [int](790*$scale)
  $script:GameGovernorTitle.Location=New-Object System.Drawing.Point($margin,[int](15*$scale));$script:GameGovernorTitle.Size=New-Object System.Drawing.Size($available,[int](34*$scale));$script:GameGovernorIntro.Location=New-Object System.Drawing.Point($margin,[int](50*$scale));$script:GameGovernorIntro.Size=New-Object System.Drawing.Size($available,[int](34*$scale))
  $y=[int](88*$scale);$script:GameGovernorStatusCard.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,[int](56*$scale));$script:GameGovernorStatusLabel.Bounds=New-Object System.Drawing.Rectangle([int](14*$scale),[int](7*$scale),($available-[int](28*$scale)),[int](42*$scale))
  $y+=[int](66*$scale);$script:GameGovernorGameGroup.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,[int](100*$scale));$inner=[int](14*$scale);$browseWidth=[int](160*$scale);$script:GameGovernorPathBox.Bounds=New-Object System.Drawing.Rectangle($inner,[int](25*$scale),[Math]::Max(100,$available-2*$inner-$browseWidth-$gap),[int](27*$scale));$script:GameGovernorBrowseButton.Bounds=New-Object System.Drawing.Rectangle(($available-$inner-$browseWidth),[int](23*$scale),$browseWidth,[int](32*$scale));$script:GameGovernorGameHint.Bounds=New-Object System.Drawing.Rectangle($inner,[int](59*$scale),($available-2*$inner),[int](26*$scale))
  $y+=[int](110*$scale);$optionHeight=[int](186*$scale);if($narrow){$optionHeight=[int](334*$scale)};$script:GameGovernorOptionsGroup.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,$optionHeight)
  $labelWidth=[int](140*$scale);$comboWidth=[int](230*$scale);$left=$inner;$right=[int]($available/2+$gap/2)
  if($narrow){$fieldWidth=[Math]::Max(90,$available-2*$inner-[int](130*$scale));$script:GameGovernorGpuLabel.Bounds=New-Object System.Drawing.Rectangle($left,[int](24*$scale),[int](125*$scale),[int](24*$scale));$script:GameGovernorGpuCombo.Bounds=New-Object System.Drawing.Rectangle(($left+[int](125*$scale)),[int](21*$scale),$fieldWidth,[int](27*$scale));$script:GameGovernorPowerLabel.Bounds=New-Object System.Drawing.Rectangle($left,[int](55*$scale),[int](125*$scale),[int](24*$scale));$script:GameGovernorPowerCombo.Bounds=New-Object System.Drawing.Rectangle(($left+[int](125*$scale)),[int](52*$scale),$fieldWidth,[int](27*$scale));$script:GameGovernorAcOnlyCheck.Location=New-Object System.Drawing.Point($left,[int](85*$scale));$script:GameGovernorRaisePriorityCheck.Location=New-Object System.Drawing.Point($left,[int](111*$scale));$script:GameGovernorLowerPriorityCheck.Location=New-Object System.Drawing.Point($left,[int](137*$scale));$script:GameGovernorEcoCheck.Location=New-Object System.Drawing.Point($left,[int](163*$scale));$script:GameGovernorMemoryCheck.Location=New-Object System.Drawing.Point($left,[int](189*$scale));$script:GameGovernorCpuLabel.Bounds=New-Object System.Drawing.Rectangle($left,[int](220*$scale),($available-2*$inner),[int](24*$scale));$script:GameGovernorCpuCombo.Bounds=New-Object System.Drawing.Rectangle($left,[int](245*$scale),[Math]::Min([int](140*$scale),($available-2*$inner)),[int](27*$scale));$script:GameGovernorAdaptiveCheck.Location=New-Object System.Drawing.Point($left,[int](275*$scale));$script:GameGovernorOptionsHint.Bounds=New-Object System.Drawing.Rectangle($left,[int](301*$scale),($available-2*$inner),[int](26*$scale))}
  else{$half=[int][Math]::Floor(($available-3*$gap)/2);$right=[int]($available/2+$gap/2);$script:GameGovernorGpuLabel.Bounds=New-Object System.Drawing.Rectangle($left,[int](25*$scale),$labelWidth,[int](24*$scale));$script:GameGovernorGpuCombo.Bounds=New-Object System.Drawing.Rectangle(($left+$labelWidth),[int](22*$scale),[Math]::Max(90,[Math]::Min($comboWidth,$half-$labelWidth)),[int](28*$scale));$script:GameGovernorPowerLabel.Bounds=New-Object System.Drawing.Rectangle($left,[int](59*$scale),$labelWidth,[int](24*$scale));$script:GameGovernorPowerCombo.Bounds=New-Object System.Drawing.Rectangle(($left+$labelWidth),[int](56*$scale),[Math]::Max(90,[Math]::Min($comboWidth,$half-$labelWidth)),[int](28*$scale));$script:GameGovernorAcOnlyCheck.Location=New-Object System.Drawing.Point($right,[int](24*$scale));$script:GameGovernorRaisePriorityCheck.Location=New-Object System.Drawing.Point($left,[int](94*$scale));$script:GameGovernorLowerPriorityCheck.Location=New-Object System.Drawing.Point($right,[int](59*$scale));$script:GameGovernorEcoCheck.Location=New-Object System.Drawing.Point($left,[int](59*$scale));$script:GameGovernorMemoryCheck.Location=New-Object System.Drawing.Point($right,[int](94*$scale));$script:GameGovernorCpuLabel.Bounds=New-Object System.Drawing.Rectangle($left,[int](129*$scale),[int](218*$scale),[int](24*$scale));$script:GameGovernorCpuCombo.Bounds=New-Object System.Drawing.Rectangle(($left+[int](220*$scale)),[int](126*$scale),[int](95*$scale),[int](28*$scale));$script:GameGovernorAdaptiveCheck.Location=New-Object System.Drawing.Point($right,[int](129*$scale));$script:GameGovernorOptionsHint.Bounds=New-Object System.Drawing.Rectangle($left,[int](157*$scale),($available-2*$inner),[int](24*$scale))}
  $y+=$optionHeight+[int](10*$scale);$listHeight=[int](205*$scale);$groupHeight=$listHeight+[int](95*$scale);$script:GameGovernorBackgroundGroup.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,$groupHeight)
  $script:GameGovernorRefreshButton.Bounds=New-Object System.Drawing.Rectangle($inner,[int](23*$scale),[int](145*$scale),[int](31*$scale));$script:GameGovernorBackgroundList.Bounds=New-Object System.Drawing.Rectangle($inner,[int](60*$scale),($available-2*$inner),$listHeight);$script:GameGovernorBackgroundHint.Bounds=New-Object System.Drawing.Rectangle($inner,([int](64*$scale)+$listHeight),($available-2*$inner),[int](24*$scale))
  $y+=$groupHeight+[int](12*$scale);$buttonHeight=[int](38*$scale);$script:GameGovernorSaveButton.Bounds=New-Object System.Drawing.Rectangle($margin,$y,[int](170*$scale),$buttonHeight);$script:GameGovernorStartButton.Bounds=New-Object System.Drawing.Rectangle(($margin+[int](182*$scale)),$y,[int](190*$scale),$buttonHeight);$script:GameGovernorRestoreButton.Bounds=New-Object System.Drawing.Rectangle(($margin+[int](384*$scale)),$y,[int](180*$scale),$buttonHeight)
  $y+=$buttonHeight+[int](12*$scale);$diagnosticHeight=[int](250*$scale);$script:GameDiagnosticGroup.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,$diagnosticHeight)
  $script:GameDiagnosticHint.Bounds=New-Object System.Drawing.Rectangle($inner,[int](23*$scale),($available-2*$inner),[int](22*$scale));$script:GameDiagnosticList.Bounds=New-Object System.Drawing.Rectangle($inner,[int](48*$scale),($available-2*$inner),[int](132*$scale))
  $diagnosticButtonWidth=[int](($available-2*$inner-2*$gap)/3);$diagnosticButtonY=[int](190*$scale);$script:GameDiagnosticRefreshButton.Bounds=New-Object System.Drawing.Rectangle($inner,$diagnosticButtonY,$diagnosticButtonWidth,[int](32*$scale));$script:GameDiagnosticDetailsButton.Bounds=New-Object System.Drawing.Rectangle(($inner+$diagnosticButtonWidth+$gap),$diagnosticButtonY,$diagnosticButtonWidth,[int](32*$scale));$script:GameDiagnosticExportButton.Bounds=New-Object System.Drawing.Rectangle(($inner+2*($diagnosticButtonWidth+$gap)),$diagnosticButtonY,$diagnosticButtonWidth,[int](32*$scale))
  $timeWidth=[int](90*$scale);$cpuWidth=[int](60*$scale);$memoryWidth=[int](60*$scale);$remaining=[Math]::Max([int](70*$scale),$available-2*$inner-$timeWidth-$cpuWidth-$memoryWidth);$gameWidth=[int]($remaining*0.32);$summaryWidth=[int]($remaining*0.48);$script:GameDiagnosticList.Columns[0].Width=$timeWidth;$script:GameDiagnosticList.Columns[1].Width=$gameWidth;$script:GameDiagnosticList.Columns[2].Width=$summaryWidth;$script:GameDiagnosticList.Columns[3].Width=$cpuWidth;$script:GameDiagnosticList.Columns[4].Width=[Math]::Max([int](30*$scale),($remaining-$gameWidth-$summaryWidth))
  $gameGovernorTab.AutoScrollMinSize=New-Object System.Drawing.Size(0,($y+$diagnosticHeight+[int](18*$scale)))
  $script:GameGovernorBackgroundList.Columns[0].Width=[int](280*$scale);$script:GameGovernorBackgroundList.Columns[1].Width=[int](70*$scale);$script:GameGovernorBackgroundList.Columns[2].Width=[Math]::Max(120,$available-2*$inner-[int](350*$scale))
}
$gameGovernorTab.Add_SizeChanged({Update-GameGovernorLayout});Update-GameGovernorLayout
$script:GameGovernorBrowseButton.Add_Click({$dialog=New-Object System.Windows.Forms.OpenFileDialog;$dialog.Filter='Game executable (*.exe)|*.exe|All files (*.*)|*.*';$dialog.Title='Choose the game executable';try{if($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK){$script:GameGovernorPathBox.Text=$dialog.FileName;Load-GameGovernorProfile $dialog.FileName}}finally{$dialog.Dispose()}})
$script:GameGovernorRefreshButton.Add_Click({Refresh-GameGovernorProcessList;Set-Status 'Running user apps refreshed for Game Governor.'})
$script:GameGovernorSaveButton.Add_Click({[void](Save-CurrentGameGovernorProfile)})
$script:GameGovernorStartButton.Add_Click({Start-GameGovernorSession})
$script:GameGovernorRestoreButton.Add_Click({if($script:ActiveGameGovernorSession){[void](Restore-GameGovernorState $script:ActiveGameGovernorSession)}elseif(Test-Path -LiteralPath $script:GameSessionFile){try{$state=Get-Content -LiteralPath $script:GameSessionFile -Raw | ConvertFrom-Json;[void](Restore-GameGovernorState $state)}catch{Show-Notice ('Saved session could not be restored. '+$_.Exception.Message) 'Restore failed' 'Error'}}})
$script:GameDiagnosticRefreshButton.Add_Click({Refresh-GameDiagnosticList;Set-Status 'Crash Detective reports refreshed.'})
$script:GameDiagnosticDetailsButton.Add_Click({Show-SelectedGameDiagnostic})
$script:GameDiagnosticExportButton.Add_Click({Export-SelectedGameDiagnostic})
$script:GameDiagnosticList.Add_DoubleClick({Show-SelectedGameDiagnostic})
$script:GameGovernorTimer=New-Object System.Windows.Forms.Timer;$script:GameGovernorTimer.Interval=2000
$script:GameGovernorTimer.Add_Tick({
  if($script:GameDiagnosticRefreshPending) {
    $reportFound=@(Get-GameDiagnosticReports | Where-Object {[string]$_.SessionId -eq [string]$script:GameDiagnosticRefreshSessionId}).Count -gt 0
    $timedOut=((Get-Date)-$script:GameDiagnosticRefreshStartedAt).TotalSeconds -ge 12
    if($reportFound -or $timedOut){Refresh-GameDiagnosticList;$script:GameDiagnosticRefreshPending=$false;$script:GameGovernorTimer.Interval=2000}
  }
  if($script:GameGovernorMonitorStarted -and -not (Test-Path -LiteralPath $script:GameSessionFile)) {
    $script:GameDiagnosticRefreshSessionId=[string]$script:ActiveGameGovernorSession.SessionId;$script:GameDiagnosticRefreshStartedAt=Get-Date;$script:GameDiagnosticRefreshPending=$true;$script:GameGovernorTimer.Interval=500
    $script:ActiveGameGovernorSession=$null;$script:GameGovernorMonitorStarted=$false;$script:GameGovernorMonitorProcessId=0;$script:ActiveGameProcess=$null;$script:GameGovernorStartButton.Enabled=$true;$script:GameGovernorRestoreButton.Enabled=$false;$script:GameGovernorStatusLabel.Text='The game ended. Previous session settings were restored.';Set-Status 'Game session restored automatically.'
  } elseif($script:GameGovernorMonitorStarted -and -not (Test-GameGovernorMonitorRunning)) {
    $script:GameGovernorMonitorStarted=$false;$script:GameGovernorMonitorProcessId=0;$script:GameGovernorStatusLabel.Text='Background monitor stopped. Tweak ybx is watching for the game to close.'
  } elseif($script:GameGovernorMonitorStarted -and (Test-Path -LiteralPath $script:GameSessionFile)) {
    try {
      $liveState=Get-Content -LiteralPath $script:GameSessionFile -Raw | ConvertFrom-Json -ErrorAction Stop
      $gameName=[IO.Path]::GetFileNameWithoutExtension([string]$liveState.GamePath)
      if([bool]$liveState.BackgroundApplied){$liveStatus='Selected background rules are active for {0}.' -f $gameName}
      elseif([bool]$liveState.AdaptivePressureOnly){$liveStatus='Watching CPU and RAM load for {0}; selected rules are currently waiting.' -f $gameName}
      else{$liveStatus='Game session is active for {0}. Previous settings will be restored when it closes.' -f $gameName}
      if(@($liveState.PressureIssues).Count){$liveStatus+=' One or more selected app rules may need review.'}
      if($script:GameGovernorStatusLabel.Text -ne $liveStatus){$script:GameGovernorStatusLabel.Text=$liveStatus}
    } catch {}
  }
  if(-not $script:GameGovernorMonitorStarted -and $script:ActiveGameGovernorSession) {
    $cpu=[TweakYbx.NativeGame]::GetSystemCpuPercent();$memory=[TweakYbx.NativeGame]::GetMemoryLoadPercent();Add-GameDiagnosticSample $script:ActiveGameGovernorSession $cpu $memory
    if(-not (Test-GameProcessIdentity $script:ActiveGameGovernorSession.GameRecord)) {
      $state=$script:ActiveGameGovernorSession;$state.EndedAt=(Get-Date).ToString('o');$state.ExitCodeAvailable=$false;$state.ExitCode=$null
      if($script:ActiveGameProcess){try{if($script:ActiveGameProcess.HasExited){$state.ExitCodeAvailable=$true;$state.ExitCode=[int]$script:ActiveGameProcess.ExitCode}}catch{}}
      [void](Restore-GameGovernorState $state -Quiet);try{[void](Save-GameDiagnosticReport $state)}catch{};if($script:GameDiagnosticList){Refresh-GameDiagnosticList}
    } else {Update-GameGovernorPressure $script:ActiveGameGovernorSession $cpu $memory}
  }
})
$diskShieldTab=New-Tab 'Disk Shield'
$diskShieldTab.AutoScroll=$true
$script:DiskShieldTitle=New-Label 'YBX Disk Queue Shield' 22 15 760 34 18
$script:DiskShieldTitle.Font=New-Object System.Drawing.Font('Segoe UI Semibold',18,[System.Drawing.FontStyle]::Bold)
$script:DiskShieldTitle.ForeColor=[System.Drawing.Color]::FromArgb(108,178,255)
$script:DiskShieldIntro=New-Label 'Reduce pressure from apps you choose when Windows reports sustained disk activity, then restore their previous mode automatically.' 22 50 1100 34 10
$script:DiskShieldIntro.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:DiskShieldStatusCard=New-Object System.Windows.Forms.Panel
$script:DiskShieldStatusCard.BackColor=[System.Drawing.Color]::FromArgb(31,39,52)
$script:DiskShieldStatusLabel=New-Label 'Shield is stopped. Refresh the list and select background apps to monitor.' 14 8 900 40 10
$script:DiskShieldStatusLabel.ForeColor=[System.Drawing.Color]::FromArgb(175,205,236)
$script:DiskShieldStatusCard.Controls.Add($script:DiskShieldStatusLabel)
$script:DiskShieldMetricCard=New-Object System.Windows.Forms.Panel
$script:DiskShieldMetricCard.BackColor=[System.Drawing.Color]::FromArgb(31,39,52)
$script:DiskShieldMetricLabel=New-Label 'Disk activity has not been measured.' 14 8 900 40 10
$script:DiskShieldMetricLabel.ForeColor=[System.Drawing.Color]::FromArgb(108,178,255)
$script:DiskShieldMetricCard.Controls.Add($script:DiskShieldMetricLabel)
foreach($card in @($script:DiskShieldStatusCard,$script:DiskShieldMetricCard)){$card.Add_Paint({param($sender,$eventArgs)$pen=New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(51,67,88),1);try{$eventArgs.Graphics.DrawRectangle($pen,0,0,($sender.ClientSize.Width-1),($sender.ClientSize.Height-1))}finally{$pen.Dispose()}})}
$script:DiskShieldAppsGroup=New-Object System.Windows.Forms.GroupBox
$script:DiskShieldAppsGroup.Text='Choose background apps';$script:DiskShieldAppsGroup.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251);$script:DiskShieldAppsGroup.BackColor=[System.Drawing.Color]::FromArgb(22,26,34)
$script:DiskShieldRefreshButton=New-Button 'Refresh running apps' 0 0 170
$script:DiskShieldProcessCountLabel=New-Label 'Only current-session user apps are listed. System and core shell processes are excluded.' 185 5 800 25 9
$script:DiskShieldProcessCountLabel.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:DiskShieldProcessList=New-Object System.Windows.Forms.ListView
$script:DiskShieldProcessList.View='Details';$script:DiskShieldProcessList.CheckBoxes=$true;$script:DiskShieldProcessList.FullRowSelect=$true;$script:DiskShieldProcessList.GridLines=$true
$script:DiskShieldProcessList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:DiskShieldProcessList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:DiskShieldProcessList.Columns.Add('App',240);[void]$script:DiskShieldProcessList.Columns.Add('PID',75);[void]$script:DiskShieldProcessList.Columns.Add('Memory',95);[void]$script:DiskShieldProcessList.Columns.Add('Window',420)
$script:DiskShieldAppsHint=New-Label 'Choose apps that can pause or run more slowly during a busy disk period. Do not select audio, security, or Windows processes.' 0 0 1100 34 9
$script:DiskShieldAppsHint.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:DiskShieldAppsGroup.Controls.AddRange([System.Windows.Forms.Control[]]@($script:DiskShieldRefreshButton,$script:DiskShieldProcessCountLabel,$script:DiskShieldProcessList,$script:DiskShieldAppsHint))
$script:DiskShieldStartButton=New-Button 'Start Disk Shield' 0 0 190
$script:DiskShieldStartButton.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)
$script:DiskShieldStopButton=New-Button 'Stop & restore' 0 0 170
$script:DiskShieldStopButton.Enabled=$false
$script:DiskShieldThresholdHint=New-Label 'The shield waits for disk activity at 80% or higher for 3 samples. It restores selected apps after activity stays at 50% or lower for 4 samples.' 22 0 1100 30 9
$script:DiskShieldThresholdHint.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$script:DiskShieldScopeHint=New-Label 'Windows background processing mode lowers CPU, memory, and I/O priority. This can slow selected apps; the tool never closes them. A recovery record is saved before changes and checked again when Tweak ybx next opens.' 22 0 1120 42 9
$script:DiskShieldScopeHint.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$diskShieldTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:DiskShieldTitle,$script:DiskShieldIntro,$script:DiskShieldStatusCard,$script:DiskShieldMetricCard,$script:DiskShieldAppsGroup,$script:DiskShieldStartButton,$script:DiskShieldStopButton,$script:DiskShieldThresholdHint,$script:DiskShieldScopeHint))
function Update-DiskShieldLayout {
  if(-not $diskShieldTab -or $diskShieldTab.ClientSize.Width -lt 280){return}
  $scale=1.0;if($script:AppZoom){$scale=$script:AppZoom/100.0};$margin=[int](22*$scale);$inner=[int](14*$scale);$gap=[int](12*$scale);$available=[Math]::Max(230,$diskShieldTab.ClientSize.Width-2*$margin-18)
  $script:DiskShieldTitle.Location=New-Object System.Drawing.Point($margin,[int](15*$scale));$script:DiskShieldTitle.Size=New-Object System.Drawing.Size($available,[int](34*$scale))
  $script:DiskShieldIntro.Bounds=New-Object System.Drawing.Rectangle($margin,[int](50*$scale),$available,[int](36*$scale))
  $y=[int](92*$scale);$cardHeight=[int](58*$scale);$script:DiskShieldStatusCard.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,$cardHeight);$script:DiskShieldStatusLabel.Bounds=New-Object System.Drawing.Rectangle($inner,[int](7*$scale),($available-2*$inner),[int](44*$scale))
  $y+=$cardHeight+$gap;$metricHeight=[int](50*$scale);$script:DiskShieldMetricCard.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,$metricHeight);$script:DiskShieldMetricLabel.Bounds=New-Object System.Drawing.Rectangle($inner,[int](6*$scale),($available-2*$inner),[int](38*$scale))
  $y+=$metricHeight+$gap;$listHeight=[int](250*$scale);$groupHeight=$listHeight+[int](105*$scale);$script:DiskShieldAppsGroup.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,$groupHeight)
  $refreshWidth=[int](170*$scale);$script:DiskShieldRefreshButton.Bounds=New-Object System.Drawing.Rectangle($inner,[int](22*$scale),$refreshWidth,[int](32*$scale));$script:DiskShieldProcessCountLabel.Bounds=New-Object System.Drawing.Rectangle(($inner+$refreshWidth+$gap),[int](24*$scale),[Math]::Max(80,($available-3*$inner-$refreshWidth-$gap)),[int](28*$scale))
  $script:DiskShieldProcessList.Bounds=New-Object System.Drawing.Rectangle($inner,[int](62*$scale),($available-2*$inner),$listHeight);$script:DiskShieldAppsHint.Bounds=New-Object System.Drawing.Rectangle($inner,([int](67*$scale)+$listHeight),($available-2*$inner),[int](30*$scale))
  $y+=$groupHeight+$gap;$buttonY=$y;$buttonHeight=[int](38*$scale);$script:DiskShieldStartButton.Bounds=New-Object System.Drawing.Rectangle($margin,$buttonY,[int](190*$scale),$buttonHeight);$script:DiskShieldStopButton.Bounds=New-Object System.Drawing.Rectangle(($margin+[int](202*$scale)),$buttonY,[int](170*$scale),$buttonHeight)
  $y+=$buttonHeight+[int](7*$scale);$script:DiskShieldThresholdHint.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,[int](32*$scale));$y+=[int](35*$scale);$script:DiskShieldScopeHint.Bounds=New-Object System.Drawing.Rectangle($margin,$y,$available,[int](44*$scale))
  $script:DiskShieldProcessList.Columns[0].Width=[int](240*$scale);$script:DiskShieldProcessList.Columns[1].Width=[int](75*$scale);$script:DiskShieldProcessList.Columns[2].Width=[int](95*$scale);$script:DiskShieldProcessList.Columns[3].Width=[Math]::Max(120,($available-2*$inner-[int](410*$scale)))
  $diskShieldTab.AutoScrollMinSize=New-Object System.Drawing.Size(0,($y+[int](55*$scale)))
}
$diskShieldTab.Add_SizeChanged({Update-DiskShieldLayout});Update-DiskShieldLayout
$script:DiskShieldRefreshButton.Add_Click({Refresh-DiskShieldProcessList;Set-Status 'Disk Shield app list refreshed.'})
$script:DiskShieldStartButton.Add_Click({if(Confirm-Action 'Start Disk Queue Shield' 'Monitors disk activity. If it stays high, Windows background processing mode lowers CPU, memory, and I/O priority for the apps you selected. Selected apps may run more slowly; Stop & restore returns them.') {Start-DiskShieldSession}})
$script:DiskShieldStopButton.Add_Click({[void](Stop-DiskShieldSession)})
$performanceTab=New-Tab 'Performance'
$performanceTab.AutoScroll=$true
$performanceTab.Controls.Add((New-Label 'Measure a real workload, compare it with your own earlier capture, and find heavy background processes.' 22 16 1050 30 11))
$performanceTab.Controls.Add((New-Label 'Profiles are labels only. Proof workflow: capture a baseline, try one tweak batch, capture the same profile within 60 seconds, then Keep or Undo in Tweaks.' 22 44 1050 24 9))
$script:PerformanceProfile=New-Object System.Windows.Forms.ComboBox
$script:PerformanceProfile.DropDownStyle='DropDownList';[void]$script:PerformanceProfile.Items.AddRange([object[]]@('Idle desktop','Gaming','Gaming + voice chat','Gaming + streaming','Custom workload'));$script:PerformanceProfile.SelectedIndex=0
$script:PerformanceProfile.Location=New-Object System.Drawing.Point(24,83);$script:PerformanceProfile.Size=New-Object System.Drawing.Size(210,30);$script:PerformanceProfile.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$script:PerformanceProfile.ForeColor=[System.Drawing.Color]::White
$script:PerformanceCaptureButton=New-Button 'Capture 15-second session' 250 80 235;$script:PerformanceCaptureButton.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)
$script:PerformanceConflictButton=New-Button 'Scan overlays' 498 80 165
$script:PerformanceTabStatus=New-Label 'Choose a profile, start the workload, then capture for 15 seconds.' 680 84 390 38 9
$script:PerformanceTabStatus.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$performanceTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:PerformanceProfile,$script:PerformanceCaptureButton,$script:PerformanceConflictButton,$script:PerformanceTabStatus))
function New-PerformanceCard([string]$CaptionText,[string]$Initial,[System.Drawing.Color]$Accent) {
  $panel=New-Object System.Windows.Forms.Panel;$panel.BackColor=[System.Drawing.Color]::FromArgb(31,39,52);$panel.Height=94
  $panel.Add_Paint({param($sender,$eventArgs)$pen=New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(51,67,88),1);try{$eventArgs.Graphics.DrawRectangle($pen,0,0,($sender.ClientSize.Width-1),($sender.ClientSize.Height-1))}finally{$pen.Dispose()}})
  $captionLabel=New-Label $CaptionText 15 11 320 20 9;$captionLabel.ForeColor=[System.Drawing.Color]::FromArgb(158,180,207)
  $value=New-Label $Initial 15 35 320 47 13;$value.ForeColor=$Accent
  $panel.Controls.AddRange([System.Windows.Forms.Control[]]@($captionLabel,$value));return @{Panel=$panel;Caption=$captionLabel;Value=$value}
}
$script:PerformanceCpuCard=New-PerformanceCard 'CPU use during capture' 'Not measured yet' ([System.Drawing.Color]::FromArgb(108,178,255))
$script:PerformanceMemoryCard=New-PerformanceCard 'System memory load' 'Not measured yet' ([System.Drawing.Color]::FromArgb(113,211,190))
$script:PerformanceRadarCard=New-PerformanceCard 'Bottleneck radar' 'Waiting for a capture' ([System.Drawing.Color]::FromArgb(255,194,112))
$performanceTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:PerformanceCpuCard.Panel,$script:PerformanceMemoryCard.Panel,$script:PerformanceRadarCard.Panel))
$script:PerformanceComparisonLabel=New-Label 'Drift watch: no earlier capture for this profile yet.' 24 188 1050 25 9;$script:PerformanceComparisonLabel.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201);$performanceTab.Controls.Add($script:PerformanceComparisonLabel)
$script:PerformanceProcessHeading=New-Label 'Background map · top CPU and memory processes' 24 218 880 26 11;$performanceTab.Controls.Add($script:PerformanceProcessHeading)
$script:PerformanceProcessList=New-Object System.Windows.Forms.ListView
$script:PerformanceProcessList.Location=New-Object System.Drawing.Point(24,248);$script:PerformanceProcessList.Size=New-Object System.Drawing.Size(1050,245);$script:PerformanceProcessList.Anchor='Top,Left,Right';$script:PerformanceProcessList.View='Details';$script:PerformanceProcessList.FullRowSelect=$true;$script:PerformanceProcessList.GridLines=$true;$script:PerformanceProcessList.BackColor=[System.Drawing.Color]::FromArgb(29,35,46);$script:PerformanceProcessList.ForeColor=[System.Drawing.Color]::FromArgb(232,236,242)
[void]$script:PerformanceProcessList.Columns.Add('Process',260);[void]$script:PerformanceProcessList.Columns.Add('Average CPU',125);[void]$script:PerformanceProcessList.Columns.Add('Memory at start',150);[void]$script:PerformanceProcessList.Columns.Add('Memory at end',150);[void]$script:PerformanceProcessList.Columns.Add('Observed growth',145);$performanceTab.Controls.Add($script:PerformanceProcessList)
$script:PerformanceGrowthLabel=New-Label 'RAM growth watch: capture a workload to check for short-term working-set growth. Growth alone does not prove a memory leak.' 24 501 1050 35 9;$script:PerformanceGrowthLabel.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201);$performanceTab.Controls.Add($script:PerformanceGrowthLabel)
$script:PerformanceConflictLabel=New-Label 'Overlay scanner: not run yet. It only checks process names and never closes anything.' 24 541 1050 38 9;$script:PerformanceConflictLabel.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201);$performanceTab.Controls.Add($script:PerformanceConflictLabel)
$script:PerformanceExportButton=New-Button 'Export private summary' 24 589 205;$script:PerformanceImportButton=New-Button 'Compare shared summary' 242 589 215;$script:PerformanceClearButton=New-Button 'Clear local capture history' 470 589 220
$performanceTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:PerformanceExportButton,$script:PerformanceImportButton,$script:PerformanceClearButton))
$performanceTab.Controls.Add((New-Label 'Only measured CPU and Windows memory-load values are reported. GPU use, disk latency, FPS, and frame times are not measured here.' 24 630 1050 38 9))
$script:PerformanceCaptures=@()
function Read-PerformanceHistory {
  if(-not (Test-Path -LiteralPath $script:PerformanceHistoryFile)){return @()}
  try {$records=@(Get-Content -LiteralPath $script:PerformanceHistoryFile -Raw | ConvertFrom-Json -ErrorAction Stop);return @($records | Where-Object {Test-PerformanceCapture $_})}catch{return @()}
}
function Save-PerformanceHistory([object[]]$Records) {
  New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
  ConvertTo-Json -InputObject @($Records) -Depth 8 | Set-Content -LiteralPath $script:PerformanceHistoryFile -Encoding UTF8
}
function Update-PerformanceDisplay($Capture) {
  if(-not $Capture){return}
  $script:PerformanceCpuCard.Value.Text=('Average {0:N1}%   ·   peak {1:N1}%' -f [double]$Capture.CpuAverage,[double]$Capture.CpuPeak)
  if($null -ne $Capture.MemoryLoadAverage){$script:PerformanceMemoryCard.Value.Text=('Average {0:N1}%   ·   peak {1}%' -f [double]$Capture.MemoryLoadAverage,[int]$Capture.MemoryLoadPeak)}else{$script:PerformanceMemoryCard.Value.Text='Not available on this PC'}
  $script:PerformanceRadarCard.Value.Text=Get-PerformanceAssessment $Capture
  $script:PerformanceProcessList.Items.Clear();$growthCandidates=@()
  foreach($process in @($Capture.TopProcesses)) {
    $row=New-Object System.Windows.Forms.ListViewItem([string]$process.Name);[void]$row.SubItems.Add(('{0:N1}%' -f [double]$process.AverageCpu));[void]$row.SubItems.Add(('{0:N1} MB' -f [double]$process.StartWorkingSetMB));[void]$row.SubItems.Add(('{0:N1} MB' -f [double]$process.EndWorkingSetMB));[void]$row.SubItems.Add(('{0:+0.0;-0.0;0} MB' -f [double]$process.GrowthMB));[void]$script:PerformanceProcessList.Items.Add($row)
    if([double]$process.GrowthMB -ge 100){$growthCandidates+=@(('{0} (+{1:N0} MB)' -f $process.Name,[double]$process.GrowthMB))}
  }
  if($growthCandidates.Count){$script:PerformanceGrowthLabel.Text=('RAM growth watch: noticeable short-term working-set growth observed in '+($growthCandidates -join ', ')+'. Repeat the same workload; this does not establish a leak.')}
  else{$script:PerformanceGrowthLabel.Text='RAM growth watch: no process in the displayed list grew by 100 MB or more during this sample. Growth alone would not prove a memory leak.'}
  $comparison=Compare-PerformanceCaptures $Capture $script:PerformanceCaptures
  if($comparison){$memoryText='memory load unavailable';if($null -ne $comparison.MemoryDelta){$memoryText=('memory load {0:+0.0;-0.0;0} points' -f [double]$comparison.MemoryDelta)};$script:PerformanceComparisonLabel.Text=('Drift watch vs {0}: CPU average {1:+0.0;-0.0;0} points; {2}. Run the same profile and workload for a useful comparison.' -f ([datetime]$comparison.CapturedAt).ToLocalTime().ToString('g'),[double]$comparison.CpuDelta,$memoryText)}
  else{$script:PerformanceComparisonLabel.Text='Drift watch: this is the first saved capture for this profile. Future captures with the same profile will be compared.'}
}
function Update-PerformanceLayout {
  if(-not $performanceTab -or $performanceTab.ClientSize.Width -lt 300){return}
  $scale=1.0;if($script:AppZoom){$scale=$script:AppZoom/100.0};$margin=[int](24*$scale);$gap=[int](12*$scale);$available=[Math]::Max(280,$performanceTab.ClientSize.Width-($margin*2)-18);$cardWidth=[int][Math]::Floor(($available-($gap*2))/3);$cardHeight=[int](94*$scale);$narrow=$available -lt [int](900*$scale)
  if($narrow){$captureX=$margin;$script:PerformanceConflictButton.Location=New-Object System.Drawing.Point(($margin+[int](250*$scale)),[int](120*$scale));$script:PerformanceTabStatus.Location=New-Object System.Drawing.Point($margin,[int](157*$scale));$script:PerformanceTabStatus.Width=$available;$cardY=[int](202*$scale);$comparisonY=[int](305*$scale);$headingY=[int](336*$scale);$listY=[int](366*$scale);$listHeight=[int](220*$scale);$growthY=[int](595*$scale);$conflictY=[int](635*$scale);$buttonY=[int](685*$scale);$noteY=[int](728*$scale)}
  else {$captureX=[int](250*$scale);$script:PerformanceConflictButton.Location=New-Object System.Drawing.Point([int](498*$scale),[int](80*$scale));$script:PerformanceTabStatus.Location=New-Object System.Drawing.Point([int](680*$scale),[int](84*$scale));$script:PerformanceTabStatus.Width=[Math]::Max(120,($available-[int](656*$scale)));$cardY=[int](120*$scale);$comparisonY=[int](222*$scale);$headingY=[int](252*$scale);$listY=[int](282*$scale);$listHeight=[int](245*$scale);$growthY=[int](535*$scale);$conflictY=[int](575*$scale);$buttonY=[int](625*$scale);$noteY=[int](665*$scale)}
  $script:PerformanceProfile.Location=New-Object System.Drawing.Point($margin,[int](83*$scale));$script:PerformanceCaptureButton.Location=New-Object System.Drawing.Point($captureX,$(if($narrow){[int](120*$scale)}else{[int](80*$scale)}));$script:PerformanceProfile.Width=[int](210*$scale);$script:PerformanceCaptureButton.Width=[int](235*$scale);$script:PerformanceConflictButton.Width=[int](165*$scale)
  $cards=@($script:PerformanceCpuCard,$script:PerformanceMemoryCard,$script:PerformanceRadarCard);for($index=0;$index -lt $cards.Count;$index++){$cards[$index].Panel.Bounds=New-Object System.Drawing.Rectangle(($margin+$index*($cardWidth+$gap)),$cardY,$cardWidth,$cardHeight);$cards[$index].Caption.Width=[Math]::Max(40,($cardWidth-30));$cards[$index].Value.Width=[Math]::Max(40,($cardWidth-30));$cards[$index].Value.Height=[Math]::Max(30,($cardHeight-42))}
  $script:PerformanceComparisonLabel.Location=New-Object System.Drawing.Point($margin,$comparisonY);$script:PerformanceComparisonLabel.Width=$available;$script:PerformanceProcessHeading.Location=New-Object System.Drawing.Point($margin,$headingY);$script:PerformanceProcessHeading.Width=$available;$script:PerformanceProcessList.Bounds=New-Object System.Drawing.Rectangle($margin,$listY,$available,[Math]::Max(150,$listHeight));$script:PerformanceGrowthLabel.Location=New-Object System.Drawing.Point($margin,$growthY);$script:PerformanceGrowthLabel.Width=$available;$script:PerformanceConflictLabel.Location=New-Object System.Drawing.Point($margin,$conflictY);$script:PerformanceConflictLabel.Width=$available
  $script:PerformanceExportButton.Location=New-Object System.Drawing.Point($margin,$buttonY);$script:PerformanceImportButton.Location=New-Object System.Drawing.Point(($margin+[int](218*$scale)),$buttonY);$script:PerformanceClearButton.Location=New-Object System.Drawing.Point(($margin+[int](446*$scale)),$buttonY);$performanceTab.Controls | Where-Object {$_ -is [System.Windows.Forms.Label] -and $_.Text -like 'Only measured CPU*'} | ForEach-Object {$_.Location=New-Object System.Drawing.Point($margin,$noteY);$_.Width=$available}
}
$performanceTab.Add_SizeChanged({Update-PerformanceLayout});Update-PerformanceLayout
$script:PerformanceCaptures=@(Read-PerformanceHistory)
if($script:PerformanceCaptures.Count){$latest=@($script:PerformanceCaptures | Sort-Object {[datetime]$_.CapturedAt} -Descending | Select-Object -First 1)[0];Update-PerformanceDisplay $latest}
$script:PerformanceCaptureButton.Add_Click({
  if($script:BackgroundJobs.ContainsKey('performance-capture')){return}
  $profile=[string]$script:PerformanceProfile.SelectedItem;if(-not $profile){$profile='Custom workload'}
  $script:PerformanceCaptureButton.Enabled=$false;$script:PerformanceTabStatus.Text='Sampling local process CPU and memory for 15 seconds...';Start-UiBackgroundTask -Name 'performance-capture' -ScriptBlock $script:PerformanceCaptureWorker -Arguments @($profile,15);if($script:BackgroundJobs.ContainsKey('performance-capture')){Set-Status ('Capturing performance for profile: '+$profile)}else{$script:PerformanceCaptureButton.Enabled=$true;$script:PerformanceTabStatus.Text='The background capture could not start.'}
})
$script:PerformanceConflictButton.Add_Click({$script:PerformanceConflictButton.Enabled=$false;$script:PerformanceTabStatus.Text='Checking currently running process names...';Start-UiBackgroundTask -Name 'performance-conflicts' -ScriptBlock $script:OverlayConflictWorker;if($script:BackgroundJobs.ContainsKey('performance-conflicts')){Set-Status 'Scanning for possible overlay overlap. No apps will be closed.'}else{$script:PerformanceConflictButton.Enabled=$true;$script:PerformanceTabStatus.Text='The background overlay check could not start.'}})
$script:PerformanceExportButton.Add_Click({
  if(-not $script:PerformanceCaptures.Count){Show-Notice 'Capture a session before exporting its summary.';return}
  $capture=@($script:PerformanceCaptures | Sort-Object {[datetime]$_.CapturedAt} -Descending | Select-Object -First 1)[0];$export=New-PrivatePerformanceSummary $capture
  $dialog=New-Object System.Windows.Forms.SaveFileDialog;$dialog.Filter='Tweak ybx performance summary (*.json)|*.json';$dialog.FileName=('Tweak-ybx-summary-{0}.json' -f (Get-Date -Format 'yyyyMMdd-HHmm'));$dialog.Title='Export aggregate performance summary'
  try{if($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK){ConvertTo-Json -InputObject $export -Depth 5 | Set-Content -LiteralPath $dialog.FileName -Encoding UTF8;Set-Status 'Aggregate summary exported. Process names, PIDs, and file paths were excluded.';Show-Notice 'The exported summary contains aggregate CPU and memory-load measurements only. It does not include process names, PIDs, paths, account details, or automatic sharing.'}}finally{$dialog.Dispose()}
})
$script:PerformanceImportButton.Add_Click({
  $dialog=New-Object System.Windows.Forms.OpenFileDialog;$dialog.Filter='Tweak ybx performance summary (*.json)|*.json';$dialog.Title='Compare a manually shared aggregate summary'
  try {
    if($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK){return}
    if((Get-Item -LiteralPath $dialog.FileName -ErrorAction Stop).Length -gt 65536){Show-Notice 'The selected file is larger than the supported summary size.' 'Summary too large' 'Warning';return}
    $rawCapture=Get-Content -LiteralPath $dialog.FileName -Raw | ConvertFrom-Json -ErrorAction Stop
    $incoming=[pscustomobject]@{Schema=[int]$rawCapture.Schema;Profile=[string]$rawCapture.Profile;CapturedAt=[string]$rawCapture.CapturedAt;DurationSeconds=[double]$rawCapture.DurationSeconds;SampleCount=[int]$rawCapture.SampleCount;CpuAverage=[double]$rawCapture.CpuAverage;CpuPeak=[double]$rawCapture.CpuPeak;MemoryLoadAverage=$rawCapture.MemoryLoadAverage;MemoryLoadPeak=$rawCapture.MemoryLoadPeak;VisibleProcessCount=0;TopProcesses=@();Source='Manually imported aggregate summary';Notes='No process-level information was imported.'}
    if(-not (Test-PerformanceCapture $incoming)){Show-Notice 'This file is not a valid Tweak ybx aggregate summary.' 'Summary not accepted' 'Warning';return}
    $script:PerformanceCaptures=@($script:PerformanceCaptures)+@($incoming)
    if($script:PerformanceCaptures.Count -gt 24){$script:PerformanceCaptures=@($script:PerformanceCaptures | Sort-Object {[datetime]$_.CapturedAt} -Descending | Select-Object -First 24)}
    Save-PerformanceHistory $script:PerformanceCaptures;Update-PerformanceDisplay $incoming;Set-Status 'Manual summary imported locally. No network connection was made.'
  } catch {Show-Notice ('Could not read the selected summary. '+$_.Exception.Message) 'Import failed' 'Warning'} finally {$dialog.Dispose()}
})
$script:PerformanceClearButton.Add_Click({if(-not $script:PerformanceCaptures.Count){Set-Status 'There are no saved performance captures to clear.';return};if(-not (Confirm-Action 'Clear performance history' 'Deletes only the local Tweak ybx performance capture file. It does not change Windows settings.')){return};if(Test-Path -LiteralPath $script:PerformanceHistoryFile){Remove-Item -LiteralPath $script:PerformanceHistoryFile -Force};$script:PerformanceCaptures=@();$script:PerformanceProcessList.Items.Clear();$script:PerformanceCpuCard.Value.Text='Not measured yet';$script:PerformanceMemoryCard.Value.Text='Not measured yet';$script:PerformanceRadarCard.Value.Text='Waiting for a capture';$script:PerformanceComparisonLabel.Text='Drift watch: no earlier capture for this profile yet.';Set-Status 'Local performance history cleared.'})
$installTab=New-Tab 'Install'
$script:CatalogIntroLabel=New-Label 'Browse apps and select them for package actions.' 20 10 800 28 10
$installTab.Controls.Add($script:CatalogIntroLabel)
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
function Request-InstallPageLayout {
  if($script:UiZoomBusy -or $script:InstallLayoutBusy -or -not $script:InstallLayoutTimer){return}
  $script:InstallLayoutTimer.Stop()
  $script:InstallLayoutTimer.Start()
}
function Update-InstallPageLayout {
  if($script:UiZoomBusy -or $script:InstallLayoutBusy -or -not $installTab -or -not $script:CatalogViewport -or -not $script:CatalogVScroll -or -not $script:CatalogHScrollTrack -or -not $actionPanel -or -not $categoryFlow){return}
  if($installTab.ClientSize.Width -lt 240 -or $installTab.ClientSize.Height -lt 100){return}
  $scale=1.0;if($script:AppZoom){$scale=$script:AppZoom/100.0}
  $margin=[int](20*$scale);$gap=[Math]::Max(5,[int](10*$scale))
  $available=[Math]::Max(100,($installTab.ClientSize.Width-2*$margin-18))
  $script:InstallLayoutBusy=$true
  $installTab.SuspendLayout()
  try {
    $script:CatalogIntroLabel.Bounds=New-Object System.Drawing.Rectangle($margin,[int](10*$scale),$available,[int](30*$scale))
    $searchWidth=[int][Math]::Min(360*$scale,[Math]::Max(120*$scale,($available*0.32)))
    $zoomButton=[Math]::Max(22,[int](26*$scale));$zoomLabel=[Math]::Max(34,[int](40*$scale))
    $zoomWidth=2*$zoomButton+$zoomLabel+[int](8*$scale)
    $zoomX=$margin+$available-$zoomWidth
    $toolbarY=[int](45*$scale);$toolbarHeight=[Math]::Max(23,[int](28*$scale))
    $script:CatalogSearch.Bounds=New-Object System.Drawing.Rectangle($margin,$toolbarY,$searchWidth,$toolbarHeight)
    $resultX=$margin+$searchWidth+$gap
    $script:CatalogResultsLabel.Bounds=New-Object System.Drawing.Rectangle($resultX,$toolbarY,([Math]::Max(10,($zoomX-$resultX-$gap))),$toolbarHeight)
    $script:CatalogZoomOutButton.Bounds=New-Object System.Drawing.Rectangle($zoomX,$toolbarY,$zoomButton,$zoomButton)
    $script:CatalogZoomLabel.Bounds=New-Object System.Drawing.Rectangle(($zoomX+$zoomButton+2),$toolbarY,$zoomLabel,$zoomButton)
    $script:CatalogZoomLabel.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $script:CatalogZoomInButton.Bounds=New-Object System.Drawing.Rectangle(($zoomX+$zoomButton+$zoomLabel+4),$toolbarY,$zoomButton,$zoomButton)

    $categoryY=[int](80*$scale);$categoryRows=1;$rowWidth=0;$rowHeight=1
    foreach($button in $categoryFlow.Controls) {
      $itemWidth=$button.Width+$button.Margin.Horizontal
      $rowHeight=[Math]::Max($rowHeight,($button.Height+$button.Margin.Vertical))
      if($rowWidth -gt 0 -and ($rowWidth+$itemWidth) -gt $available){$categoryRows++;$rowWidth=0}
      $rowWidth+=$itemWidth
    }
    $categoryHeight=$categoryRows*$rowHeight+[int](4*$scale)
    $categoryFlow.Anchor='None';$categoryFlow.AutoScroll=$false;$categoryFlow.WrapContents=$true
    $categoryFlow.Bounds=New-Object System.Drawing.Rectangle($margin,$categoryY,$available,$categoryHeight)

    $bodyY=$categoryY+$categoryHeight+$gap
    $trackHeight=[Math]::Max(20,[int](22*$scale))
    $bodyHeight=[Math]::Max(120,($installTab.ClientSize.Height-$bodyY-$margin))
    $sideWidth=[Math]::Max(130,[int](185*$scale)+18)
    $gridX=$margin+$sideWidth+$gap;$gridWidth=[Math]::Max(80,($available-$sideWidth-$gap))
    $gridHeight=[Math]::Max(90,($bodyHeight-$trackHeight-[int](4*$scale)))
    $actionPanel.Anchor='None';$actionPanel.AutoScroll=$true
    $actionPanel.Bounds=New-Object System.Drawing.Rectangle($margin,$bodyY,$sideWidth,$bodyHeight)
    $script:CatalogGrid.Anchor='None'
    $script:CatalogGrid.Bounds=New-Object System.Drawing.Rectangle($gridX,$bodyY,$gridWidth,$gridHeight)
    $script:CatalogHScrollTrack.Anchor='None'
    $trackWidth=[Math]::Max(1,($gridWidth-[System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth))
    $script:CatalogHScrollTrack.Bounds=New-Object System.Drawing.Rectangle($gridX,($bodyY+$gridHeight+[int](4*$scale)),$trackWidth,$trackHeight)
    $script:CatalogViewport.Anchor='None';$script:CatalogVScroll.Anchor='None'
    $script:CatalogHScrollTrack.BringToFront()
  } finally {$installTab.ResumeLayout($false);$script:InstallLayoutBusy=$false}
  Set-CatalogGridLayout
}

$script:CatalogZoomOutButton.Add_Click({Set-CatalogZoom -10})
$script:CatalogZoomInButton.Add_Click({Set-CatalogZoom 10})
$categoryFlow=New-Object System.Windows.Forms.FlowLayoutPanel
$categoryFlow.Location=New-Object System.Drawing.Point(20,79);$categoryFlow.Size=New-Object System.Drawing.Size(1050,40)
$categoryFlow.Anchor='None';$categoryFlow.WrapContents=$true;$categoryFlow.AutoScroll=$false;$categoryFlow.FlowDirection='LeftToRight'
$installTab.Controls.Add($categoryFlow)
$script:InstallLayoutTimer=New-Object System.Windows.Forms.Timer
$script:InstallLayoutTimer.Interval=140
$script:InstallLayoutTimer.Add_Tick({$script:InstallLayoutTimer.Stop();Update-InstallPageLayout})
$script:Form.Add_FormClosed({if($script:InstallLayoutTimer){$script:InstallLayoutTimer.Stop();$script:InstallLayoutTimer.Dispose()}})
$installTab.Add_SizeChanged({Request-InstallPageLayout})
$script:Form.Add_SizeChanged({Request-InstallPageLayout})
$script:Form.Add_Shown({$null=$script:Form.BeginInvoke([Action]{Update-InstallPageLayout})})
$script:Form.Add_Shown({Register-DarkScrollbarHosts $script:Form;Sync-DarkScrollbars;$script:DarkScrollbarTimer.Start()})
$script:CatalogCategoryButtons=@{}
$script:CatalogCategories=@('All','Browsers','Communications','Development','Document','Games','Microsoft Tools','Microsoft AI','Multimedia Tools','Pro Tools','Selfhosted Tools','Utilities')
foreach($category in $script:CatalogCategories) {
  $categoryLabel=$category
  switch($category){'Communications'{$categoryLabel='Comms'};'Document'{$categoryLabel='Documents'};'Microsoft Tools'{$categoryLabel='MS Tools'};'Microsoft AI'{$categoryLabel='MS AI'};'Multimedia Tools'{$categoryLabel='Multimedia'};'Selfhosted Tools'{$categoryLabel='Selfhosted'}}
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
Request-InstallPageLayout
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
$script:CatalogHScroll.Add_ValueChanged({if($script:CatalogScrollBusy -or $script:CatalogLayoutBusy){return};Apply-CatalogGridScroll;Load-VisibleCatalogIcons;if($script:CatalogHScrollTrack){$script:CatalogHScrollTrack.Invalidate()}})
$script:CatalogVScroll.Add_ValueChanged({if($script:CatalogScrollBusy -or $script:CatalogLayoutBusy){return};Apply-CatalogGridScroll;Load-VisibleCatalogIcons})
$script:CatalogHScroll.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogVScroll.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogViewport.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogContent.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogGrid.Add_MouseWheel({param($sender,$eventArgs)Invoke-CatalogWheel $sender $eventArgs})
$script:CatalogGrid.Add_SizeChanged({Request-InstallPageLayout})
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
$script:SafetyFusePanel=New-Object System.Windows.Forms.Panel;$script:SafetyFusePanel.Location=New-Object System.Drawing.Point(22,510);$script:SafetyFusePanel.Size=New-Object System.Drawing.Size(1038,48);$script:SafetyFusePanel.BackColor=[System.Drawing.Color]::FromArgb(31,39,52);$script:SafetyFusePanel.Visible=$true
$script:SafetyFusePanel.Add_Paint({param($sender,$eventArgs)$pen=New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(51,67,88),1);try{$eventArgs.Graphics.DrawRectangle($pen,0,0,($sender.ClientSize.Width-1),($sender.ClientSize.Height-1))}finally{$pen.Dispose()}})
$script:SafetyFuseStateLabel=New-Label 'Safety fuse is ready. Applied tweaks can be reviewed for 60 seconds and automatically reverted unless kept.' 12 6 660 34 9
$script:SafetyFuseCountdownLabel=New-Label 'Not active' 685 11 190 24 9;$script:SafetyFuseCountdownLabel.ForeColor=[System.Drawing.Color]::FromArgb(255,194,112)
$script:SafetyFuseKeepButton=New-Button 'Keep' 885 8 65;$script:SafetyFuseKeepButton.Enabled=$false
$script:SafetyFuseUndoButton=New-Button 'Undo now' 960 8 75;$script:SafetyFuseUndoButton.Enabled=$false
$script:SafetyFusePanel.Controls.AddRange([System.Windows.Forms.Control[]]@($script:SafetyFuseStateLabel,$script:SafetyFuseCountdownLabel,$script:SafetyFuseKeepButton,$script:SafetyFuseUndoButton));$tweaksTab.Controls.Add($script:SafetyFusePanel)
$script:SafetyFuseTimer=New-Object System.Windows.Forms.Timer;$script:SafetyFuseTimer.Interval=1000
$script:SafetyFuseTimer.Add_Tick({$script:SafetyFuseSeconds--;if($script:SafetyFuseSeconds -le 0){$script:SafetyFuseTimer.Stop();Stop-SafetyFuse 'Undo'}else{$script:SafetyFuseCountdownLabel.Text=('Auto-revert in {0} seconds unless you keep this trial.' -f $script:SafetyFuseSeconds)}})
$script:SafetyFuseKeepButton.Add_Click({Stop-SafetyFuse 'Keep'})
$script:SafetyFuseUndoButton.Add_Click({Stop-SafetyFuse 'Undo'})
$script:Form.Add_FormClosing({$script:FormClosingNow=$true;if($script:SafetyFuseSnapshot){$script:SafetyFuseTimer.Stop();Stop-SafetyFuse 'Undo'}})
  $tweaksTab.Controls.Add((New-Label 'Gaming and privacy setup' 22 574 240 24 11))
  $gamingSetupButton=New-Button 'Apply gaming and privacy setup' 22 606 245
  $restoreGamingSetupButton=New-Button 'Restore previous values' 280 606 205
  $gamingSetupButton.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)
  $tweaksTab.Controls.AddRange([System.Windows.Forms.Control[]]@($gamingSetupButton,$restoreGamingSetupButton))
  $tweaksTab.Controls.Add((New-Label 'Applies all five settings together. Restore returns them to the values saved before the first application.' 22 650 1020 34 9))
  $tweaksTab.Controls.Add((New-Label 'Special settings' 22 692 160 24 11))
  $tweaksTab.Controls.Add((New-Label 'MPO display mode' 22 724 120 28 9))
$mpoMode=New-Object System.Windows.Forms.ComboBox
$mpoMode.DropDownStyle='DropDownList';[void]$mpoMode.Items.AddRange([object[]]@('Enabled (Windows default)','Disabled (Compatibility)','Fully Disabled'));$mpoMode.SelectedIndex=-1
$mpoMode.BackColor=[System.Drawing.Color]::FromArgb(35,42,54);$mpoMode.ForeColor=[System.Drawing.Color]::White
  $mpoMode.Location=New-Object System.Drawing.Point(145,720);$mpoMode.Size=New-Object System.Drawing.Size(235,30);$tweaksTab.Controls.Add($mpoMode)
  $mpoButton=New-Button 'Apply MPO mode' 392 716 160;$tweaksTab.Controls.Add($mpoButton)
  $ultimateEnable=New-Button 'Enable Ultimate Performance' 570 716 220;$ultimateDisable=New-Button 'Remove Tweak ybx plan' 805 716 205
$tweaksTab.Controls.AddRange([System.Windows.Forms.Control[]]@($ultimateEnable,$ultimateDisable))
  $tweaksTab.Controls.Add((New-Label 'MPO can affect display behavior; restart may be needed. Ultimate Performance is intended for plugged-in desktops and can increase power use and heat.' 22 758 1030 34 9))
  $tweaksTab.Controls.Add((New-Label 'Brave AI and News' 22 806 240 24 11))
  $tweaksTab.Controls.Add((New-Label 'One action saves and verifies policies for Brave Leo AI Chat and Brave News. Then choose Brave Menu > Exit, reopen Brave, and confirm at brave://policy. Restore the saved values here.' 22 836 1030 42 9))
  $braveCleanupButton=New-Button 'Disable Brave AI & News' 22 886 205
  $restoreBraveButton=New-Button 'Restore Brave settings' 240 886 205
  $braveCleanupButton.BackColor=[System.Drawing.Color]::FromArgb(37,99,170)
  $tweaksTab.Controls.AddRange([System.Windows.Forms.Control[]]@($braveCleanupButton,$restoreBraveButton))
  $gamingSetupButton.Add_Click({Apply-Tweaks $script:GamingSetupKeys})
  $restoreGamingSetupButton.Add_Click({Restore-GamingSetup})
$braveCleanupButton.Add_Click({Apply-BraveCleanup})
$restoreBraveButton.Add_Click({Restore-BraveCleanup})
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
$script:PerformanceCaptureWorker={
  param([string]$Profile,[int]$DurationSeconds)
  $ErrorActionPreference='Stop';$DurationSeconds=[Math]::Max(2,[Math]::Min(60,$DurationSeconds));$coreCount=[Math]::Max(1,[Environment]::ProcessorCount);$memoryApi=$false
  try {
    if(-not ('YbxPerfMemoryStatus' -as [type])) {
      Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class YbxPerfMemoryStatus {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Auto)]
  public sealed class MemoryStatus {
    public uint Length; public uint Load; public ulong TotalPhysical; public ulong AvailablePhysical;
    public ulong TotalPageFile; public ulong AvailablePageFile; public ulong TotalVirtual; public ulong AvailableVirtual; public ulong AvailableExtendedVirtual;
    public MemoryStatus() { Length=(uint)Marshal.SizeOf(typeof(MemoryStatus)); }
  }
  [DllImport("kernel32.dll", SetLastError=true)] [return: MarshalAs(UnmanagedType.Bool)]
  private static extern bool GlobalMemoryStatusEx([In, Out] MemoryStatus status);
  public static int GetLoad() { var status=new MemoryStatus(); return GlobalMemoryStatusEx(status) ? (int)status.Load : -1; }
}
'@ -ErrorAction Stop
    }
    $memoryApi=$true
  } catch { $memoryApi=$false }
  function Get-YbxPerfMemoryLoad { if(-not $memoryApi){return $null};try{$value=[YbxPerfMemoryStatus]::GetLoad();if($value -ge 0 -and $value -le 100){return $value}}catch{};return $null }
  function Get-YbxPerfProcessSnapshot {
    $items=@{}
    foreach($process in @(Get-Process -ErrorAction SilentlyContinue)) {
      try {$id=[int]$process.Id;$name=[string]$process.ProcessName;$cpu=[double]$process.TotalProcessorTime.TotalMilliseconds;$ws=[long]$process.WorkingSet64;$private=[long]$process.PrivateMemorySize64;$items[[string]$id]=@{Id=$id;Name=$name;CpuMs=$cpu;WorkingSet=$ws;PrivateBytes=$private}} catch {} finally {try{$process.Dispose()}catch{}}
    }
    return $items
  }
  $startedAt=[DateTime]::UtcNow;$watch=[Diagnostics.Stopwatch]::StartNew();$first=Get-YbxPerfProcessSnapshot;$previous=$first;$stats=@{};$cpuSamples=New-Object System.Collections.ArrayList;$memorySamples=New-Object System.Collections.ArrayList
  $memoryLoad=Get-YbxPerfMemoryLoad;if($null -ne $memoryLoad){[void]$memorySamples.Add([int]$memoryLoad)};$sampleCount=0
  while($watch.Elapsed.TotalSeconds -lt $DurationSeconds) {
    Start-Sleep -Milliseconds 900;$current=Get-YbxPerfProcessSnapshot;$elapsedMs=[Math]::Max(1.0,($watch.Elapsed.TotalMilliseconds-([double]$sampleCount*900.0)));$totalCpuMs=0.0
    foreach($id in $current.Keys) {
      $item=$current[$id]
      if(-not $stats.ContainsKey($id)) {$startWs=[long]$item.WorkingSet;$startPrivate=[long]$item.PrivateBytes;if($first.ContainsKey($id)){$startWs=[long]$first[$id].WorkingSet;$startPrivate=[long]$first[$id].PrivateBytes};$stats[$id]=@{Id=[int]$item.Id;Name=[string]$item.Name;StartWorkingSet=$startWs;EndWorkingSet=[long]$item.WorkingSet;PeakWorkingSet=[long]$item.WorkingSet;StartPrivate=$startPrivate;EndPrivate=[long]$item.PrivateBytes;CpuMs=0.0}}
      $stat=$stats[$id];$stat.EndWorkingSet=[long]$item.WorkingSet;$stat.EndPrivate=[long]$item.PrivateBytes;$stat.PeakWorkingSet=[Math]::Max([long]$stat.PeakWorkingSet,[long]$item.WorkingSet)
      if($previous.ContainsKey($id) -and $previous[$id].Name -eq $item.Name) {$delta=[double]$item.CpuMs-[double]$previous[$id].CpuMs;if($delta -ge 0){$stat.CpuMs+=$delta;$totalCpuMs+=$delta}}
    }
    [void]$cpuSamples.Add([Math]::Round([Math]::Min(100.0,($totalCpuMs/($elapsedMs*$coreCount))*100.0),2));$memoryLoad=Get-YbxPerfMemoryLoad;if($null -ne $memoryLoad){[void]$memorySamples.Add([int]$memoryLoad)};$previous=$current;$sampleCount++
  }
  $watch.Stop();$duration=[Math]::Max(1.0,$watch.Elapsed.TotalSeconds);$chosen=@{}
  foreach($item in @($stats.Values | Sort-Object CpuMs -Descending | Select-Object -First 6)+@($stats.Values | Sort-Object PeakWorkingSet -Descending | Select-Object -First 6)){$chosen[[string]$item.Id]=$item}
  $top=@();foreach($item in @($chosen.Values | Sort-Object PeakWorkingSet -Descending)){$top+=@{Name=[string]$item.Name;AverageCpu=[Math]::Round(([double]$item.CpuMs/($duration*$coreCount))*100.0,2);StartWorkingSetMB=[Math]::Round(([double]$item.StartWorkingSet/1MB),1);EndWorkingSetMB=[Math]::Round(([double]$item.EndWorkingSet/1MB),1);PeakWorkingSetMB=[Math]::Round(([double]$item.PeakWorkingSet/1MB),1);GrowthMB=[Math]::Round((([double]$item.EndWorkingSet-[double]$item.StartWorkingSet)/1MB),1)}}
  $cpuAvg=0.0;$cpuPeak=0.0;if($cpuSamples.Count){$cpuAvg=[Math]::Round((($cpuSamples|Measure-Object -Average).Average),2);$cpuPeak=[Math]::Round((($cpuSamples|Measure-Object -Maximum).Maximum),2)}
  $memAvg=$null;$memPeak=$null;if($memorySamples.Count){$memAvg=[Math]::Round((($memorySamples|Measure-Object -Average).Average),1);$memPeak=[int](($memorySamples|Measure-Object -Maximum).Maximum)}
  [pscustomobject]@{Schema=1;Profile=$Profile;CapturedAt=$startedAt.ToString('o');DurationSeconds=[Math]::Round($duration,1);SampleCount=$sampleCount;CpuAverage=$cpuAvg;CpuPeak=$cpuPeak;MemoryLoadAverage=$memAvg;MemoryLoadPeak=$memPeak;VisibleProcessCount=$first.Count;TopProcesses=@($top);Source='Tweak ybx local process sampling';Notes='CPU is estimated from accessible process CPU-time deltas and normalized by logical processor count. Working set is process memory, not unique physical RAM. Windows memory-load data may be unavailable.'}
}
function Get-PerformanceAssessment($Capture) {
  if(-not $Capture -or [int]$Capture.SampleCount -lt 1){return 'No valid sample was captured.'}
  $cpuHot=([double]$Capture.CpuAverage -ge 80 -and [double]$Capture.CpuPeak -ge 95);$ramKnown=$null -ne $Capture.MemoryLoadAverage;$ramHot=$ramKnown -and [double]$Capture.MemoryLoadAverage -ge 90
  if($cpuHot -and $ramHot){return 'CPU and system memory were both heavily used during this sample. This is a clue, not proof of the cause.'}
  if($cpuHot){return 'High CPU use appeared during this sample. Review the process list and repeat under the same workload.'}
  if($ramHot){return 'System memory use was high during this sample. Review the process list and repeat under the same workload.'}
  if(-not $ramKnown){return 'No sustained CPU pressure was detected. System memory, GPU, disk latency, and frame time were not fully available here.'}
  return 'No strong CPU or memory pressure appeared in this short sample. This does not rule out GPU, disk, driver, heat, or game-specific issues.'
}
function Compare-PerformanceCaptures($Capture,[object[]]$History) {
  $baseline=@($History | Where-Object {$_.Profile -eq $Capture.Profile -and $_.CapturedAt -ne $Capture.CapturedAt} | Sort-Object {[datetime]$_.CapturedAt} -Descending | Select-Object -First 1)
  if(-not $baseline.Count){return $null};$previous=$baseline[0]
  return [pscustomobject]@{CapturedAt=[string]$previous.CapturedAt;CpuDelta=[Math]::Round(([double]$Capture.CpuAverage-[double]$previous.CpuAverage),2);MemoryDelta=$(if($null -ne $Capture.MemoryLoadAverage -and $null -ne $previous.MemoryLoadAverage){[Math]::Round(([double]$Capture.MemoryLoadAverage-[double]$previous.MemoryLoadAverage),1)}else{$null})}
}
function Test-PerformanceCapture($Capture) {
  try {
    if([int]$Capture.Schema -ne 1 -or [string]$Capture.Profile -notin @('Idle desktop','Gaming','Gaming + voice chat','Gaming + streaming','Custom workload')){return $false}
    $capturedAt=[datetime]::MinValue;if(-not [datetime]::TryParse([string]$Capture.CapturedAt,[ref]$capturedAt)){return $false}
    $cpuAvg=[double]$Capture.CpuAverage;$cpuPeak=[double]$Capture.CpuPeak
    if([double]::IsNaN($cpuAvg) -or [double]::IsInfinity($cpuAvg) -or [double]::IsNaN($cpuPeak) -or [double]::IsInfinity($cpuPeak) -or $cpuAvg -lt 0 -or $cpuAvg -gt $cpuPeak -or $cpuPeak -gt 100){return $false}
    if([int]$Capture.SampleCount -lt 1 -or [int]$Capture.SampleCount -gt 100 -or [double]$Capture.DurationSeconds -lt 1 -or [double]$Capture.DurationSeconds -gt 60){return $false}
    if($null -ne $Capture.MemoryLoadAverage -and ([double]$Capture.MemoryLoadAverage -lt 0 -or [double]$Capture.MemoryLoadAverage -gt 100)){return $false}
    if($null -ne $Capture.MemoryLoadPeak -and ([int]$Capture.MemoryLoadPeak -lt 0 -or [int]$Capture.MemoryLoadPeak -gt 100)){return $false}
    return $true
  } catch {return $false}
}
function New-PrivatePerformanceSummary($Capture) {
  if(-not (Test-PerformanceCapture $Capture)) { throw 'The capture is incomplete and cannot be exported.' }
  return [pscustomobject]@{Schema=1;Profile=[string]$Capture.Profile;CapturedAt=[string]$Capture.CapturedAt;DurationSeconds=[double]$Capture.DurationSeconds;SampleCount=[int]$Capture.SampleCount;CpuAverage=[double]$Capture.CpuAverage;CpuPeak=[double]$Capture.CpuPeak;MemoryLoadAverage=$Capture.MemoryLoadAverage;MemoryLoadPeak=$Capture.MemoryLoadPeak;VisibleProcessCount=[int]$Capture.VisibleProcessCount;TopProcesses=@();Source='Tweak ybx aggregate performance summary';Notes='Process-level names, PIDs, paths, and account details were excluded.'}
}
$script:OverlayConflictWorker={
  $rules=@(@{Pattern='^(obs|obs64|streamlabs)$';Name='OBS / Streamlabs capture'},@{Pattern='^(discord)$';Name='Discord overlay'},@{Pattern='^(overwolf|overwolflauncher)$';Name='Overwolf overlay'},@{Pattern='^(gamebar|gamebarftserver|xboxgamebar)$';Name='Xbox Game Bar'},@{Pattern='^(nvcontainer|nvidia share|nvspcaps64)$';Name='NVIDIA overlay'},@{Pattern='^(rtss|rivatunerstatisticsserver)$';Name='RivaTuner overlay'},@{Pattern='^(medal|medalencoder)$';Name='Medal capture'},@{Pattern='^(steelseriesgg|steelseriesengine3)$';Name='SteelSeries capture / overlay'})
  $running=@();foreach($process in @(Get-Process -ErrorAction SilentlyContinue)){try{$running+=@([string]$process.ProcessName)}catch{}finally{try{$process.Dispose()}catch{}}};$found=@()
  foreach($rule in $rules){if(@($running | Where-Object {$_ -match $rule.Pattern}).Count){$found+=@([string]$rule.Name)}}
  [pscustomobject]@{Found=@($found);CheckedAt=(Get-Date).ToUniversalTime().ToString('o');Note=$(if($found.Count -ge 2){'Several capture or overlay tools are open. This may create overlap; it does not prove a conflict.'}elseif($found.Count -eq 1){'One known capture or overlay tool was found. No conflict can be concluded from this alone.'}else{'No listed capture or overlay process was found in this check.'})}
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
$script:DiskShieldSampleWorker={
  try {
    $row=@(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfDisk_PhysicalDisk -ErrorAction Stop | Where-Object {[string]$_.Name -eq '_Total'} | Select-Object -First 1)
    if(-not $row.Count){throw 'Windows did not return the total physical-disk activity counter.'}
    [pscustomobject]@{Available=$true;PercentBusy=[Math]::Max(0,[double]$row[0].PercentDiskTime);QueueLength=[Math]::Max(0,[double]$row[0].AvgDiskQueueLength);LatencyMs=[Math]::Round([Math]::Max(0,[double]$row[0].AvgDisksecPerTransfer)*1000,2);SampledAt=(Get-Date).ToString('o');Error=''}
  } catch {[pscustomobject]@{Available=$false;PercentBusy=0.0;QueueLength=0.0;LatencyMs=0.0;SampledAt=(Get-Date).ToString('o');Error=$_.Exception.Message}}
}
$script:DiskShieldTimer=New-Object System.Windows.Forms.Timer
$script:DiskShieldTimer.Interval=2500
$script:DiskShieldTimer.Add_Tick({
  if(-not $script:DiskShieldSession -or $script:BackgroundJobs.ContainsKey('disk-shield-sample')){return}
  try {$job=Start-Job -ScriptBlock $script:DiskShieldSampleWorker -ErrorAction Stop;$script:BackgroundJobs['disk-shield-sample']=$job;if(-not $script:BackgroundPollTimer.Enabled){$script:BackgroundPollTimer.Start()}}
  catch {[void](Stop-DiskShieldSession -Quiet);$script:DiskShieldStatusLabel.Text=('Disk Shield stopped because its background monitor could not start. '+$_.Exception.Message);Set-Status 'Disk Shield monitor could not start; selected app settings were restored.'}
})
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
      if($name -ne 'disk-shield-sample'){Set-ExecutionActivity $name -Complete -Result 'Failed:'}
      if($name -eq 'temp-scan' -and $script:TempScanButton){$script:TempScanButton.Enabled=$true}
      if($name -eq 'performance-capture' -and $script:PerformanceCaptureButton){$script:PerformanceCaptureButton.Enabled=$true;$script:PerformanceTabStatus.Text='Capture failed. Check the status message and try again.'}
      if($name -eq 'performance-conflicts' -and $script:PerformanceConflictButton){$script:PerformanceConflictButton.Enabled=$true;$script:PerformanceTabStatus.Text='Overlay scan failed. Try again.'}
      if($name -eq 'apps'){$script:AppCountLabel.Text='App inventory could not be loaded.'}
      if($name -like 'package-*'){Add-ChangeHistory 'Package operation' 'Failed' $false $failure}
      elseif($name -in @('temp-clean','shader-clean','driver-remove','uninstall')){$actionLabel=switch($name){'temp-clean'{'Clean temporary files'}'shader-clean'{'Clear DirectX shader cache'}'driver-remove'{'Remove NVIDIA driver packages'}'uninstall'{'Uninstall selected apps'}};Add-ChangeHistory $actionLabel 'Failed' $false $failure}
      if($name -eq 'disk-shield-sample') {[void](Stop-DiskShieldSession -Quiet);$script:DiskShieldStatusLabel.Text=('Disk Shield stopped because disk activity could not be measured. '+$failure);Set-Status 'Disk Shield monitor failed; selected app settings were restored.';continue}
      Set-Status ("Background task '$name' failed. " + $failure)
      continue
    }
    if($name -ne 'disk-shield-sample'){Set-ExecutionActivity $name -Complete -Result 'Completed:'}
    $payload=$output[-1]
    if($name -eq 'disk-shield-sample'){Update-DiskShieldPressure $payload;continue}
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
      'performance-capture' {
        $script:PerformanceCaptureButton.Enabled=$true
        if(-not (Test-PerformanceCapture $payload)){ $script:PerformanceTabStatus.Text='Capture returned incomplete measurements.';Set-Status 'Performance capture returned incomplete data; nothing was saved.';continue }
        $script:PerformanceCaptures=@($script:PerformanceCaptures)+@($payload)
        if($script:PerformanceCaptures.Count -gt 24){$script:PerformanceCaptures=@($script:PerformanceCaptures | Sort-Object {[datetime]$_.CapturedAt} -Descending | Select-Object -First 24)}
        try {Save-PerformanceHistory $script:PerformanceCaptures;Update-PerformanceDisplay $payload;$script:PerformanceTabStatus.Text=('Captured {0} seconds for {1}. Local data only.' -f [Math]::Round([double]$payload.DurationSeconds),$payload.Profile);Set-Status ('Performance capture saved for '+$payload.Profile+'.')} catch {$script:PerformanceTabStatus.Text='Could not save the local capture.';Set-Status ('Performance capture finished, but saving failed: '+$_.Exception.Message)}
      }
      'performance-conflicts' {
        $script:PerformanceConflictButton.Enabled=$true;$script:PerformanceConflictLabel.Text=[string]$payload.Note
        if(@($payload.Found).Count){$script:PerformanceConflictLabel.Text+=(' Detected: '+(@($payload.Found) -join ', ')+'.')}
        $script:PerformanceTabStatus.Text='Overlay check complete. Nothing was closed or changed.';Set-Status 'Overlay scan finished. It reports possible overlap only; it does not prove a conflict.'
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
  [void](Stop-DiskShieldSession -Quiet)
  if($script:BackgroundPollTimer){$script:BackgroundPollTimer.Stop();$script:BackgroundPollTimer.Dispose()}
  if($script:SafetyFuseTimer){$script:SafetyFuseTimer.Stop();$script:SafetyFuseTimer.Dispose()}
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
$script:StartupBefore=New-Label 'Before: waiting for list' 12 25 224 28 9
$script:StartupAfter=New-Label 'After: choose a change' 12 57 224 32 9
$startupSide.Controls.Add($script:StartupBefore);$startupSide.Controls.Add($script:StartupAfter)
$selectStartupButton=New-Button 'Select enabled' 12 98 220
$selectAdobeStartupButton=New-Button 'Select Adobe startup items' 12 136 220
$selectLogitechStartupButton=New-Button 'Select Logitech Download Assistant' 12 174 220
$disableStartupButton=New-Button 'Disable selected' 12 212 220
$restoreStartupButton=New-Button 'Restore selected' 12 250 220
$clearStartupButton=New-Button 'Clear selection' 12 288 220
foreach($startupButton in @($selectStartupButton,$selectAdobeStartupButton,$selectLogitechStartupButton,$disableStartupButton,$restoreStartupButton,$clearStartupButton)) {$startupButton.Size=New-Object System.Drawing.Size(220,34)}
$startupSide.Controls.AddRange([System.Windows.Forms.Control[]]@($selectStartupButton,$selectAdobeStartupButton,$selectLogitechStartupButton,$disableStartupButton,$restoreStartupButton,$clearStartupButton))
$startupSide.Controls.Add((New-Label 'Only current-user Run entries and Startup-folder shortcuts are managed.' 12 330 224 42 8))
$startupTab.Controls.Add((New-Label 'Quick selection only marks matching entries. Review them, then use Disable selected; disabled entries can be restored from this tab.' 20 493 950 34 9))
$script:StartupSearch.Add_TextChanged({$script:StartupSearchTimer.Stop();$script:StartupSearchTimer.Start()})
$refreshStartup.Add_Click({if(Confirm-Action 'Refresh startup list' 'Reads this account current startup entries again. It does not enable or disable anything.') {Refresh-StartupList}})
$selectStartupButton.Add_Click({if(Confirm-Action 'Select enabled startup items' 'Checks startup items currently enabled for this account. It does not disable them.') {foreach($row in $script:StartupList.Items){$row.Checked=[bool]$row.Tag.Enabled};Set-Status 'Enabled startup items selected.'}})
$selectAdobeStartupButton.Add_Click({Select-StartupVendor 'Adobe'})
$selectLogitechStartupButton.Add_Click({Select-StartupVendor 'Logitech'})
$disableStartupButton.Add_Click({Disable-SelectedStartup})
$restoreStartupButton.Add_Click({Restore-SelectedStartup})
$clearStartupButton.Add_Click({if(Confirm-Action 'Clear startup selection' 'Unchecks selected startup rows. It does not change Windows startup settings.') {foreach($row in $script:StartupList.Items){$row.Checked=$false};Set-Status 'Startup selection cleared.'}})

$systemTab=New-Tab 'System'
$script:SystemHeading=New-Label 'System controls' 24 18 600 34 16
$script:SystemHeading.Font=New-Object System.Drawing.Font('Segoe UI Semibold',16,[System.Drawing.FontStyle]::Bold)
$script:SystemHeading.ForeColor=[System.Drawing.Color]::FromArgb(232,240,251)
$script:SystemDescription=New-Label 'Open Windows settings and tools. Changes are made in Windows.' 24 55 800 34 10
$script:SystemDescription.ForeColor=[System.Drawing.Color]::FromArgb(163,180,201)
$systemTab.Controls.AddRange([System.Windows.Forms.Control[]]@($script:SystemHeading,$script:SystemDescription))
$script:SystemLayout=New-Object System.Windows.Forms.Panel
$script:SystemLayout.BackColor=$systemTab.BackColor
$systemTab.Controls.Add($script:SystemLayout)

$startupButton=New-Button 'Startup apps' 0 0 200
$updateButton=New-Button 'Windows Update' 0 0 200
$powerButton=New-Button 'Power settings' 0 0 200
$displayButton=New-Button 'Display settings' 0 0 200
$browserButton=New-Button 'Default browser' 0 0 200
$appearanceButton=New-Button 'Performance options' 0 0 200
$bitlockerButton=New-Button 'BitLocker settings' 0 0 200
$servicesButton=New-Button 'Windows Services' 0 0 200
$networkButton=New-Button 'Network adapters' 0 0 200
$graphicsButton=New-Button 'Graphics settings' 0 0 200
$backgroundButton=New-Button 'Background apps' 0 0 200
$resumeButton=New-Button 'Cross-device Resume' 0 0 200
$activityButton=New-Button 'Activity history' 0 0 200
$notificationsButton=New-Button 'Notifications' 0 0 200

$systemIcons=@(
  @{Button=$startupButton;Icon='Startup'},@{Button=$updateButton;Icon='Maintenance'},
  @{Button=$browserButton;Icon='Browser'},@{Button=$powerButton;Icon='Startup'},
  @{Button=$displayButton;Icon='System'},@{Button=$appearanceButton;Icon='CPU'},
  @{Button=$bitlockerButton;Icon='Lock'},@{Button=$servicesButton;Icon='Tools'},
  @{Button=$networkButton;Icon='Network'},@{Button=$graphicsButton;Icon='GPU'},
  @{Button=$backgroundButton;Icon='Apps'},@{Button=$resumeButton;Icon='Startup'},
  @{Button=$activityButton;Icon='History'},@{Button=$notificationsButton;Icon='System'}
)
foreach($item in $systemIcons) {
  $button=$item.Button
  $button.Image=Get-UiGlyphImage $item.Icon 30
  $button.TextImageRelation=[System.Windows.Forms.TextImageRelation]::ImageBeforeText
  $button.ImageAlign=[System.Drawing.ContentAlignment]::MiddleLeft
  $button.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
  $button.Padding=New-Object System.Windows.Forms.Padding(10,0,8,0)
  $button.BackColor=[System.Drawing.Color]::FromArgb(35,46,62)
  $button.FlatAppearance.BorderColor=[System.Drawing.Color]::FromArgb(65,84,109)
  $button.Font=New-Object System.Drawing.Font('Segoe UI Semibold',10)
  $script:SystemLayout.Controls.Add($button)
}
$script:SystemGroups=New-Object System.Collections.ArrayList
foreach($group in @(
  @{Title='Windows preferences';Buttons=@($startupButton,$updateButton,$browserButton)},
  @{Title='Device and performance';Buttons=@($powerButton,$displayButton,$appearanceButton,$graphicsButton)},
  @{Title='App activity';Buttons=@($backgroundButton,$resumeButton,$activityButton,$notificationsButton)},
  @{Title='System tools';Buttons=@($bitlockerButton,$servicesButton,$networkButton)}
)) {
  $label=New-Label $group.Title 0 0 300 26 10
  $label.Font=New-Object System.Drawing.Font('Segoe UI Semibold',10,[System.Drawing.FontStyle]::Bold)
  $label.ForeColor=[System.Drawing.Color]::FromArgb(158,180,207)
  $script:SystemLayout.Controls.Add($label)
  [void]$script:SystemGroups.Add(@{Label=$label;Buttons=$group.Buttons})
}
function Update-SystemPageLayout {
  if($script:UiZoomBusy -or $script:SystemLayoutBusy -or -not $script:SystemGroups -or -not $systemTab){return}
  $scale=1.0;if($script:AppZoom){$scale=$script:AppZoom/100.0}
  $margin=[int](24*$scale);$gap=[int](10*$scale)
  $available=$systemTab.ClientSize.Width-2*$margin-18
  if($available -lt 140){return}
  $columns=3
  if($available -lt (3*205+2*10)*$scale){$columns=2}
  if($available -lt (2*205+10)*$scale){$columns=1}
  $cellWidth=[int][Math]::Floor(($available-($columns-1)*$gap)/[double]$columns)
  $cellHeight=[int](52*$scale);$labelHeight=[int](26*$scale)
  $script:SystemLayoutBusy=$true
  try {
    $script:SystemHeading.Bounds=New-Object System.Drawing.Rectangle($margin,[int](18*$scale),$available,[int](34*$scale))
    $script:SystemDescription.Bounds=New-Object System.Drawing.Rectangle($margin,[int](54*$scale),$available,[int](36*$scale))
    $script:SystemLayout.Location=New-Object System.Drawing.Point($margin,[int](100*$scale))
    $y=0
    foreach($group in $script:SystemGroups) {
      $group.Label.Bounds=New-Object System.Drawing.Rectangle(0,$y,$available,$labelHeight)
      $y+=$labelHeight+[int](5*$scale)
      for($i=0;$i -lt $group.Buttons.Count;$i++) {
        $column=$i % $columns;$row=[int][Math]::Floor($i/[double]$columns)
        $group.Buttons[$i].Bounds=New-Object System.Drawing.Rectangle(($column*($cellWidth+$gap)),($y+$row*($cellHeight+$gap)),$cellWidth,$cellHeight)
      }
      $rows=[int][Math]::Ceiling($group.Buttons.Count/[double]$columns)
      $y+=$rows*($cellHeight+$gap)+[int](12*$scale)
    }
    $script:SystemLayout.Size=New-Object System.Drawing.Size($available,[Math]::Max(1,$y))
  } finally {$script:SystemLayoutBusy=$false}
}
$systemTab.Add_SizeChanged({Update-SystemPageLayout})
Update-SystemPageLayout
$startupButton.Add_Click({Open-SettingsAfterConfirm 'Open Startup apps' 'Opens the Windows page where you can review which apps start with Windows. No startup item is changed here.' 'ms-settings:startupapps' 'Opened Startup apps settings.'})
$updateButton.Add_Click({Open-SettingsAfterConfirm 'Open Windows Update' 'Opens the Windows Update page. No update is installed by opening this page.' 'ms-settings:windowsupdate' 'Opened Windows Update settings.'})
$powerButton.Add_Click({Open-SettingsAfterConfirm 'Open Power settings' 'Opens Windows power and sleep options. No power setting is changed by opening this page.' 'ms-settings:powersleep' 'Opened Power settings.'})
$displayButton.Add_Click({Open-SettingsAfterConfirm 'Open Display settings' 'Opens Windows display options. No display setting is changed by opening this page.' 'ms-settings:display' 'Opened Display settings.'})
$browserButton.Add_Click({Open-SettingsAfterConfirm 'Open Default apps' 'Opens Windows default app settings so you can choose your preferred browser.' 'ms-settings:defaultapps' 'Opened default app settings.'})
$appearanceButton.Add_Click({if(Confirm-Action 'Adjust visual performance' 'Opens Windows Performance Options, where you can adjust animations, shadows, and other visual effects yourself. This button does not change them.') {Start-Process 'SystemPropertiesPerformance.exe';Set-Status 'Opened Windows Performance Options.'}})
$bitlockerButton.Add_Click({if(Confirm-Action 'Review BitLocker settings' 'Opens the Windows drive-encryption management page. Tweak ybx will not decrypt drives or remove recovery protectors. Decryption can expose your files if the device is lost.') {Start-Process 'control.exe' -ArgumentList '/name Microsoft.BitLockerDriveEncryption';Set-Status 'Opened BitLocker management.'}})
$servicesButton.Add_Click({if(Confirm-Action 'Review Windows services' 'Opens the Services console for review. Changing Windows services can disable updates, networking, audio, printing, or sign-in. Tweak ybx does not change any service here.') {Start-Process 'services.msc';Set-Status 'Opened Windows Services.'}})
$networkButton.Add_Click({if(Confirm-Action 'Review network adapters' 'Opens Network Connections. Disabling IPv6 or changing adapter properties can disrupt internet access, VPNs, or local network features. Tweak ybx does not change adapter settings here.') {Start-Process 'ncpa.cpl';Set-Status 'Opened Network Connections.'}})
foreach($link in @(
  @{Button=$graphicsButton;Title='Graphics settings';Description='Review Windows graphics options, including optimizations for windowed games on supported systems.';Destination='ms-settings:display-advancedgraphics'},
  @{Button=$backgroundButton;Title='Background apps';Description='Open Installed apps. For a supported app, choose its menu, Advanced options, then Background apps permissions.';Destination='ms-settings:appsfeatures'},
  @{Button=$resumeButton;Title='Cross-device Resume';Description='Open Windows app settings, then Apps > Resume to choose supported apps that can continue activity from another device.';Destination='ms-settings:appsfeatures'},
  @{Button=$activityButton;Title='Activity history';Description='Review Windows activity history options. Availability depends on your Windows version.';Destination='ms-settings:privacy-activityhistory'},
  @{Button=$notificationsButton;Title='Notifications';Description='Review Windows notifications and choose which apps can send them.';Destination='ms-settings:notifications'}
)) {
  $link.Button.Tag=$link
  $link.Button.Add_Click({param($sender,$eventArgs) Open-WindowsFeaturePage $sender.Tag})
}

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
$storageButton=New-Button 'Open Storage settings' 304 410 220
$maintenanceTab.Controls.Add($storageButton)
$storageButton.Add_Click({Open-WindowsFeaturePage @{Title='Storage settings';Description='Review storage usage and Storage Sense options in Windows. Opening this page does not delete files.';Destination='ms-settings:storagesense'}})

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
Set-TabHeaderLayout
Update-OverviewLayout
Update-SystemPageLayout
Update-InstallPageLayout
$script:AppZoomMetrics=New-Object System.Collections.ArrayList
foreach($page in $script:TabPages){$page.AutoScroll=$true;if($page -eq $installTab){$page.AutoScrollPosition=New-Object System.Drawing.Point(0,0);$page.HorizontalScroll.Enabled=$false};Save-AppZoomMetrics $page}
$script:DarkScrollbarTimer=New-Object System.Windows.Forms.Timer
$script:DarkScrollbarTimer.Interval=120
$script:DarkScrollbarTimer.Add_Tick({Sync-DarkScrollbars})
$script:Form.Add_FormClosed({if($script:GameGovernorTimer){$script:GameGovernorTimer.Stop();$script:GameGovernorTimer.Dispose()};if($script:DiskShieldTimer){$script:DiskShieldTimer.Stop();$script:DiskShieldTimer.Dispose()};if($script:DarkScrollbarTimer){$script:DarkScrollbarTimer.Stop();$script:DarkScrollbarTimer.Dispose()}})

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
Recover-PendingSafetyFuse
$script:Form.Add_Shown({Restore-PendingGameGovernorSession;Restore-PendingDiskShieldSession;$script:GameGovernorTimer.Start()})
[void]$script:Form.ShowDialog()
