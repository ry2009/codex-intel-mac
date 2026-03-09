#!/usr/bin/env bash

set -euo pipefail

SCRIPT_NAME="$(basename "$0")"

usage() {
  cat <<'EOF'
Usage:
  prepare-artifacts.sh [options]

Options:
  --workdir <path>                Build directory (default: /tmp/codex-intel-build)
  --electron-version <version>    Electron version (default: 40.0.0)
  --better-sqlite3-version <ver>  better-sqlite3 version (default: 12.5.0)
  --node-pty-version <version>    node-pty version (default: 1.1.0)
  --force-clean                   Remove workdir before building
  -h, --help                      Show help
EOF
}

log() {
  printf '[%s] %s\n' "$SCRIPT_NAME" "$*"
}

die() {
  printf '%s\n' "$*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1"
}

require_file() {
  local path="$1"
  [[ -f "$path" ]] || die "Missing file: $path"
}

first_existing() {
  local candidate
  for candidate in "$@"; do
    if [[ -e "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

WORKDIR="/tmp/codex-intel-build"
ELECTRON_VERSION="40.0.0"
BETTER_SQLITE3_VERSION="12.5.0"
NODE_PTY_VERSION="1.1.0"
FORCE_CLEAN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --workdir)
      WORKDIR="${2:-}"
      shift 2
      ;;
    --electron-version)
      ELECTRON_VERSION="${2:-}"
      shift 2
      ;;
    --better-sqlite3-version)
      BETTER_SQLITE3_VERSION="${2:-}"
      shift 2
      ;;
    --node-pty-version)
      NODE_PTY_VERSION="${2:-}"
      shift 2
      ;;
    --force-clean)
      FORCE_CLEAN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

require_command npm
require_command npx

if [[ "$FORCE_CLEAN" -eq 1 ]]; then
  log "Removing existing workdir: $WORKDIR"
  rm -rf "$WORKDIR"
fi

mkdir -p "$WORKDIR"
cd "$WORKDIR"

if [[ ! -f package.json ]]; then
  log "Initializing npm project in $WORKDIR"
  npm init -y >/dev/null
fi

log "Installing build dependencies"
npm install \
  "electron@${ELECTRON_VERSION}" \
  "better-sqlite3@${BETTER_SQLITE3_VERSION}" \
  "node-pty@${NODE_PTY_VERSION}" \
  "@electron/rebuild"

if [[ ! -d node_modules/electron/dist/Electron.app ]]; then
  log "Downloading Electron runtime payload"
  (cd node_modules/electron && node install.js)
fi

log "Rebuilding native modules for Electron x64"
npx electron-rebuild \
  -f \
  -w better-sqlite3,node-pty \
  --arch x64 \
  --version "$ELECTRON_VERSION" \
  --module-dir .

ELECTRON_APP="${WORKDIR}/node_modules/electron/dist/Electron.app"
BETTER_SQLITE3_NODE="${WORKDIR}/node_modules/better-sqlite3/build/Release/better_sqlite3.node"
PTY_NODE="$(first_existing \
  "${WORKDIR}/node_modules/node-pty/build/Release/pty.node" \
  "${WORKDIR}/node_modules/node-pty/prebuilds/darwin-x64/pty.node")"
SPAWN_HELPER="$(first_existing \
  "${WORKDIR}/node_modules/node-pty/build/Release/spawn-helper" \
  "${WORKDIR}/node_modules/node-pty/prebuilds/darwin-x64/spawn-helper")"

require_file "$BETTER_SQLITE3_NODE"
require_file "$PTY_NODE"
require_file "$SPAWN_HELPER"

cat > "${WORKDIR}/artifact-paths.env" <<EOF
ELECTRON_APP=${ELECTRON_APP}
BETTER_SQLITE3_NODE=${BETTER_SQLITE3_NODE}
PTY_NODE=${PTY_NODE}
SPAWN_HELPER=${SPAWN_HELPER}
EOF

log "Done"
printf '\nArtifacts:\n'
printf '  ELECTRON_APP=%s\n' "$ELECTRON_APP"
printf '  BETTER_SQLITE3_NODE=%s\n' "$BETTER_SQLITE3_NODE"
printf '  PTY_NODE=%s\n' "$PTY_NODE"
printf '  SPAWN_HELPER=%s\n' "$SPAWN_HELPER"
printf '\nSaved: %s\n' "${WORKDIR}/artifact-paths.env"

