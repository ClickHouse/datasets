#!/usr/bin/env bash
# build.sh [output]: builds minicrawl-crawler against the system libcurl.
#
# Needs a C++20 compiler and libcurl's headers (Debian/Ubuntu: libcurl4-openssl-dev). For the key
# exchange group in the log and an ML-KEM key share in the handshake, libcurl must be 8.x built
# with OpenSSL 3.5 or newer (Ubuntu 26.04 ships 8.18 with OpenSSL 3.5.5); older ones build and
# run, but log less and offer only classical groups.
#
# CURL_INCLUDE=<dir> uses headers from elsewhere, e.g. a libcurl4-openssl-dev .deb unpacked with
# `dpkg -x` instead of installed; the library is then the system's libcurl.so.4.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${1:-$here/minicrawl-crawler}"
if [ -n "${CURL_INCLUDE:-}" ]; then
    cflags="-I$CURL_INCLUDE"
    libs="$(ls /usr/lib/*/libcurl.so.4 /usr/lib64/libcurl.so.4 2>/dev/null | head -1 || true)"
    [ -n "$libs" ] || { echo "libcurl.so.4 not found" >&2; exit 1; }
elif command -v curl-config >/dev/null; then
    cflags="$(curl-config --cflags)"
    libs="$(curl-config --libs)"
else
    echo "libcurl headers not found: install libcurl4-openssl-dev, or set CURL_INCLUDE" >&2
    exit 1
fi
# shellcheck disable=SC2086
${CXX:-g++} -std=c++20 -O2 -Wall -Wextra $cflags -o "$out" "$here/minicrawl_crawler.cpp" $libs -pthread
echo "$out"
