#!/bin/bash
# Cross-compile static iperf3 3.22.2 for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out}"
IPERF3_VER="3.22.2"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "iperf-$IPERF3_VER" ]; then
    curl -fsSL -o "iperf-$IPERF3_VER.tar.gz" \
      "https://downloads.es.net/pub/iperf/iperf-$IPERF3_VER.tar.gz" || \
    curl -fsSL -o "iperf-$IPERF3_VER.tar.gz" \
      "https://github.com/esnet/iperf/releases/download/$IPERF3_VER/iperf-$IPERF3_VER.tar.gz"
    tar xzf "iperf-$IPERF3_VER.tar.gz"
fi

cd "iperf-$IPERF3_VER"
make distclean >/dev/null 2>&1 || true

# Disable OpenSSL, stdatomic (avoids 64-bit kernel atomics on 2.6.24), and Linux >2.6.24 sockopts
./configure \
  --host="$T" \
  --prefix=/usr/local \
  --enable-static-bin \
  --disable-shared \
  --without-openssl \
  ac_cv_header_stdatomic_h=no \
  CC="$T-gcc" \
  CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE" \
  LDFLAGS="-static -no-pie"

make -j"$(nproc)" -C src iperf3
cp src/iperf3 "$OUT/iperf3"
"$T-strip" "$OUT/iperf3"
"$T-readelf" -l "$OUT/iperf3" | grep -i interp && { echo "ERROR: iperf3 has PT_INTERP"; exit 1; } || true
"$T-objdump" -d "$OUT/iperf3" | grep -qi 'ffff0f60' && { echo "ERROR: iperf3 uses kuser_cmpxchg64"; exit 1; } || true
ls -lh "$OUT/iperf3"
file "$OUT/iperf3"
