#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
flags=(-std=c++23 -fno-rtti -fno-exceptions -Wall -Wextra -Werror -O2)
if [[ ${SANITIZE:-0} == 1 ]]; then
    flags+=(-fsanitize=address,undefined -fno-omit-frame-pointer)
fi
"${CXX:-c++}" "${flags[@]}" -Imain tests/host.cpp -o "$scratch/check"
"$scratch/check"
