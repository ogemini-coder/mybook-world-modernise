#!/bin/bash
# Cross-compile static Dropbear 2026.95 (multi-call) for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out}"
DROPBEAR_VER="2026.95"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "dropbear-$DROPBEAR_VER" ]; then
    curl -fsSL -o "dropbear-$DROPBEAR_VER.tar.bz2" "https://matt.ucc.asn.au/dropbear/releases/dropbear-$DROPBEAR_VER.tar.bz2"
    tar xjf "dropbear-$DROPBEAR_VER.tar.bz2"
fi

cd "dropbear-$DROPBEAR_VER"
cat > localoptions.h <<'EOF'
#define DROPBEAR_SMALL_CODE 0
#define INETD_MODE 0
#define SFTPSERVER_PATH "/usr/sbin/sftp-server"
#define DEFAULT_PATH "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
#define DEFAULT_ROOT_PATH "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
EOF

./configure \
    --host="$T" \
    --disable-zlib \
    --disable-lastlog \
    --disable-utmp \
    --disable-utmpx \
    --disable-wtmp \
    --disable-wtmpx \
    --disable-harden \
    CC="$T-gcc" \
    CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s" \
    LDFLAGS="-static -no-pie"

make -j"$(nproc)" PROGRAMS="dropbear dbclient dropbearkey scp" MULTI=1 STATIC=1

if $T-nm dropbearmulti | grep -qE '__kernel_cmpxchg64|__check_for_sync8_kernelhelper'; then
    echo "WARNING: binary uses 64-bit kernel helpers (incompatible with Linux 2.6.24)" >&2
    exit 1
fi

cp dropbearmulti "$OUT/dropbearmulti"
$T-strip "$OUT/dropbearmulti"
ls -lh "$OUT/dropbearmulti"
file "$OUT/dropbearmulti"
