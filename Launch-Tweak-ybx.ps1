& {
  $ErrorActionPreference = 'Stop'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $version = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $uri = 'https://api.github.com/repos/y1bx/Tweak-ybx/contents/PC-Tweak-Assistant.ps1?ref=main'
    $path = Join-Path $env:TEMP ('Tweak-ybx-{0}.ps1' -f $version)
    $logoUri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/assets/ybx-logo.png?refresh=$version"
    $iconUri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/assets/ybx.ico?refresh=$version"
    $catalogUri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/app-catalog.json?refresh=$version"
    $logoPath = Join-Path $env:TEMP 'Tweak-ybx-logo.png'
    $iconPath = Join-Path $env:TEMP 'Tweak-ybx.ico'
    $catalogPath = Join-Path $env:TEMP 'Tweak-ybx-app-catalog.json'
    Invoke-WebRequest -UseBasicParsing -Uri $logoUri -OutFile $logoPath -ErrorAction Stop
    Invoke-WebRequest -UseBasicParsing -Uri $iconUri -OutFile $iconPath -ErrorAction Stop
    Invoke-WebRequest -UseBasicParsing -Uri $catalogUri -OutFile $catalogPath -ErrorAction Stop
    $sourceInfo = Invoke-RestMethod -UseBasicParsing -Uri $uri -Headers @{Accept='application/vnd.github+json';'X-GitHub-Api-Version'='2022-11-28'} -ErrorAction Stop
    if($sourceInfo.encoding -ne 'base64' -or [string]::IsNullOrWhiteSpace([string]$sourceInfo.content)) { throw 'GitHub did not return the script source.' }
    $sourceBytes = [Convert]::FromBase64String(([string]$sourceInfo.content -replace '\s',''))
    [IO.File]::WriteAllBytes($path,$sourceBytes)
    $parseTokens = $null
    $parseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$parseTokens,[ref]$parseErrors) | Out-Null
    if($parseErrors.Count -gt 0) {
      $syntaxError = $parseErrors[0]
      throw ("Downloaded script syntax error at line {0}: {1}" -f $syntaxError.Extent.StartLineNumber,$syntaxError.Message)
    }
    Set-ExecutionPolicy -Scope Process Bypass -Force
    & $path
  } catch {
    Write-Error ("Tweak ybx failed: {0}`nFile: {1}`nLine: {2}" -f $_.Exception.Message,$_.InvocationInfo.ScriptName,$_.InvocationInfo.ScriptLineNumber)
  }
}

