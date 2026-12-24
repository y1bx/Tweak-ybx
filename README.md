# Tweak ybx

An English-language PowerShell desktop assistant for reviewing Windows settings, managing startup entries and apps, cleaning selected temporary caches, and inspecting older NVIDIA display-driver packages.

> **Before you start:** Read each confirmation carefully. This app can make system changes when you approve them. A restore point cannot recover uninstalled apps or deleted files. No tweak guarantees a measurable speed increase.

## Layout and zoom

The System page groups its controls into evenly sized rows for Windows preferences, device and performance settings, and system tools. The layout adapts to the window width. The Install page reflows its cards when the window or zoom changes, and keeps scrolling available for the catalog.

## Latest update

Version **1.0.58** adds **YBX Game Governor**, which saves per-game profiles and applies reversible graphics, power, game-priority, and selected background-app rules. It can wait for sustained CPU or memory pressure before applying background limits and runs a separate hidden monitor to restore the session when the game exits. The Performance page now uses a shorter name. Version **1.0.57** draws custom scrollbars with an app-colored track and darker thumb. Version **1.0.56** tested Windows dark scrollbar theming. Version **1.0.55** enlarges the What's new window to fit the available screen and adds scrolling so every update stays readable. Version **1.0.54** fixes startup in Windows PowerShell 5.1. Version **1.0.53** added local CPU and memory sampling, same-profile comparisons, background-process review, RAM-growth observations, and overlay checks. A 60-second safety fuse offers **Keep** or **Undo** after a selected tweak batch. Aggregate summaries can be exported or manually imported for comparison. Copilot apps remain available in Install under **MS AI**; the separate Windows AI page remains removed. Existing one-button Gaming and privacy setup, Brave cleanup, and startup controls remain available.

## Screenshots

These are screenshots supplied by the project owner from Tweak ybx.

### Overview
![Tweak ybx Overview](docs/images/overview.png)

### Install
Browse the catalog, search by app name or description, filter by category, save favorites from an app card's right-click menu, and select multiple apps for a package action.
![Tweak ybx Install](docs/images/install.png)

### Tweaks
![Tweak ybx Tweaks](docs/images/tweaks.png)
![Tweak ybx Tweaks lower options](docs/images/tweaks-lower.png)

### Apps
![Tweak ybx Apps](docs/images/apps.png)

### Startup
![Tweak ybx Startup](docs/images/startup.png)

The local command-path column is hidden in this screenshot for privacy.

### System
![Tweak ybx System](docs/images/system.png)

### Optional tools
![Tweak ybx Tools](docs/images/tools.png)

### NVIDIA driver review
![Tweak ybx GPU Drivers](docs/images/gpu-drivers.png)

### Maintenance
![Tweak ybx Maintenance](docs/images/maintenance.png)

### Recovery
![Tweak ybx Recovery](docs/images/recovery.png)

### History
![Tweak ybx History](docs/images/history.png)

## Quick start

### One-command launch

Open PowerShell and paste this single line. This short command downloads the latest launcher, app script, logo, icon, and app catalog to your temporary folder, then starts Tweak ybx. No folder navigation or ZIP extraction is needed:

```powershell
irm https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/Launch-Tweak-ybx.ps1 | iex
```

The command uses `iex` to start the small launcher script from this project's GitHub repository. The launcher downloads the app script into your temporary folder and checks its PowerShell syntax. Tweak ybx displays a Yes/No permission question every time it starts. If it is not already elevated, choosing Yes also triggers the Windows UAC prompt. The Windows account must be an administrator or provide administrator credentials; declining either prompt stops the app from opening. Administrator rights still cannot override Windows component protection or organization policies. The execution-policy bypass applies to that PowerShell process only; it does not change the computer's permanent policy. You can review the [PowerShell source](PC-Tweak-Assistant.ps1) before running it.

### Run from the downloaded ZIP

1. Choose **Code → Download ZIP**.
2. Right-click the ZIP, choose **Extract All**, and open the extracted folder. Do not run the script from inside the ZIP preview.
3. Double-click `Run-Tweak-ybx.bat`.
4. Read the explanation before each action. Approve the Windows Administrator prompt only when you intend to apply a system-level action.

The launcher starts Windows PowerShell with an execution-policy bypass scoped to that process. It does not change the computer's permanent PowerShell policy, download a remote script, or run `iex`.

## Features

### Install

Includes **241 catalog entries**, organized by category with search and multi-selection. Availability depends on the package manager and Windows version. Each entry provides an app name, description, package ID, and publisher icon or initials fallback. Icons are cached locally. Right-click a card to add or remove it from favorites. **Show installed apps** uses the app inventory already loaded by the app; it does not start another synchronous inventory scan. **Check for updates** asks WinGet for installed packages with updates, then shows matching catalog entries under **Updates only**. This update filter requires WinGet and only covers catalog entries with matching WinGet IDs.

Choose **WinGet** or **Chocolatey**, then install, upgrade, uninstall the selected catalog entries, or upgrade all packages known to the chosen manager. Actions run in the background so the main window remains responsive. The fixed execution area shows the operation and elapsed time, then reports success or failure and writes the result to local history. **Update all** may update applications beyond this catalog. Some apps have no ID for one selected package manager and will be skipped. Edge and selected Windows runtime packages are protected from catalog uninstallation; the installed-app management tab also protects Edge and core Windows components. The catalog includes app names, descriptions, categories, package-manager IDs, and publisher links; application icons load from publisher sites.

### Overview

Shows Windows edition/version, processor, graphics adapter, memory, free space on the Windows drive, detected installed-app count, and enabled current-user startup count. **Refresh dashboard** rereads the information.

### YBX Game Governor

Choose the game's executable, refresh the running-app list, and check only the background apps you want to manage. Save a local profile or click **Launch with profile** to save it and start the game. The app records the settings it can read before making changes.

- **Graphics preference** saves Windows' per-app choice for Windows decides, power saving, or high performance. The choice may have no effect on a PC with only one graphics adapter.
- **Temporary power plan** selects an existing power plan for the game and restores the previous active plan at the end. **Use plan only while plugged in** switches back to the old plan when a laptop goes onto battery.
- **Raise game priority one step** uses Above Normal, never Realtime.
- **Lower selected app priority**, **EcoQoS**, and **Lower selected app memory priority** apply only to checked, non-Windows user apps. **Optional CPU cap per app** uses a Windows job limit for each checked process. Caps can slow those apps, and some apps or nested job restrictions may reject a change.
- **Wait for CPU >70% or RAM >85%** is on by default. The background rules wait for three consecutive two-second readings above either pressure threshold, then restore their saved values after four readings with CPU at or below 50% and memory at or below 75%. This is whole-system pressure, not a diagnosis of the game or a thermal sensor reading.
- A hidden monitor watches for the chosen game's process to exit and restores saved process, GPU-preference, and power-plan values, even if the main Tweak ybx window closes. If the monitor cannot start or exits early, the app reports that and watches while it remains open. On the next app launch, an ended game's saved session is restored; a still-running game resumes monitoring.
- **Restore session now** ends the temporary profile early. The tool does not force-close selected apps, change Windows services, or promise better FPS.

Profiles and active-session recovery data stay on this PC under `%LOCALAPPDATA%\Tweak-ybx\game-profiles.json` and `active-game-session.json`. Choose the actual game executable when possible; a launcher that exits before starting the game cannot represent the full play session. Hardware and process restrictions can prevent an individual option from applying; those options are reported as unavailable instead of being treated as successful.

### Performance

Choose a session label such as **Gaming** or **Gaming + voice chat**, run the same workload, and click **Capture 15-second session**. Profiles are labels for comparisons only; they do not change Windows settings. The capture runs in the background so the main window stays responsive.

- **Bottleneck radar** looks for sustained CPU or Windows memory pressure during the captured interval. It reports clues and a suggested next check, not a guaranteed diagnosis or speed-up.
- **Background map** lists processes that were among the highest in CPU time or working-set memory during the sample. Working set can include shared pages and is not the same as unique physical RAM.
- **RAM growth watch** calls out a process whose working set grew by at least 100 MB during that short interval. A rise alone does not establish a memory leak.
- **Drift watch** compares CPU and available system memory-load measurements with the most recent saved capture carrying the same profile label. Use the same workload and conditions for a meaningful comparison.
- **Scan overlays** checks process names for known capture or overlay tools. It reports possible overlap only; it does not close processes and cannot prove that a conflict caused a crash.
- **Export private summary** saves aggregate CPU and memory-load fields without process names, PIDs, paths, or account details. **Compare shared summary** imports such a JSON file locally. Nothing is uploaded or sent automatically.

Captures are kept on this PC in `%LOCALAPPDATA%\Tweak-ybx\performance-sessions.json`, with at most 24 recent captures. The capture uses accessible process CPU-time deltas and normalizes them by logical processor count. Windows memory-load data may be unavailable. This page does not measure GPU use, disk latency, FPS, frame time, temperatures, or input delay. A missing measurement is shown as unavailable rather than guessed.

### Tweak safety fuse

After **Apply selected tweaks** succeeds, the app starts a 60-second review period. Click **Keep** to leave the applied values in place, or **Undo now** to restore the exact registry and power-plan values captured immediately before that batch. Closing Tweak ybx during the review also tries to restore those values. If the app exits unexpectedly, the next launch offers to recover the saved pre-trial values. This fuse covers selected Tweaks batches; other app actions keep their own confirmation and restore behavior.

### Tweaks

The profiles only check options in the list. They do not change Windows until **Apply selected tweaks** is clicked and confirmed.

| Profile | Included options |
| --- | --- |
| Light | Disable transparency |
| Minimal | Same one option as Light |
| Medium | Light plus disable window animations, turn off Windows tips/suggestions, and turn off background Game Bar capture |
| Standard | Disable transparency and animations, turn off tips/suggestions and suggested consumer apps, and add **End task** to supported Windows 11 taskbar menus |
| High | Medium plus reduce visual effects, enable Game Mode, hide the Widgets taskbar button, choose Windows High performance power mode, turn off suggested consumer apps and update peer sharing, and add **End task** to supported Windows 11 taskbar menus |

High performance may use more power, increase heat, and reduce laptop battery life. Disabling background capture prevents Xbox Game Bar background recording. Disabling update peer sharing leaves Windows Update available but can increase internet use. End task may close an app without saving. Hiding the Widgets button changes the taskbar layout; it does not uninstall Widgets.

The **Gaming and privacy setup** group contains five settings. Select them individually or click **Apply gaming and privacy setup** to apply all five together:

- **Enable optimizations for windowed games** enables Windows' graphics optimization for compatible DirectX 10 and 11 games in windowed or borderless mode. Restart affected games. Windows notes that Auto HDR can also enable this setting.
- **Turn off peer-to-peer update sharing** stops Windows from sharing update downloads with other PCs. Windows Update stays available, but downloads may use more internet data.
- **Turn off background game capture** prevents Xbox Game Bar from recording gameplay in the background. Background clips will not be available until restored.
- **Enable Game Mode** asks Windows to prioritize games while they run. Results vary by PC and game.
- **Block Windows text and image generation access** blocks apps from using Windows' text and image generation capability. This setting controls app permission; it does not mean AI is continually running in the background. Its availability depends on the Windows version.

Before the setup is first applied, Tweak ybx saves the current values of these five settings separately. **Restore previous values** returns just these settings to their saved state, including removing values that Windows did not have before. It does not revert unrelated tweaks. If the setup is applied again before it is restored, the original saved values are kept.

The **Optional preferences** group is separate from the presets and starts unchecked. It includes the settings shown in the screenshot that are not already covered: detailed blue-screen and sign-in messages, lock-screen and sign-in appearance, new Outlook preference, Num Lock, S0/S3 sleep behavior, scroll bars, Settings home, Bing search, Start recommendations, Sticky Keys, battery percentage, taskbar Search and Task View, and window snapping. They join the existing dark mode, file visibility, mouse, taskbar, and long-path preferences. Each item has a short explanation, asks before applying, and is included in the saved registry backup. Some options depend on Windows version or hardware. S3 sleep can change sleep and wake behavior; S0 network connectivity can use more battery; Start recommendations can affect Windows Spotlight; and hidden files or extensions should be changed carefully.

The **Brave cleanup** action is one button for both changes: it disables the Brave Leo AI Chat entry in the sidebar and its address-bar integration, and turns off the Brave News feed on New Tab. It applies to the current Windows account through Brave's supported policies; restart Brave afterward. Brave may display “managed by your organization” while those policies are active. **Restore Brave settings** returns the two values to what they were before the first application.

`MPO display mode` separately restores Windows defaults or applies the compatibility or full-disable workaround. Display behavior can change; restart may be needed. `Ultimate Performance` separately creates a power profile and records its ID so the app can remove only the profile it created. It is intended for plugged-in desktop PCs and can increase power use, heat, and fan noise. These special actions also request confirmation and save a backup.

The interface uses a dark navy palette with blue active tabs and rounded buttons. The header shows the current app version and a **What's new** button with a short release summary. The version and summary are maintained in `PC-Tweak-Assistant.ps1` for each published app update. It is an original layout inspired by common Windows utility patterns.

This tool does not automatically decrypt drives or disable BitLocker. Decryption can expose personal data and remove protection; manage it only through Windows after confirming that is what you intend.

Before applying, the app saves the registry values it tracks and attempts to create a Windows restore point. If restore-point creation fails, it asks whether to continue. The saved settings restore applies to tracked tweaks and power mode; it does not restore removed apps or deleted files.

### Apps

Searches detected desktop and Microsoft Store apps. You can select removable entries and uninstall them in a batch. Desktop apps use their registered uninstallers; Store apps are removed from the current user. The app count and free space are displayed for comparison. Microsoft Edge and selected core Windows components are protected from bulk removal.

Uninstalling can remove app data and cannot be reversed by System Restore. Some uninstallers show an additional confirmation.

### Change review and history

Before a confirmed action, a review window shows its scope, expected effect, and available reversal information. The fixed footer shows current background work and elapsed time without covering the selected tab. When work completes, it reports the result. Open **History** to review recent completed tweak, package, startup, and maintenance changes, their timestamps, outcomes, and whether a restart or sign-out may be needed. The history file is stored only on this PC in `%LOCALAPPDATA%\Tweak-ybx\change-history.json`.

### Startup

Lists current-user `Run` registry entries and Startup-folder shortcuts. **Select Adobe startup items** and **Select Logitech Download Assistant** mark matching entries for review; neither changes startup by itself. Use **Disable selected** to stop checked entries from starting automatically, after its confirmation. Tweak ybx saves disabled entries so they can be restored from this tab. Adobe network access is not blocked. This list does not claim to include every Windows service or scheduled task.

### System

Confirmed shortcuts open Windows Startup apps, Windows Update, Power, Display, graphics, Default apps, background app options, cross-device Resume, activity history, notifications, **Adjust the appearance and performance of Windows**, BitLocker management, Windows Services, and Network Connections. On Windows 11, background permissions are available from an individual supported app's **Advanced options**. The BitLocker shortcut only opens Windows controls; Tweak ybx does not decrypt drives or remove recovery protectors. The Services and Network shortcuts are review-only; changing services or disabling IPv6 can break Windows features or connectivity.

### Tools

Offers optional links to publisher download pages. Tweak ybx does not download or install the tools.

- [Bulk Crap Uninstaller](https://www.bcuninstaller.com/) helps find and remove installed programs in batches and can look for leftovers. Carefully review any leftover files before deleting them.
- [WizTree](https://www.diskanalyzer.com/download) visualizes disk usage to help find large files and folders. Do not delete unfamiliar Windows or application files simply because they are large.

### GPU Drivers

Scans older third-party **NVIDIA display-driver packages**. The list shows the published INF, provider, version, and reported INF path. The currently bound display INF and newest version per provider are excluded from candidates. Select the exact packages to review; the app shows them again before removal and attempts a restore point first. If Windows cannot make a restore point, it asks before proceeding.

Removal uses Windows PnPUtil without its force option, so Windows can refuse a package that is still in use. Removing old packages may free storage and removes some rollback options; it does not guarantee faster performance. Review paths and keep a current NVIDIA installer available. **Never delete files directly from DriverStore.**

### Maintenance

- **Scan temporary files** estimates file counts and sizes in the current user's `%TEMP%` and the Windows Temp folder. Review both folder totals before selecting **Clean reviewed files**. The estimate can change while Windows or apps are running.
- **Clean reviewed files** removes items still present in those folders. Files in use or protected are skipped. Deletion cannot be undone.
- **Open Windows Disk Cleanup** opens the Windows utility so you can review its categories before choosing what to remove.
- **Open Storage settings** opens Windows Storage Sense options for review. Opening the page does not delete files.
- **Clear DirectX shader cache** removes the current user's cache. Windows and games rebuild it; the first game launch afterward may stutter briefly.

### Recovery

Attempts to create a Windows restore point or restores the saved tweak registry values and power mode. System Protection must be available for a restore point. Restore points are not file backups.

## Troubleshooting

### The PowerShell command says the script cannot be found

Extract the ZIP first. Open PowerShell in that extracted folder, then run the two direct-launch commands above. The BAT launcher is simpler and uses the script beside itself.

### Windows asks for Administrator approval

Some changes need administrator rights. Approve only when you chose that specific action and agree with its explanation. Canceling the prompt leaves that action unapplied.

### NVIDIA driver list is empty

Open **GPU Drivers** and click **Scan older drivers**. The inventory can require Administrator privileges. An empty result means the scan found no packages matching its older, unused NVIDIA criteria; it does not mean the GPU has no driver.

### The app doesn't show a graphics name

On **Overview**, click **Refresh dashboard**. Some virtual adapters or remote sessions may not report the physical GPU name.

## Privacy

The app reads local Windows information and does not send a diagnostic report. To show app pictures, the Install tab requests a public favicon from Google's favicon service using the publisher's hostname for cards in view; this shares the hostname with Google. Icons are cached in `%LOCALAPPDATA%\Tweak-ybx\AppIcons`, and generated initials appear if the icon service is unavailable. Favorites and change history are stored locally in `%LOCALAPPDATA%\Tweak-ybx`; they are not uploaded. Package installation, update, and removal run through your selected WinGet or Chocolatey package manager. The Tools tab opens publisher websites only after confirmation. Settings backups are saved locally in `%LOCALAPPDATA%\Tweak-ybx`.

## Project files

```text
PC-Tweak-Assistant.ps1   Main Windows PowerShell 5.1 app
app-catalog.json         Application catalog (241 entries)
Run-Tweak-ybx.bat        Launcher
README.md                English user guide
docs/images/             App screenshots
PUBLISHING.md            GitHub publishing steps
LICENSE                  MIT License
THIRD-PARTY-NOTICES.md   Third-party license notices
```

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1
- Administrator approval for system-wide changes, restore points, and NVIDIA driver removal

## License

Released under the MIT License. See [LICENSE](LICENSE).
