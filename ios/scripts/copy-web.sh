#!/bin/bash
set -euo pipefail

ROOT="${SRCROOT:-$(cd "$(dirname "$0")/../.." && pwd)}"
WEB_ROOT="$(cd "${ROOT}/.." && pwd)"
DEST="${TARGET_BUILD_DIR:-${ROOT}/build}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:-www-preview}/www"

if [[ -z "${TARGET_BUILD_DIR:-}" ]]; then
  DEST="${ROOT}/build/www"
fi

rm -rf "${DEST}"
mkdir -p "${DEST}/data"

cp "${WEB_ROOT}/index.html" "${DEST}/index.html"
if [[ -f "${WEB_ROOT}/404.html" ]]; then
  cp "${WEB_ROOT}/404.html" "${DEST}/404.html"
fi
if [[ -f "${WEB_ROOT}/privacy.html" ]]; then
  cp "${WEB_ROOT}/privacy.html" "${DEST}/privacy.html"
fi
cp -R "${WEB_ROOT}/data/." "${DEST}/data/"

echo "Copied LEOR web bundle to ${DEST}"
