#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
PRODUCT_NAME="BarClearer"
APP_BUNDLE="${PROJECT_DIR}/dist/${PRODUCT_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
INSTALL_PATH="/Applications/${PRODUCT_NAME}.app"

DO_INSTALL=1
REGEN_ICON=0
for arg in "$@"; do
    case "${arg}" in
        --no-install) DO_INSTALL=0 ;;
        --regen-icon) REGEN_ICON=1 ;;
        *)
            echo "Unknown argument: ${arg}" >&2
            exit 2
            ;;
    esac
done

cd "${PROJECT_DIR}"

if [[ "${REGEN_ICON}" -eq 1 || ! -f "${PROJECT_DIR}/Resources/AppIcon.icns" ]]; then
    echo "Generating Resources/AppIcon.icns..."
    swift "${SCRIPT_DIR}/generate-icon.swift"
fi

echo "Building ${PRODUCT_NAME} (release)..."
swift build --configuration release --product "${PRODUCT_NAME}"
BIN_DIR="$(swift build --configuration release --show-bin-path)"
BINARY_PATH="${BIN_DIR}/${PRODUCT_NAME}"

if [[ ! -x "${BINARY_PATH}" ]]; then
    echo "Missing built executable at ${BINARY_PATH}" >&2
    exit 1
fi

rm -rf "${APP_BUNDLE}"
mkdir -p "${CONTENTS_DIR}/MacOS" "${CONTENTS_DIR}/Resources"
install -m 755 "${BINARY_PATH}" "${CONTENTS_DIR}/MacOS/${PRODUCT_NAME}"
install -m 644 "${PROJECT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
install -m 644 "${PROJECT_DIR}/Resources/AppIcon.icns" "${CONTENTS_DIR}/Resources/AppIcon.icns"

plutil -lint "${CONTENTS_DIR}/Info.plist"

# Resolve signing identity:
# 1. Explicit CODESIGN_IDENTITY env var wins (e.g. CODESIGN_IDENTITY="-" for ad-hoc).
# 2. Otherwise prefer a stable local Apple Development / BarClearer identity so rebuilds
#    preserve macOS TCC Accessibility grants across upgrades.
# 3. Fallback cleanly to ad-hoc "-".
IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "${IDENTITY}" ]]; then
    AUTO_ID="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Apple Development:|BarClearer/{print $2; exit}')"
    if [[ -n "${AUTO_ID}" ]]; then
        IDENTITY="${AUTO_ID}"
    else
        IDENTITY="-"
    fi
fi

echo "Signing ${APP_BUNDLE} with identity: ${IDENTITY}"
codesign --force --deep --sign "${IDENTITY}" "${APP_BUNDLE}"
codesign --verify --deep --strict "${APP_BUNDLE}"

if [[ "${DO_INSTALL}" -eq 1 ]]; then
    echo "Installing to ${INSTALL_PATH}..."
    rm -rf "${INSTALL_PATH}"
    ditto "${APP_BUNDLE}" "${INSTALL_PATH}"
    codesign --verify --deep --strict "${INSTALL_PATH}"
    echo "Installed ${INSTALL_PATH}"
else
    echo "Built ${APP_BUNDLE} (--no-install)"
fi
