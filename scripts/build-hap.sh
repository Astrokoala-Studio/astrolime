#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="${ROOT_DIR}/dist"

VERSION="$(grep -o '"versionName"[[:space:]]*:[[:space:]]*"[^"]*"' "${ROOT_DIR}/AppScope/app.json5" | head -n1 | sed 's/.*"versionName"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')"
BUILD_MODE="${BUILD_MODE:-release}"

export DEVECO_STUDIO_HOME="${DEVECO_STUDIO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-${DEVECO_STUDIO_HOME}/sdk}"
export OHOS_NDK_HOME="${OHOS_NDK_HOME:-${DEVECO_SDK_HOME}/default/openharmony}"
if [[ -d "${DEVECO_STUDIO_HOME}/jbr/Contents/Home" ]]; then
  export JAVA_HOME="${DEVECO_STUDIO_HOME}/jbr/Contents/Home"
  export PATH="${JAVA_HOME}/bin:${PATH}"
fi
export PATH="${DEVECO_STUDIO_HOME}/tools/node/bin:${DEVECO_STUDIO_HOME}/tools/ohpm/bin:${DEVECO_STUDIO_HOME}/tools/hvigor/bin:${PATH}"

cd "${ROOT_DIR}"
ohpm install --all

hvigorw --mode module \
  -p product=default \
  -p module=entry@default \
  -p buildMode="${BUILD_MODE}" \
  assembleHap --no-daemon

mkdir -p "${DIST_DIR}"
HAP_SRC="${ROOT_DIR}/entry/build/default/outputs/default/entry-default-unsigned.hap"
HAP_OUT="${DIST_DIR}/Astrolime-${VERSION}-unsigned.hap"
cp "${HAP_SRC}" "${HAP_OUT}"
(cd "${DIST_DIR}" && shasum -a 256 "Astrolime-${VERSION}-unsigned.hap" > SHA256SUMS.txt)

echo "=== Built ${HAP_OUT} ==="
ls -lh "${HAP_OUT}"
cat "${DIST_DIR}/SHA256SUMS.txt"
unzip -t "${HAP_OUT}" >/dev/null
unzip -l "${HAP_OUT}" | grep -E "modules\.abc|module\.json|input_method_config\.json"
