#!/usr/bin/env bash
# =============================================================================
# sync-actions-to-ghes.sh
#
# Syncs a curated set of GitHub Actions from github.com to a GitHub Enterprise
# Server (GHES) instance using the official `actions-sync` tool.
#
# Prerequisites:
#   - actions-sync binary installed and on $PATH
#     https://github.com/actions/actions-sync/releases
#   - A PAT for github.com with: read:packages, repo (public_repo is enough)
#   - A PAT for your GHES instance with: admin:org, repo
# =============================================================================

set -euo pipefail

# -----------------------------------------------------------------------------
# Configuration — override via environment variables or edit defaults here
# -----------------------------------------------------------------------------

# Source (github.com)
GHCOM_PAT="${GHCOM_PAT:?'GHCOM_PAT (github.com PAT) must be set'}"

# Destination (GHES)
GHES_HOST="${GHES_HOST:?'GHES_HOST must be set (e.g. ghes.example.com)'}"
GHES_PAT="${GHES_PAT:?'GHES_PAT (GHES admin PAT) must be set'}"

# Local cache directory used by actions-sync between pull and push
CACHE_DIR="${CACHE_DIR:-/tmp/actions-sync-cache}"

# Optional: path to actions-sync binary (defaults to whatever is on $PATH)
ACTIONS_SYNC_BIN="${ACTIONS_SYNC_BIN:-actions-sync}"

# Concurrency for pull/push operations
CONCURRENT_REQUESTS="${CONCURRENT_REQUESTS:-4}"

# Path to the actions list file (one "owner/repo" per line; blank lines and
# lines starting with # are ignored)
ACTIONS_LIST_FILE="${ACTIONS_LIST_FILE:-actions-list.txt}"

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

log()  { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }
info() { log "INFO  $*"; }
warn() { log "WARN  $*" >&2; }
die()  { log "ERROR $*" >&2; exit 1; }

check_dependencies() {
  info "Checking dependencies..."
  if ! command -v "$ACTIONS_SYNC_BIN" &>/dev/null; then
    die "'actions-sync' not found. Download it from https://github.com/actions/actions-sync/releases"
  fi
  info "actions-sync found: $("$ACTIONS_SYNC_BIN" version 2>/dev/null || echo '<version unknown>')"
}

validate_actions_file() {
  [[ -f "$ACTIONS_LIST_FILE" ]] \
    || die "Actions list file not found: '$ACTIONS_LIST_FILE'. Set ACTIONS_LIST_FILE or pass it as the first argument."

  local count
  count=$(grep -cE '^[^#[:space:]]' "$ACTIONS_LIST_FILE" || true)
  [[ "$count" -gt 0 ]] \
    || die "Actions list file '$ACTIONS_LIST_FILE' contains no valid entries."

  info "Actions list file: $ACTIONS_LIST_FILE ($count actions)"
}

pull_actions() {
  info "--- PULL PHASE ---"
  info "Pulling actions from github.com into cache: $CACHE_DIR"

  "$ACTIONS_SYNC_BIN" pull \
    --cache-dir           "$CACHE_DIR" \
    --repo-name-list      "$ACTIONS_LIST_FILE" \
    --source-token        "$GHCOM_PAT" \
    --concurrent-requests "$CONCURRENT_REQUESTS"

  info "Pull complete."
}

push_actions() {
  info "--- PUSH PHASE ---"
  info "Pushing actions from cache to GHES: https://$GHES_HOST"

  "$ACTIONS_SYNC_BIN" push \
    --cache-dir              "$CACHE_DIR" \
    --destination-token      "$GHES_PAT" \
    --destination-url        "https://$GHES_HOST" \
    --concurrent-requests    "$CONCURRENT_REQUESTS"

  info "Push complete."
}

cleanup() {
  :  # nothing to clean up — actions file is managed by the caller
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------

main() {
  # Allow the actions list file to be passed as a positional argument
  if [[ $# -gt 0 ]]; then
    ACTIONS_LIST_FILE="$1"
  fi

  info "=============================="
  info " actions-sync  |  GHES Sync  "
  info "=============================="
  info "Target GHES: $GHES_HOST"

  check_dependencies
  validate_actions_file

  mkdir -p "$CACHE_DIR"

  pull_actions
  push_actions

  info "=============================="
  info " Sync finished successfully.  "
  info "=============================="
}

main "$@"
