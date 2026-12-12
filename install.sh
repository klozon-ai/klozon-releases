#!/usr/bin/env sh
# Install script for the klz CLI (macOS / Linux).
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh
#   curl -fsSL ... | sh -s -- --version v0.0.1 --dir /usr/local/bin
#
# Options:
#   --version TAG   Install a specific release tag (default: latest)
#   --dir PATH      Install directory (default: /usr/local/bin, fallback: ~/.local/bin)
#   --repo OWNER/R  Override the GitHub releases repo (default: klozon-ai/klozon-releases)
#   -h, --help      Show this help
#
# Environment:
#   KLZ_VERSION, KLZ_INSTALL_DIR, KLZ_RELEASE_REPO, KLZ_GITHUB_PROXY (comma-separated mirror prefixes)

set -eu

REPO="${KLZ_RELEASE_REPO:-klozon-ai/klozon-releases}"
VERSION="${KLZ_VERSION:-}"
INSTALL_DIR="${KLZ_INSTALL_DIR:-}"
WEB_BASE="https://github.com"

COLOR=0
if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then COLOR=1; fi

info() {
  if [ "$COLOR" -eq 1 ]; then printf '\033[1;34m==>\033[0m %s\n' "$*" >&2
  else printf '==> %s\n' "$*" >&2; fi
}
ok() {
  if [ "$COLOR" -eq 1 ]; then printf '\033[1;32m✓\033[0m %s\n' "$*" >&2
  else printf 'OK: %s\n' "$*" >&2; fi
}
warn() {
  if [ "$COLOR" -eq 1 ]; then printf '\033[1;33m!\033[0m %s\n' "$*" >&2
  else printf 'Warning: %s\n' "$*" >&2; fi
}
fail() {
  if [ "$COLOR" -eq 1 ]; then printf '\033[1;31m✗ Error:\033[0m %s\n' "$*" >&2
  else printf 'Error: %s\n' "$*" >&2; fi
  exit 1
}
step() { info "[$1/5] $2"; }

usage() {
  sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    --version) VERSION="${2:-}"; shift 2 ;;
    --dir) INSTALL_DIR="${2:-}"; shift 2 ;;
    --repo) REPO="${2:-}"; shift 2 ;;
    -h|--help) usage ;;
    *) fail "Unknown option: $1" ;;
  esac
done

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "required command '$1' not found in PATH"
}

need_cmd curl

# --- detect platform -------------------------------------------------------
step 1 "Detecting platform"
OS="$(uname -s)"
ARCH="$(uname -m)"

case "$OS" in
  Darwin) GOOS="darwin" ;;
  Linux) GOOS="linux" ;;
  *) fail "unsupported OS: $OS (use install.ps1 on Windows)" ;;
esac

case "$ARCH" in
  x86_64|amd64) GOARCH="amd64" ;;
  arm64|aarch64) GOARCH="arm64" ;;
  *) fail "unsupported architecture: $ARCH" ;;
esac

ASSET="klz-${GOOS}-${GOARCH}"

# --- resolve version -------------------------------------------------------
proxies() {
  if [ -n "${KLZ_GITHUB_PROXY:-}" ]; then
    printf '%s' "$KLZ_GITHUB_PROXY" | tr ',' '\n'
  else
    printf '%s\n' "https://ghfast.top/" "https://gh-proxy.com/"
  fi
}

# try_fetch <url> <outfile>: tries url directly, then via proxy mirrors.
try_fetch() {
  url="$1"; out="$2"; show_progress="${3:-no}"
  rm -f "$out"
  if [ "$show_progress" = "yes" ]; then
    if curl -fsSL --progress-bar --connect-timeout 15 "$url" -o "$out" && [ -s "$out" ]; then
      return 0
    fi
  elif curl -fsSL --connect-timeout 15 "$url" -o "$out" 2>/dev/null && [ -s "$out" ]; then
    return 0
  fi
  for p in $(proxies); do
    case "$url" in
      https://github.com/*)
        rm -f "$out"
        if [ "$show_progress" = "yes" ]; then
          if curl -fsSL --progress-bar --connect-timeout 15 "${p}${url}" -o "$out" && [ -s "$out" ]; then
            return 0
          fi
        elif curl -fsSL --connect-timeout 15 "${p}${url}" -o "$out" 2>/dev/null && [ -s "$out" ]; then
          return 0
        fi
        ;;
    esac
  done
  return 1
}

step 2 "Resolving release version"
if [ -z "$VERSION" ] || [ "$VERSION" = "latest" ]; then
  info "Looking up latest release for ${REPO}..."
  FINAL_URL="$(curl -fsSL -o /dev/null -w '%{url_effective}' --connect-timeout 15 \
    "${WEB_BASE}/${REPO}/releases/latest" 2>/dev/null || true)"
  if [ -z "$FINAL_URL" ]; then
    for p in $(proxies); do
      FINAL_URL="$(curl -fsSL -o /dev/null -w '%{url_effective}' --connect-timeout 15 \
        "${p}${WEB_BASE}/${REPO}/releases/latest" 2>/dev/null || true)"
      [ -n "$FINAL_URL" ] && break
    done
  fi
  VERSION="$(printf '%s' "$FINAL_URL" | sed -n 's|.*/releases/tag/\([^/?]*\).*|\1|p')"
  [ -n "$VERSION" ] || fail "could not resolve latest release tag"
fi
case "$VERSION" in v*) ;; *) VERSION="v${VERSION}" ;; esac
info "Target: klz ${VERSION} (${GOOS}/${GOARCH})"

# --- pick install dir ------------------------------------------------------
step 3 "Preparing install directory"
if [ -z "$INSTALL_DIR" ]; then
  if [ -w /usr/local/bin ]; then
    INSTALL_DIR="/usr/local/bin"
  else
    INSTALL_DIR="${HOME}/.local/bin"
  fi
fi
info "Install directory: ${INSTALL_DIR}"
mkdir -p "$INSTALL_DIR" 2>/dev/null || fail "cannot create install dir: $INSTALL_DIR"
if [ ! -w "$INSTALL_DIR" ]; then
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  else
    fail "install dir $INSTALL_DIR is not writable and sudo is unavailable; re-run with --dir ~/.local/bin"
  fi
else
  SUDO=""
fi

# --- download & verify -----------------------------------------------------
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

BASE_URL="${WEB_BASE}/${REPO}/releases/download/${VERSION}"
step 4 "Downloading and verifying ${ASSET}"
try_fetch "${BASE_URL}/${ASSET}" "${TMP_DIR}/klz" \
  yes || fail "download failed for ${ASSET} (${VERSION})"
try_fetch "${BASE_URL}/checksums.txt" "${TMP_DIR}/checksums.txt" \
  || fail "download failed for checksums.txt"

EXPECTED="$(awk -v a="$ASSET" '{n=$2; sub(/^\*/,"",n); if (n==a) print $1}' "${TMP_DIR}/checksums.txt" | head -n1)"
[ -n "$EXPECTED" ] || fail "no checksum entry for ${ASSET} in checksums.txt"

if command -v shasum >/dev/null 2>&1; then
  ACTUAL="$(shasum -a 256 "${TMP_DIR}/klz" | awk '{print $1}')"
else
  need_cmd sha256sum
  ACTUAL="$(sha256sum "${TMP_DIR}/klz" | awk '{print $1}')"
fi
[ "$EXPECTED" = "$ACTUAL" ] || fail "sha256 mismatch: expected $EXPECTED, got $ACTUAL"
ok "SHA-256 checksum verified"

# --- install ---------------------------------------------------------------
step 5 "Installing and checking klz"
chmod 0755 "${TMP_DIR}/klz"
$SUDO mv "${TMP_DIR}/klz" "${INSTALL_DIR}/klz"
$SUDO chmod 0755 "${INSTALL_DIR}/klz"
ok "Installed to ${INSTALL_DIR}/klz"

case ":$PATH:" in
  *":${INSTALL_DIR}:"*) ;;
  *) warn "${INSTALL_DIR} is not in your PATH. Add it with:"
     info "export PATH=\"${INSTALL_DIR}:\$PATH\"" ;;
esac

if ! "${INSTALL_DIR}/klz" version --format json 2>/dev/null; then
  "${INSTALL_DIR}/klz" version || fail "installed binary could not be run"
fi
printf '\n'
ok "klz ${VERSION} installed successfully"
printf '  Install location: %s\n' "${INSTALL_DIR}/klz" >&2
printf '  Next: run "klz version" to verify, then "klz init" to get started.\n' >&2
