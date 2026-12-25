# Changelog

Updates are listed by app version. This page focuses on user-facing changes.

## v1.0.61

### YBX Disk Queue Shield

- Added a live disk activity, average queue, and response-time view.
- After disk activity remains at 80% or higher for three samples, Windows background processing mode is applied only to selected current-session apps.
- Windows background processing mode lowers CPU, memory, and I/O priority; selected apps may run more slowly while active.
- Selected app modes restore after disk activity remains at 50% or lower for four samples, when the user stops the shield, or when the app closes normally.
- A recovery record is saved before applying process changes and checked again the next time Tweak ybx opens.
- System and core shell processes are excluded from the selectable app list.

## v1.0.60

### Tweaks and rollback

- A blocked or unsupported registry setting no longer aborts the rest of a selected tweak batch.
- If a multi-part tweak fails partway through, its own partial writes are restored before the next tweak runs.
- Rollback skips values that already match the saved state and continues restoring other values if one is inaccessible.
- Partial results identify which tweak could not be applied and are recorded in local History.
- Power-plan changes now report activation failures instead of appearing successful when Windows rejects them.
- Saved settings, gaming/privacy, Brave, and MPO rollback now use the same per-value restore behavior; backups remain available when a value is still blocked.

## v1.0.59

### Game sessions and diagnostics

- Added **Crash Detective** session reports with game exit information when available and nearby Windows events.
- Added local CPU and memory pressure summaries for managed game sessions.
- Expanded **YBX Game Governor** with per-game graphics and power preferences, temporary process controls, and recovery when a session ends or the app restarts.
- Improved session history so earlier reports stay available.

### Performance Lab

- Added short CPU and memory captures and same-profile comparisons.
- Added checks for busy background processes, short-term RAM growth, and known overlay process names.
- Added private summary export and comparison.

### Tweaks and interface

- Added a timed Keep/Undo review for selected tweaks.
- Added one-button gaming and privacy setup with saved-value restore.
- Added Brave AI and News controls with restore options.
- Improved page scrolling and the release-notes layout.

### Compatibility

- Fixed startup under Windows PowerShell 5.1.
- Added startup controls for Adobe and Logitech entries.

## Earlier versions

Earlier change details are available in the app's **What's new** panel.
