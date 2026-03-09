#!/usr/bin/env bash

set -euo pipefail

SCRIPT_NAME="$(basename "$0")"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

usage() {
  cat <<'EOF'
Usage:
  quickstart.sh [options]

Options:
  --source-app <path>    Source Codex.app (default: /Applications/Codex.app)
  --output-app <path>    Output app path (default: /tmp/Codex-Intel.app)
  --workdir <path>       Build workdir (default: /tmp/codex-intel-build)
  --skip-build           Skip prepare-artifacts step
  --skip-cli-bundle      Do not bundle codex CLI into app
  --open                 Open rebuilt app when finished
  -h, --help             Show help
EOF
}

log() {
  printf '[%s] %s\n' "$SCRIPT_NAME" "$*"
}

SOURCE_APP="/Applications/Codex.app"
OUTPUT_APP="/tmp/Codex-Intel.app"
WORKDIR="/tmp/codex-intel-build"
SKIP_BUILD=0
SKIP_CLI_BUNDLE=0
OPEN_APP=0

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
    --workdir)
      WORKDIR="${2:-}"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    --skip-cli-bundle)
      SKIP_CLI_BUNDLE=1
      shift
      ;;
    --open)
      OPEN_APP=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\n' "$1" >&2
      exit 1
      ;;
  esac
done

if [[ "$SKIP_BUILD" -eq 0 ]]; then
  log "Preparing Intel artifacts"
  "${REPO_ROOT}/scripts/prepare-artifacts.sh" --workdir "$WORKDIR"
else
  log "Skipping artifact build"
fi

REPACK_ARGS=(
  --source-app "$SOURCE_APP"
  --artifact-dir "$WORKDIR"
  --output-app "$OUTPUT_APP"
)

if [[ "$SKIP_CLI_BUNDLE" -eq 1 ]]; then
  REPACK_ARGS+=(--skip-cli-bundle)
fi

log "Repackaging app"
"${REPO_ROOT}/scripts/repackage-codex-intel.sh" "${REPACK_ARGS[@]}"

if [[ "$OPEN_APP" -eq 1 ]]; then
  log "Opening ${OUTPUT_APP}"
  open "$OUTPUT_APP"
fi

log "Completed"

