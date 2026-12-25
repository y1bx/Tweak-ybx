<div align="center">
  <img src="assets/ybx-logo.png" width="104" alt="Tweak ybx logo">
  <h1>Tweak ybx</h1>
  <p><strong>Windows controls, game profiles, and diagnostics in one practical toolkit.</strong></p>
  <p>Review what a change does, apply only what you choose, and use the available restore options when you want to go back.</p>

  <p>
    <img src="https://img.shields.io/badge/Windows-Utility-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Windows utility">
    <img src="https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=for-the-badge&logo=powershell&logoColor=white" alt="PowerShell 5.1 or later">
    <img src="https://img.shields.io/github/v/release/y1bx/Tweak-ybx?display_name=tag&style=for-the-badge&color=2F81F7" alt="Latest release">
    <img src="https://img.shields.io/badge/License-MIT-44CC11?style=for-the-badge" alt="MIT License">
  </p>

  <p>
    <a href="https://github.com/y1bx/Tweak-ybx/releases/latest"><strong>⬇ Download the latest release</strong></a>
    &nbsp; · &nbsp;
    <a href="#screenshots">View screenshots</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/y1bx/Tweak-ybx/issues">Report a problem</a>
  </p>
</div>

---

## What it does

Tweak ybx brings common Windows maintenance and game-session tools together in a clear interface. It explains selected actions before applying them and keeps relevant restore controls close by.

| ✨ Feature | What you can do |
| --- | --- |
| 🎮 **YBX Game Governor** | Save a profile for a game and manage its selected graphics preference, power plan, priority, and chosen background apps for that session. |
| 🧭 **Crash Detective** | Review local game-session reports, exit codes when available, CPU and memory peaks, and nearby Windows warnings. |
| 📊 **Performance Lab** | Capture short CPU and memory samples, compare sessions, and spot busy background processes. |
| 💽 **YBX Disk Queue Shield** | Watch sustained disk activity and temporarily put only the background apps you select into Windows background processing mode, then restore them when activity eases or you stop the shield. |
| 🛠️ **Windows tweaks** | Review descriptions, choose a preset or individual settings, and get a 60-second Keep/Undo review after supported changes. |
| 📦 **Apps and startup** | Search the app catalog, manage supported installed apps, and review current-user startup entries. |
| 🧹 **Maintenance and recovery** | Review selected cleanup targets and restore settings tracked by the app. |

> **Performance varies by PC.** No setting guarantees higher FPS or fixes every crash. Check each confirmation before applying an action. Some features require Administrator approval; Windows policies, permissions, hardware, or app behavior can limit what applies.

Disk Queue Shield is deliberately limited to apps you select. Windows background processing mode lowers CPU, memory, and I/O priority, so selected apps can run more slowly while the shield is active. Tweak ybx saves a recovery record before applying it and retries restoration when the app next opens.

## Download and launch

### Download the latest release

1. Open **[the latest release](https://github.com/y1bx/Tweak-ybx/releases/latest)** and download its ZIP asset.
2. Extract it to a folder.
3. Run `Run-Tweak-ybx.bat` from the extracted folder.
4. Approve an Administrator prompt only when you choose an action that needs it.

### Quick launch with PowerShell

Review the [launcher source](Launch-Tweak-ybx.ps1), then open PowerShell and run:

```powershell
irm https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/Launch-Tweak-ybx.ps1 | iex
```

The launcher downloads the current app files and asks before requesting Administrator access.

## Screenshots

Click any screenshot to open it at full size.

<table>
  <tr>
    <td align="center"><a href="docs/images/overview.png"><img src="docs/images/overview.png" width="300" alt="Tweak ybx overview dashboard"></a><br><strong>Overview</strong></td>
    <td align="center"><a href="docs/images/game-governor-profile.png"><img src="docs/images/game-governor-profile.png" width="300" alt="Game Governor game profile"></a><br><strong>Game Governor</strong></td>
    <td align="center"><a href="docs/images/game-governor-session.png"><img src="docs/images/game-governor-session.png" width="300" alt="Game session and Crash Detective report"></a><br><strong>Game session</strong></td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/performance.png"><img src="docs/images/performance.png" width="300" alt="Performance Lab session comparison"></a><br><strong>Performance Lab</strong></td>
    <td align="center"><a href="docs/images/install.png"><img src="docs/images/install.png" width="300" alt="Install app catalog"></a><br><strong>Install</strong></td>
    <td align="center"><a href="docs/images/tweaks.png"><img src="docs/images/tweaks.png" width="300" alt="Windows tweaks and descriptions"></a><br><strong>Tweaks</strong></td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/tweaks-lower.png"><img src="docs/images/tweaks-lower.png" width="300" alt="Additional tweak controls"></a><br><strong>More tweaks</strong></td>
    <td align="center"><a href="docs/images/apps.png"><img src="docs/images/apps.png" width="300" alt="Installed apps management"></a><br><strong>Apps</strong></td>
    <td align="center"><a href="docs/images/startup.png"><img src="docs/images/startup.png" width="300" alt="Startup item management"></a><br><strong>Startup</strong></td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/system.png"><img src="docs/images/system.png" width="300" alt="Windows system shortcuts"></a><br><strong>System</strong></td>
    <td align="center"><a href="docs/images/tools.png"><img src="docs/images/tools.png" width="300" alt="Optional Windows tools"></a><br><strong>Tools</strong></td>
    <td align="center"><a href="docs/images/gpu-drivers.png"><img src="docs/images/gpu-drivers.png" width="300" alt="NVIDIA driver package review"></a><br><strong>GPU Drivers</strong></td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/maintenance.png"><img src="docs/images/maintenance.png" width="300" alt="Maintenance controls"></a><br><strong>Maintenance</strong></td>
    <td align="center"><a href="docs/images/recovery.png"><img src="docs/images/recovery.png" width="300" alt="Recovery options"></a><br><strong>Recovery</strong></td>
    <td align="center"><a href="docs/images/history.png"><img src="docs/images/history.png" width="300" alt="Local change history"></a><br><strong>History</strong></td>
  </tr>
</table>

## What changed in v1.0.61

- Added **YBX Disk Queue Shield**, which waits for sustained disk activity before lowering selected background apps and restores their previous processing mode when pressure eases or the session ends.
- Added a saved recovery record that is checked again when Tweak ybx starts.
- The shield only lists current-session user apps and explains that Windows background mode also lowers CPU and memory priority.

## What changed in v1.0.60

- A permission-blocked tweak is reported by name without aborting other selected tweaks.
- Partial writes are rolled back, and saved values that are already correct are skipped during recovery.
- Power-plan activation failures are reported instead of being shown as successful.
- Saved settings, gaming/privacy, Brave, and MPO restores now keep retryable backups when Windows blocks a value.
- Updated the release notes and local History details for partial tweak results.

## Previous changes in v1.0.59

- Added **Crash Detective** game-exit reports with nearby Windows events and CPU/memory summaries.
- Expanded **Game Governor** with per-game graphics and power preferences, temporary process controls, and recovery when a session ends or the app restarts.
- Added **Performance Lab** CPU/memory captures, same-profile comparisons, background-process checks, and private summary export.
- Added a timed Keep/Undo review for selected tweaks, plus one-button gaming/privacy and Brave AI/News controls with restore options.
- Improved scrolling and release-note layout, and fixed startup under Windows PowerShell 5.1.

Read the [full changelog](CHANGELOG.md) for the grouped update notes.

## Privacy and limits

- Game-session reports and Performance Lab captures stay local; they are not uploaded automatically.
- Performance Lab samples CPU and Windows memory load. It does not measure FPS, GPU load, temperatures, disk latency, or frame times.
- Cleanup and uninstall actions can remove data or applications. Review each confirmation; restore options do not recover deleted files or uninstalled apps.
- Tweak ybx does not disable security software or remove Windows protection.

## Help and contributions

- Found a bug? Open an **[issue](https://github.com/y1bx/Tweak-ybx/issues)** with the app version and the exact message you saw. Remove personal information from screenshots and logs first.
- Want to contribute? Read [CONTRIBUTING.md](CONTRIBUTING.md).
- Security issue? Follow [SECURITY.md](SECURITY.md) and avoid posting sensitive details publicly.

## License

Released under the [MIT License](LICENSE).
