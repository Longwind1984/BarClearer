#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
EXTRA_FLAGS=()

# Under Apple CommandLineTools (without full Xcode), Swift Testing requires explicit rpaths
# for Testing.framework and lib_TestingInterop.dylib.
if [[ "${DEV_DIR}" == *"CommandLineTools"* ]]; then
    CLT_FRAMEWORKS="${DEV_DIR}/Library/Developer/Frameworks"
    CLT_USRLIB="${DEV_DIR}/usr/lib/swift/macosx"
    if [[ -d "${CLT_FRAMEWORKS}" ]]; then
        EXTRA_FLAGS+=(-Xlinker -rpath -Xlinker "${CLT_FRAMEWORKS}")
    fi
    if [[ -d "${CLT_USRLIB}" ]]; then
        EXTRA_FLAGS+=(-Xlinker -rpath -Xlinker "${CLT_USRLIB}")
    fi
fi

if [[ "${#EXTRA_FLAGS[@]}" -gt 0 ]]; then
    swift test "${EXTRA_FLAGS[@]}" "$@"
else
    swift test "$@"
fi
