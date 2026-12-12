# Install script for the klz CLI (Windows PowerShell 5.1+ / PowerShell 7+).
#
# Usage:
#   irm https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex
#   irm https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex
#   $env:KLZ_VERSION="v0.0.2"; $env:KLZ_INSTALL_DIR="D:\klz"; irm <url> | iex
#
# Environment overrides: KLZ_VERSION, KLZ_INSTALL_DIR, KLZ_RELEASE_REPO, KLZ_GITHUB_PROXY

param(
    [string]$Version = $env:KLZ_VERSION,
    [string]$Dir = $env:KLZ_INSTALL_DIR,
    [string]$Repo = $(if ($env:KLZ_RELEASE_REPO) { $env:KLZ_RELEASE_REPO } else { "klozon-ai/klozon-releases" })
)

$ErrorActionPreference = "Stop"
$WebBase = "https://github.com"

function Write-Log($msg) { Write-Host $msg }
function Fail($msg) { Write-Host "Error: $msg" -ForegroundColor Red; exit 1 }

# --- detect architecture ---------------------------------------------------
$arch = $env:PROCESSOR_ARCHITECTURE
switch ($arch) {
    "AMD64" { $goarch = "amd64" }
    "ARM64" { $goarch = "arm64" }
    default { Fail "unsupported architecture: $arch" }
}
$asset = "klz-windows-$goarch.exe"

# --- proxy fallback helper -------------------------------------------------
function Get-Proxies {
    if ($env:KLZ_GITHUB_PROXY) {
        return $env:KLZ_GITHUB_PROXY.Split(",") | ForEach-Object { $_.Trim() } | Where-Object { $_ }
    }
    return @("https://ghfast.top/", "https://gh-proxy.com/")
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
if (-not $Version -or $Version -eq "latest") {
    Write-Log "-> Resolving latest release tag for $Repo..."
    $resolved = $null
    try {
        $resp = Invoke-WebRequest -UseBasicParsing -Uri "$WebBase/$Repo/releases/latest" `
            -MaximumRedirection 0 -TimeoutSec 15 -ErrorAction SilentlyContinue
    } catch {
        $resp = $_.Exception.Response
    }
    if ($resp -and $resp.Headers.Location) {
        $resolved = ($resp.Headers.Location -split "/tag/")[-1].Split("?")[0].Split("/")[0]
    }
    if (-not $resolved) {
        foreach ($p in Get-Proxies) {
            try {
                $resp = Invoke-WebRequest -UseBasicParsing -Uri ($p + "$WebBase/$Repo/releases/latest") `
                    -MaximumRedirection 0 -TimeoutSec 15 -ErrorAction SilentlyContinue
            } catch {
                $resp = $_.Exception.Response
            }
            if ($resp -and $resp.Headers.Location) {
                $resolved = ($resp.Headers.Location -split "/tag/")[-1].Split("?")[0].Split("/")[0]
                break
            }
        }
    }
    if (-not $resolved) { Fail "could not resolve latest release tag" }
    $Version = $resolved
}
if (-not $Version.StartsWith("v")) { $Version = "v$Version" }
Write-Log "-> Installing klz $Version (windows/$goarch)"

# --- pick install dir ------------------------------------------------------
if (-not $Dir) {
    $Dir = Join-Path $env:LOCALAPPDATA "Programs\klz"
}
New-Item -ItemType Directory -Force -Path $Dir | Out-Null

# --- download & verify -----------------------------------------------------
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("klz-install-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

try {
    $baseUrl = "$WebBase/$Repo/releases/download/$Version"
    $binPath = Join-Path $tmp "klz.exe"
    $sumPath = Join-Path $tmp "checksums.txt"

    Write-Log "-> Downloading $asset"
    if (-not (Try-Download "$baseUrl/$asset" $binPath)) { Fail "download failed for $asset ($Version)" }
    if (-not (Try-Download "$baseUrl/checksums.txt" $sumPath)) { Fail "download failed for checksums.txt" }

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
    Write-Log "-> Checksum verified"

    # --- install -----------------------------------------------------------
    $target = Join-Path $Dir "klz.exe"
    Copy-Item -Force $binPath $target
    Write-Log "-> Installed to $target"

    # add to user PATH if missing
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if (-not ($userPath.Split(";") -contains $Dir)) {
        [Environment]::SetEnvironmentVariable("Path", "$userPath;$Dir", "User")
        Write-Log "-> Added $Dir to your user PATH (restart your terminal to pick it up)"
    }

    & $target version
    Write-Log "Done."
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
