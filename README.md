# Tweak ybx

A Windows utility for reviewing selected settings and managing apps, startup items, maintenance, and game sessions.

> **Before using an action:** Read its confirmation. Some actions need Administrator approval. Restore options cover only the settings described; they cannot recover deleted files or uninstalled apps. Results vary by PC.

## App screenshots

The screenshots are grouped in one gallery. Click any image to view it larger.

<table>
  <tr>
    <td align="center"><a href="docs/images/overview.png"><img src="docs/images/overview.png" width="300" alt="Overview page"></a><br>Overview</td>
    <td align="center"><a href="docs/images/game-governor-profile.png"><img src="docs/images/game-governor-profile.png" width="300" alt="Game Governor profile"></a><br>Game Governor — profile</td>
    <td align="center"><a href="docs/images/game-governor-session.png"><img src="docs/images/game-governor-session.png" width="300" alt="Game Governor session and Crash Detective"></a><br>Game Governor — session</td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/performance.png"><img src="docs/images/performance.png" width="300" alt="Performance Lab"></a><br>Performance Lab</td>
    <td align="center"><a href="docs/images/install.png"><img src="docs/images/install.png" width="300" alt="Install page"></a><br>Install</td>
    <td align="center"><a href="docs/images/tweaks.png"><img src="docs/images/tweaks.png" width="300" alt="Tweaks page"></a><br>Tweaks</td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/tweaks-lower.png"><img src="docs/images/tweaks-lower.png" width="300" alt="More Tweaks options"></a><br>More Tweaks options</td>
    <td align="center"><a href="docs/images/apps.png"><img src="docs/images/apps.png" width="300" alt="Apps page"></a><br>Apps</td>
    <td align="center"><a href="docs/images/startup.png"><img src="docs/images/startup.png" width="300" alt="Startup page"></a><br>Startup</td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/system.png"><img src="docs/images/system.png" width="300" alt="System page"></a><br>System</td>
    <td align="center"><a href="docs/images/tools.png"><img src="docs/images/tools.png" width="300" alt="Tools page"></a><br>Tools</td>
    <td align="center"><a href="docs/images/gpu-drivers.png"><img src="docs/images/gpu-drivers.png" width="300" alt="GPU Drivers page"></a><br>GPU Drivers</td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/maintenance.png"><img src="docs/images/maintenance.png" width="300" alt="Maintenance page"></a><br>Maintenance</td>
    <td align="center"><a href="docs/images/recovery.png"><img src="docs/images/recovery.png" width="300" alt="Recovery page"></a><br>Recovery</td>
    <td align="center"><a href="docs/images/history.png"><img src="docs/images/history.png" width="300" alt="History page"></a><br>History</td>
  </tr>
</table>

## Start the app

### Quick launch

Open PowerShell and run:

```powershell
irm https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/Launch-Tweak-ybx.ps1 | iex
```

This downloads the launcher and app files from this repository. The app asks before requesting Administrator access. You can review [the PowerShell source](PC-Tweak-Assistant.ps1) first.

### Download ZIP

Choose **Code → Download ZIP**, extract the folder, then run `Run-Tweak-ybx.bat`. Do not run the script from inside the ZIP preview.

## Main features

- **Tweaks:** Review Windows preferences, choose a preset, and apply selected changes with a 60-second Keep/Undo review.
- **Gaming and privacy setup:** Apply five selected gaming and privacy settings together, then restore their saved values.
- **YBX Game Governor:** Save a profile per game. Temporarily manage that game's graphics preference, power plan, priority, and only the background apps you select. The app records the prior values and tries to restore them when the game closes.
- **Crash Detective:** Keeps local game-session reports with an exit code when available, system-wide CPU/RAM peaks, and nearby Windows crash, display-driver, or resource warnings. These are clues, not a guaranteed diagnosis. Reports are not uploaded automatically.
- **Performance Lab:** Capture short CPU and memory samples, compare sessions, and review busy background processes. It does not measure FPS, GPU load, temperatures, or frame times.
- **Apps and Install:** Search the app catalog, manage selected installed apps, and use WinGet or Chocolatey for package actions.
- **Startup, Maintenance, Recovery:** Review current-user startup entries, inspect selected cleanup targets, and restore tracked settings.
- **Other pages:** Shortcuts to Windows controls, optional publisher tools, older NVIDIA driver packages, and local change history.

## Latest update — v1.0.59

- Added Crash Detective reports to Game Governor.
- Added local CPU and memory pressure summaries for managed game sessions.
- Improved multi-report history so previous sessions remain visible.

## Important limits

- No tweak guarantees faster performance; test changes with the same workload and restore them if they cause problems.
- CPU and memory percentages are whole-system readings. A missing Windows event does not rule out a game kick or an issue logged only by the game.
- Windows policies, hardware limits, or app permissions can prevent a selected action from applying. The app reports actions it cannot complete.
- Tweak ybx does not disable security software or remove Windows protection.

## Troubleshooting

- **The app does not open:** Extract the ZIP first and run `Run-Tweak-ybx.bat` from the extracted folder.
- **An action needs permission:** Approve the Windows prompt only if you selected that action and agree with its explanation.
- **An option is unavailable:** Check the message shown by the app; availability depends on Windows version, hardware, and permissions.

## License

See [LICENSE](LICENSE).
