#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

FLUTTER_BIN="${FLUTTER_BIN:-$(command -v flutter || true)}"
if [[ -z "$FLUTTER_BIN" && -x "$HOME/flutter/bin/flutter" ]]; then
  FLUTTER_BIN="$HOME/flutter/bin/flutter"
fi
if [[ -z "$FLUTTER_BIN" ]]; then
  echo "Error: flutter binary not found on PATH or at \$HOME/flutter/bin/flutter" >&2
  exit 1
fi

ENV_FILE="${1:-config/env.json}"

if [[ -f "$ENV_FILE" ]]; then
  echo "Building Linux Desktop Release with defines from $ENV_FILE..."
  "$FLUTTER_BIN" build linux --release --dart-define-from-file="$ENV_FILE"
else
  echo "Note: $ENV_FILE not found. Building offline-capable Linux Desktop Release without cloud defines..."
  "$FLUTTER_BIN" build linux --release
fi

echo "Desktop bundle ready at: $ROOT_DIR/build/linux/x64/release/bundle/msm_books"
