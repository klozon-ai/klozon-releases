# Klozon 1.3.1

This repository distributes the CLI, platform checksums and installers. Install the CLI after the release is available. A web project needs Node.js 22.14+ (22.x) or 24.x and pnpm 10.28.2. Install Git for automatic repository initialization. Docker is optional for local SQLite development. No Go toolchain, developer checkout or private registry is needed.

## macOS and Linux

```sh
(
  set -e
  installer="$(mktemp)"
  trap 'rm -f "$installer"' EXIT
  curl -qfsSL --retry 3 --retry-delay 2 --connect-timeout 15 --max-time 120 \
    https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh -o "$installer"
  sh "$installer" --version v1.3.1
)
```

## Slow networks

On macOS and Linux the installer prefers the smaller versioned archive. It resumes interrupted transfers within the same run and restarts when a server cannot resume. It checks both SHA-256 digests and the CLI version before replacing an installation. By default GitHub supplies the tag and checksums. Built-in mirrors can supply payloads. Use only trusted sources for `KLZ_GITHUB_PROXY` because explicitly selected mirrors can also provide checksums.

The shared payload deadline defaults to 3600 seconds. Run `export KLZ_DOWNLOAD_TIMEOUT=7200` in the installer shell for a longer transfer. If dependency preflight times out, preserve the pnpm store and retry creation only if the target was untouched. Run `klz doctor --intent build --format json` on an existing site. Keep the pinned lockfile and integrity checks.

## Windows PowerShell

```powershell
$env:KLZ_VERSION = "v1.3.1"
irm https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex
```

## First project

```sh
node --version
pnpm --version
klz version --format json
klz template list
klz new my-site --template corporate-standard --style minimal-light --locale zh-CN --with-examples
cd my-site
klz doctor --intent build --format json
klz dev
```

Use `klz new example --starter blank` or `klz new example --starter base` for a minimal site. Run `npx skills add klozon-ai/klozon-skills --all` to install the four Skills. Open a new terminal if PATH changed. Check `command -v klz` or `Get-Command klz` if multiple copies exist.

## Distribution contract

The public release provides Darwin, Linux and Windows builds for amd64 and arm64, plus checksums.txt. The installer verifies the SHA-256 and tag before replacing a binary. Use KLZ_INSTALL_DIR for a custom installation directory. For offline validation set KLZ_OFFLINE_DIR to a reviewed release directory with the binary and checksums.txt and set KLZ_VERSION explicitly. Use authenticated, independently verified release assets for offline transfers.

Versioned catalog: https://raw.githubusercontent.com/klozon-ai/klozon-templates/v1.3.1/templates.json
The npm starter resolves to @klozon-ai/starter@1.3.1. Leave workspace provenance intact. Never roll a site back to an engine which cannot parse its schemas. The CLI installation does not provision hosting or publish a site.
