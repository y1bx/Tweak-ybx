# Release checklist

Use this checklist when publishing a Tweak ybx update.

## Repository description and topics

Suggested description for GitHub's **About** panel:

> PowerShell toolkit for Windows tweaks, game profiles, app management, and local diagnostics.

Suggested topics:

`windows` · `powershell` · `windows-tweaks` · `pc-optimization` · `game-performance` · `gaming-utility` · `system-utility`

## App release

1. Update `$script:AppVersion` and `$script:ReleaseHighlights` near the top of `PC-Tweak-Assistant.ps1`.
2. Update the version and summary in `README.md` and `CHANGELOG.md`.
3. Package the runnable files with one top-level `Tweak-ybx-v<version>` folder. Include `assets/` and `docs/images/` once; exclude `.git/`, temporary build files, and nested copies of `output/`.
4. Create a GitHub Release using the matching tag, for example `v1.0.59`, and attach `Tweak-ybx-v1.0.59.zip`.
5. Confirm the asset downloads and that `Run-Tweak-ybx.bat` is present after extraction.

The repository's **Code → Download ZIP** remains available for the current source tree.
