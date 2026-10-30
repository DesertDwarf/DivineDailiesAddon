# Installs the current build into your own WoW clients for testing. Run it through deploy.bat.
#
# Builds the same zip as make-zip.ps1, then, for each AddOns folder listed in
# tools\deploy-targets.txt (one per line, # for comments; this file stays on your computer),
# replaces that folder's DivineDailies with the new build.
#
#   deploy.bat          install into every listed folder
#   deploy.bat -WhatIf  only show what would happen
#
# After deploying, type /reload in game. If files were added or removed, restart the game.

param([switch]$WhatIf)
$ErrorActionPreference = 'Stop'

$targetsFile = Join-Path $PSScriptRoot 'deploy-targets.txt'
if (-not (Test-Path $targetsFile)) { throw "List your AddOns folders in $targetsFile first." }
$targets = Get-Content $targetsFile | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }

# Check every target before touching any: it must exist and be a folder named AddOns, so a
# typo can never replace something else.
foreach ($target in $targets) {
    if (-not (Test-Path $target -PathType Container)) { throw "Not a folder: $target" }
    if ((Split-Path $target -Leaf) -ne 'AddOns') { throw "Not an AddOns folder: $target" }
}

$zip = & (Join-Path $PSScriptRoot 'make-zip.ps1') | Select-Object -Last 1
if (-not $zip -or -not (Test-Path $zip)) { throw 'Building the zip failed.' }

foreach ($target in $targets) {
    $addon = Join-Path $target 'DivineDailies'
    if ($WhatIf) {
        Write-Host "Would replace $addon"
        continue
    }
    if (Test-Path $addon) { Remove-Item $addon -Recurse -Force }
    Expand-Archive -Path $zip -DestinationPath $target
    Write-Host "Installed $(Split-Path $zip -Leaf) into $target"
}
if (-not $WhatIf) { Write-Host 'In game: /reload (restart the game if files were added or removed).' }
