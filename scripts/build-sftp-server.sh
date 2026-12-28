#!/bin/bash
# Cross-compile static OpenSSH 9.9p2 sftp-server for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out}"
OPENSSH_VER="9.9p2"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "openssh-$OPENSSH_VER" ]; then
    curl -fsSL -o "openssh-$OPENSSH_VER.tar.gz" "https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-$OPENSSH_VER.tar.gz"
    tar xzf "openssh-$OPENSSH_VER.tar.gz"
fi

cd "openssh-$OPENSSH_VER"
./configure \
    --host="$T" \
    --without-openssl \
    --without-zlib \
    --without-selinux \
    --without-pam \
    --without-pie \
    --disable-lastlog \
    --disable-utmp \
    --disable-utmpx \
    --disable-wtmp \
    --disable-wtmpx \
    --disable-strip \
    CC="$T-gcc" \
    LD="$T-gcc" \
    AR="$T-ar" \
    RANLIB="$T-ranlib" \
    CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s" \
    LDFLAGS="-static -no-pie"

make -j"$(nproc)" sftp-server
# Explicit non-PIE static link for Linux 2.6.24 compatibility
$T-gcc -o sftp-server sftp-common.o sftp-server.o sftp-server-main.o \
    -L. -Lopenbsd-compat/ -static -no-pie -lssh -lopenbsd-compat -lssh

if $T-nm sftp-server | grep -qE '__kernel_cmpxchg64|__check_for_sync8_kernelhelper'; then
    echo "WARNING: binary uses 64-bit kernel helpers (incompatible with Linux 2.6.24)" >&2
    exit 1
fi

cp sftp-server "$OUT/sftp-server"
$T-strip "$OUT/sftp-server"
ls -lh "$OUT/sftp-server"
file "$OUT/sftp-server"
