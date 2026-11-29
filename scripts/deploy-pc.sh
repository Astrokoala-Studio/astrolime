#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(grep -o '"versionName"[[:space:]]*:[[:space:]]*"[^"]*"' "${ROOT_DIR}/AppScope/app.json5" | head -n1 | sed 's/.*"versionName"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')"

export DEVECO_HOME="/Applications/DevEco-Studio.app/Contents"
export JAVA_HOME="${DEVECO_HOME}/jbr/Contents/Home"
export HAPSIGN_JAVA="${JAVA_HOME}/bin/java"
export HAPSIGN_KEYTOOL="${JAVA_HOME}/bin/keytool"
export HAPSIGN_HAP_SIGN_TOOL="${DEVECO_HOME}/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar"
export HAPSIGN_HDC="${DEVECO_HOME}/sdk/default/openharmony/toolchains/hdc"
export PATH="$HOME/.local/bin:${JAVA_HOME}/bin:${DEVECO_HOME}/sdk/default/openharmony/toolchains:${PATH}"

TARGET="${1:-192.168.31.135:36673}"
HAP_PATH="${2:-${ROOT_DIR}/dist/Astrolime-${VERSION}-unsigned.hap}"

"${HAPSIGN_HDC}" tconn "${TARGET}" || true
exec hapsign deploy \
  --hap "${HAP_PATH}" \
  --serial "${TARGET}" \
  --state-dir "${HOME}/.local/share/hapsign/state" \
  --json
