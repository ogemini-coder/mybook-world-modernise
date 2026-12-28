#!/bin/bash
# Cross-compile static rsync 3.5.2 (with zlib 1.4 and xxHash 0.8.4) for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
SYSROOT="${SYSROOT:-$WORKDIR/sysroot}"
OUT="${OUT:-$(pwd)/out}"
RSYNC_VER="3.5.2"
ZLIB_VER="1.4"
XXHASH_VER="0.8.4"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$SYSROOT/lib" "$SYSROOT/include" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

# 1. zlib
if [ ! -d "zlib-$ZLIB_VER" ]; then
    curl -fsSL -o "zlib-$ZLIB_VER.tar.gz" "https://github.com/madler/zlib/releases/download/v$ZLIB_VER/zlib-$ZLIB_VER.tar.gz"
    tar xzf "zlib-$ZLIB_VER.tar.gz"
fi
if [ ! -f "$SYSROOT/lib/libz.a" ]; then
    (cd "zlib-$ZLIB_VER" && make distclean >/dev/null 2>&1 || true
     CC="$T-gcc" AR="$T-ar" RANLIB="$T-ranlib" CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s" ./configure --prefix="$SYSROOT" --static
     make -j"$(nproc)" && make install)
fi

# 2. xxHash
if [ ! -d "xxHash-$XXHASH_VER" ]; then
    curl -fsSL -o "xxHash-$XXHASH_VER.tar.gz" "https://github.com/Cyan4973/xxHash/archive/refs/tags/v$XXHASH_VER.tar.gz"
    tar xzf "xxHash-$XXHASH_VER.tar.gz"
fi
if [ ! -f "$SYSROOT/lib/libxxhash.a" ]; then
    (cd "xxHash-$XXHASH_VER" && make clean >/dev/null 2>&1 || true
     make -j"$(nproc)" CC="$T-gcc" AR="$T-ar" CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s" libxxhash.a
     cp libxxhash.a "$SYSROOT/lib/" && cp xxhash.h xxh3.h "$SYSROOT/include/")
fi

# 3. rsync
if [ ! -d "rsync-$RSYNC_VER" ]; then
    curl -fsSL -o "rsync-$RSYNC_VER.tar.gz" "https://github.com/RsyncProject/rsync/releases/download/v$RSYNC_VER/rsync-$RSYNC_VER.tar.gz"
    tar xzf "rsync-$RSYNC_VER.tar.gz"
fi

cd "rsync-$RSYNC_VER"
make distclean >/dev/null 2>&1 || true
CC="$T-gcc" \
CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -I$SYSROOT/include" \
LDFLAGS="-static -no-pie -L$SYSROOT/lib" \
ac_cv_func_openat2=no \
./configure \
    --host="$T" \
    --disable-openssl \
    --disable-zstd \
    --disable-lz4 \
    --disable-idn \
    --disable-md2man \
    --disable-acl-support \
    --disable-xattr-support \
    --with-included-popt=yes \
    --with-included-zlib=no

make -j"$(nproc)"
cp rsync "$OUT/rsync"
$T-strip "$OUT/rsync"

if $T-objdump -d "$OUT/rsync" | grep -qE '0xffff0f60|__kuser_cmpxchg64'; then
    echo "WARNING: binary uses 64-bit kernel helpers (incompatible with Linux 2.6.24)" >&2
    exit 1
fi

ls -lh "$OUT/rsync"
file "$OUT/rsync"
