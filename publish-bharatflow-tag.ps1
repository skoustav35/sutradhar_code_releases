param(
  [Parameter(Mandatory = $true)]
  [string]$GradleVersion,

  [string]$ExePath = "",
  [string]$DmgPath = "",
  [string]$TagSuffix = "",
  [switch]$NoPush
)

$ErrorActionPreference = "Stop"

$cleanVer = $GradleVersion.Trim().TrimStart("v", "V")
if (-not $cleanVer -or $cleanVer -notmatch '^\d+(\.\d+)*$') {
  throw "GradleVersion must be a dotted numeric version like 1.0.1 (got '$GradleVersion')"
}

if (-not $ExePath -and -not $DmgPath) {
  throw "Provide at least one installer via -ExePath or -DmgPath."
}

$resolvedExe = if ($ExePath) { (Resolve-Path -LiteralPath $ExePath).ProviderPath } else { "" }
$resolvedDmg = if ($DmgPath) { (Resolve-Path -LiteralPath $DmgPath).ProviderPath } else { "" }
$ExePath = $resolvedExe
$DmgPath = $resolvedDmg

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $repoRoot
try {
  $destDir = Join-Path $repoRoot "bharatflow\v$cleanVer"
  New-Item -ItemType Directory -Force -Path $destDir | Out-Null

  $manifestPath = Join-Path $repoRoot "bharatflow-latest.json"
  $manifest = if (Test-Path $manifestPath) {
    Get-Content $manifestPath -Raw | ConvertFrom-Json
  } else {
    [pscustomobject]@{}
  }

  $manifest | Add-Member -NotePropertyName "bharatflowVersion" -NotePropertyValue $cleanVer -Force
  $manifest | Add-Member -NotePropertyName "updatedAt" -NotePropertyValue ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) -Force

  $effectiveSuffix = $TagSuffix.Trim()
  if (-not $effectiveSuffix) {
    if ($ExePath -and -not $DmgPath) { $effectiveSuffix = "exe" }
    elseif ($DmgPath -and -not $ExePath) { $effectiveSuffix = "dmg" }
  }
  $tagName = if ($effectiveSuffix) { "bharatflow-v$cleanVer-$effectiveSuffix" } else { "bharatflow-v$cleanVer" }

  if ($ExePath) {
    if (-not (Test-Path $ExePath)) { throw "EXE not found: $ExePath" }
    $exeName = "BharatFlow-Setup-$cleanVer.exe"
    $exeDest = Join-Path $destDir $exeName
    Copy-Item -LiteralPath $ExePath -Destination $exeDest -Force
    $exeBytes = (Get-Item $exeDest).Length
    $exeHash = (Get-FileHash $exeDest -Algorithm SHA256).Hash.ToLowerInvariant()
    $manifest | Add-Member -NotePropertyName "bharatflowWinExeName" -NotePropertyValue $exeName -Force
    $manifest | Add-Member -NotePropertyName "bharatflowWinExeBytes" -NotePropertyValue $exeBytes -Force
    $manifest | Add-Member -NotePropertyName "bharatflowWinExeSha256" -NotePropertyValue $exeHash -Force
    $manifest | Add-Member -NotePropertyName "bharatflowWinExeUrl" -NotePropertyValue "https://github.com/skoustav35/sutradhar_code_releases/releases/download/$tagName/$exeName" -Force
  }

  if ($DmgPath) {
    if (-not (Test-Path $DmgPath)) { throw "DMG not found: $DmgPath" }
    $dmgName = "BharatFlow-$cleanVer.dmg"
    $dmgDest = Join-Path $destDir $dmgName
    Copy-Item -LiteralPath $DmgPath -Destination $dmgDest -Force
    $dmgBytes = (Get-Item $dmgDest).Length
    $dmgHash = (Get-FileHash $dmgDest -Algorithm SHA256).Hash.ToLowerInvariant()
    $manifest | Add-Member -NotePropertyName "bharatflowMacDmgName" -NotePropertyValue $dmgName -Force
    $manifest | Add-Member -NotePropertyName "bharatflowMacDmgBytes" -NotePropertyValue $dmgBytes -Force
    $manifest | Add-Member -NotePropertyName "bharatflowMacDmgSha256" -NotePropertyValue $dmgHash -Force
    $manifest | Add-Member -NotePropertyName "bharatflowMacDmgUrl" -NotePropertyValue "https://github.com/skoustav35/sutradhar_code_releases/releases/download/$tagName/$dmgName" -Force
  }

  $jsonText = ($manifest | ConvertTo-Json -Depth 5) + "`n"
  [System.IO.File]::WriteAllText($manifestPath, $jsonText, (New-Object System.Text.UTF8Encoding($false)))

  git add "bharatflow/v$cleanVer" "bharatflow-latest.json"
  git commit -m "release(bharatflow): publish Gradle $cleanVer ($tagName)"
  git tag -f $tagName

  Write-Host ""
  Write-Host "Tagged BharatFlow Gradle $cleanVer as git tag '$tagName'." -ForegroundColor Green

  if (-not $NoPush) {
    git push origin main
    git push origin "refs/tags/$tagName" --force
    Write-Host "Pushed commit and tag '$tagName' to GitHub! Release workflow will attach binaries automatically." -ForegroundColor Cyan
  } else {
    Write-Host "Dry/local tag complete (-NoPush). Run 'git push origin main && git push origin $tagName' to publish." -ForegroundColor Yellow
  }
} finally {
  Pop-Location
}
