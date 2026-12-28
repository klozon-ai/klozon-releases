#!/usr/bin/env sh
# Install script for the klz CLI (macOS / Linux).
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh
#   curl -fsSL ... | sh -s -- --version v1.3.0 --dir /usr/local/bin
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
OFFLINE_DIR="${KLZ_OFFLINE_DIR:-}"
ACTIVE_PREFIX=""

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

[ -n "$OFFLINE_DIR" ] || need_cmd curl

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
    printf '%s\n' "https://ghfast.top/" "https://gh-proxy.com/" "https://ghproxy.net/" "https://hub.gitmirror.com/"
  fi
}

normalize_proxy() {
  case "$1" in
    ""|direct) printf '%s' "$1" ;;
    */) printf '%s' "$1" ;;
    *) printf '%s/' "$1" ;;
  esac
}

# Emit ordered source prefixes (mirrors first, direct GitHub fallback last).
source_candidates() {
  if [ -n "$ACTIVE_PREFIX" ]; then
    printf '%s\n' "$ACTIVE_PREFIX"
  fi
  for p in $(proxies); do
    p="$(normalize_proxy "$p")"
    if [ -n "$p" ] && [ "$p" != "$ACTIVE_PREFIX" ]; then
      printf '%s\n' "$p"
    fi
  done
  if [ "$ACTIVE_PREFIX" != "direct" ]; then
    case ",${KLZ_GITHUB_PROXY:-}," in
      *,direct,*) ;;
      *) printf '%s\n' "direct" ;;
    esac
  fi
}

build_url() {
  prefix="$1"; url="$2"
  if [ "$prefix" = "direct" ]; then
    printf '%s' "$url"
  else
    printf '%s%s' "$prefix" "$url"
  fi
}

# try_fetch <url> <outfile> [show_progress]: tries candidate sources with slow-link fallback.
try_fetch() {
  url="$1"; out="$2"; show_progress="${3:-no}"
  for src in $(source_candidates); do
    case "$url" in
      https://github.com/*) ;;
      *) [ "$src" = "direct" ] || continue ;;
    esac
    target="$(build_url "$src" "$url")"
    rm -f "$out"
    if [ "$show_progress" = "yes" ]; then
      if [ "$src" = "direct" ]; then
        info "Fetching directly from github.com..."
      else
        info "Fetching via mirror ${src}..."
      fi
      if curl -fL --progress-bar --connect-timeout 8 --speed-limit 51200 --speed-time 10 "$target" -o "$out" && [ -s "$out" ]; then
        ACTIVE_PREFIX="$src"
        return 0
      fi
      warn "Download from ${src} failed or too slow, trying next source..."
    else
      if curl -fsSL --connect-timeout 8 --max-time 15 "$target" -o "$out" 2>/dev/null && [ -s "$out" ]; then
        ACTIVE_PREFIX="$src"
        return 0
      fi
    fi
  done
  return 1
}

step 2 "Resolving release version"
if [ -n "$OFFLINE_DIR" ] && { [ -z "$VERSION" ] || [ "$VERSION" = latest ]; }; then
  fail "Set an explicit KLZ_VERSION when installing from verified offline assets."
fi
if [ -z "$VERSION" ] || [ "$VERSION" = "latest" ]; then
  info "Looking up latest release for ${REPO}..."
  FINAL_URL=""
  for src in $(source_candidates); do
    target="$(build_url "$src" "${WEB_BASE}/${REPO}/releases/latest")"
    FINAL_URL="$(curl -fsSLI -o /dev/null -w '%{url_effective}' --connect-timeout 6 --max-time 12 \
      "$target" 2>/dev/null || true)"
    case "$FINAL_URL" in
      */releases/tag/*)
        ACTIVE_PREFIX="$src"
        break
        ;;
      *)
        FINAL_URL=""
        ;;
    esac
  done
  VERSION="$(printf '%s' "$FINAL_URL" | sed -n 's|.*/releases/tag/\([^/?]*\).*|\1|p')"
  [ -n "$VERSION" ] || fail "could not resolve latest release tag"
fi
case "$VERSION" in v*) ;; *) VERSION="v${VERSION}" ;; esac
printf '%s\n' "$VERSION" | grep -Eq '^v[0-9]+[.][0-9]+[.][0-9]+$' || fail "expected vX.Y.Z"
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
if [ -n "$OFFLINE_DIR" ]; then
  cp "$OFFLINE_DIR/$ASSET" "$TMP_DIR/klz"
  cp "$OFFLINE_DIR/checksums.txt" "$TMP_DIR/checksums.txt"
else
try_fetch "${BASE_URL}/${ASSET}" "${TMP_DIR}/klz" \
  yes || fail "download failed for ${ASSET} (${VERSION})"
try_fetch "${BASE_URL}/checksums.txt" "${TMP_DIR}/checksums.txt" \
  || fail "download failed for checksums.txt"

fi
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
META="$("${TMP_DIR}/klz" version --format json)" || fail "candidate cannot run"
printf '%s\n' "$META" | grep -Fq '"version": "'"${VERSION}"'"'  || fail "candidate tag mismatch"
$SUDO mv "${TMP_DIR}/klz" "${INSTALL_DIR}/klz"
$SUDO chmod 0755 "${INSTALL_DIR}/klz"
ok "Installed to ${INSTALL_DIR}/klz"

case ":$PATH:" in
  *":${INSTALL_DIR}:"*) ;;
  *) warn "${INSTALL_DIR} is not in your PATH. Add it with:"
     info "export PATH=\"${INSTALL_DIR}:\$PATH\"" ;;
esac

"${INSTALL_DIR}/klz" version || fail "installed binary could not be run"
printf '\n'
ok "klz ${VERSION} installed successfully"
printf '  Install location: %s\n' "${INSTALL_DIR}/klz" >&2
printf '  Next: run "klz version" to verify, then "klz new my-site --starter blank". Use Node.js 22.14+ (22.x) or 24.x and pnpm 10.28.2 for web projects.\n' >&2
