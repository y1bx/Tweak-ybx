& {
  $ErrorActionPreference = 'Stop'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $version = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $uri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/PC-Tweak-Assistant.ps1?refresh=$version"
    $path = Join-Path $env:TEMP 'Tweak-ybx.ps1'
    $logoUri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/assets/ybx-logo.png?refresh=$version"
    $iconUri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/assets/ybx.ico?refresh=$version"
    $catalogUri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/app-catalog.json?refresh=$version"
    $logoPath = Join-Path $env:TEMP 'Tweak-ybx-logo.png'
    $iconPath = Join-Path $env:TEMP 'Tweak-ybx.ico'
    $catalogPath = Join-Path $env:TEMP 'Tweak-ybx-app-catalog.json'
    Invoke-WebRequest -UseBasicParsing -Uri $logoUri -OutFile $logoPath -ErrorAction Stop
    Invoke-WebRequest -UseBasicParsing -Uri $iconUri -OutFile $iconPath -ErrorAction Stop
    Invoke-WebRequest -UseBasicParsing -Uri $catalogUri -OutFile $catalogPath -ErrorAction Stop
    Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $path -ErrorAction Stop
    Set-ExecutionPolicy -Scope Process Bypass -Force
    & $path
  } catch {
    Write-Error ("Tweak ybx failed: {0}`nFile: {1}`nLine: {2}" -f $_.Exception.Message,$_.InvocationInfo.ScriptName,$_.InvocationInfo.ScriptLineNumber)
  }
}

