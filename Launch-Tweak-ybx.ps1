& {
  $ErrorActionPreference = 'Stop'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $version = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $uri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/PC-Tweak-Assistant.ps1?refresh=$version"
    $path = Join-Path $env:TEMP 'Tweak-ybx.ps1'
    $logoUri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/assets/ybx-logo.png?refresh=$version"
    $logoPath = Join-Path $env:TEMP 'Tweak-ybx-logo.png'
    Invoke-WebRequest -UseBasicParsing -Uri $logoUri -OutFile $logoPath -ErrorAction Stop
    Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $path -ErrorAction Stop
    Set-ExecutionPolicy -Scope Process Bypass -Force
    & $path
  } catch {
    Write-Error $_
  }
}
