#!/usr/bin/env bash
# Builds the personal MIMO APK and prints its name and size.
#   tool/build_apk.sh            -> arm64 release  (dist/sahbi-<version>-<sha>.apk)
#   tool/build_apk.sh universal  -> all ABIs
# Env: SAHBI_BACKEND_URL (default: the Vercel backend), MIMO_PERSONAL (default true).
# Needs a Flutter SDK + Android SDK. On a phone-only setup, GitHub Actions
# (.github/workflows/android.yml) builds the same APK instead.
set -euo pipefail
cd "$(dirname "$0")/.."

mode="${1:-arm64}"
version="$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)"
sha="$(git rev-parse --short HEAD 2>/dev/null || echo nogit)"
backend="${SAHBI_BACKEND_URL:-https://sahbi-8jkp.vercel.app}"
defines=(
  "--dart-define=SAHBI_BACKEND_URL=$backend"
  "--dart-define=SAHBI_VERSION=$version+$sha"
  "--dart-define=MIMO_PERSONAL=${MIMO_PERSONAL:-true}"
)

if [[ "$mode" == "universal" ]]; then
  flutter build apk --release "${defines[@]}"
  src="build/app/outputs/flutter-apk/app-release.apk"
  name="sahbi-$version-$sha-universal.apk"
else
  flutter build apk --release --split-per-abi --target-platform android-arm64 "${defines[@]}"
  src="build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
  name="sahbi-$version-$sha.apk"
fi

mkdir -p dist
cp "$src" "dist/$name"
bytes="$(stat -c %s "dist/$name" 2>/dev/null || stat -f %z "dist/$name")"
printf 'dist/%s  %s bytes (%s MB)\n' "$name" "$bytes" "$(awk "BEGIN{printf \"%.1f\", $bytes/1048576}")"
