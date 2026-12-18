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

# If ~/.gradle/gradle.properties caps MaxMetaspaceSize at 384m, AGP R8 release
# minification can fail with OutOfMemoryError: Metaspace. Use a temporary
# GRADLE_USER_HOME that reuses existing caches/wrapper/jdks without altering
# the user's global ~/.gradle configuration.
TEMP_GRADLE_HOME=""
cleanup() {
  if [[ -n "$TEMP_GRADLE_HOME" && -d "$TEMP_GRADLE_HOME" ]]; then
    rm -rf "$TEMP_GRADLE_HOME"
  fi
}
trap cleanup EXIT

BASE_GRADLE_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
if [[ -f "$BASE_GRADLE_HOME/gradle.properties" ]] && grep -q "MaxMetaspaceSize=384m" "$BASE_GRADLE_HOME/gradle.properties"; then
  TEMP_GRADLE_HOME="$(mktemp -d)"
  for sub in caches wrapper jdks native daemon notifications; do
    if [[ -e "$BASE_GRADLE_HOME/$sub" ]]; then
      ln -s "$BASE_GRADLE_HOME/$sub" "$TEMP_GRADLE_HOME/$sub"
    fi
  done
  cat > "$TEMP_GRADLE_HOME/gradle.properties" <<'EOF'
org.gradle.daemon=false
org.gradle.vfs.watch=false
org.gradle.jvmargs=-Xmx3G -XX:MaxMetaspaceSize=1G
EOF
  export GRADLE_USER_HOME="$TEMP_GRADLE_HOME"
fi

if [[ -f "$ENV_FILE" ]]; then
  echo "Building Android Release APK with defines from $ENV_FILE..."
  "$FLUTTER_BIN" build apk --release --dart-define-from-file="$ENV_FILE"
else
  echo "Note: $ENV_FILE not found. Building offline-capable Android Release APK without cloud defines..."
  "$FLUTTER_BIN" build apk --release
fi

echo "APK ready at: $ROOT_DIR/build/app/outputs/flutter-apk/app-release.apk"
