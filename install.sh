#!/usr/bin/env sh
# Install script for the klz CLI (macOS / Linux).
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh
#   curl -fsSL ... | sh -s -- --version v1.3.4 --dir /usr/local/bin
#
# Options:
#   --version TAG   Install a specific release tag (default: latest)
#   --dir PATH      Install directory (default: /usr/local/bin, fallback: ~/.local/bin)
#   --repo OWNER/R  Override the GitHub releases repo (default: klozon-ai/klozon-releases)
#   -h, --help      Show this help
#
# Environment:
#   KLZ_VERSION, KLZ_INSTALL_DIR, KLZ_RELEASE_REPO, KLZ_GITHUB_PROXY (comma-separated mirror prefixes)
#   KLZ_DOWNLOAD_TIMEOUT (seconds, default 3600 across all payload attempts)

set -eu

REPO="${KLZ_RELEASE_REPO:-klozon-ai/klozon-releases}"
VERSION="${KLZ_VERSION:-}"
INSTALL_DIR="${KLZ_INSTALL_DIR:-}"
WEB_BASE="https://github.com"
OFFLINE_DIR="${KLZ_OFFLINE_DIR:-}"
ACTIVE_PREFIX=""
# A single deadline covers all data sources and retries.
DOWNLOAD_TIMEOUT="${KLZ_DOWNLOAD_TIMEOUT:-3600}"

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
    printf '%s\n' direct "https://gh-proxy.com/" "https://gh-proxy.org/" "https://ghproxy.com/"
  fi
}

normalize_proxy() {
  case "$1" in
    ""|direct) printf '%s' "$1" ;;
    */) printf '%s' "$1" ;;
    *) printf '%s/' "$1" ;;
  esac
}

# Prefer GitHub unless the operator has explicitly selected mirrors.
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
  if [ -n "${KLZ_GITHUB_PROXY:-}" ] && [ "$ACTIVE_PREFIX" != "direct" ]; then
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

# Only the origin or user-selected mirrors can establish the version and
# checksums. Built-in mirrors can still supply the verified payload.
metadata_sources() {
  if [ -n "${KLZ_GITHUB_PROXY:-}" ]; then source_candidates; else printf '%s\n' direct; fi
}

checksum() {
  awk -v a="$1" '{n=$2; sub(/^\*/,"",n); if (n==a && length($1)==64 && $1 ~ /^[0-9a-fA-F]+$/) print tolower($1)}' "$TMP_DIR/checksums.txt"
}

sha256() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    sha256sum "$1" | awk '{print $1}'
  fi
}

# curl --retry alone misses DNS and TLS handshake interruptions on older
# macOS releases. Only use metadata from a successful request.
metadata_curl() {
  for n in 1 2 3; do
    if result="$(curl -qfsSL --connect-timeout 12 --max-time 45 "$@")"; then
      printf '%s' "$result"
      return 0
    else
      rc=$?
    fi
    case "$rc" in
      6|7|18|22|28|35|52|55|56|92) if [ "$n" -lt 3 ]; then sleep "$n"; fi ;;
      *) return 1 ;;
    esac
  done
  return 1
}

fetch_checksums() {
  for src in $(metadata_sources); do
    target="$(build_url "$src" "$BASE_URL/checksums.txt")"
    if metadata_curl "$target" -o "$TMP_DIR/checksums.txt" && [ -n "$(checksum "$ASSET")" ]; then
      ACTIVE_PREFIX="$src"
      return 0
    fi
  done
  fail "cannot obtain checksums for $VERSION; check GitHub access or configure a trusted KLZ_GITHUB_PROXY"
}

# Resume the same immutable asset within this invocation. A server without
# Range support gets a clean retry. No bytes are used before digest validation.
fetch_asset() {
  file="$1"; out="$2"; digest="$3"
  for src in $(source_candidates); do
    target="$(build_url "$src" "$BASE_URL/$file")"
    for attempt in 1 2 3; do
      left=$((DEADLINE - $(date +%s)))
      [ "$left" -gt 0 ] || fail "download time limit reached; increase KLZ_DOWNLOAD_TIMEOUT (seconds)"
      if [ -s "$out" ]; then
        info "Resuming $file (attempt $attempt)"
      else
        info "Fetching $file (attempt $attempt)"
      fi
      if http="$(curl -qfL --progress-bar --connect-timeout 15 --max-time "$left" \
          --speed-limit 1 --speed-time 90 -C - -o "$out" -w '%{http_code}' "$target")"; then
        if [ -s "$out" ] && [ "$(sha256 "$out")" = "$digest" ]; then
          return 0
        fi
        warn "SHA-256 mismatch for $file; discarding invalid download"
        rm -f "$out"
        break
      else
        rc=$?
      fi
      case "$rc:$http" in
        33:*|36:*|22:416) rm -f "$out" ;; # Range rejected
        6:*|7:*|18:*|28:*|35:*|52:*|55:*|56:*|92:*|22:408|22:429|22:5??)
          if [ "$attempt" -lt 3 ]; then sleep "$attempt"; fi ;;
        23:*) fail "cannot write $file; check free space and permissions" ;;
        *) break ;;
      esac
    done
    warn "Source unavailable or invalid; trying the next source"
  done
  return 1
}

step 2 "Resolving release version"
if [ -n "$OFFLINE_DIR" ] && { [ -z "$VERSION" ] || [ "$VERSION" = latest ]; }; then
  fail "Set an explicit KLZ_VERSION when installing from verified offline assets."
fi
if [ -z "$VERSION" ] || [ "$VERSION" = "latest" ]; then
  info "Looking up latest release for ${REPO}..."
  VERSION=""
  for src in $(metadata_sources); do
    target="$(build_url "$src" "${WEB_BASE}/${REPO}/releases/latest")"
    # Read the tag from Location without fetching the HTML release page.
    # A mirror can move to another host before returning the tag.
    for _ in 1 2; do
      location="$(metadata_curl -I --no-location -o /dev/null -w '%{redirect_url}' "$target" 2>/dev/null)" || break
      location="${location%%#*}"
      case "$location" in
        */releases/tag/*)
          VERSION="$(printf '%s' "$location" | sed -n 's|.*/releases/tag/\([^/?#]*\).*|\1|p')"
          break ;;
        https://*/releases/latest) target="$location" ;;
        *) break ;;
      esac
    done
    # Only explicitly selected mirrors can also provide release metadata.
    if [ -z "$VERSION" ] && [ "$src" != direct ]; then
      api="$(build_url "$src" "https://api.github.com/repos/$REPO/releases/latest")"
      if release="$(metadata_curl "$api" 2>/dev/null)"; then
        VERSION="$(printf '%s\n' "$release" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\(v[0-9][0-9]*[.][0-9][0-9]*[.][0-9][0-9]*\)".*/\1/p' | head -n 1)"
      fi
    fi
    if [ -n "$VERSION" ]; then ACTIVE_PREFIX="$src"; break; fi
  done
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
if ! command -v shasum >/dev/null 2>&1; then need_cmd sha256sum; fi
if [ -n "$OFFLINE_DIR" ]; then
  cp "$OFFLINE_DIR/$ASSET" "$TMP_DIR/klz"
  cp "$OFFLINE_DIR/checksums.txt" "$TMP_DIR/checksums.txt"
else
  case "$DOWNLOAD_TIMEOUT" in
    ''|0*|*[!0-9]*|???????*) fail "KLZ_DOWNLOAD_TIMEOUT must be 1-999999 seconds" ;;
  esac
  fetch_checksums
  DEADLINE=$(( $(date +%s) + DOWNLOAD_TIMEOUT ))
  ARCHIVE="$ASSET-$VERSION.tar.gz"
  ARCHIVE_SHA="$(checksum "$ARCHIVE")"
  if [ -n "$ARCHIVE_SHA" ] && command -v tar >/dev/null 2>&1; then
    fetch_asset "$ARCHIVE" "$TMP_DIR/archive" "$ARCHIVE_SHA" || fail "download failed for $ARCHIVE"
    # Extract only the CLI to a fixed path, never filenames supplied by tar.
    tar -xOzf "$TMP_DIR/archive" klz > "$TMP_DIR/klz" || fail "invalid release archive"
  else
    fetch_asset "$ASSET" "$TMP_DIR/klz" "$(checksum "$ASSET")" || fail "download failed for $ASSET"
  fi
fi
EXPECTED="$(checksum "$ASSET")"
[ -n "$EXPECTED" ] || fail "no checksum entry for $ASSET in checksums.txt"
[ "$EXPECTED" = "$(sha256 "$TMP_DIR/klz")" ] || fail "sha256 mismatch for $ASSET"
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
