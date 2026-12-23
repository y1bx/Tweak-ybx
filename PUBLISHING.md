# Publishing to GitHub

The repository folder is ready. The screenshots are stored in `docs/images/` and referenced by `README.md`. The Startup screenshot has its local command paths hidden.

## Create the GitHub repository

1. Sign in to GitHub and open **New repository**.
2. Name it `tweak-ybx` and choose **Public** if you want anyone to be able to view and download it.
3. Do not initialize the repository with a README, `.gitignore`, or license; those files are already included here.
4. Copy the HTTPS URL GitHub shows, for example `https://github.com/USERNAME/tweak-ybx.git`.

## Push this folder

Open PowerShell in this folder and run these commands, replacing `USERNAME` with the GitHub account name and using the URL from GitHub:

```powershell
git init -b main
git add .
git commit -m "Initial release of Tweak ybx"
git remote add origin https://github.com/USERNAME/tweak-ybx.git
git push -u origin main
```

Git may ask you to authenticate through its credential manager or browser. Never paste a password or personal access token into an issue, chat, or source file.

## Create a release ZIP

After pushing, open **Releases → Draft a new release**, use a tag matching `$script:AppVersion` (currently `v1.0.52`), attach the ZIP package from this project's parent `outputs` folder, and publish the release. A release makes the downloadable ZIP easy to find; the repository's **Code → Download ZIP** also works.

Before publishing each app update, increment `$script:AppVersion` and replace `$script:ReleaseHighlights` near the top of `PC-Tweak-Assistant.ps1` with a few short, user-facing changes. Use the same version for the GitHub release tag.

