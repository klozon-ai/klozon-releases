```text
  _  __ _     ______
 | |/ /| |   |__  /
 | ' / | |      / /
 | . \ | |___  / /__
 |_|\_\|_____|/_____|
```

# klozon-releases

**English** | [简体中文](README.zh-CN.md)

Official release repository for the Klozon `klz` CLI. It hosts the **prebuilt binaries, checksums, install scripts, curated Starter registry, and template artifacts**.

## Curated Starter registry

`starters.json` at the repository root is the default curated registry read by
`klz init`, `klz starter list`, and `npm create @klozon-ai/site`. Copy the reviewed
`klozon-starter/registry/starters.json` from the source repository and place the
matching verified tarball under `artifacts/<id>-<version>.tgz` before updating
its version or `integrity` here. Keep this registry small: it contains curated
entries only; clients provide the `Other` choice themselves.

All curated Starters are currently distributed directly via verified tarballs in
`artifacts/<id>-<version>.tgz` rather than separate npm packages (such as
`@klozon-ai/starter-corporate-standard`). If a Starter is published via npm in
the future, switch its `source` to the npm package identifier only after
`npm view <package>@<version> version` returns that version: `klz init`
resolves npm metadata before downloading, so an early switch fails with a 404.

## Install klz CLI

### macOS / Linux

```bash
# Standard one-line install (fetches the latest release automatically)
curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh

# Accelerated install via China GitHub mirror
curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh
```

### Windows (PowerShell)

```powershell
# Standard one-line install (fetches the latest release automatically)
irm https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex

# Accelerated install via China GitHub mirror
irm https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex

# Specify a version tag or custom install directory
$env:KLZ_VERSION="v0.0.2"; $env:KLZ_INSTALL_DIR="D:\klz"; irm https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex
```

The installer detects your OS and CPU architecture, downloads the matching binary from [Releases](../../releases), verifies its SHA-256 checksum against `checksums.txt`, and installs it to a PATH directory:

| Platform | Architectures | Default install location |
| --- | --- | --- |
| macOS | amd64 (Intel) / arm64 (Apple Silicon) | `/usr/local/bin` (falls back to `~/.local/bin` if not writable) |
| Linux | amd64 / arm64 | `/usr/local/bin` (falls back to `~/.local/bin` if not writable) |
| Windows | amd64 / arm64 | `%LOCALAPPDATA%\Programs\klz` (added to user PATH automatically) |

### Common options

```bash
# Standard one-line install (fetches the latest release automatically)
curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh

# Accelerated install via China GitHub mirror
curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh

# Specify a version tag or custom install directory
curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh -s -- --version v0.0.2 --dir ~/.local/bin
```

### Environment variables

| Variable | Description |
| --- | --- |
| `KLZ_VERSION` | Pin the version to install (same as `--version`) |
| `KLZ_INSTALL_DIR` | Custom install directory (same as `--dir`) |
| `KLZ_RELEASE_REPO` | Override the releases repo (default `klozon-ai/klozon-releases`, useful for forks/private mirrors) |
| `KLZ_GITHUB_PROXY` | Comma-separated GitHub mirror prefixes (built-in fallback includes `ghfast.top`, `gh-proxy.com`) |

## Upgrading

Once installed, `klz` ships with a self-update command that reuses the same asset naming, SHA-256 verification, and mirror fallback as the install script — no need to rerun it:

```bash
klz upgrade            # upgrade to the latest version
klz upgrade --check    # check for a new version without installing
klz upgrade --tag v0.0.2   # upgrade / roll back to a specific version
```

## Manual download

Each release ships the following assets (`{os}` ∈ `linux/darwin/windows`, `{arch}` ∈ `amd64/arm64`):

- `klz-{os}-{arch}[.exe]`: standalone executable binary
- `klz-{os}-{arch}-{tag}.tar.gz` / `.zip`: archive bundle including the README
- `checksums.txt`: SHA-256 checksums for all assets
- `install.sh` / `install.ps1`: copies of the installers in this repo

Manual verification example:

```bash
curl -fsSLO https://github.com/klozon-ai/klozon-releases/releases/latest/download/klz-darwin-arm64
curl -fsSLO https://github.com/klozon-ai/klozon-releases/releases/latest/download/checksums.txt
grep klz-darwin-arm64 checksums.txt | shasum -a 256 -c -
chmod +x klz-darwin-arm64 && sudo mv klz-darwin-arm64 /usr/local/bin/klz
```

## After installation

```bash
klz version          # verify the installation
klz init             # initialize a standalone site workspace in an empty directory
```

## License

[Apache License 2.0](LICENSE)
