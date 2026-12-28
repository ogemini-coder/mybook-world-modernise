#!/bin/bash
# Cross-compile static smartmontools 7.5 (smartctl + smartd) for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out}"
SMART_VER="7.5"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "smartmontools-$SMART_VER" ]; then
    curl -fsSL -o "smartmontools-$SMART_VER.tar.gz" \
      "https://github.com/smartmontools/smartmontools/releases/download/RELEASE_${SMART_VER//./_}/smartmontools-$SMART_VER.tar.gz"
    tar xzf "smartmontools-$SMART_VER.tar.gz"
fi

cd "smartmontools-$SMART_VER"
make distclean >/dev/null 2>&1 || true

./configure \
  --host="$T" \
  --prefix=/usr/local \
  --without-libcap-ng \
  --without-selinux \
  --without-libsystemd \
  --with-initscriptdir=no \
  --with-systemdsystemunitdir=no \
  CC="$T-gcc" CXX="$T-g++" \
  CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE" \
  CXXFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE" \
  LDFLAGS="-static -no-pie"

make -j"$(nproc)" smartctl smartd

for b in smartctl smartd; do
    cp "$b" "$OUT/$b"
    "$T-strip" "$OUT/$b"
    "$T-readelf" -l "$OUT/$b" | grep -i interp && { echo "ERROR: $b has PT_INTERP"; exit 1; } || true
    "$T-objdump" -d "$OUT/$b" | grep -qi 'ffff0f60' && { echo "ERROR: $b uses kuser_cmpxchg64"; exit 1; } || true
    ls -lh "$OUT/$b"
    file "$OUT/$b"
done
