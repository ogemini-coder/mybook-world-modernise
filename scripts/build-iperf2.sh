#!/bin/bash
# Cross-compile static iperf 2.2.2 (iperf2) for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out}"
IPERF_VER="2.2.2"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "iperf-$IPERF_VER" ]; then
    curl -fsSL -o "iperf-$IPERF_VER.tar.gz" \
      "https://downloads.sourceforge.net/project/iperf2/iperf-$IPERF_VER.tar.gz"
    tar xzf "iperf-$IPERF_VER.tar.gz"
fi

cd "iperf-$IPERF_VER"
make distclean >/dev/null 2>&1 || true

# Disable Linux >2.6.24 socket options/syscalls (sendmmsg/recvmmsg, SO_REUSEPORT, SO_MAX_PACING_RATE, etc.)
./configure \
  --host="$T" \
  --prefix=/usr/local \
  --disable-fastsampling \
  ac_cv_func_malloc_0_nonnull=yes \
  ac_cv_func_sendmmsg=no \
  ac_cv_func_recvmmsg=no \
  ac_cv_have_decl_SO_REUSEPORT=no \
  ac_cv_have_decl_SO_MAX_PACING_RATE=no \
  ac_cv_have_decl_SO_TXTIME=no \
  ac_cv_have_decl_SO_ZEROCOPY=no \
  ac_cv_have_decl_MSG_ZEROCOPY=no \
  ac_cv_have_decl_TCP_NOTSENT_LOWAT=no \
  ac_cv_have_decl_TCP_TX_DELAY=no \
  CC="$T-gcc" CXX="$T-g++" \
  CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE" \
  CXXFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE" \
  LDFLAGS="-static -no-pie"

make -j"$(nproc)"
cp src/iperf "$OUT/iperf"
"$T-strip" "$OUT/iperf"
"$T-readelf" -l "$OUT/iperf" | grep -i interp && { echo "ERROR: iperf has PT_INTERP"; exit 1; } || true
"$T-objdump" -d "$OUT/iperf" | grep -qi 'ffff0f60' && { echo "ERROR: iperf uses kuser_cmpxchg64"; exit 1; } || true
ls -lh "$OUT/iperf"
file "$OUT/iperf"
