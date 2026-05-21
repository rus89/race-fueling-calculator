#!/usr/bin/env bash
# ABOUTME: Cloudflare Pages build entrypoint — installs Flutter, runs pub get, builds web release.
# ABOUTME: Invoked by Cloudflare Pages (Build command: bash scripts/cloudflare-build.sh).
set -euo pipefail

FLUTTER_CHANNEL="${FLUTTER_CHANNEL:-stable}"
FLUTTER_HOME="${HOME}/flutter"

if [[ ! -x "${FLUTTER_HOME}/bin/flutter" ]]; then
  echo "Cloning Flutter SDK (${FLUTTER_CHANNEL}) into ${FLUTTER_HOME}"
  git clone --depth 1 --branch "${FLUTTER_CHANNEL}" \
    https://github.com/flutter/flutter.git "${FLUTTER_HOME}"
fi

export PATH="${FLUTTER_HOME}/bin:${PATH}"

flutter --version
flutter config --no-analytics
flutter pub get

cd packages/app
flutter build web --release

echo "Build output: packages/app/build/web"
