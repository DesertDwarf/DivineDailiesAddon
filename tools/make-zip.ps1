# Builds dist\DivineDailies-v<version>.zip for hand-delivered test builds.
# Run it through make-zip.bat. Releases on CurseForge use the packager instead (see .pkgmeta).
#
# Test builds for the pastor are tagged v<version>-beta.<n> (see README); other builds are named
# after CHANGELOG.md's first "## v" heading and the short commit hash. The zip holds a single DivineDailies folder with the files the
# TOC loads, plus Media, README.md and CHANGELOG.md.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$heading = Select-String -Path 'CHANGELOG.md' -Pattern '^## v(\S+)' | Select-Object -First 1
if (-not $heading) { throw 'No "## v<version>" heading found in CHANGELOG.md.' }
$version = $heading.Matches[0].Groups[1].Value

# A commit tagged with a version (for example v1.2.0-beta.2) is named after the tag; any other
# commit is named <CHANGELOG version>-<short hash>.
# git prints "no tag exactly matches" when there's no tag; Windows PowerShell would treat that
# as a fatal error under 'Stop', so relax it for this one call.
$ErrorActionPreference = 'Continue'
$tag = (& git describe --tags --exact-match --match 'v*' HEAD 2>$null)
$tagFound = $LASTEXITCODE -eq 0 -and $tag
$ErrorActionPreference = 'Stop'
if ($tagFound) {
    $label = $tag.Substring(1)
} else {
    $commit = (& git rev-parse --short HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $commit) { $commit = 'nogit' }
    $label = "$version-$commit"
}
$dirty = (& git status --porcelain 2>$null)
if ($dirty) { $label = "$label-modified" }

# Files the TOC loads: every line that isn't blank or a "#" comment/directive.
$tocFiles = Get-Content 'DivineDailies.toc' | Where-Object { $_.Trim() -and -not $_.StartsWith('#') } |
    ForEach-Object { $_.Trim() }
$files = @('DivineDailies.toc') + @($tocFiles) + @('README.md', 'CHANGELOG.md')

$stage = Join-Path ([IO.Path]::GetTempPath()) ("DivineDailies-zip-" + [Guid]::NewGuid().ToString('N'))
$addon = Join-Path $stage 'DivineDailies'
New-Item -ItemType Directory -Path $addon | Out-Null
try {
    foreach ($file in $files) {
        if (-not (Test-Path $file)) { throw "Missing file: $file" }
        Copy-Item $file -Destination $addon
    }
    Copy-Item 'Media' -Destination $addon -Recurse

    # Show the real version in the in-game AddOns list instead of the packager placeholder,
    # written as the release packager does: v1.2.0-beta.2.
    $toc = Join-Path $addon 'DivineDailies.toc'
    (Get-Content $toc -Raw).Replace('@project-version@', "v$label") |
        Set-Content -Path $toc -NoNewline -Encoding ASCII

    New-Item -ItemType Directory -Path 'dist' -Force | Out-Null
    $zip = Join-Path (Resolve-Path 'dist') "DivineDailies-v$label.zip"
    if (Test-Path $zip) { Remove-Item $zip }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip)
    Write-Host "Created $zip"
    if ($dirty) { Write-Host 'Note: there are uncommitted changes, so the name ends in "-modified".' }
    Write-Output $zip # deploy.ps1 reads this.
}
finally {
    Remove-Item $stage -Recurse -Force
}
