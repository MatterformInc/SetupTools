#Requires -Version 5.1
<#
.SYNOPSIS
  Updates this SetupTools folder from the public GitHub repo, with no GitHub account and no GitHub Desktop.
    - Git clone: "git pull --ff-only" (anonymous for a public repo).
    - Otherwise: downloads the latest release (or the main branch if there are no releases yet) as a ZIP
      over HTTPS from github.com/MatterformInc/SetupTools only, and copies it over this folder.
  Keeps local files: config.json (your defaults) and autounattend.xml are never overwritten.
  Writes version.txt with what was installed. Exit code: 0 = updated / already current, 1 = failed.
#>
$Repo = 'MatterformInc/SetupTools'
$Base = Split-Path $PSScriptRoot -Parent
$Keep = @('config.json', 'autounattend.xml', 'Windows Install\autounattend.xml')
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$headers = @{ 'User-Agent' = 'SetupTools-Updater' }

Write-Host "Updating SetupTools in $Base ..."

# --- Git clone: just pull ---
if (Test-Path (Join-Path $Base '.git')) {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { Write-Host 'FAILED  This folder is a git clone but git is not installed. Pull with GitHub Desktop instead.'; exit 1 }
    $before = (& git -C $Base rev-parse --short HEAD 2>$null)
    $out = & git -C $Base pull --ff-only 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAILED  git pull: $out"
        Write-Host '        Local changes or a different branch can block the update; check the folder with GitHub Desktop.'
        exit 1
    }
    $after = (& git -C $Base rev-parse --short HEAD 2>$null)
    if ($before -eq $after) { Write-Host "Already up to date ($after)." } else { Write-Host "Updated $before -> $after." }
    exit 0
}

# --- ZIP download: latest release if there is one, else the main branch ---
try {
    $zipUrl = $null; $version = $null
    try {
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers -UseBasicParsing -ErrorAction Stop
        $zipUrl = "https://github.com/$Repo/archive/refs/tags/$($rel.tag_name).zip"
        $version = "release $($rel.tag_name)"
    } catch {
        $commit = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/commits/main" -Headers $headers -UseBasicParsing -ErrorAction Stop
        $zipUrl = "https://github.com/$Repo/archive/refs/heads/main.zip"
        $version = "main $($commit.sha.Substring(0, 7))"
    }

    $versionFile = Join-Path $Base 'version.txt'
    if ((Test-Path $versionFile) -and ((Get-Content $versionFile -Raw).Trim() -eq $version)) {
        Write-Host "Already up to date ($version)."
        exit 0
    }

    $work = Join-Path ([IO.Path]::GetTempPath()) ("SetupTools-update-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    $zip = Join-Path $work 'setuptools.zip'
    Write-Host "Downloading $version ..."
    Invoke-WebRequest -Uri $zipUrl -OutFile $zip -Headers $headers -UseBasicParsing -ErrorAction Stop
    Expand-Archive -Path $zip -DestinationPath (Join-Path $work 'x') -Force
    $src = Get-ChildItem (Join-Path $work 'x') -Directory | Select-Object -First 1
    if (-not $src -or -not (Test-Path (Join-Path $src.FullName 'SetupTools-GUI.ps1'))) { throw 'downloaded archive does not look like SetupTools' }

    # Copy over this folder, skipping local-only files.
    $copied = 0
    foreach ($f in Get-ChildItem $src.FullName -Recurse -File) {
        $relPath = $f.FullName.Substring($src.FullName.Length).TrimStart('\')
        if (-not $relPath) { continue }
        if ($Keep -contains $relPath) { continue }
        $dest = Join-Path $Base $relPath
        New-Item -ItemType Directory -Path (Split-Path $dest) -Force | Out-Null
        Copy-Item -Path $f.FullName -Destination $dest -Force
        $copied++
    }
    Set-Content -Path $versionFile -Value $version -Encoding UTF8
    Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Updated to $version ($copied files). Your config.json was kept."
    exit 0
} catch {
    Write-Host "FAILED  Update: $($_.Exception.Message)"
    Write-Host '        Check the internet connection, or download the ZIP from github.com/MatterformInc/SetupTools.'
    exit 1
}
