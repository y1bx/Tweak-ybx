& {
  $ErrorActionPreference = 'Stop'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $version = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $uri = "https://raw.githubusercontent.com/y1bx/Tweak-ybx/main/PC-Tweak-Assistant.ps1?refresh=$version"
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
    Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $path -ErrorAction Stop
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

