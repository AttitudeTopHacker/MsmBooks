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

# Ensure R8 / AGP has generous Metaspace even if ~/.gradle/gradle.properties
# sets MaxMetaspaceSize=384m, without symlinking ~/.gradle/caches (which breaks
# Gradle 9.x Kotlin DSL accessors).
BASE_GRADLE_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
if [[ -f "$BASE_GRADLE_HOME/gradle.properties" ]] && grep -q "MaxMetaspaceSize=384m" "$BASE_GRADLE_HOME/gradle.properties"; then
  export GRADLE_OPTS="${GRADLE_OPTS:-} \"-Dorg.gradle.jvmargs=-Xmx3G -XX:MaxMetaspaceSize=1G\""
fi

if [[ -f "$ENV_FILE" ]]; then
  echo "Building Android Release APK with defines from $ENV_FILE..."
  "$FLUTTER_BIN" build apk --release --dart-define-from-file="$ENV_FILE"
else
  echo "Note: $ENV_FILE not found. Building offline-capable Android Release APK without cloud defines..."
  "$FLUTTER_BIN" build apk --release
fi

echo "APK ready at: $ROOT_DIR/build/app/outputs/flutter-apk/app-release.apk"
