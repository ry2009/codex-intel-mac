#!/usr/bin/env bash

set -euo pipefail

SCRIPT_NAME="$(basename "$0")"

usage() {
  cat <<'EOF'
Usage:
  repackage-codex-intel.sh [options]

Options:
  --source-app <path>            Source Codex.app (default: /Applications/Codex.app)
  --output-app <path>            Output app path (default: /tmp/Codex-Intel.app)
  --artifact-dir <path>          Artifact directory from prepare-artifacts.sh
  --electron-app <path>          Electron.app x64 path
  --better-sqlite3 <path>        x64 better_sqlite3.node path
  --pty-node <path>              x64 pty.node path
  --spawn-helper <path>          x64 spawn-helper path
  --cli-bin <path>               x64 codex binary to bundle
  --skip-cli-bundle              Do not bundle a CLI binary
  --sparkle-node <path>          Optional x64 sparkle.node
  -h, --help                     Show help
EOF
}

log() {
  printf '[%s] %s\n' "$SCRIPT_NAME" "$*"
}

die() {
  printf '%s\n' "$*" >&2
  exit 1
}

require_file() {
  local path="$1"
  [[ -f "$path" ]] || die "Missing file: $path"
}

require_dir() {
  local path="$1"
  [[ -d "$path" ]] || die "Missing directory: $path"
}

copy_file() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  cp -f "$src" "$dst"
}

copy_dir() {
  local src="$1"
  local dst="$2"
  rm -rf "$dst"
  mkdir -p "$(dirname "$dst")"
  ditto "$src" "$dst"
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

detect_cli_bin() {
  local npm_root=""
  local candidates=()

  if command -v npm >/dev/null 2>&1; then
    npm_root="$(npm root -g 2>/dev/null || true)"
  fi

  if [[ -n "$npm_root" ]]; then
    candidates+=("${npm_root}/@openai/codex/node_modules/@openai/codex-darwin-x64/vendor/x86_64-apple-darwin/codex/codex")
    candidates+=("${npm_root}/@openai/codex-darwin-x64/vendor/x86_64-apple-darwin/codex/codex")
  fi

  candidates+=("/usr/local/lib/node_modules/@openai/codex/node_modules/@openai/codex-darwin-x64/vendor/x86_64-apple-darwin/codex/codex")
  candidates+=("/opt/homebrew/lib/node_modules/@openai/codex/node_modules/@openai/codex-darwin-x64/vendor/x86_64-apple-darwin/codex/codex")

  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

SOURCE_APP="/Applications/Codex.app"
OUTPUT_APP="/tmp/Codex-Intel.app"
ARTIFACT_DIR=""
ELECTRON_APP=""
BETTER_SQLITE3_NODE=""
PTY_NODE=""
SPAWN_HELPER=""
CLI_BIN=""
SPARKLE_NODE=""
SKIP_CLI_BUNDLE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --source-app)
      SOURCE_APP="${2:-}"
      shift 2
      ;;
    --output-app)
      OUTPUT_APP="${2:-}"
      shift 2
      ;;
    --artifact-dir)
      ARTIFACT_DIR="${2:-}"
      shift 2
      ;;
    --electron-app)
      ELECTRON_APP="${2:-}"
      shift 2
      ;;
    --better-sqlite3)
      BETTER_SQLITE3_NODE="${2:-}"
      shift 2
      ;;
    --pty-node)
      PTY_NODE="${2:-}"
      shift 2
      ;;
    --spawn-helper)
      SPAWN_HELPER="${2:-}"
      shift 2
      ;;
    --cli-bin)
      CLI_BIN="${2:-}"
      shift 2
      ;;
    --skip-cli-bundle)
      SKIP_CLI_BUNDLE=1
      shift
      ;;
    --sparkle-node)
      SPARKLE_NODE="${2:-}"
      shift 2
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

if [[ -n "$ARTIFACT_DIR" ]]; then
  require_dir "$ARTIFACT_DIR"

  [[ -n "$ELECTRON_APP" ]] || ELECTRON_APP="${ARTIFACT_DIR}/node_modules/electron/dist/Electron.app"
  [[ -n "$BETTER_SQLITE3_NODE" ]] || BETTER_SQLITE3_NODE="${ARTIFACT_DIR}/node_modules/better-sqlite3/build/Release/better_sqlite3.node"
  [[ -n "$PTY_NODE" ]] || PTY_NODE="$(first_existing \
    "${ARTIFACT_DIR}/node_modules/node-pty/build/Release/pty.node" \
    "${ARTIFACT_DIR}/node_modules/node-pty/prebuilds/darwin-x64/pty.node")"
  [[ -n "$SPAWN_HELPER" ]] || SPAWN_HELPER="$(first_existing \
    "${ARTIFACT_DIR}/node_modules/node-pty/build/Release/spawn-helper" \
    "${ARTIFACT_DIR}/node_modules/node-pty/prebuilds/darwin-x64/spawn-helper")"
fi

[[ -n "$ELECTRON_APP" ]] || die "Missing --electron-app (or provide --artifact-dir)"
[[ -n "$BETTER_SQLITE3_NODE" ]] || die "Missing --better-sqlite3 (or provide --artifact-dir)"
[[ -n "$PTY_NODE" ]] || die "Missing --pty-node (or provide --artifact-dir)"
[[ -n "$SPAWN_HELPER" ]] || die "Missing --spawn-helper (or provide --artifact-dir)"

if [[ -z "$CLI_BIN" && "$SKIP_CLI_BUNDLE" -eq 0 ]]; then
  CLI_BIN="$(detect_cli_bin || true)"
  if [[ -n "$CLI_BIN" ]]; then
    log "Auto-detected Intel codex CLI: $CLI_BIN"
  else
    log "Intel codex CLI not found; proceeding without bundling CLI"
    SKIP_CLI_BUNDLE=1
  fi
fi

require_dir "$SOURCE_APP"
require_dir "$ELECTRON_APP"
require_file "$BETTER_SQLITE3_NODE"
require_file "$PTY_NODE"
require_file "$SPAWN_HELPER"

if [[ "$SKIP_CLI_BUNDLE" -eq 0 ]]; then
  require_file "$CLI_BIN"
fi

if [[ -n "$SPARKLE_NODE" ]]; then
  require_file "$SPARKLE_NODE"
fi

ELECTRON_MAIN="${ELECTRON_APP}/Contents/MacOS/Electron"
ELECTRON_FRAMEWORKS_DIR="${ELECTRON_APP}/Contents/Frameworks"

require_file "$ELECTRON_MAIN"
require_dir "$ELECTRON_FRAMEWORKS_DIR"

for framework in \
  "Electron Framework.framework" \
  "Mantle.framework" \
  "ReactiveObjC.framework" \
  "Squirrel.framework"
do
  require_dir "${ELECTRON_FRAMEWORKS_DIR}/${framework}"
done

for helper in \
  "Electron Helper.app/Contents/MacOS/Electron Helper" \
  "Electron Helper (GPU).app/Contents/MacOS/Electron Helper (GPU)" \
  "Electron Helper (Plugin).app/Contents/MacOS/Electron Helper (Plugin)" \
  "Electron Helper (Renderer).app/Contents/MacOS/Electron Helper (Renderer)"
do
  require_file "${ELECTRON_FRAMEWORKS_DIR}/${helper}"
done

log "Copying source app bundle"
rm -rf "$OUTPUT_APP"
ditto "$SOURCE_APP" "$OUTPUT_APP"

OUTPUT_FRAMEWORKS_DIR="${OUTPUT_APP}/Contents/Frameworks"
OUTPUT_RESOURCES_DIR="${OUTPUT_APP}/Contents/Resources"
OUTPUT_UNPACKED_DIR="${OUTPUT_RESOURCES_DIR}/app.asar.unpacked"

log "Replacing Electron runtime binaries with x64 versions"
copy_file "$ELECTRON_MAIN" "${OUTPUT_APP}/Contents/MacOS/Codex"
chmod +x "${OUTPUT_APP}/Contents/MacOS/Codex"

copy_file \
  "${ELECTRON_FRAMEWORKS_DIR}/Electron Helper.app/Contents/MacOS/Electron Helper" \
  "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper.app/Contents/MacOS/Codex Helper"
chmod +x "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper.app/Contents/MacOS/Codex Helper"

copy_file \
  "${ELECTRON_FRAMEWORKS_DIR}/Electron Helper (GPU).app/Contents/MacOS/Electron Helper (GPU)" \
  "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper (GPU).app/Contents/MacOS/Codex Helper (GPU)"
chmod +x "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper (GPU).app/Contents/MacOS/Codex Helper (GPU)"

copy_file \
  "${ELECTRON_FRAMEWORKS_DIR}/Electron Helper (Plugin).app/Contents/MacOS/Electron Helper (Plugin)" \
  "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper (Plugin).app/Contents/MacOS/Codex Helper (Plugin)"
chmod +x "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper (Plugin).app/Contents/MacOS/Codex Helper (Plugin)"

copy_file \
  "${ELECTRON_FRAMEWORKS_DIR}/Electron Helper (Renderer).app/Contents/MacOS/Electron Helper (Renderer)" \
  "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper (Renderer).app/Contents/MacOS/Codex Helper (Renderer)"
chmod +x "${OUTPUT_FRAMEWORKS_DIR}/Codex Helper (Renderer).app/Contents/MacOS/Codex Helper (Renderer)"

for framework in \
  "Electron Framework.framework" \
  "Mantle.framework" \
  "ReactiveObjC.framework" \
  "Squirrel.framework"
do
  copy_dir "${ELECTRON_FRAMEWORKS_DIR}/${framework}" "${OUTPUT_FRAMEWORKS_DIR}/${framework}"
done

log "Installing x64 native addons"
copy_file \
  "$BETTER_SQLITE3_NODE" \
  "${OUTPUT_UNPACKED_DIR}/node_modules/better-sqlite3/build/Release/better_sqlite3.node"
chmod +x "${OUTPUT_UNPACKED_DIR}/node_modules/better-sqlite3/build/Release/better_sqlite3.node"

copy_file \
  "$PTY_NODE" \
  "${OUTPUT_UNPACKED_DIR}/node_modules/node-pty/build/Release/pty.node"
chmod +x "${OUTPUT_UNPACKED_DIR}/node_modules/node-pty/build/Release/pty.node"

copy_file \
  "$SPAWN_HELPER" \
  "${OUTPUT_UNPACKED_DIR}/node_modules/node-pty/build/Release/spawn-helper"
chmod +x "${OUTPUT_UNPACKED_DIR}/node_modules/node-pty/build/Release/spawn-helper"

copy_file \
  "$PTY_NODE" \
  "${OUTPUT_UNPACKED_DIR}/node_modules/node-pty/prebuilds/darwin-x64/pty.node"
chmod +x "${OUTPUT_UNPACKED_DIR}/node_modules/node-pty/prebuilds/darwin-x64/pty.node"

if [[ "$SKIP_CLI_BUNDLE" -eq 0 ]]; then
  log "Bundling x64 codex CLI"
  copy_file "$CLI_BIN" "${OUTPUT_RESOURCES_DIR}/codex"
  chmod +x "${OUTPUT_RESOURCES_DIR}/codex"
  copy_file "$CLI_BIN" "${OUTPUT_UNPACKED_DIR}/codex"
  chmod +x "${OUTPUT_UNPACKED_DIR}/codex"
else
  log "Skipping bundled CLI"
fi

if [[ -n "$SPARKLE_NODE" ]]; then
  log "Installing x64 sparkle.node"
  copy_file "$SPARKLE_NODE" "${OUTPUT_RESOURCES_DIR}/native/sparkle.node"
  chmod +x "${OUTPUT_RESOURCES_DIR}/native/sparkle.node"
  copy_file "$SPARKLE_NODE" "${OUTPUT_UNPACKED_DIR}/native/sparkle.node"
  chmod +x "${OUTPUT_UNPACKED_DIR}/native/sparkle.node"
else
  log "Removing sparkle.node (auto-update disabled)"
  rm -f "${OUTPUT_RESOURCES_DIR}/native/sparkle.node"
  rm -f "${OUTPUT_UNPACKED_DIR}/native/sparkle.node"
fi

log "Removing stale signatures and quarantine metadata"
find "$OUTPUT_APP" -name _CodeSignature -type d -prune -exec rm -rf {} +
xattr -cr "$OUTPUT_APP"

log "Ad-hoc signing rebuilt app"
codesign --force --deep --sign - "$OUTPUT_APP"

log "Verifying signature"
codesign --verify --deep --strict "$OUTPUT_APP"

log "Done: $OUTPUT_APP"
if [[ "$SKIP_CLI_BUNDLE" -eq 1 ]]; then
  printf '\nCLI was not bundled. Launch with:\n'
  printf '  CODEX_CLI_PATH=/absolute/path/to/intel/codex open %q\n' "$OUTPUT_APP"
fi

