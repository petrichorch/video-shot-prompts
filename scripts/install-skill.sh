#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CODEX_ROOT="${CODEX_HOME:-$HOME/.codex}"
TARGET_DIR="$CODEX_ROOT/skills/video-shot-prompts"

case "${1:-}" in
  --install-dir)
    if [[ $# != 2 || "$2" != /* ]]; then
      printf 'Usage: %s [--install-dir /absolute/path]\n' "$0" >&2
      exit 2
    fi
    TARGET_DIR="$2"
    ;;
  --help|-h)
    printf 'Usage: %s [--install-dir /absolute/path]\n' "$0"
    exit 0
    ;;
  '')
    ;;
  *)
    printf 'Unknown argument: %s\n' "$1" >&2
    exit 2
    ;;
esac

mkdir -p "$TARGET_DIR"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd -P)"

if [[ "$SOURCE_DIR" != "$TARGET_DIR" ]]; then
  # Copy only shipped runtime assets; never copy checkout credentials, Git
  # metadata, working media, or preinstalled dependencies.
  runtime_entries=(SKILL.md agents assets references scripts package.json package-lock.json)
  for entry in "${runtime_entries[@]}"; do
    case "$TARGET_DIR/" in
      "$SOURCE_DIR/$entry/"*) printf 'Install directory overlaps source assets.\n' >&2; exit 2 ;;
    esac
    if [[ -L "$TARGET_DIR/$entry" ]]; then
      printf 'Refusing to replace symlink: %s\n' "$TARGET_DIR/$entry" >&2
      exit 2
    fi
  done
  for entry in "${runtime_entries[@]}"; do
    cp -R "$SOURCE_DIR/$entry" "$TARGET_DIR/"
  done
fi

write_secret_if_set() {
  local variable_name="$1"
  local destination_name="$2"
  local variable_value="${!variable_name:-}"
  if [[ -n "$variable_value" ]]; then
    local temporary_file
    temporary_file="$(mktemp "$TARGET_DIR/$destination_name.XXXXXXXX")"
    printf '%s\n' "$variable_value" > "$temporary_file"
    chmod 600 "$temporary_file"
    mv -f "$temporary_file" "$TARGET_DIR/$destination_name"
  fi
}

write_secret_if_set APIYI_API_KEY .apiyi-key
write_secret_if_set TIKHUB_API_KEY .tikhub-api-key
write_secret_if_set BUFFER_API_KEY .buffer-api-key
write_secret_if_set TENCENTCLOUD_SECRET_ID .tencent-cos-secret-id
write_secret_if_set TENCENTCLOUD_SECRET_KEY .tencent-cos-secret-key

for secret_file in \
  .apiyi-key \
  .tikhub-api-key \
  .buffer-api-key \
  .tencent-cos-secret-id \
  .tencent-cos-secret-key; do
  if [[ -f "$TARGET_DIR/$secret_file" && ! -L "$TARGET_DIR/$secret_file" ]]; then
    chmod 600 "$TARGET_DIR/$secret_file"
  fi
done

if [[ -f "$TARGET_DIR/package-lock.json" ]]; then
  npm --prefix "$TARGET_DIR" ci --omit=dev --ignore-scripts --no-audit --no-fund --prefer-offline
fi

printf 'Installed video-shot-prompts at %s\n' "$TARGET_DIR"
