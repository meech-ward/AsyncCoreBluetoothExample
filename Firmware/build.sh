#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
: "${IDF_PATH:?Activate ESP-IDF in this shell first}"
export IDF_COMPONENT_MANAGER=0
build="$PWD/.build/esp32c6"
idf.py -B "$build" -DIDF_TARGET=esp32c6 -DSDKCONFIG="$build/sdkconfig" build
python3 -B tests/image.py "$build"
