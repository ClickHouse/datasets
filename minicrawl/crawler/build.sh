#!/usr/bin/env bash
# build.sh [output]: builds minicrawl-crawler against the system libcurl and OpenSSL.
#
# Needs a C++20 compiler and the headers of libcurl and OpenSSL (Debian/Ubuntu:
# libcurl4-openssl-dev, libssl-dev). libcurl must be built with OpenSSL - the metadata column
# reads each handshake through OpenSSL's own callbacks, so it must be the same OpenSSL libcurl
# uses. For the key exchange group in the log and an ML-KEM key share in the handshake, libcurl
# must be 8.x with OpenSSL 3.5 or newer (Ubuntu 26.04 ships 8.18 with OpenSSL 3.5.5).
#
# CURL_INCLUDE=<dir> and OPENSSL_INCLUDE=<dir> use headers from elsewhere, e.g. the .debs unpacked
# with `dpkg -x` instead of installed; the libraries are then the system's libcurl.so.4,
# libssl.so.3 and libcrypto.so.3.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${1:-$here/minicrawl-crawler}"
lib() { ls /usr/lib/*/"$1" /usr/lib64/"$1" /usr/lib/"$1" 2>/dev/null | head -1 || true; }
if [ -n "${CURL_INCLUDE:-}" ]; then
    cflags="-I$CURL_INCLUDE"
    libs="$(lib libcurl.so.4)"
    [ -n "$libs" ] || { echo "libcurl.so.4 not found" >&2; exit 1; }
elif command -v curl-config >/dev/null; then
    cflags="$(curl-config --cflags)"
    libs="$(curl-config --libs)"
else
    echo "libcurl headers not found: install libcurl4-openssl-dev, or set CURL_INCLUDE" >&2
    exit 1
fi
if [ -n "${OPENSSL_INCLUDE:-}" ]; then
    # opensslconf.h lives in the multiarch directory next to the generic ones.
    cflags="$cflags -I$OPENSSL_INCLUDE"
    for d in "$OPENSSL_INCLUDE"/*-linux-gnu; do [ -d "$d" ] && cflags="$cflags -I$d"; done
    ssl="$(lib libssl.so.3)"; crypto="$(lib libcrypto.so.3)"
    [ -n "$ssl" ] && [ -n "$crypto" ] || { echo "libssl.so.3 / libcrypto.so.3 not found" >&2; exit 1; }
    libs="$libs $ssl $crypto"
elif pkg-config --exists openssl 2>/dev/null; then
    cflags="$cflags $(pkg-config --cflags openssl)"
    libs="$libs $(pkg-config --libs openssl)"
else
    libs="$libs -lssl -lcrypto"
fi
# shellcheck disable=SC2086
${CXX:-g++} -std=c++20 -O2 -Wall -Wextra $cflags -o "$out" "$here/minicrawl_crawler.cpp" $libs -pthread
echo "$out"
