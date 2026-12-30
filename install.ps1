# Install script for the klz CLI (Windows PowerShell 5.1+ / PowerShell 7+).
#
# Usage:
#   irm https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex
#   $env:KLZ_VERSION="v1.3.5"; $env:KLZ_INSTALL_DIR="D:\klz"; irm <url> | iex
#
# Environment overrides: KLZ_VERSION, KLZ_INSTALL_DIR, KLZ_RELEASE_REPO, KLZ_GITHUB_PROXY

param(
    [string]$Version = $env:KLZ_VERSION,
    [string]$Dir = $env:KLZ_INSTALL_DIR,
    [string]$Repo = $(if ($env:KLZ_RELEASE_REPO) { $env:KLZ_RELEASE_REPO } else { "klozon-ai/klozon-releases" })
)

$ErrorActionPreference = "Stop"
$WebBase = "https://github.com"

function Write-Info($msg) { Write-Host "==> " -ForegroundColor Blue -NoNewline; Write-Host $msg }
function Write-Ok($msg) { Write-Host "✓ " -ForegroundColor Green -NoNewline; Write-Host $msg }
function Write-Step([int]$Number, [string]$Message) {
    Write-Info "[$Number/5] $Message"
}
function Fail($msg) { Write-Host "✗ Error: " -ForegroundColor Red -NoNewline; Write-Host $msg; exit 1 }

# --- detect architecture ---------------------------------------------------
Write-Step 1 "Detecting platform"
$arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
switch ($arch) {
    "AMD64" { $goarch = "amd64" }
    "ARM64" { $goarch = "arm64" }
    default { Fail "unsupported architecture: $arch" }
}
$asset = "klz-windows-$goarch.exe"

# --- proxy fallback helper -------------------------------------------------
function Get-Proxies {
    if ($env:KLZ_GITHUB_PROXY) {
        return $env:KLZ_GITHUB_PROXY.Split(",") | ForEach-Object { $_.Trim() } | Where-Object { $_ } | ForEach-Object { $_.TrimEnd("/") + "/" }
    }
    return @("https://gh-proxy.com/", "https://gh-proxy.org/", "https://ghproxy.com/")
}

function Try-Download([string]$Url, [string]$OutFile) {
    try {
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $OutFile -TimeoutSec 30
        if ((Get-Item $OutFile).Length -gt 0) { return $true }
    } catch { }
    foreach ($p in Get-Proxies) {
        if ($Url.StartsWith("https://github.com/")) {
            try {
                Invoke-WebRequest -UseBasicParsing -Uri ($p + $Url) -OutFile $OutFile -TimeoutSec 30
                if ((Get-Item $OutFile).Length -gt 0) { return $true }
            } catch { }
        }
    }
    return $false
}

# --- resolve version -------------------------------------------------------
Write-Step 2 "Resolving release version"
if ($env:KLZ_OFFLINE_DIR -and (-not $Version -or $Version -eq "latest")) { Fail "Offline installation requires KLZ_VERSION" }
if (-not $Version -or $Version -eq "latest") {
    Write-Info "Looking up latest release for $Repo..."
    $resolved = $null
    foreach ($prefix in (@("") + @(Get-Proxies))) {
        $url = "$prefix$WebBase/$Repo/releases/latest"
        # A mirror can redirect to another host before returning the tag.
        for ($hop = 0; $hop -lt 2; $hop++) {
            try {
                $resp = Invoke-WebRequest -UseBasicParsing -Uri $url `
                    -MaximumRedirection 0 -TimeoutSec 15 -ErrorAction SilentlyContinue
            } catch {
                $resp = $_.Exception.Response
            }
            $location = [string]$resp.Headers.Location
            if ($location -match '/releases/tag/(v[0-9]+[.][0-9]+[.][0-9]+)(?:[/?#]|$)') {
                $resolved = $Matches[1]
                break
            }
            if ($location -notmatch '^https://.+/releases/latest$') { break }
            $url = $location
        }
        if (-not $resolved -and $prefix) {
            try {
                $release = Invoke-RestMethod -UseBasicParsing -Uri ($prefix + "https://api.github.com/repos/$Repo/releases/latest") -TimeoutSec 15
                if ($release.tag_name -match '^v[0-9]+[.][0-9]+[.][0-9]+$') { $resolved = $release.tag_name }
            } catch { }
        }
        if ($resolved) { break }
    }
    if (-not $resolved) { Fail "could not resolve latest release tag" }
    $Version = $resolved
}
if (-not $Version.StartsWith("v")) { $Version = "v$Version" }
if ($Version -and $Version -ne "latest") {
    if ($Version -notmatch '^v[0-9]+[.][0-9]+[.][0-9]+$') { Fail "expected vX.Y.Z" }
    Write-Info "Target: klz $Version (windows/$goarch)"
}

# --- pick install dir ------------------------------------------------------
Write-Step 3 "Preparing install directory"
if (-not $Dir) {
    $Dir = Join-Path $env:LOCALAPPDATA "Programs\klz"
}
Write-Info "Install directory: $Dir"
New-Item -ItemType Directory -Force -Path $Dir | Out-Null

# --- download & verify -----------------------------------------------------
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("klz-install-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

try {
    $baseUrl = "$WebBase/$Repo/releases/download/$Version"
    $binPath = Join-Path $tmp "klz.exe"
    $sumPath = Join-Path $tmp "checksums.txt"

    Write-Step 4 "Downloading and verifying $asset"
    if ($env:KLZ_OFFLINE_DIR) {
        Copy-Item -LiteralPath (Join-Path $env:KLZ_OFFLINE_DIR $asset) -Destination $binPath
        Copy-Item -LiteralPath (Join-Path $env:KLZ_OFFLINE_DIR "checksums.txt") -Destination $sumPath
    } else {
        if (-not (Try-Download "$baseUrl/$asset" $binPath)) { Fail "download failed for $asset ($Version)" }
        if (-not (Try-Download "$baseUrl/checksums.txt" $sumPath)) { Fail "download failed for checksums.txt" }

    }
    $expected = $null
    foreach ($line in Get-Content $sumPath) {
        $parts = $line.Trim() -split "\s+"
        if ($parts.Count -ge 2) {
            $name = [System.IO.Path]::GetFileName($parts[1].TrimStart("*"))
            if ($name -eq $asset) { $expected = $parts[0].ToLower(); break }
        }
    }
    if (-not $expected) { Fail "no checksum entry for $asset in checksums.txt" }

    $actual = (Get-FileHash -Algorithm SHA256 $binPath).Hash.ToLower()
    if ($actual -ne $expected) { Fail "sha256 mismatch: expected $expected, got $actual" }
    Write-Ok "SHA-256 checksum verified"

    # --- install -----------------------------------------------------------
    Write-Step 5 "Installing and checking klz"
    $target = Join-Path $Dir "klz.exe"
    $metadata = & $binPath version --format json | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0 -or $metadata.data.version -ne $Version) { Fail "candidate tag mismatch" }
    Copy-Item -Force $binPath $target
    Write-Ok "Installed to $target"

    # add to user PATH if missing
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $pathEntries = if ($userPath) { $userPath -split ";" } else { @() }
    if ($pathEntries -notcontains $Dir) {
        $newUserPath = if ($userPath) { "$userPath;$Dir" } else { $Dir }
        [Environment]::SetEnvironmentVariable("Path", $newUserPath, "User")
        Write-Ok "Added $Dir to your user PATH (restart your terminal to use it)"
    }

    $env:Path = "$Dir;$env:Path"
    & $target version
    if ($LASTEXITCODE -ne 0) { Fail "installed binary could not be run" }
    Write-Host ""
    Write-Ok "klz $Version installed successfully"
    Write-Host "  Install location: $target"
    Write-Host "  Next: run 'klz version' to verify, then 'klz new my-site --starter blank'. Web projects require Node.js 22.14+ (22.x) or 24.x and pnpm 10.28.2."
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
